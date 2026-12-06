import 'package:flutter_test/flutter_test.dart';
import 'package:atelierapp/core/models/user_profile.dart';

void main() {
  group('UserProfile', () {
    test('toMetadataMap omits null fields', () {
      const profile = UserProfile(gender: 'male', ageBracket: '25-34');
      final map = profile.toMetadataMap();

      expect(map, {
        'gender': 'male',
        'age_bracket': '25-34',
      });
      expect(map.containsKey('height_cm'), isFalse);
      expect(map.containsKey('body_type'), isFalse);
      expect(map.containsKey('style_preference'), isFalse);
    });

    test('toMetadataMap with all fields', () {
      const profile = UserProfile(
        gender: 'female',
        ageBracket: '18-24',
        heightCm: '170',
        bodyType: 'hourglass',
        stylePreference: 'minimal',
      );
      final map = profile.toMetadataMap();

      expect(map, {
        'gender': 'female',
        'age_bracket': '18-24',
        'height_cm': '170',
        'body_type': 'hourglass',
        'style_preference': 'minimal',
      });
    });

    test('fromMetadataMap round-trips correctly', () {
      const original = UserProfile(
        gender: 'non_binary',
        ageBracket: '35-44',
        heightCm: '165',
        bodyType: 'rectangle',
        stylePreference: 'streetwear',
      );
      final map = original.toMetadataMap();
      final restored = UserProfile.fromMetadataMap(map);

      expect(restored.gender, equals(original.gender));
      expect(restored.ageBracket, equals(original.ageBracket));
      expect(restored.heightCm, equals(original.heightCm));
      expect(restored.bodyType, equals(original.bodyType));
      expect(restored.stylePreference, equals(original.stylePreference));
    });

    test('fromMetadataMap handles null map', () {
      final restored = UserProfile.fromMetadataMap(null);
      expect(restored.gender, isNull);
      expect(restored.ageBracket, isNull);
      expect(restored.heightCm, isNull);
      expect(restored.bodyType, isNull);
      expect(restored.stylePreference, isNull);
    });

    test('fromMetadataMap handles empty map', () {
      final restored = UserProfile.fromMetadataMap({});
      expect(restored.gender, isNull);
      expect(restored.ageBracket, isNull);
    });

    test('fromMetadataMap ignores unknown keys', () {
      const map = {'gender': 'male', 'unknown_field': 'value'};
      final restored = UserProfile.fromMetadataMap(map);
      expect(restored.gender, equals('male'));
      expect(restored.ageBracket, isNull);
    });

    test('hasMinimalData is true when gender is set', () {
      final profile = UserProfile(gender: 'male');
      expect(profile.hasMinimalData, isTrue);
    });

    test('hasMinimalData is true when ageBracket is set', () {
      final profile = UserProfile(ageBracket: '25-34');
      expect(profile.hasMinimalData, isTrue);
    });

    test('hasMinimalData is true when both are set', () {
      final profile = UserProfile(gender: 'female', ageBracket: '18-24');
      expect(profile.hasMinimalData, isTrue);
    });

    test('hasMinimalData is false when both are null', () {
      final profile = UserProfile();
      expect(profile.hasMinimalData, isFalse);
    });

    test('hasMinimalData is false when only height is set', () {
      final profile = UserProfile(heightCm: '170');
      expect(profile.hasMinimalData, isFalse);
    });
  });
}