import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/storage_service.dart';
import '../theme/theme.dart';

/// Renders a clothing image from a private-bucket path by resolving a
/// short-lived signed URL. Guest items use an absolute local file path and
/// are rendered directly from disk.
class ClothingImage extends ConsumerWidget {
  final String? path;
  final BoxFit fit;
  final Widget placeholder;
  final Widget errorWidget;

  const ClothingImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.placeholder = const Center(
      child: CircularProgressIndicator(color: AppTheme.ink, strokeWidth: 2),
    ),
    this.errorWidget = const Center(
      child: Icon(Icons.broken_image_outlined, color: AppTheme.ink),
    ),
  });

  static bool _isLocalFilePath(String value) {
    if (value.startsWith('file://')) return true;
    if (value.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(value);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raw = path?.trim();
    if (raw == null || raw.isEmpty) return errorWidget;

    if (_isLocalFilePath(raw)) {
      final filePath = raw.startsWith('file://')
          ? Uri.parse(raw).toFilePath()
          : raw;
      return Image.file(
        File(filePath),
        fit: fit,
        // Decode at ~2x display size to avoid OOM on budget devices
        cacheWidth: 200,
        cacheHeight: 330,
        errorBuilder: (_, _, _) => errorWidget,
      );
    }

    final normalized = storagePathFromValue(raw);
    if (normalized == null) return errorWidget;

    final signedUrl = ref.watch(signedImageUrlProvider(normalized));
    return signedUrl.when(
      loading: () => placeholder,
      error: (_, _) => errorWidget,
      data: (url) {
        if (url == null || url.isEmpty) return errorWidget;
        return CachedNetworkImage(
          imageUrl: url,
          cacheKey: normalized,
          fit: fit,
          // Decode at ~2x display size (grid item ~195x325) for sharpness
          memCacheWidth: 200,
          memCacheHeight: 330,
          // Limit disk cache entry size to prevent storage bloat
          maxWidthDiskCache: 400,
          maxHeightDiskCache: 600,
          // Faster fade transitions to reduce perceived latency
          fadeInDuration: const Duration(milliseconds: 100),
          fadeOutDuration: const Duration(milliseconds: 50),
          placeholder: (_, _) => placeholder,
          errorWidget: (_, _, _) => errorWidget,
        );
      },
    );
  }
}
