import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/clothing_item.dart';

/// Email of the retired shared demo account. It is recognised only so old
/// sessions stay confined to guest restrictions during rollout.
const String guestDemoEmail = 'demo@atelier.app';

bool isGuestEmail(String? email) =>
    email?.trim().toLowerCase() == guestDemoEmail;

/// A guest is an anonymous, per-installation Supabase user. The email check is
/// retained only to recognise and contain sessions created by the retired demo
/// account; it must never grant access to a privileged feature.
bool isGuestUser(User? user) =>
    user?.isAnonymous == true || isGuestEmail(user?.email);

/// Local-only closet used while signed in as the guest account.
///
/// Nothing in this service touches Supabase: guest items and images never
/// enter the database or the storage bucket. Files live under
/// `<documents>/guest_closet/` and are removed on sign-out.
class GuestClosetService {
  static const String _dirName = 'guest_closet';
  static const String _itemsFileName = 'guest_items.json';
  static const String _imagesDirName = 'images';

  static Future<Directory> _baseDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/$_dirName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<File> _itemsFile() async {
    final dir = await _baseDir();
    return File('${dir.path}/$_itemsFileName');
  }

  static String newItemId() =>
      'guest-${DateTime.now().microsecondsSinceEpoch}';

  /// Writes the processed image locally and returns its absolute path.
  static Future<String> saveImage(
    List<int> bytes,
    String extension,
  ) async {
    final dir = await _baseDir();
    final imagesDir = Directory('${dir.path}/$_imagesDirName');
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }

    final safeExtension = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final file = File(
      '${imagesDir.path}/$stamp.${safeExtension.isEmpty ? 'png' : safeExtension}',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Saves a thumbnail variant of the processed image for efficient grid display.
  static Future<String> saveThumbnail(
    List<int> bytes,
    String extension,
  ) async {
    final dir = await _baseDir();
    final imagesDir = Directory('${dir.path}/$_imagesDirName');
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }

    final safeExtension = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final file = File(
      '${imagesDir.path}/${stamp}_thumb.${safeExtension.isEmpty ? 'png' : safeExtension}',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<List<ClothingItem>> load() async {
    try {
      final file = await _itemsFile();
      if (!await file.exists()) return const [];

      final raw = await file.readAsString();
      final list = jsonDecode(raw) as List<dynamic>;
      final items = list
          .map((e) => ClothingItem.fromMap(e as Map<String, dynamic>))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    } catch (_) {
      // Corrupt or partially written JSON: start clean rather than crash.
      return const [];
    }
  }

  static Future<void> add(ClothingItem item) async {
    // `load()` may return the unmodifiable const [] for a missing/corrupt file.
    final items = <ClothingItem>[item, ...await load()];
    await _write(items);
  }

  /// Updates the tags of a local guest item. Returns false when the item is
  /// missing (for example after the guest folder was cleared).
  static Future<bool> update(
    String id, {
    required String category,
    required String color,
    required String fabric,
    required String season,
  }) async {
    final items = List<ClothingItem>.of(await load());
    final index = items.indexWhere((item) => item.id == id);
    if (index == -1) return false;

    final old = items[index];
    items[index] = ClothingItem(
      id: old.id,
      imagePath: old.imagePath,
      category: category,
      color: color,
      fabric: fabric,
      season: season,
      userId: old.userId,
      createdAt: old.createdAt,
    );
    await _write(items);
    return true;
  }

  /// Atomic write: a crash mid-write cannot corrupt the existing closet.
  static Future<void> _write(List<ClothingItem> items) async {
    final file = await _itemsFile();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode(items.map((e) => e.toJson()).toList()),
      flush: true,
    );
    // rename replaces the destination atomically; never delete the live file
    // first, which would leave a gap where the closet appears empty.
    await temp.rename(file.path);
  }

  /// Deletes every guest item and image on sign-out so a shared device never
  /// keeps the previous guest's closet.
  static Future<void> clear() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/$_dirName');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}
