import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:camera/camera.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/theme.dart';
import '../../core/services/image_service.dart';
import '../../core/widgets/brutalist_button.dart';
import '../../core/widgets/neo_brutalist_control_button.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  bool _isProcessing = false;
  bool _isCaptured = false;
  bool _isFlashOn = false;
  CameraController? _cameraController;
  bool _isCameraReady = false;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  void _showInfo(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  void _handleBackNavigation() {
    context.go('/closet');
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _cameraError = 'No camera available on this device.';
          _isCameraReady = false;
        });
        return;
      }

      final preferredCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        preferredCamera,
        ResolutionPreset.medium,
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
        _isCameraReady = true;
        _cameraError = null;
        _isFlashOn = false;
      });
    } catch (e, st) {
      debugPrint('CaptureScreen._initializeCamera error: $e');
      print(st);
      if (!mounted) {
        return;
      }
      setState(() {
        _cameraError =
            'Camera unavailable. Please allow camera permission in settings.';
        _isCameraReady = false;
      });
    }
  }

  Future<void> _processAndNavigate(XFile file) async {
    final compressedBytes = await ImageService().compressImage(file);
    if (compressedBytes == null || compressedBytes.isEmpty || !mounted) {
      _showInfo('Image could not be processed. Try another photo.');
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    await Future<void>.delayed(const Duration(seconds: 2));

    if (!mounted) {
      return;
    }

    setState(() {
      _isProcessing = false;
      _isCaptured = true;
    });

    await context.push('/capture/result');

    if (!mounted) {
      return;
    }

    setState(() {
      _isCaptured = false;
    });
  }

  Future<void> _handleGalleryFlow() async {
    if (_isProcessing || _isCaptured) {
      return;
    }

    final file = await ImageService().captureImage(fromCamera: false);
    if (file == null || !mounted) {
      _showInfo('No image selected or permission was denied.');
      return;
    }

    await _processAndNavigate(file);
  }

  Future<void> _handleCaptureFlow() async {
    if (_isProcessing || _isCaptured) {
      return;
    }

    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      _showInfo('Camera is not ready yet.');
      return;
    }

    try {
      final file = await controller.takePicture();
      await _processAndNavigate(file);
    } catch (e, st) {
      debugPrint('CaptureScreen._handleCaptureFlow error: $e');
      print(st);
      _showInfo('Failed to capture image. Please try again.');
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      _showInfo('Camera is not ready yet.');
      return;
    }

    try {
      final nextFlashMode = _isFlashOn ? FlashMode.off : FlashMode.torch;
      await controller.setFlashMode(nextFlashMode);
      if (!mounted) {
        return;
      }
      setState(() {
        _isFlashOn = !_isFlashOn;
      });
      _showInfo(
        _isFlashOn
            ? 'Flash enabled for next capture.'
            : 'Flash disabled for next capture.',
      );
    } catch (e, st) {
      debugPrint('CaptureScreen._toggleFlash error: $e');
      print(st);
      _showInfo('Flash is not available on this device.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        _handleBackNavigation();
      },
      child: Scaffold(
        backgroundColor: AppTheme.canvas,
        body: _buildViewfinderState(),
      ),
    );
  }

  Widget _buildViewfinderState() {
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
                  if (_isCameraReady && _cameraController != null)
                    Positioned.fill(
                      child: ClipRect(child: CameraPreview(_cameraController!)),
                    )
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
                            _cameraError ?? 'Opening camera...',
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
                  if (_isProcessing)
                    Container(
                      color: Colors.black54,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 3,
                            ),
                            SizedBox(height: 14.h),
                            Text(
                              'AI Vision Processing...',
                              style: GoogleFonts.spaceGrotesk(
                                color: Colors.white,
                                fontSize: 16.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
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
          SizedBox(height: 24.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              NeoBrutalistControlButton(
                icon: Icons.photo_library_outlined,
                size: 64.w,
                tooltip: 'Gallery',
                semanticLabel: 'Open gallery',
                onPressed: _isProcessing || _isCaptured
                    ? () {}
                    : () {
                        _handleGalleryFlow();
                      },
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  child: _buildCaptureActionButton(),
                ),
              ),
              NeoBrutalistControlButton(
                icon: _isFlashOn ? Icons.flash_on : Icons.flash_off,
                size: 64.w,
                tooltip: _isFlashOn ? 'Flash on' : 'Flash off',
                semanticLabel: 'Toggle flash',
                onPressed: _toggleFlash,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureActionButton() {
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
            onTap: _isProcessing || _isCaptured
                ? null
                : () {
                    _handleCaptureFlow();
                  },
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            child: Center(
              child: Text(
                'CAPTURE',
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

class CaptureResultScreen extends StatelessWidget {
  const CaptureResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: ListView(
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
                'AI RESULT',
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
              child: CachedNetworkImage(
                imageUrl:
                    'https://images.unsplash.com/photo-1551028719-00167b16eac5?auto=format&fit=crop&w=900&q=80',
                fit: BoxFit.cover,
                placeholder: (context, url) => const Center(
                  child: CircularProgressIndicator(
                    color: AppTheme.ink,
                    strokeWidth: 3,
                  ),
                ),
                errorWidget: (context, url, error) => Icon(
                  Icons.broken_image_outlined,
                  color: AppTheme.ink,
                  size: 32.sp,
                ),
              ),
            ),
          ),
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
              const _EditableSquareTag(
                label: 'CATEGORY',
                initialValue: 'Jacket',
                color: AppTheme.primary,
              ),
              SizedBox(width: 16.w),
              const _EditableSquareTag(
                label: 'COLOR',
                initialValue: 'Brown',
                color: AppTheme.primary,
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Row(
            children: [
              const _EditableSquareTag(
                label: 'FABRIC',
                initialValue: 'Leather',
                color: AppTheme.primary,
              ),
              SizedBox(width: 16.w),
              const _EditableSquareTag(
                label: 'SEASON',
                initialValue: 'Winter',
                color: AppTheme.secondary,
              ),
            ],
          ),
          SizedBox(height: 28.h),
          BrutalistButton(
            text: 'SAVE TO CLOSET',
            backgroundColor: AppTheme.primary,
            textColor: Colors.white,
            icon: Icons.check,
            onPressed: () {
              context.go('/closet');
            },
          ),
        ],
      ),
    );
  }
}

class _EditableSquareTag extends StatefulWidget {
  final String label;
  final String initialValue;
  final Color color;

  const _EditableSquareTag({
    required this.label,
    required this.initialValue,
    required this.color,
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
                  decoration: const InputDecoration(
                    isDense: true,
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white),
                    ),
                  ),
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
