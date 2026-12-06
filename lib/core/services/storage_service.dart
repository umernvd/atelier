import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_logger.dart';

const String clothingImagesBucket = 'clothing-images';

/// Accepts either a bucket-relative path or a legacy public/signed URL and
/// returns the bucket-relative path. Returns `null` for empty values or
/// unrelated external URLs.
String? storagePathFromValue(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;

  final withoutQuery = trimmed.split('?').first.split('#').first;
  const marker = '/clothing-images/';
  final index = withoutQuery.indexOf(marker);
  if (index >= 0) {
    final path = withoutQuery.substring(index + marker.length);
    return path.isEmpty ? null : path;
  }

  // A full URL on another host cannot be signed by this project.
  if (withoutQuery.startsWith('http://') ||
      withoutQuery.startsWith('https://')) {
    return null;
  }
  return withoutQuery;
}

class StorageService {
  const StorageService();

  Future<String?> signedImageUrl(
    String path, {
    int expiresInSeconds = 3600,
  }) async {
    try {
      final url = await Supabase.instance.client.storage
          .from(clothingImagesBucket)
          .createSignedUrl(path, expiresInSeconds);
      return url.isEmpty ? null : url;
    } catch (e) {
      AppLogger.warn('storage', 'failed to sign image URL', e);
      return null;
    }
  }
}

final storageServiceProvider = Provider<StorageService>(
  (ref) => const StorageService(),
);

/// Signed URLs are cached for 50 minutes (they expire after 60), so scrolling
/// the closet does not re-sign every image on each rebuild.
final signedImageUrlProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, path) async {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 50), link.close);
  ref.onDispose(timer.cancel);

  return ref.read(storageServiceProvider).signedImageUrl(path);
});
