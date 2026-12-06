import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/features/capture/capture_controller.dart';

void main() {
  group('CaptureState', () {
    test('defaults to idle, not captured, no data', () {
      const state = CaptureState();

      expect(state.stage, CaptureProcessingState.idle);
      expect(state.isCaptured, isFalse);
      expect(state.cleanImagePath, isNull);
      expect(state.cleanImageBytes, isNull);
      expect(state.errorMessage, isNull);
      expect(state.isProcessing, isFalse);
    });

    group('isProcessing', () {
      for (final stage in [
        CaptureProcessingState.compressing,
        CaptureProcessingState.removingBackground,
        CaptureProcessingState.uploading,
      ]) {
        test('is true for $stage', () {
          expect(
            CaptureState(stage: stage).isProcessing,
            isTrue,
          );
        });
      }

      for (final stage in [
        CaptureProcessingState.idle,
        CaptureProcessingState.complete,
        CaptureProcessingState.error,
      ]) {
        test('is false for $stage', () {
          expect(
            CaptureState(stage: stage).isProcessing,
            isFalse,
          );
        });
      }
    });

    group('copyWith', () {
      test('keeps existing values when args are null', () {
        const state = CaptureState(
          stage: CaptureProcessingState.complete,
          isCaptured: true,
          cleanImagePath: 'https://example.com/x.png',
          errorMessage: 'old error',
        );

        final next = state.copyWith();

        expect(next.stage, CaptureProcessingState.complete);
        expect(next.isCaptured, isTrue);
        expect(next.cleanImagePath, 'https://example.com/x.png');
        expect(next.errorMessage, 'old error');
      });

      test('clearCleanImagePath nulls the path but keeps it by default', () {
        const state = CaptureState(
          cleanImagePath: 'cleaned/user-1/x.png',
        );

        expect(
          state.copyWith(cleanImagePath: 'y.png').cleanImagePath,
          'y.png',
        );
        expect(
          state.copyWith().cleanImagePath,
          'cleaned/user-1/x.png',
        );
        expect(
          state.copyWith(clearCleanImagePath: true).cleanImagePath,
          isNull,
        );
      });

      test('clearErrorMessage nulls the error but keeps it by default', () {
        const state = CaptureState(errorMessage: 'boom');

        expect(state.copyWith(errorMessage: 'next').errorMessage, 'next');
        expect(state.copyWith().errorMessage, 'boom');
        expect(
          state.copyWith(clearErrorMessage: true).errorMessage,
          isNull,
        );
      });

      test('clear flags win over provided values (matches _setStage usage)', () {
        const state = CaptureState(errorMessage: 'old');

        final next = state.copyWith(
          errorMessage: 'new',
          clearErrorMessage: true,
        );

        expect(next.errorMessage, isNull);
      });

      test('stage and isCaptured update independently', () {
        const state = CaptureState();

        final next = state.copyWith(
          stage: CaptureProcessingState.complete,
          isCaptured: true,
        );

        expect(next.stage, CaptureProcessingState.complete);
        expect(next.isCaptured, isTrue);
        expect(next.cleanImagePath, isNull);
      });

      test('cleanImageBytes is kept by default and can be cleared', () {
        final bytes = Uint8List.fromList([1, 2, 3]);
        final state = CaptureState(cleanImageBytes: bytes);

        expect(state.copyWith().cleanImageBytes, same(bytes));
        expect(
          state.copyWith(cleanImageBytes: Uint8List.fromList([4])).cleanImageBytes,
          [4],
        );
        expect(
          state.copyWith(clearCleanImageBytes: true).cleanImageBytes,
          isNull,
        );
      });

      test('clear flags win over provided bytes', () {
        final state = CaptureState(cleanImageBytes: Uint8List.fromList([1]));

        final next = state.copyWith(
          cleanImageBytes: Uint8List.fromList([2]),
          clearCleanImageBytes: true,
        );

        expect(next.cleanImageBytes, isNull);
      });
    });
  });
}
