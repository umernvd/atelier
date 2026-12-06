import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/core/services/ai_service.dart';

void main() {
  group('AISuggestion.fromRaw', () {
    test('parses a valid whole-string JSON response', () {
      final suggestion = AISuggestion.fromRaw(
        '{"text":"Wear the blue shirt","items":[0,2]}',
      );

      expect(suggestion.text, 'Wear the blue shirt');
      expect(suggestion.itemIndices, [0, 2]);
    });

    test('parses JSON embedded in prose (brace-slice fallback)', () {
      final suggestion = AISuggestion.fromRaw(
        'Sure! Here is my suggestion: {"text":"Nice combo","items":[1]} hope that helps',
      );

      expect(suggestion.text, 'Nice combo');
      expect(suggestion.itemIndices, [1]);
    });

    test('returns raw text when no JSON is present', () {
      final suggestion = AISuggestion.fromRaw('no json here at all');

      expect(suggestion.text, 'no json here at all');
      expect(suggestion.itemIndices, isEmpty);
    });

    test('coerces string indices to int and drops non-numeric entries', () {
      // Note: doubles like 3.0 stringify to "3.0" and are dropped by
      // int.tryParse — only ints and integer-strings survive.
      final suggestion = AISuggestion.fromRaw(
        '{"text":"ok","items":["1","x",3.0,"nope","7"]}',
      );

      expect(suggestion.itemIndices, [1, 7]);
    });

    test('defaults itemIndices to empty when items is missing', () {
      final suggestion = AISuggestion.fromRaw('{"text":"only text"}');

      expect(suggestion.text, 'only text');
      expect(suggestion.itemIndices, isEmpty);
    });

    test('falls through to raw text when text is empty in JSON', () {
      // Empty text makes _tryParseJson return null → brace-slice also finds
      // no valid payload → raw fallback keeps the whole string.
      const raw = '{"text":"","items":[0]}';
      final suggestion = AISuggestion.fromRaw(raw);

      expect(suggestion.text, raw);
      expect(suggestion.itemIndices, isEmpty);
    });

    test('falls back to raw text when multiple JSON objects make the slice invalid', () {
      // Brace-slice spans from the first { to the last }, which is not
      // valid JSON here — so the parser keeps the whole raw string.
      const raw =
          'noise {"text":"first","items":[]} noise {"text":"second","items":[5]} noise';
      final suggestion = AISuggestion.fromRaw(raw);

      expect(suggestion.text, raw);
      expect(suggestion.itemIndices, isEmpty);
    });
  });
}
