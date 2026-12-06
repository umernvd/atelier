import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/clothing_item.dart';

/// Offline cache for one user's closet.
///
/// The cache file is scoped by user id so a cached closet can never be shown
/// to a different account (for example after a crash that skipped sign-out).
class ClosetCacheService {
  static const String _filePrefix = 'closet_cache';

  static Future<Directory> _dir() => getApplicationDocumentsDirectory();

  static Future<File> _fileFor(String userId) async {
    final dir = await _dir();
    return File('${dir.path}/${_filePrefix}_$userId.json');
  }

  static Future<void> save(String userId, List<ClothingItem> items) async {
    final file = await _fileFor(userId);
    final json = jsonEncode(items.map((e) => e.toJson()).toList());
    await file.writeAsString(json);
  }

  static Future<List<ClothingItem>?> load(String userId) async {
    try {
      final file = await _fileFor(userId);
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => ClothingItem.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  /// Clears one user's cache, or every closet cache file when [userId] is
  /// omitted (used on sign-out so no account data survives locally).
  static Future<void> clear({String? userId}) async {
    final dir = await _dir();
    if (!await dir.exists()) return;

    if (userId != null) {
      final file = await _fileFor(userId);
      if (await file.exists()) await file.delete();
      return;
    }

    await for (final entity in dir.list()) {
      final name = entity.path.split(Platform.pathSeparator).last;
      // Also removes the legacy single-file `closet_cache.json`.
      if (entity is File && name.startsWith(_filePrefix)) {
        await entity.delete();
      }
    }
  }
}
