import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/ai_providers.dart';
import '../../core/services/ai_service.dart';
import '../../core/services/guest_closet_service.dart';
import '../../core/services/image_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';
import '../../core/widgets/clothing_image.dart';
import '../../core/widgets/neo_brutalist_control_button.dart';
import '../../core/widgets/refreshable_list_view.dart';
import 'bulk_import_dialog.dart';
import 'capture_controller.dart';

class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen>
    with WidgetsBindingObserver {
  static const bool _useInAppCameraPreview = true;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _cameraInitializing = false;
  bool _isTakingPicture = false;
  bool _isBulkImportOpen = false;
  bool _flashOn = false;
  bool? _wasTickerEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Delay camera init until first frame so branch visibility (TickerMode)
    // is available; avoids starting camera when capture tab is offstage.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isCaptureBranchActive()) {
        return;
      }
      unawaited(_initializeCamera());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeCamera(updateState: false));
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_useInAppCameraPreview) {
      return;
    }

    final tickerEnabled = _isCaptureBranchActive();
    final previous = _wasTickerEnabled;
    _wasTickerEnabled = tickerEnabled;

    if (previous == null) {
      return;
    }

    if (previous && !tickerEnabled) {
      unawaited(_disposeCamera(updateState: false));
      return;
    }

    if (!previous && tickerEnabled) {
      unawaited(_initializeCamera());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_useInAppCameraPreview) {
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_disposeCamera(updateState: false));
      return;
    }

    if (state == AppLifecycleState.resumed) {
      if (_isCaptureBranchActive()) {
        unawaited(_initializeCamera());
      }
    }
  }

  bool _isCaptureBranchActive() => TickerMode.valuesOf(context).enabled;

  Future<void> _initializeCamera() async {
    if (!_useInAppCameraPreview || _cameraInitializing || _cameraReady) {
      return;
    }

    setState(() {
      _cameraInitializing = true;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No camera is available on this device.'),
              duration: Duration(seconds: 2),
            ),
          );
          setState(() {
            _cameraInitializing = false;
          });
        }
        return;
      }

      final rear = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        rear,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await controller.initialize();
      await controller.setFlashMode(FlashMode.off);

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _cameraController = controller;
        _cameraReady = true;
        _cameraInitializing = false;
        _flashOn = false;
      });
    } on CameraException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _cameraReady = false;
        _cameraInitializing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Camera unavailable: ${error.description ?? error.code}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _cameraReady = false;
        _cameraInitializing = false;
      });
    }
  }

  Future<void> _disposeCamera({bool updateState = true}) async {
    final controller = _cameraController;
    _cameraController = null;

    if (updateState && mounted) {
      setState(() {
        _cameraReady = false;
        _flashOn = false;
      });
    } else {
      _cameraReady = false;
      _cameraInitializing = false;
      _flashOn = false;
    }

    if (controller != null) {
      await controller.dispose();
    }
  }

  Future<void> _handleBackNavigation() async {
    await _disposeCamera(updateState: false);
    if (!mounted) {
      return;
    }
    context.go('/closet');
  }

  String _getProcessingMessage(CaptureProcessingState stage) {
    switch (stage) {
      case CaptureProcessingState.compressing:
        return 'Optimizing image...';
      case CaptureProcessingState.removingBackground:
        return 'Removing background...';
      case CaptureProcessingState.uploading:
        return 'Saving to your closet...';
      default:
        return 'Processing...';
    }
  }

  String _getStageProgress(CaptureProcessingState stage) {
    switch (stage) {
      case CaptureProcessingState.compressing:
        return 'Step 1 of 3';
      case CaptureProcessingState.removingBackground:
        return 'Step 2 of 3';
      case CaptureProcessingState.uploading:
        return 'Step 3 of 3';
      default:
        return '';
    }
  }

  Widget _buildProcessingOverlay(
    BuildContext context,
    CaptureProcessingState stage,
  ) {
    return Container(
      color: AppTheme.ink.withValues(alpha: 0.72),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              color: AppTheme.primary,
              strokeWidth: 3,
            ),
            const SizedBox(height: 20),
            Text(
              _getProcessingMessage(stage),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppTheme.canvas,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _getStageProgress(stage),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.canvas.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _processPickerCapture({required bool fromCamera}) async {
    final current = ref.read(captureControllerProvider);
    if (current.stage != CaptureProcessingState.idle) {
      return;
    }

    await ref
        .read(captureControllerProvider.notifier)
        .processCapture(fromCamera: fromCamera);

    await _handlePostProcessingResult();
  }

  Future<void> _processInAppCameraCapture() async {
    if (!_useInAppCameraPreview || _isTakingPicture) {
      return;
    }

    final current = ref.read(captureControllerProvider);
    if (current.stage != CaptureProcessingState.idle) {
      return;
    }

    final controller = _cameraController;
    if (!_cameraReady ||
        controller == null ||
        !controller.value.isInitialized) {
      await _processPickerCapture(fromCamera: true);
      return;
    }

    setState(() {
      _isTakingPicture = true;
    });

    // Resolve the container-scoped notifier before awaiting: a WidgetRef is
    // unusable once this branch is disposed (e.g. tab switch while capturing).
    final captureController = ref.read(captureControllerProvider.notifier);

    try {
      final file = await controller.takePicture();
      await captureController.processCapturedFile(file);
    } on CameraException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Capture failed: ${error.description ?? error.code}'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    } finally {
      if (mounted) {
        setState(() {
          _isTakingPicture = false;
        });
      }
    }

    await _handlePostProcessingResult();
  }

  Future<void> _handlePostProcessingResult() async {
    if (!context.mounted) {
      return;
    }

    final nextState = ref.read(captureControllerProvider);
    if (nextState.stage == CaptureProcessingState.error) {
      return;
    }

    if (nextState.stage != CaptureProcessingState.complete ||
        !nextState.isCaptured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to process image. Please try again.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    await _disposeCamera(updateState: false);
    if (!mounted) {
      return;
    }

    final captureController = ref.read(captureControllerProvider.notifier);

    await context.push('/capture/result');
    captureController.clearCapturedFlag();
  }

  Future<void> _startBulkImport() async {
    // The picker and the progress dialog are modal; a second tap while they
    // are open would start a second batch.
    if (_isBulkImportOpen) return;
    _isBulkImportOpen = true;
    try {
      final result = await runBulkImportFlow(context, ref);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          behavior: SnackBarBehavior.floating,
          action: result.saved > 0
              ? SnackBarAction(
                  label: 'VIEW',
                  onPressed: () => context.go('/closet'),
                )
              : null,
        ),
      );
      if (result.saved > 0) {
        context.go('/closet');
      }
    } finally {
      _isBulkImportOpen = false;
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (!_useInAppCameraPreview || controller == null || !_cameraReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Flash is unavailable right now.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    try {
      final nextFlashOn = !_flashOn;
      await controller.setFlashMode(
        nextFlashOn ? FlashMode.torch : FlashMode.off,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _flashOn = nextFlashOn;
      });
    } on CameraException {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Flash is not supported on this camera.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CaptureState>(captureControllerProvider, (previous, next) {
      if (next.stage == CaptureProcessingState.error &&
          previous?.stage != CaptureProcessingState.error &&
          context.mounted) {
        final message =
            next.errorMessage ?? 'Image processing failed. Please try again.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppTheme.secondary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );

        // Return to idle so controls are enabled again.
        ref.read(captureControllerProvider.notifier).clearCapturedFlag();
      }
    });

    final state = ref.watch(captureControllerProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        unawaited(_handleBackNavigation());
      },
      child: Scaffold(
        backgroundColor: AppTheme.canvas,
        body: RefreshableListView(
          onRefresh: () async => ref.invalidate(captureControllerProvider),
          enabled: false, // Camera view doesn't scroll, but keep for future
          child: _buildViewfinderState(context, state),
        ),
      ),
    );
  }

  Widget _buildViewfinderState(BuildContext context, CaptureState state) {
    final controlsDisabled = state.isProcessing;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 32.h),
      child: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.grey[900],
                border: Border.all(color: AppTheme.ink, width: 3),
                boxShadow: const [
                  BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                ],
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_cameraReady && _cameraController != null)
                    CameraPreview(_cameraController!)
                  else
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.filter_center_focus,
                            color: Colors.white,
                            size: 48.sp,
                          ),
                          SizedBox(height: 12.h),
                          Text(
                            _cameraInitializing
                                ? 'Starting camera...'
                                : 'Camera preview unavailable',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.spaceGrotesk(
                              color: Colors.white,
                              fontSize: 18.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 20.h,
                    child: Text(
                      'PLACE CLOTHING ITEM HERE',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.spaceGrotesk(
                        color: Colors.white,
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (state.isProcessing)
                    Positioned.fill(
                      child: _buildProcessingOverlay(context, state.stage),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: 20.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppTheme.ink, width: 3),
              boxShadow: const [
                BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb, color: AppTheme.secondary, size: 20.sp),
                SizedBox(width: 10.w),
                Expanded(
                  child: Text(
                    'Tip: Use a contrasting surface for best AI results.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.sp,
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 12.h),
          Opacity(
            opacity: controlsDisabled ? 0.4 : 1.0,
            child: GestureDetector(
              onTap: controlsDisabled ? null : _startBulkImport,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 10.h),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.photo_library_outlined,
                      size: 18.sp,
                      color: AppTheme.ink,
                    ),
                    SizedBox(width: 8.w),
                    Text(
                      'IMPORT MANY FROM GALLERY',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: 24.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Opacity(
                opacity: controlsDisabled ? 0.4 : 1.0,
                child: NeoBrutalistControlButton(
                  icon: Icons.photo_library_outlined,
                  size: 64.w,
                  tooltip: 'Gallery',
                  semanticLabel: 'Open gallery',
                  onPressed: controlsDisabled
                      ? null
                      : () {
                          _processPickerCapture(fromCamera: false);
                        },
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  child: Opacity(
                    opacity: controlsDisabled ? 0.4 : 1.0,
                    child: _buildCaptureActionButton(context, state),
                  ),
                ),
              ),
              Opacity(
                opacity: controlsDisabled ? 0.4 : 1.0,
                child: NeoBrutalistControlButton(
                  icon: _flashOn ? Icons.flash_on : Icons.flash_off,
                  size: 64.w,
                  tooltip: _flashOn ? 'Turn flash off' : 'Turn flash on',
                  semanticLabel: _flashOn ? 'Flash on' : 'Flash off',
                  onPressed: controlsDisabled ? null : _toggleFlash,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureActionButton(BuildContext context, CaptureState state) {
    return SizedBox(
      height: 64.h,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.primary,
          border: Border.all(color: AppTheme.ink, width: 3),
          boxShadow: const [
            BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: state.isProcessing || _cameraInitializing || _isTakingPicture
                ? null
                : () {
                    if (_useInAppCameraPreview) {
                      _processInAppCameraCapture();
                      return;
                    }

                    _processPickerCapture(fromCamera: true);
                  },
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            child: Center(
              child: Text(
                _cameraInitializing
                    ? 'PREPARING...'
                    : (_isTakingPicture ? 'CAPTURING...' : 'CAPTURE'),
                style: GoogleFonts.spaceGrotesk(
                  color: Colors.white,
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CaptureResultScreen extends ConsumerStatefulWidget {
  const CaptureResultScreen({super.key});

  @override
  ConsumerState<CaptureResultScreen> createState() =>
      _CaptureResultScreenState();
}

class _CaptureResultScreenState extends ConsumerState<CaptureResultScreen> {
  bool _isSaving = false;
  bool _isTagging = false;
  bool _tagFailed = false;
  String _tagMessage = '';
  String _category = '';
  String _color = '';
  String _fabric = '';
  String _season = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_autoTag());
      }
    });
  }

  Future<void> _autoTag({bool overwrite = false}) async {
    if (isGuestUser(Supabase.instance.client.auth.currentUser)) {
      setState(() {
        _tagFailed = true;
        _tagMessage = 'Create an account to use AI auto-tagging.';
      });
      return;
    }
    if (_isTagging) return;

    final state = ref.read(captureControllerProvider);
    var bytes = state.cleanImageBytes;

    // Guest items may still be on disk if this screen was restored.
    if ((bytes == null || bytes.isEmpty) &&
        state.cleanImagePath != null &&
        _isLocalPath(state.cleanImagePath!)) {
      try {
        bytes = await File(state.cleanImagePath!).readAsBytes();
      } catch (_) {
        bytes = null;
      }
    }

    if (bytes == null || bytes.isEmpty) {
      if (!mounted) return;
      setState(() {
        _tagFailed = true;
        _tagMessage = 'Auto-tag unavailable. Add tags manually.';
      });
      return;
    }

    setState(() {
      _isTagging = true;
      _tagFailed = false;
      _tagMessage = 'AI is reading this item...';
    });

    try {
      final thumbnail =
          await ImageService().createTaggingThumbnail(bytes) ?? bytes;
      final tags = await ref
          .read(aiServiceProvider)
          .tagClothing(imageBytes: thumbnail)
          .timeout(const Duration(seconds: 25));

      if (!mounted) return;
      setState(() {
        if (overwrite || _category.trim().isEmpty) {
          _category = tags.category;
        }
        if (overwrite || _color.trim().isEmpty) _color = tags.color;
        if (overwrite || _fabric.trim().isEmpty) _fabric = tags.fabric;
        if (overwrite || _season.trim().isEmpty) _season = tags.season;
        _tagFailed = false;
        _tagMessage = 'AI tags applied. Edit any field if needed.';
      });
    } on AIServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _tagFailed = true;
        _tagMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _tagFailed = true;
        _tagMessage = 'Auto-tag unavailable. Add tags manually.';
      });
    } finally {
      if (mounted) {
        setState(() => _isTagging = false);
      }
    }
  }

  static bool _isLocalPath(String value) {
    if (value.startsWith('file://')) return true;
    if (value.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(value);
  }

  Future<void> _saveToCloset() async {
    if (_isSaving) {
      return;
    }

    final category = _category.trim().isEmpty ? 'Other' : _category.trim();
    final color = _color.trim();
    final fabric = _fabric.trim();
    final season = _season.trim();

    final state = ref.read(captureControllerProvider);
    if (state.cleanImagePath == null || state.cleanImagePath!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No processed image available to save.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final success = await ref
        .read(captureControllerProvider.notifier)
        .saveToCloset(
          category: category,
          color: color,
          fabric: fabric,
          season: season,
        );

    if (!mounted) {
      return;
    }

    setState(() {
      _isSaving = false;
    });

    if (success) {
      ref.read(captureControllerProvider.notifier).clearCapturedFlag();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Added to closet'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'VIEW',
            onPressed: () => context.go('/closet'),
          ),
        ),
      );
      // Keep the capture loop warm for the next item.
      context.go('/capture');
      return;
    }

    final nextState = ref.read(captureControllerProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextState.errorMessage ?? 'Unable to save item. Please try again.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildResultState(BuildContext context, CaptureState state) {
    final cleanImagePath = state.cleanImagePath ?? '';

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 32.h),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/capture');
                }
              },
              icon: Icon(Icons.arrow_back, color: AppTheme.ink, size: 24.sp),
              padding: EdgeInsets.zero,
              constraints: BoxConstraints(minWidth: 28.w, minHeight: 28.h),
            ),
            SizedBox(width: 8.w),
            Text(
              'ITEM DETAILS',
              style: GoogleFonts.spaceGrotesk(
                color: AppTheme.ink,
                fontSize: 20.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        SizedBox(height: 20.h),
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppTheme.ink, width: 3),
              boxShadow: const [
                BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
              ],
            ),
            child: cleanImagePath.isNotEmpty
                ? ClothingImage(
                    path: cleanImagePath,
                    fit: BoxFit.cover,
                    placeholder: Center(
                      child: CircularProgressIndicator(
                        color: AppTheme.ink,
                        strokeWidth: 3,
                      ),
                    ),
                    errorWidget: Icon(
                      Icons.broken_image_outlined,
                      color: AppTheme.ink,
                      size: 32.sp,
                    ),
                  )
                : Center(
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      color: AppTheme.ink,
                      size: 32.sp,
                    ),
                  ),
          ),
        ),
        if (_isTagging || _tagMessage.isNotEmpty) ...[
          SizedBox(height: 12.h),
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: _tagFailed
                  ? AppTheme.secondary.withValues(alpha: 0.12)
                  : AppTheme.primary.withValues(alpha: 0.12),
              border: Border.all(color: AppTheme.ink, width: 2),
            ),
            child: Row(
              children: [
                if (_isTagging)
                  SizedBox(
                    width: 16.w,
                    height: 16.w,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.ink,
                    ),
                  )
                else
                  Icon(
                    _tagFailed ? Icons.info_outline : Icons.auto_awesome,
                    size: 18.sp,
                    color: AppTheme.ink,
                  ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Text(
                    _tagMessage,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                      height: 1.3,
                    ),
                  ),
                ),
                if (!_isTagging)
                  TextButton(
                    onPressed: () => _autoTag(overwrite: true),
                    child: Text(
                      'RE-TAG',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            'AI tags by Google Gemini. On the free tier, images may be used '
            "to improve Google's products. Avoid photos with people or "
            'sensitive information.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.sp,
              color: AppTheme.ink.withValues(alpha: 0.55),
              height: 1.3,
            ),
          ),
        ],
        SizedBox(height: 20.h),
        Text(
          'TECHNICAL SPECIFICATIONS',
          style: GoogleFonts.spaceGrotesk(
            color: AppTheme.ink,
            fontSize: 12.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        SizedBox(height: 12.h),
        Row(
          children: [
            _EditableSquareTag(
              label: 'CATEGORY',
              initialValue: _category,
              color: AppTheme.primary,
              onChanged: (value) => setState(() => _category = value),
            ),
            SizedBox(width: 16.w),
            _EditableSquareTag(
              label: 'COLOR',
              initialValue: _color,
              color: AppTheme.primary,
              onChanged: (value) => setState(() => _color = value),
            ),
          ],
        ),
        SizedBox(height: 16.h),
        Row(
          children: [
            _EditableSquareTag(
              label: 'FABRIC',
              initialValue: _fabric,
              color: AppTheme.primary,
              onChanged: (value) => setState(() => _fabric = value),
            ),
            SizedBox(width: 16.w),
            _EditableSquareTag(
              label: 'SEASON',
              initialValue: _season,
              color: AppTheme.secondary,
              onChanged: (value) => setState(() => _season = value),
            ),
          ],
        ),
        SizedBox(height: 28.h),
        Stack(
          alignment: Alignment.center,
          children: [
            Opacity(
              opacity: _isSaving ? 0.75 : 1.0,
              child: BrutalistButton(
                text: _isSaving ? 'SAVING...' : 'SAVE TO CLOSET',
                backgroundColor: AppTheme.primary,
                textColor: Colors.white,
                icon: _isSaving ? null : Icons.check,
                onPressed: () {
                  _saveToCloset();
                },
              ),
            ),
            if (_isSaving)
              const Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(captureControllerProvider);

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: _buildResultState(context, state),
    );
  }
}

class _EditableSquareTag extends StatefulWidget {
  final String label;
  final String initialValue;
  final Color color;
  final ValueChanged<String>? onChanged;

  const _EditableSquareTag({
    required this.label,
    required this.initialValue,
    required this.color,
    this.onChanged,
  });

  @override
  State<_EditableSquareTag> createState() => _EditableSquareTagState();
}

class _EditableSquareTagState extends State<_EditableSquareTag> {
  bool _isEditing = false;
  late final TextEditingController _controller;
  late String _currentValue;

  @override
  void initState() {
    super.initState();
    _currentValue = widget.initialValue;
    _controller = TextEditingController(text: _currentValue);
  }

  @override
  void didUpdateWidget(_EditableSquareTag oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Never write to the controller while the user is typing: the parent
    // rebuilds on every keystroke, so syncing here would reset the caret and
    // thrash the IME connection. External updates (AI tags) still land when the
    // field is not being edited.
    if (!_isEditing && oldWidget.initialValue != widget.initialValue) {
      _currentValue = widget.initialValue;
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          padding: EdgeInsets.all(10.w),
          decoration: BoxDecoration(
            color: widget.color,
            border: Border.all(color: AppTheme.ink, width: 3),
            boxShadow: const [
              BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 10.sp,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      setState(() => _isEditing = true);
                    },
                    icon: Icon(Icons.edit, color: Colors.white, size: 16.sp),
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: 24.w,
                      minHeight: 24.h,
                    ),
                    splashRadius: 14.r,
                  ),
                ],
              ),
              const Spacer(),
              if (!_isEditing)
                Text(
                  _currentValue,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                )
              else
                TextField(
                  controller: _controller,
                  autofocus: true,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  cursorColor: Colors.white,
                  decoration: InputDecoration(
                    isDense: true,
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.8)),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white),
                    ),
                  ),
                  onChanged: (value) {
                    final nextValue = value.trim();
                    _currentValue = nextValue;
                    widget.onChanged?.call(nextValue);
                  },
                  onSubmitted: (value) {
                    final nextValue = value.trim();
                    setState(() {
                      if (nextValue.isNotEmpty) {
                        _currentValue = nextValue;
                      }
                      _isEditing = false;
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
