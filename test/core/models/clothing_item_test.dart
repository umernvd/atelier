import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/core/models/clothing_item.dart';

void main() {
  group('ClothingItem', () {
    final createdAt = DateTime(2026, 10, 13, 12);

    Map<String, dynamic> fullMap() => <String, dynamic>{
      'id': 'abc-123',
      'image_path': 'cleaned/user-1/img.png',
      'category': 'Shirt',
      'color': 'Blue',
      'fabric': 'Cotton',
      'season': 'Summer',
      'user_id': 'user-1',
      'created_at': createdAt.toIso8601String(),
    };

    test('fromMap parses all fields', () {
      final item = ClothingItem.fromMap(fullMap());

      expect(item.id, 'abc-123');
      expect(item.imagePath, 'cleaned/user-1/img.png');
      expect(item.category, 'Shirt');
      expect(item.color, 'Blue');
      expect(item.fabric, 'Cotton');
      expect(item.season, 'Summer');
      expect(item.userId, 'user-1');
      expect(item.createdAt, createdAt);
    });

    test('fromMap still reads the legacy image_url column', () {
      final item = ClothingItem.fromMap({
        'image_url': 'https://example.com/img.png',
        'created_at': createdAt.toIso8601String(),
      });

      expect(item.imagePath, 'https://example.com/img.png');
    });

    test('fromMap tolerates missing optional fields', () {
      final item = ClothingItem.fromMap({
        'created_at': createdAt.toIso8601String(),
      });

      expect(item.id, isNull);
      expect(item.imagePath, isNull);
      expect(item.category, isNull);
      expect(item.color, isNull);
      expect(item.fabric, isNull);
      expect(item.season, isNull);
      expect(item.userId, isNull);
      expect(item.createdAt, createdAt);
    });

    test('fromMap throws when created_at is missing', () {
      expect(() => ClothingItem.fromMap(const {}), throwsA(isA<TypeError>()));
    });

    test('fromMap throws when created_at is malformed', () {
      expect(
        () => ClothingItem.fromMap({'created_at': 'not-a-date'}),
        throwsFormatException,
      );
    });

    test('toInsertMap omits id and includes the rest', () {
      final item = ClothingItem.fromMap(fullMap());
      final map = item.toInsertMap();

      expect(map.containsKey('id'), isFalse);
      expect(map['image_path'], 'cleaned/user-1/img.png');
      expect(map.containsKey('image_url'), isFalse);
      expect(map['category'], 'Shirt');
      expect(map['color'], 'Blue');
      expect(map['fabric'], 'Cotton');
      expect(map['season'], 'Summer');
      expect(map['user_id'], 'user-1');
      expect(map['created_at'], createdAt.toIso8601String());
    });

    test('toJson includes id (cache format differs from insert format)', () {
      final item = ClothingItem.fromMap(fullMap());
      final json = item.toJson();

      expect(json['id'], 'abc-123');
      expect(json['image_path'], 'cleaned/user-1/img.png');
      expect(json['created_at'], createdAt.toIso8601String());
    });

    test('round-trips through fromMap(toJson())', () {
      final original = ClothingItem.fromMap(fullMap());
      final restored = ClothingItem.fromMap(original.toJson());

      expect(restored.id, original.id);
      expect(restored.imagePath, original.imagePath);
      expect(restored.category, original.category);
      expect(restored.color, original.color);
      expect(restored.fabric, original.fabric);
      expect(restored.season, original.season);
      expect(restored.userId, original.userId);
      expect(restored.createdAt, original.createdAt);
    });

    group('toPromptString', () {
      test('returns Unknown item when all four fields are empty', () {
        final item = ClothingItem(
          imagePath: null,
          category: null,
          color: '',
          fabric: '',
          season: '',
          userId: null,
          createdAt: createdAt,
        );
        expect(item.toPromptString(), 'Unknown item');
      });

      test('wraps season in parentheses only', () {
        final item = ClothingItem(
          imagePath: null,
          category: null,
          color: null,
          fabric: null,
          season: 'Winter',
          userId: null,
          createdAt: createdAt,
        );
        expect(item.toPromptString(), '(Winter)');
      });

      test('joins color category fabric (season)', () {
        final item = ClothingItem.fromMap(fullMap());
        expect(item.toPromptString(), 'Blue Shirt Cotton (Summer)');
      });

      test('skips empty-string fields', () {
        final item = ClothingItem(
          imagePath: null,
          category: 'Kurta',
          color: '',
          fabric: null,
          season: null,
          userId: null,
          createdAt: createdAt,
        );
        expect(item.toPromptString(), 'Kurta');
      });
    });
  });
}
