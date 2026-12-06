import 'package:atelierapp/core/utils/app_logger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppLogger.redactUrl', () {
    test('strips query string and fragment', () {
      final redacted = AppLogger.redactUrl(
        'https://project.supabase.co/storage/v1/object/public/clothing-images/'
        'cleaned/uid/1.png?token=secret#frag',
      );

      expect(
        redacted,
        'https://project.supabase.co/storage/v1/object/public/'
        'clothing-images/cleaned/uid/1.png',
      );
      expect(redacted, isNot(contains('secret')));
      expect(redacted, isNot(contains('?')));
      expect(redacted, isNot(contains('#')));
    });

    test('strips user info embedded in the authority', () {
      final redacted = AppLogger.redactUrl('https://user:pw@host.test/a.png');

      expect(redacted, 'https://host.test/a.png');
      expect(redacted, isNot(contains('pw')));
    });

    test('returns a placeholder for values that are not absolute URLs', () {
      expect(AppLogger.redactUrl(''), '<redacted-url>');
      expect(AppLogger.redactUrl('not a url'), '<redacted-url>');
      expect(AppLogger.redactUrl('/relative/path.png'), '<redacted-url>');
    });

    test('keeps scheme and host when the path is empty', () {
      expect(AppLogger.redactUrl('https://host.test'), 'https://host.test');
    });
  });
}
