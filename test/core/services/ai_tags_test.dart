import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/core/services/ai_service.dart';

void main() {
  group('ClothingTags', () {
    test('fromMap reads and trims all four fields', () {
      final tags = ClothingTags.fromMap({
        'category': '  Shirt  ',
        'color': ' Navy ',
        'fabric': ' Cotton ',
        'season': ' All-Season ',
      });

      expect(tags.category, 'Shirt');
      expect(tags.color, 'Navy');
      expect(tags.fabric, 'Cotton');
      expect(tags.season, 'All-Season');
      expect(tags.isEmpty, isFalse);
    });

    test('fromMap tolerates missing keys and numeric values', () {
      final tags = ClothingTags.fromMap({
        'category': 12,
        'color': null,
      });

      expect(tags.category, '12');
      expect(tags.color, '');
      expect(tags.fabric, '');
      expect(tags.season, '');
    });

    test('empty constant reports isEmpty', () {
      expect(ClothingTags.empty.isEmpty, isTrue);
      expect(ClothingTags.empty.category, '');
    });
  });
}
