import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/services/image_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';
import 'bulk_import_controller.dart';

/// Opens the gallery multi-picker, runs the serial import, and shows a
/// non-dismissible progress dialog until the batch finishes or is cancelled.
///
/// Returns the final state so callers can show their own summary. The closet
/// is invalidated once by the controller.
Future<BulkImportState> runBulkImportFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final files = await ImageService().pickImages(
    limit: BulkImportController.maxBatch,
  );
  if (!context.mounted) {
    // Caller disposed while the picker was open: never touch `ref`.
    return const BulkImportState();
  }
  if (files.isEmpty) {
    return ref.read(bulkImportControllerProvider);
  }

  final controller = ref.read(bulkImportControllerProvider.notifier);
  unawaited(controller.start(files));

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _BulkImportDialog(),
  );

  if (!context.mounted) {
    return const BulkImportState();
  }
  return ref.read(bulkImportControllerProvider);
}

/// Progress dialog for the serial bulk import. Closes itself when the
/// controller reports `done`; Cancel only stops the loop between items.
class _BulkImportDialog extends ConsumerStatefulWidget {
  const _BulkImportDialog();

  @override
  ConsumerState<_BulkImportDialog> createState() => _BulkImportDialogState();
}

class _BulkImportDialogState extends ConsumerState<_BulkImportDialog> {
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    // A batch can finish (or fail fast, e.g. no session / ONNX unavailable)
    // before the first frame, and `ref.listen` only reports transitions.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _closed) return;
      if (ref.read(bulkImportControllerProvider).done) _close();
    });
  }

  /// `maybePop()` honours `PopScope(canPop: false)` and would return
  /// `doNotPop`, leaving the dialog stuck forever. A direct `pop()` bypasses
  /// `PopScope`, which is what "the batch is over" means here.
  void _close() {
    if (_closed) return;
    _closed = true;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<BulkImportState>(bulkImportControllerProvider, (previous, next) {
      if (next.done && !(previous?.done ?? false)) {
        _close();
      }
    });

    final state = ref.watch(bulkImportControllerProvider);

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Container(
          padding: EdgeInsets.all(20.w),
          decoration: BoxDecoration(
            color: AppTheme.canvas,
            border: Border.all(color: AppTheme.ink, width: 3),
            boxShadow: const [
              BoxShadow(color: AppTheme.ink, offset: Offset(6, 6)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'IMPORTING',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ink,
                  letterSpacing: 1.0,
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                state.message.isEmpty ? 'Preparing...' : state.message,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.sp,
                  color: AppTheme.ink,
                  height: 1.35,
                ),
              ),
              SizedBox(height: 14.h),
              ClipRRect(
                child: LinearProgressIndicator(
                  value: state.progress,
                  minHeight: 10.h,
                  backgroundColor: Colors.white,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppTheme.primary,
                  ),
                ),
              ),
              SizedBox(height: 8.h),
              Text(
                '${state.processed} / ${state.total}',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ink,
                ),
              ),
              SizedBox(height: 18.h),
              BrutalistButton(
                text: state.cancelling ? 'CANCELLING...' : 'CANCEL',
                backgroundColor: state.cancelling
                    ? AppTheme.secondary.withValues(alpha: 0.6)
                    : AppTheme.secondary,
                textColor: Colors.white,
                // `BrutalistButton.onPressed` is non-nullable; an empty handler
                // is the established disabled pattern (§6).
                onPressed: state.cancelling
                    ? () {}
                    : () => ref
                        .read(bulkImportControllerProvider.notifier)
                        .cancel(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
