import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/features/capture/bulk_import_controller.dart';

void main() {
  group('BulkImportState', () {
    test('defaults to idle', () {
      const state = BulkImportState();

      expect(state.isRunning, isFalse);
      expect(state.done, isFalse);
      expect(state.cancelled, isFalse);
      expect(state.cancelling, isFalse);
      expect(state.total, 0);
      expect(state.processed, 0);
      expect(state.saved, 0);
      expect(state.failed, 0);
      expect(state.message, '');
    });

    group('progress', () {
      test('is zero when nothing has been queued', () {
        expect(const BulkImportState().progress, 0);
      });

      test('is proportional to processed / total', () {
        const state = BulkImportState(total: 10, processed: 5);
        expect(state.progress, 0.5);
      });

      test('clamps to 1 when processed overshoots total', () {
        const state = BulkImportState(total: 3, processed: 5);
        expect(state.progress, 1.0);
      });

      test('reaches 1 for a finished batch', () {
        const state = BulkImportState(total: 2, processed: 2);
        expect(state.progress, 1.0);
      });
    });

    group('copyWith', () {
      test('keeps existing values when nothing is passed', () {
        const original = BulkImportState(
          isRunning: true,
          cancelling: true,
          total: 4,
          processed: 1,
          saved: 1,
          failed: 0,
          message: 'Processing 2 of 4...',
        );

        final copy = original.copyWith();

        expect(copy.isRunning, isTrue);
        expect(copy.done, isFalse);
        expect(copy.cancelling, isTrue);
        expect(copy.total, 4);
        expect(copy.processed, 1);
        expect(copy.saved, 1);
        expect(copy.failed, 0);
        expect(copy.message, 'Processing 2 of 4...');
      });

      test('overrides the cancelling flag independently', () {
        const original = BulkImportState(isRunning: true);

        expect(original.copyWith(cancelling: true).cancelling, isTrue);
        expect(
          original.copyWith(cancelling: true).copyWith(cancelling: false)
              .cancelling,
          isFalse,
        );
        expect(original.copyWith(cancelling: true).isRunning, isTrue);
      });

      test('overrides completion fields independently', () {
        const original = BulkImportState(isRunning: true, total: 3);

        final finished = original.copyWith(
          isRunning: false,
          done: true,
          cancelled: true,
          processed: 3,
          saved: 2,
          failed: 1,
          message: 'Import cancelled. 2 added, 1 skipped.',
        );

        expect(finished.isRunning, isFalse);
        expect(finished.done, isTrue);
        expect(finished.cancelled, isTrue);
        expect(finished.cancelling, isFalse);
        expect(finished.processed, 3);
        expect(finished.saved, 2);
        expect(finished.failed, 1);
        expect(finished.message, 'Import cancelled. 2 added, 1 skipped.');
      });

      test('can clear message to an empty string', () {
        const original = BulkImportState(message: 'Processing...');
        expect(original.copyWith(message: '').message, '');
      });
    });
  });

  group('BulkImportController', () {
    test('caps each batch at 20 items', () {
      expect(BulkImportController.maxBatch, 20);
    });
  });
}
