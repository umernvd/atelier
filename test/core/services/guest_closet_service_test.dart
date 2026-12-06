import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/core/models/clothing_item.dart';
import 'package:atelierapp/core/services/guest_closet_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return tempDir.path;
      }
      return null;
    });
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('guest_closet_test');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  ClothingItem sampleItem(
    String id, {
    DateTime? createdAt,
    String category = 'Shirt',
  }) {
    return ClothingItem(
      id: id,
      imagePath: '${tempDir.path}/guest_closet/images/$id.webp',
      category: category,
      color: 'Blue',
      fabric: 'Cotton',
      season: 'Summer',
      userId: 'demo-user',
      createdAt: createdAt ?? DateTime(2026, 11, 29, 12),
    );
  }

  File itemsFile() => File('${tempDir.path}/guest_closet/guest_items.json');

  group('isGuestEmail', () {
    test('matches only the demo email', () {
      expect(isGuestEmail('demo@atelier.app'), isTrue);
      expect(isGuestEmail('DEMO@ATELIER.APP'), isTrue);
      expect(isGuestEmail('user@example.com'), isFalse);
      expect(isGuestEmail(null), isFalse);
    });
  });

  group('GuestClosetService', () {
    test('saveImage writes bytes under guest_closet/images', () async {
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      final path = await GuestClosetService.saveImage(bytes, 'webp');
      final file = File(path);

      expect(file.path, contains('guest_closet/images/'));
      expect(file.path, endsWith('.webp'));
      expect(await file.readAsBytes(), bytes);
    });

    test('saveImage sanitises the extension', () async {
      final path = await GuestClosetService.saveImage(
        Uint8List.fromList([1]),
        '../png',
      );

      expect(path, endsWith('.png'));
      expect(File(path).existsSync(), isTrue);
    });

    test('add then load round-trips items newest first', () async {
      await GuestClosetService.add(
        sampleItem('old', createdAt: DateTime(2026, 11, 28)),
      );
      await GuestClosetService.add(
        sampleItem('new', createdAt: DateTime(2026, 11, 29)),
      );

      final loaded = await GuestClosetService.load();
      expect(loaded.map((e) => e.id), ['new', 'old']);
      expect(loaded.first.category, 'Shirt');
      expect(loaded.first.userId, 'demo-user');
    });

    test('load returns empty for a missing or corrupt file', () async {
      expect(await GuestClosetService.load(), isEmpty);

      await itemsFile().writeAsString('{not json');
      expect(await GuestClosetService.load(), isEmpty);
    });

    test('update changes tags and preserves identity', () async {
      final original = sampleItem('a');
      await GuestClosetService.add(original);

      final updated = await GuestClosetService.update(
        'a',
        category: 'Jeans',
        color: 'Black',
        fabric: 'Denim',
        season: 'All-Season',
      );

      expect(updated, isTrue);
      final loaded = (await GuestClosetService.load()).single;
      expect(loaded.category, 'Jeans');
      expect(loaded.color, 'Black');
      expect(loaded.fabric, 'Denim');
      expect(loaded.season, 'All-Season');
      expect(loaded.id, 'a');
      expect(loaded.imagePath, original.imagePath);
      expect(loaded.createdAt, original.createdAt);
    });

    test('update returns false for a missing item', () async {
      expect(
        await GuestClosetService.update(
          'missing',
          category: 'Shirt',
          color: 'Blue',
          fabric: 'Cotton',
          season: 'Summer',
        ),
        isFalse,
      );
    });

    test('write is atomic and leaves no temp file', () async {
      await GuestClosetService.add(sampleItem('a'));

      final dir = Directory('${tempDir.path}/guest_closet');
      final leftovers =
          dir.listSync().where((e) => e.path.endsWith('.tmp')).toList();
      expect(leftovers, isEmpty);
      expect(jsonDecode(await itemsFile().readAsString()), isA<List<dynamic>>());
    });

    test('clear deletes items and images', () async {
      await GuestClosetService.add(sampleItem('a'));
      await GuestClosetService.saveImage(Uint8List.fromList([1]), 'webp');

      await GuestClosetService.clear();

      expect(Directory('${tempDir.path}/guest_closet').existsSync(), isFalse);
      expect(await GuestClosetService.load(), isEmpty);
    });
  });
}
