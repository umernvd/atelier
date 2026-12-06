import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/clothing_item.dart';
import '../../core/services/ai_service.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/services/image_service.dart';
import '../../core/utils/app_logger.dart';
import '../closet/closet_controller.dart';

class BulkImportState {
  final bool isRunning;
  final bool done;
  final bool cancelled;
  final bool cancelling;
  final int total;
  final int processed;
  final int saved;
  final int failed;
  final String message;

  const BulkImportState({
    this.isRunning = false,
    this.done = false,
    this.cancelled = false,
    this.cancelling = false,
    this.total = 0,
    this.processed = 0,
    this.saved = 0,
    this.failed = 0,
    this.message = '',
  });

  double get progress => total == 0 ? 0 : (processed / total).clamp(0.0, 1.0);

  BulkImportState copyWith({
    bool? isRunning,
    bool? done,
    bool? cancelled,
    bool? cancelling,
    int? total,
    int? processed,
    int? saved,
    int? failed,
    String? message,
  }) {
    return BulkImportState(
      isRunning: isRunning ?? this.isRunning,
      done: done ?? this.done,
      cancelled: cancelled ?? this.cancelled,
      cancelling: cancelling ?? this.cancelling,
      total: total ?? this.total,
      processed: processed ?? this.processed,
      saved: saved ?? this.saved,
      failed: failed ?? this.failed,
      message: message ?? this.message,
    );
  }
}

/// Processes a gallery multi-select serially: background removal and the ONNX
/// session are not safe to run in parallel, and serial processing keeps memory
/// bounded on mid-range phones.
class BulkImportController extends Notifier<BulkImportState> {
  static const int maxBatch = 20;
  static const String _logTag = 'bulk_import';

  final ImageService _imageService = ImageService();
  final AIService _aiService = AIService();

  bool _cancelRequested = false;
  bool _taggingDisabled = false;

  @override
  BulkImportState build() => const BulkImportState();

  void cancel() {
    if (!state.isRunning || state.done || state.cancelling) return;
    _cancelRequested = true;
    state = state.copyWith(
      cancelling: true,
      message: 'Cancelling after this item...',
    );
  }

  Future<void> start(List<XFile> files) async {
    if (state.isRunning || files.isEmpty) return;

    _cancelRequested = false;
    _taggingDisabled = false;

    final batch = files.take(maxBatch).toList();
    state = BulkImportState(
      isRunning: true,
      total: batch.length,
      message: files.length > maxBatch
          ? 'Importing the first ${batch.length} of ${files.length}...'
          : 'Preparing ${batch.length} item(s)...',
    );

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      state = state.copyWith(
        isRunning: false,
        done: true,
        message: 'Please sign in again.',
      );
      return;
    }

    // Fail fast with a readable reason instead of silently skipping every
    // item while the ONNX session is unavailable.
    try {
      await _imageService.ensureBackgroundRemoverReady();
    } catch (e) {
      AppLogger.error(_logTag, 'background remover unavailable', e);
      state = state.copyWith(
        isRunning: false,
        done: true,
        message:
            'Background remover unavailable. Restart the app and try again.',
      );
      return;
    }

    final isGuest = isGuestUser(user);
    var saved = 0;
    var failed = 0;
    String? firstFailure;

    for (var i = 0; i < batch.length; i++) {
      if (_cancelRequested) break;

      state = state.copyWith(
        processed: i,
        saved: saved,
        failed: failed,
        message: 'Processing ${i + 1} of ${batch.length}...',
      );

      final failure = await _guardedProcessOne(batch[i], user.id, isGuest);
      if (failure == null) {
        saved++;
      } else {
        failed++;
        firstFailure ??= failure;
      }
      state = state.copyWith(
        processed: i + 1,
        saved: saved,
        failed: failed,
      );
    }

    ref.invalidate(closetControllerProvider);

    final cancelled = _cancelRequested && saved + failed < batch.length;
    final summary = cancelled
        ? 'Import cancelled. $saved added, $failed skipped.'
        : '$saved added, $failed skipped.';
    state = state.copyWith(
      isRunning: false,
      done: true,
      cancelling: false,
      cancelled: cancelled,
      processed: saved + failed,
      saved: saved,
      failed: failed,
      message: firstFailure == null
          ? summary
          : '$summary Reason: $firstFailure.',
    );
  }

  /// Last-resort guard: an unexpected throw must never abort the whole batch
  /// (the loop runs unawaited from the dialog).
  Future<String?> _guardedProcessOne(
    XFile file,
    String userId,
    bool isGuest,
  ) async {
    try {
      return await _processOne(file, userId, isGuest);
    } catch (e, st) {
      AppLogger.error(_logTag, 'item import failed', e, st);
      return 'processing error';
    }
  }

  /// Returns null on success, or a coarse reason for the UI summary. Raw
  /// exceptions are logged, never shown (AGENTS.md §21.1).
  Future<String?> _processOne(
    XFile file,
    String userId,
    bool isGuest,
  ) async {
    final compressed = await _imageService.compressImage(file);
    if (compressed == null || compressed.isEmpty) {
      return 'unreadable image';
    }

    final Uint8List clean;
    try {
      clean = await _imageService.removeBackgroundOnDevice(compressed);
    } catch (e, st) {
      AppLogger.error(_logTag, 'background removal failed', e, st);
      return 'background removal failed';
    }

    final payload = await _imageService.optimizeProcessedImageForUpload(clean);
    if (payload == null) return 'image could not be compressed';

    final String imagePath;
    if (isGuest) {
      try {
        imagePath = await GuestClosetService.saveImage(
          payload.bytes,
          payload.extension,
        );
      } catch (e, st) {
        AppLogger.error(_logTag, 'guest image save failed', e, st);
        return 'image could not be saved';
      }
    } else {
      final stamp = DateTime.now().microsecondsSinceEpoch;
      imagePath = 'cleaned/$userId/$stamp.${payload.extension}';
      try {
        await Supabase.instance.client.storage
            .from('clothing-images')
            .uploadBinary(
              imagePath,
              payload.bytes,
              fileOptions: FileOptions(
                contentType: payload.contentType,
                upsert: false,
              ),
            );
      } catch (e, st) {
        AppLogger.error(_logTag, 'upload failed', e, st);
        return 'upload failed';
      }
    }

    var tags = ClothingTags.empty;
    if (!isGuest && !_taggingDisabled) {
      try {
        final thumbnail =
            await _imageService.createTaggingThumbnail(payload.bytes) ??
                payload.bytes;
        tags = await _aiService
            .tagClothing(imageBytes: thumbnail)
            .timeout(const Duration(seconds: 25));
      } on AIServiceException catch (e) {
        if (e.statusCode == 429) {
          // Stop calling the tagger for the rest of this batch; still save
          // the remaining items so a quota limit cannot block the import.
          _taggingDisabled = true;
        }
        AppLogger.warn(_logTag, 'tagging skipped for one item', e);
      } catch (e) {
        AppLogger.warn(_logTag, 'tagging skipped for one item', e);
      }
    }

    final item = ClothingItem(
      id: isGuest ? GuestClosetService.newItemId() : null,
      imagePath: imagePath,
      category: tags.category.isEmpty ? 'Other' : tags.category,
      color: tags.color,
      fabric: tags.fabric,
      season: tags.season,
      userId: userId,
      createdAt: DateTime.now(),
    );

    try {
      if (isGuest) {
        await GuestClosetService.add(item);
      } else {
        await Supabase.instance.client
            .from('clothing_items')
            .insert(item.toInsertMap());
      }
    } catch (e, st) {
      AppLogger.error(_logTag, 'saving clothing item failed', e, st);
      if (!isGuest) {
        // Best effort: a failed insert would otherwise leave an orphan object
        // in the private bucket forever.
        await _removeUploadedObject(imagePath);
      }
      return 'could not be saved';
    }
    return null;
  }

  Future<void> _removeUploadedObject(String imagePath) async {
    try {
      await Supabase.instance.client.storage
          .from('clothing-images')
          .remove([imagePath]);
    } catch (e) {
      AppLogger.warn(_logTag, 'orphan cleanup failed', e);
    }
  }
}

final bulkImportControllerProvider =
    NotifierProvider<BulkImportController, BulkImportState>(
  BulkImportController.new,
);
