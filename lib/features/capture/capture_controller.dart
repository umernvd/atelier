import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/clothing_item.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/services/image_service.dart';
import '../../core/utils/app_logger.dart';
import '../closet/closet_controller.dart';

enum CaptureProcessingState {
  idle,
  compressing,
  removingBackground,
  uploading,
  complete,
  error,
}

class CaptureState {
  final CaptureProcessingState stage;
  final bool isCaptured;
  final String? cleanImagePath;

  /// Processed bytes kept in memory so the result screen can auto-tag
  /// without downloading the image back from storage.
  final Uint8List? cleanImageBytes;

  /// Thumbnail path for efficient grid display
  final String? thumbnailPath;

  final String? errorMessage;

  const CaptureState({
    this.stage = CaptureProcessingState.idle,
    this.isCaptured = false,
    this.cleanImagePath,
    this.cleanImageBytes,
    this.thumbnailPath,
    this.errorMessage,
  });

  bool get isProcessing =>
      stage == CaptureProcessingState.compressing ||
      stage == CaptureProcessingState.removingBackground ||
      stage == CaptureProcessingState.uploading;

  CaptureState copyWith({
    CaptureProcessingState? stage,
    bool? isCaptured,
    String? cleanImagePath,
    bool clearCleanImagePath = false,
    Uint8List? cleanImageBytes,
    bool clearCleanImageBytes = false,
    String? thumbnailPath,
    bool clearThumbnailPath = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return CaptureState(
      stage: stage ?? this.stage,
      isCaptured: isCaptured ?? this.isCaptured,
      cleanImagePath: clearCleanImagePath
          ? null
          : (cleanImagePath ?? this.cleanImagePath),
      cleanImageBytes: clearCleanImageBytes
          ? null
          : (cleanImageBytes ?? this.cleanImageBytes),
      thumbnailPath: clearThumbnailPath
          ? null
          : (thumbnailPath ?? this.thumbnailPath),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
    );
  }
}

class CaptureController extends Notifier<CaptureState> {
  static const String _storageBucket = 'clothing-images';
  static const String _logTag = 'capture_controller';
  final ImageService _imageService = ImageService();

  @override
  CaptureState build() {
    ref.onDispose(() {
      unawaited(_imageService.disposeBackgroundRemover());
      AppLogger.info(_logTag, 'disposed ONNX session');
    });

    unawaited(_initializeBackgroundRemover());
    return const CaptureState();
  }

  Future<void> _initializeBackgroundRemover() async {
    try {
      await _imageService.initializeBackgroundRemover();
      AppLogger.info(_logTag, 'ONNX session ready');
    } catch (e) {
      AppLogger.error(_logTag, 'ONNX init failed', e);
      _setStage(
        CaptureProcessingState.error,
        errorMessage: 'Background remover initialization failed: $e',
      );
    }
  }

  void _setStage(CaptureProcessingState next, {String? errorMessage}) {
    AppLogger.debug(_logTag, 'stage -> $next');
    state = state.copyWith(
      stage: next,
      errorMessage: errorMessage,
      clearErrorMessage: errorMessage == null,
    );
  }

  String _uniqueSuffix() =>
      '${DateTime.now().microsecondsSinceEpoch}_${math.Random().nextInt(1000000).toString().padLeft(6, '0')}';

  Future<void> processCapture({required bool fromCamera}) async {
    if (state.isProcessing || state.isCaptured) {
      return;
    }

    final file = await _imageService.captureImage(fromCamera: fromCamera);
    if (file == null) {
      return;
    }

    await _processFile(file);
  }

  Future<void> processCapturedFile(XFile file) async {
    if (state.isProcessing || state.isCaptured) {
      return;
    }

    await _processFile(file);
  }

  Future<void> _processFile(XFile file) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _setStage(
        CaptureProcessingState.error,
        errorMessage: 'Please sign in again to capture items.',
      );
      return;
    }
    final userId = user.id;
    final isGuest = isGuestUser(user);

    state = state.copyWith(
      stage: CaptureProcessingState.compressing,
      isCaptured: false,
      clearCleanImagePath: true,
      clearCleanImageBytes: true,
      clearErrorMessage: true,
    );
    AppLogger.debug(
      _logTag,
      'stage -> ${CaptureProcessingState.compressing}',
    );

    try {
      final compressedBytes = await _imageService.compressImage(file);
      if (compressedBytes == null || compressedBytes.isEmpty) {
        throw Exception('Unable to compress the selected image');
      }

      _setStage(CaptureProcessingState.removingBackground);
      final cleanImageBytes = await _imageService.removeBackgroundOnDevice(
        compressedBytes,
      );
      final uploadPayload = await _imageService.optimizeProcessedImageForUpload(
        cleanImageBytes,
      );
      if (uploadPayload == null) {
        throw Exception('Unable to optimize processed image below 500KB');
      }

      // Generate thumbnail for efficient grid display (~400x600 WebP)
      final thumbnailBytes = await _imageService.createThumbnail(cleanImageBytes);
      String? thumbnailPath;
      if (thumbnailBytes != null) {
        if (isGuest) {
          thumbnailPath = await GuestClosetService.saveThumbnail(
            thumbnailBytes,
            'webp',
          );
        } else {
          // For registered users, thumbnail goes to same folder with _thumb suffix
          final uniqueId = _uniqueSuffix();
          final thumbPath = 'cleaned/$userId/${uniqueId}_thumb.webp';
          await Supabase.instance.client.storage.from(_storageBucket).uploadBinary(
            thumbPath,
            thumbnailBytes,
            fileOptions: FileOptions(contentType: 'image/webp', upsert: false),
          );
          thumbnailPath = thumbPath;
        }
      }

      _setStage(CaptureProcessingState.uploading);
      final String cleanPath;
      if (isGuest) {
        // Guest content stays on this device. No storage upload, no DB row.
        cleanPath = await GuestClosetService.saveImage(
          uploadPayload.bytes,
          uploadPayload.extension,
        );
      } else {
        final uniqueId = _uniqueSuffix();
        cleanPath = 'cleaned/$userId/$uniqueId.${uploadPayload.extension}';
        final storage = Supabase.instance.client.storage.from(_storageBucket);

        await storage.uploadBinary(
          cleanPath,
          uploadPayload.bytes,
          fileOptions: FileOptions(
            contentType: uploadPayload.contentType,
            upsert: false,
          ),
        );
      }

      // The bucket is private; store the path and resolve a short-lived
      // signed URL at render time. Guests store an absolute local path.
      _setStage(CaptureProcessingState.complete);
      state = state.copyWith(
        isCaptured: true,
        cleanImagePath: cleanPath,
        cleanImageBytes: uploadPayload.bytes,
        thumbnailPath: thumbnailPath,
        clearErrorMessage: true,
      );
    } catch (e, st) {
      AppLogger.error(_logTag, 'processing failed', e, st);
      _setStage(
        CaptureProcessingState.error,
        errorMessage: 'Image processing failed: $e',
      );
      state = state.copyWith(
        isCaptured: false,
        clearCleanImagePath: true,
        clearCleanImageBytes: true,
        clearThumbnailPath: true,
      );
    }
  }

  void clearCapturedFlag() {
    state = state.copyWith(
      stage: CaptureProcessingState.idle,
      isCaptured: false,
      clearErrorMessage: true,
      clearCleanImagePath: true,
      clearCleanImageBytes: true,
      clearThumbnailPath: true,
    );
    AppLogger.debug(_logTag, 'stage -> ${CaptureProcessingState.idle}');
  }

  Future<bool> saveToCloset({
    required String category,
    required String color,
    required String fabric,
    required String season,
  }) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      state = state.copyWith(errorMessage: 'Please sign in again.');
      return false;
    }
    final userId = user.id;
    final isGuest = isGuestUser(user);

    final current = state;

    final item = ClothingItem(
      id: isGuest ? GuestClosetService.newItemId() : null,
      imagePath: current.cleanImagePath,
      category: category,
      color: color,
      fabric: fabric,
      season: season,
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

      // Force closet query to refetch so newly saved items appear immediately.
      ref.invalidate(closetControllerProvider);

      state = state.copyWith(clearErrorMessage: true);
      return true;
    } catch (e, st) {
      final message = 'Failed to save to closet: $e';
      AppLogger.error(_logTag, 'failed to save to closet', e, st);
      state = state.copyWith(errorMessage: message);
      return false;
    }
  }
}

final captureControllerProvider =
    NotifierProvider<CaptureController, CaptureState>(CaptureController.new);
