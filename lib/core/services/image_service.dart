import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_background_remover/image_background_remover.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/app_logger.dart';

class UploadImagePayload {
  const UploadImagePayload({
    required this.bytes,
    required this.extension,
    required this.contentType,
  });

  final Uint8List bytes;
  final String extension;
  final String contentType;
}

class ImageService {
  factory ImageService() => instance;

  ImageService._internal();

  static final ImageService instance = ImageService._internal();

  static const int _maxCompressedBytes = 500 * 1024;
  static const String _logTag = 'image_service';
  final ImagePicker _picker = ImagePicker();

  Future<XFile?> captureImage({required bool fromCamera}) async {
    try {
      final source = fromCamera ? ImageSource.camera : ImageSource.gallery;
      return await _picker.pickImage(source: source);
    } catch (e, st) {
      AppLogger.error(_logTag, 'captureImage failed', e, st);
      return null;
    }
  }

  /// Multi-select for bulk wardrobe import. [limit] caps the selection in the
  /// system picker where the platform supports it.
  Future<List<XFile>> pickImages({int? limit}) async {
    try {
      return await _picker.pickMultiImage(imageQuality: 92, limit: limit);
    } catch (e, st) {
      AppLogger.error(_logTag, 'pickImages failed', e, st);
      return const [];
    }
  }

  /// Small JPEG used for vision tagging. Keeps AI latency/cost low.
  Future<Uint8List?> createTaggingThumbnail(Uint8List imageBytes) async {
    try {
      return await FlutterImageCompress.compressWithList(
        imageBytes,
        minWidth: 640,
        minHeight: 640,
        quality: 60,
        format: CompressFormat.jpeg,
      );
    } catch (e, st) {
      AppLogger.error(_logTag, 'createTaggingThumbnail failed', e, st);
      return null;
    }
  }

  /// Creates a thumbnail (~400x600 WebP) for efficient grid display.
  /// Returns null on failure (caller should handle gracefully).
  Future<Uint8List?> createThumbnail(Uint8List imageBytes) async {
    try {
      return await FlutterImageCompress.compressWithList(
        imageBytes,
        minWidth: 400,
        minHeight: 600,
        quality: 70,
        format: CompressFormat.webp,
      );
    } catch (e, st) {
      AppLogger.error(_logTag, 'createThumbnail failed', e, st);
      return null;
    }
  }

  /// Memoised ONNX session init. Every caller shares one in-flight future, so
  /// the bulk importer and the single-capture path can both await readiness
  /// without racing or creating a second session.
  Future<void>? _backgroundRemoverReady;

  /// Makes sure the ONNX session exists. Safe to call repeatedly/concurrently.
  Future<void> ensureBackgroundRemoverReady() {
    final pending = _backgroundRemoverReady;
    if (pending != null) return pending;

    final future = _initBackgroundRemover();
    _backgroundRemoverReady = future;
    // Never cache a failure: the next attempt should retry.
    future.catchError((Object _) {
      if (identical(_backgroundRemoverReady, future)) {
        _backgroundRemoverReady = null;
      }
    });
    return future;
  }

  Future<void> _initBackgroundRemover() async {
    try {
      await BackgroundRemover.instance.initializeOrt();
    } catch (e) {
      throw Exception(
        'Failed to initialize background remover ONNX session: $e',
      );
    }
  }

  Future<void> initializeBackgroundRemover() => ensureBackgroundRemoverReady();

  Future<Uint8List> removeBackgroundOnDevice(Uint8List imageBytes) async {
    try {
      await ensureBackgroundRemoverReady();
      final ui.Image uiImage = await BackgroundRemover.instance.removeBg(
        imageBytes,
        threshold: 0.5,
        smoothMask: true,
        enhanceEdges: true,
      );

      final byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('removeBg returned image bytes as null');
      }

      return byteData.buffer.asUint8List();
    } catch (e) {
      throw Exception('On-device background removal failed: $e');
    }
  }

  Future<void> disposeBackgroundRemover() async {
    // The memo is stale once the session is gone; the next caller re-inits.
    _backgroundRemoverReady = null;
    try {
      await BackgroundRemover.instance.dispose();
    } catch (e) {
      AppLogger.warn(_logTag, 'disposeBackgroundRemover failed', e);
    }
  }

  Future<Uint8List?> compressImage(XFile file) async {
    try {
      if (file.path.isEmpty) {
        AppLogger.warn(_logTag, 'compressImage: file path is empty');
        return null;
      }

      int quality = 70;
      Uint8List? compressed;

      while (quality >= 20) {
        compressed = await FlutterImageCompress.compressWithFile(
          file.path,
          minWidth: 800,
          minHeight: 800,
          quality: quality,
          format: CompressFormat.jpeg,
        );

        if (compressed == null) {
          AppLogger.warn(_logTag, 'compressImage: compression returned null');
          return null;
        }

        if (compressed.lengthInBytes < _maxCompressedBytes) {
          return compressed;
        }

        quality -= 10;
      }

      final size = compressed?.lengthInBytes ?? -1;
      AppLogger.warn(
        _logTag,
        'compressImage: unable to compress below 500KB (final $size bytes)',
      );
      return null;
    } catch (e, st) {
      AppLogger.error(_logTag, 'compressImage failed', e, st);
      return null;
    }
  }

  Future<UploadImagePayload?> optimizeProcessedImageForUpload(
    Uint8List cleanImageBytes,
  ) async {
    if (cleanImageBytes.isEmpty) {
      AppLogger.warn(_logTag, 'optimizeProcessedImageForUpload: empty bytes');
      return null;
    }

    if (cleanImageBytes.lengthInBytes <= _maxCompressedBytes) {
      return UploadImagePayload(
        bytes: cleanImageBytes,
        extension: 'png',
        contentType: 'image/png',
      );
    }

    final dimensions = await _decodeImageDimensions(cleanImageBytes);
    final sourceWidth = dimensions?.$1 ?? 1024;
    final sourceHeight = dimensions?.$2 ?? 1024;
    var bestSize = cleanImageBytes.lengthInBytes;

    const scales = [1.0, 0.85, 0.7, 0.55, 0.45];
    const qualities = [90, 80, 70, 60];

    for (final scale in scales) {
      final targetWidth = math.max(1, (sourceWidth * scale).round());
      final targetHeight = math.max(1, (sourceHeight * scale).round());

      for (final quality in qualities) {
        final candidate = await FlutterImageCompress.compressWithList(
          cleanImageBytes,
          minWidth: targetWidth,
          minHeight: targetHeight,
          quality: quality,
          format: CompressFormat.webp,
          keepExif: false,
        );

        if (candidate.isEmpty) {
          continue;
        }

        final candidateSize = candidate.lengthInBytes;
        if (candidateSize < bestSize) {
          bestSize = candidateSize;
        }

        if (candidateSize <= _maxCompressedBytes) {
          AppLogger.debug(
            _logTag,
            'optimized processed image: '
            '${cleanImageBytes.lengthInBytes} -> $candidateSize bytes',
          );
          return UploadImagePayload(
            bytes: candidate,
            extension: 'webp',
            contentType: 'image/webp',
          );
        }
      }
    }

    AppLogger.warn(
      _logTag,
      'unable to reduce processed image below 500KB '
      '(input ${cleanImageBytes.lengthInBytes} bytes, best $bestSize bytes)',
    );
    return null;
  }

  Future<(int, int)?> _decodeImageDimensions(Uint8List imageBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(imageBytes);
      final frameInfo = await codec.getNextFrame();
      final width = frameInfo.image.width;
      final height = frameInfo.image.height;
      frameInfo.image.dispose();
      codec.dispose();
      return (width, height);
    } catch (e) {
      AppLogger.warn(_logTag, 'decodeImageDimensions failed', e);
      return null;
    }
  }
}
