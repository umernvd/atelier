import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/core/models/clothing_item.dart';
import 'package:atelierapp/core/services/closet_cache_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return tempDir.path;
          }
          return null;
        });
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('closet_cache_test');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  ClothingItem sampleItem(String id) => ClothingItem(
    id: id,
    imagePath: 'cleaned/user-1/$id.png',
    category: 'Shirt',
    color: 'Blue',
    fabric: 'Cotton',
    season: 'Summer',
    userId: 'user-1',
    createdAt: DateTime(2026, 10, 13),
  );

  File cacheFile([String userId = 'user-1']) =>
      File('${tempDir.path}/closet_cache_$userId.json');

  group('ClosetCacheService', () {
    test('save then load round-trips items', () async {
      final items = [sampleItem('a'), sampleItem('b')];

      await ClosetCacheService.save('user-1', items);
      final loaded = await ClosetCacheService.load('user-1');

      expect(loaded, isNotNull);
      expect(loaded, hasLength(2));
      expect(loaded![0].id, 'a');
      expect(loaded[0].category, 'Shirt');
      expect(loaded[1].id, 'b');
      expect(loaded[1].createdAt, DateTime(2026, 10, 13));
    });

    test('load returns null when the cache file does not exist', () async {
      expect(await ClosetCacheService.load('user-1'), isNull);
    });

    test('load returns null for corrupt JSON', () async {
      await cacheFile().writeAsString('{not valid json');

      expect(await ClosetCacheService.load('user-1'), isNull);
    });

    test('load returns null when an entry is missing created_at', () async {
      await cacheFile().writeAsString(
        jsonEncode([
          {'id': 'x', 'category': 'Shirt'},
        ]),
      );

      expect(await ClosetCacheService.load('user-1'), isNull);
    });

    test('caches are scoped per user and never cross-load', () async {
      await ClosetCacheService.save('user-1', [sampleItem('a')]);
      await ClosetCacheService.save('user-2', [sampleItem('b')]);

      final first = await ClosetCacheService.load('user-1');
      final second = await ClosetCacheService.load('user-2');

      expect(first!.single.id, 'a');
      expect(second!.single.id, 'b');
      expect(await ClosetCacheService.load('user-3'), isNull);
    });

    test('clear removes only the requested user', () async {
      await ClosetCacheService.save('user-1', [sampleItem('a')]);
      await ClosetCacheService.save('user-2', [sampleItem('b')]);

      await ClosetCacheService.clear(userId: 'user-1');

      expect(await ClosetCacheService.load('user-1'), isNull);
      expect(await ClosetCacheService.load('user-2'), isNotNull);
    });

    test('clear without a user removes every cache file', () async {
      await ClosetCacheService.save('user-1', [sampleItem('a')]);
      await ClosetCacheService.save('user-2', [sampleItem('b')]);
      await File('${tempDir.path}/closet_cache.json').writeAsString('[]');

      await ClosetCacheService.clear();

      final leftovers = tempDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('closet_cache'))
          .toList();
      expect(leftovers, isEmpty);
      expect(await ClosetCacheService.load('user-1'), isNull);
    });

    test('clear is a no-op when no cache exists', () async {
      await expectLater(ClosetCacheService.clear(), completes);
    });

    test('save overwrites previous contents', () async {
      await ClosetCacheService.save('user-1', [sampleItem('old')]);
      await ClosetCacheService.save(
        'user-1',
        [sampleItem('new1'), sampleItem('new2')],
      );

      final loaded = await ClosetCacheService.load('user-1');
      expect(loaded, hasLength(2));
      expect(loaded!.every((e) => e.id != 'old'), isTrue);
    });
  });
}
