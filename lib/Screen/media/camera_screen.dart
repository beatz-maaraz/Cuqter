import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

class CustomCameraScreen extends StatefulWidget {
  final bool isActive;
  const CustomCameraScreen({super.key, this.isActive = true});

  @override
  State<CustomCameraScreen> createState() => _CustomCameraScreenState();
}

class _CustomCameraScreenState extends State<CustomCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  bool _isReady = false;
  bool _isCapturing = false;
  bool _isSwitching = false;
  bool _showGrid = false;
  bool _showShutterFlash = false;

  final ValueNotifier<bool> _isRecordingNotifier = ValueNotifier(false);
  bool get _isRecording => _isRecordingNotifier.value;
  final ValueNotifier<int> _recordDurationNotifier = ValueNotifier(0);

  int _selectedCameraIndex = 0;
  String _mode = 'PHOTO';
  FlashMode _flashMode = FlashMode.auto;
  double _flipTurns = 0.0;

  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _currentZoom = 1.0;

  Offset? _focusPoint;
  Timer? _focusTimer;
  Timer? _recordTimer;
  Timer? _flashTimer;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActive) {
      _initCameras();
    }
  }

  @override
  void didUpdateWidget(covariant CustomCameraScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        _initCameras();
      } else {
        _disposeController();
      }
    }
  }

  Future<void> _disposeController() async {
    final old = _controller;
    _controller = null;
    if (mounted) {
      setState(() => _isReady = false);
    }
    await old?.dispose();
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _focusTimer?.cancel();
    _flashTimer?.cancel();
    _isRecordingNotifier.dispose();
    _recordDurationNotifier.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.isActive) return;
    final CameraController? cameraController = _controller;
    if (cameraController == null || !cameraController.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeController();
    } else if (state == AppLifecycleState.resumed && _cameras.isNotEmpty) {
      _initCameraController(_cameras[_selectedCameraIndex]);
    }
  }

  Future<void> _initCameras() async {
    try {
      if (!kIsWeb) {
        final Map<Permission, PermissionStatus> statuses = await [
          Permission.camera,
          Permission.microphone,
        ].request();

        if (statuses[Permission.camera] != PermissionStatus.granted) {
          if (!mounted) return;
          setState(() {
            _errorMessage =
                'Camera permission is required to use this feature.';
          });
          return;
        }
      }

      _cameras = await availableCameras();
      if (_cameras.isNotEmpty) {
        await _initCameraController(_cameras[_selectedCameraIndex]);
      } else {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'No cameras found on this device.';
        });
      }
    } catch (e) {
      debugPrint('Error initializing cameras: $e');
      if (!mounted) return;
      setState(() {
        if (e.toString().contains('MissingPluginException')) {
          _errorMessage =
              'Native dependency missing.\nPlease completely STOP and RESTART the app.';
        } else {
          _errorMessage = 'Camera initialization failed:\n$e';
        }
      });
    }
  }

  Future<void> _initCameraController(
    CameraDescription cameraDescription,
  ) async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      await old.dispose();
    }

    final CameraController cameraController = CameraController(
      cameraDescription,
      ResolutionPreset.high,
      enableAudio: true,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    _controller = cameraController;

    try {
      await cameraController.initialize();
      if (!kIsWeb) {
        try {
          await cameraController.setFlashMode(_flashMode);
        } catch (e) {
          debugPrint('Flash not supported on this camera: $e');
        }
      }
      double minZoom = 1.0;
      double maxZoom = 1.0;
      try {
        minZoom = await cameraController.getMinZoomLevel();
        maxZoom = await cameraController.getMaxZoomLevel();
      } catch (_) {}

      if (mounted && _controller == cameraController) {
        setState(() {
          _minZoom = minZoom;
          _maxZoom = maxZoom;
          _currentZoom = minZoom.clamp(1.0, maxZoom);
          _isReady = true;
          _errorMessage = null;
        });
      }
    } catch (e) {
      debugPrint('Camera init error: $e');
      if (mounted) {
        setState(() {
          _isReady = false;
          _errorMessage = 'Could not start camera preview.';
        });
      }
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _controller == null || _isSwitching) return;
    if (_isRecording) return;
    _isSwitching = true;
    HapticFeedback.selectionClick();
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    setState(() {
      _flipTurns += 0.5;
      _isReady = false;
    });
    await _initCameraController(_cameras[_selectedCameraIndex]);
    _isSwitching = false;
  }

  Future<void> _toggleFlash() async {
    if (_controller == null || kIsWeb) return;
    final nextMode = switch (_flashMode) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      FlashMode.off => FlashMode.auto,
      _ => FlashMode.auto,
    };
    try {
      await _controller!.setFlashMode(nextMode);
      HapticFeedback.selectionClick();
      if (mounted) setState(() => _flashMode = nextMode);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Flash is not supported on this camera.'),
          ),
        );
      }
    }
  }

  Future<void> _setZoom(double zoom) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final clamped = zoom.clamp(_minZoom, _maxZoom);
    try {
      await controller.setZoomLevel(clamped);
      HapticFeedback.selectionClick();
      if (mounted) setState(() => _currentZoom = clamped);
    } catch (_) {}
  }

  Future<void> _handleTapToFocus(
    TapDownDetails details,
    BoxConstraints constraints,
  ) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final offset = details.localPosition;
    final point = Offset(
      (offset.dx / constraints.maxWidth).clamp(0.0, 1.0),
      (offset.dy / constraints.maxHeight).clamp(0.0, 1.0),
    );

    _focusTimer?.cancel();
    setState(() => _focusPoint = offset);
    HapticFeedback.selectionClick();

    try {
      await controller.setFocusPoint(point);
      await controller.setExposurePoint(point);
    } catch (_) {}

    _focusTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _focusPoint = null);
    });
  }

  Future<XFile> _saveToCuqterFolder(XFile file) async {
    if (kIsWeb) return file;
    try {
      if (Platform.isAndroid) {
        final Directory folder = Directory(
          '/storage/emulated/0/Android/media/com.example.cuqter/Cuqter/Cuqter Camera',
        );
        if (!await folder.exists()) {
          await folder.create(recursive: true);
        }
        final String fileName =
            '${DateTime.now().millisecondsSinceEpoch}_${file.name}';
        final String newPath = '${folder.path}/$fileName';
        await File(file.path).copy(newPath);
        return XFile(newPath);
      }
    } catch (e) {
      debugPrint('Error saving to custom folder: $e');
    }
    return file;
  }

  void _triggerShutterFlash() {
    _flashTimer?.cancel();
    setState(() => _showShutterFlash = true);
    _flashTimer = Timer(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _showShutterFlash = false);
    });
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture ||
        _isCapturing) {
      return;
    }
    _isCapturing = true;
    HapticFeedback.mediumImpact();
    _triggerShutterFlash();
    try {
      final XFile photo = await controller.takePicture();
      final XFile savedPhoto = await _saveToCuqterFolder(photo);
      if (mounted) {
        if (Navigator.canPop(context)) {
          Navigator.pop(context, {'file': savedPhoto, 'type': 'photo'});
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Photo saved to gallery')),
          );
        }
      }
    } catch (e) {
      debugPrint('Error taking photo: $e');
    } finally {
      _isCapturing = false;
    }
  }

  Future<void> _startVideoRecording() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isRecordingVideo) {
      return;
    }
    try {
      HapticFeedback.mediumImpact();
      await controller.startVideoRecording();
      _isRecordingNotifier.value = true;
      _recordDurationNotifier.value = 0;

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _recordDurationNotifier.value++;
      });
    } catch (e) {
      debugPrint('Error starting video: $e');
    }
  }

  Future<void> _stopVideoRecording() async {
    final controller = _controller;
    if (controller == null || !controller.value.isRecordingVideo) return;
    try {
      _recordTimer?.cancel();
      final XFile video = await controller.stopVideoRecording();
      final XFile savedVideo = await _saveToCuqterFolder(video);
      _isRecordingNotifier.value = false;
      _recordDurationNotifier.value = 0;
      HapticFeedback.lightImpact();

      if (mounted) {
        if (Navigator.canPop(context)) {
          Navigator.pop(context, {'file': savedVideo, 'type': 'video'});
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Video saved to gallery')),
          );
        }
      }
    } catch (e) {
      debugPrint('Error stopping video: $e');
    }
  }

  Future<void> _openGallery() async {
    if (_isRecording) return;
    final ImagePicker picker = ImagePicker();
    final XFile? media = _mode == 'PHOTO'
        ? await picker.pickImage(source: ImageSource.gallery)
        : await picker.pickVideo(source: ImageSource.gallery);

    if (media != null && mounted) {
      Navigator.pop(context, {
        'file': media,
        'type': _mode == 'PHOTO' ? 'photo' : 'video',
      });
    }
  }

  String _formatDuration(int seconds) {
    final min = (seconds ~/ 60).toString().padLeft(2, '0');
    final sec = (seconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  Widget _buildRoundActionButton({
    required Widget icon,
    required VoidCallback? onTap,
    String? tooltip,
    double size = 42,
    Color? fillColor,
  }) {
    final button = Material(
      color: fillColor ?? Colors.black.withValues(alpha: 0.42),
      shape: CircleBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.16), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: icon),
        ),
      ),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip, child: button);
    }
    return button;
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: const Center(
                      child: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedCamera01,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: () {
                      if (Navigator.canPop(context)) {
                        Navigator.pop(context);
                      } else {
                        setState(() => _errorMessage = null);
                        _initCameras();
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      Navigator.canPop(context) ? 'Go Back' : 'Retry',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final bool isCameraReady =
        _isReady && _controller != null && _controller!.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: isCameraReady
            ? _buildCameraContent(context)
            : const Center(
                key: ValueKey('loadingScreen'),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Widget _buildCameraContent(BuildContext context) {
    final controller = _controller!;
    final previewSize = controller.value.previewSize;

    return LayoutBuilder(
      key: const ValueKey('cameraScreen'),
      builder: (context, constraints) {
        final viewAspect = constraints.maxWidth / constraints.maxHeight;
        final camAspect = previewSize != null
            ? (constraints.maxWidth < constraints.maxHeight
                  ? previewSize.height / previewSize.width
                  : previewSize.width / previewSize.height)
            : (1 / controller.value.aspectRatio);
        final scale = (viewAspect / camAspect) < 1
            ? (camAspect / viewAspect)
            : (viewAspect / camAspect);

        return Stack(
          fit: StackFit.expand,
          children: [
            // Full-bleed preview with tap-to-focus
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _handleTapToFocus(details, constraints),
              child: ClipRect(
                child: Transform.scale(
                  scale: scale,
                  child: Center(child: CameraPreview(controller)),
                ),
              ),
            ),

            // Toggleable rule-of-thirds grid
            if (_showGrid)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: GridPainter()),
                ),
              ),

            // Focus indicator ring
            if (_focusPoint != null)
              Positioned(
                left: _focusPoint!.dx - 30,
                top: _focusPoint!.dy - 30,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_focusPoint),
                    tween: Tween(begin: 1.25, end: 1.0),
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    builder: (_, s, child) =>
                        Transform.scale(scale: s, child: child),
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.9),
                          width: 1.6,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Subtle shutter blink on photo capture
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showShutterFlash ? 0.65 : 0.0,
                duration: const Duration(milliseconds: 80),
                child: const ColoredBox(color: Colors.black),
              ),
            ),

            _buildTopBar(),
            _buildBottomControls(),
          ],
        );
      },
    );
  }

  Widget _buildTopBar() {
    final topPad = MediaQuery.of(context).padding.top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: RepaintBoundary(
        child: Container(
          padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.62),
                Colors.black.withValues(alpha: 0.0),
              ],
            ),
          ),
          child: Row(
            children: [
              if (Navigator.canPop(context))
                _buildRoundActionButton(
                  tooltip: 'Close',
                  icon: const huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedCancel01,
                    color: Colors.white,
                    size: 20,
                  ),
                  onTap: () {
                    if (!_isRecording) Navigator.pop(context);
                  },
                )
              else
                const SizedBox(width: 42),
              Expanded(
                child: Center(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _isRecordingNotifier,
                    builder: (_, isRec, _) {
                      if (!isRec) return const SizedBox.shrink();
                      return ValueListenableBuilder<int>(
                        valueListenable: _recordDurationNotifier,
                        builder: (_, duration, _) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Colors.redAccent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                _formatDuration(duration),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              _buildRoundActionButton(
                tooltip: _showGrid ? 'Hide grid' : 'Show grid',
                fillColor: _showGrid
                    ? Colors.white.withValues(alpha: 0.24)
                    : null,
                icon: const huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedGridTable,
                  color: Colors.white,
                  size: 19,
                ),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _showGrid = !_showGrid);
                },
              ),
              const SizedBox(width: 8),
              _buildRoundActionButton(
                tooltip: 'Flash: ${_flashMode.name}',
                icon: _buildFlashIcon(),
                onTap: _toggleFlash,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFlashIcon() {
    if (_flashMode == FlashMode.always) {
      return const huge.HugeIcon(
        icon: huge.HugeIcons.strokeRoundedFlash,
        color: Colors.amberAccent,
        size: 20,
      );
    }
    if (_flashMode == FlashMode.off) {
      return const huge.HugeIcon(
        icon: huge.HugeIcons.strokeRoundedFlashOff,
        color: Colors.white70,
        size: 20,
      );
    }
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        const huge.HugeIcon(
          icon: huge.HugeIcons.strokeRoundedFlash,
          color: Colors.white,
          size: 19,
        ),
        Positioned(
          right: -5,
          bottom: -3,
          child: Text(
            'A',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 9,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildZoomPill(double target, String label) {
    final isSelected = (_currentZoom - target).abs() < 0.25;
    return GestureDetector(
      onTap: () => _setZoom(target),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white
              : Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildBottomControls() {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: ValueListenableBuilder<bool>(
        valueListenable: _isRecordingNotifier,
        builder: (context, isRec, _) {
          return Container(
            padding: EdgeInsets.fromLTRB(26, 28, 26, bottomPad + 22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.78),
                  Colors.black.withValues(alpha: 0.0),
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_maxZoom >= 2.0) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildZoomPill(1.0, '1×'),
                      const SizedBox(width: 8),
                      _buildZoomPill(2.0, '2×'),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // Mode switcher (PHOTO / VIDEO)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.48),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: SizedBox(
                    width: 156,
                    height: 32,
                    child: Stack(
                      children: [
                        AnimatedAlign(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: _mode == 'PHOTO'
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: FractionallySizedBox(
                            widthFactor: 0.5,
                            child: Container(
                              height: 32,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            _buildModeLabel('PHOTO'),
                            _buildModeLabel('VIDEO'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // Main controls row: Gallery | Shutter | Flip
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Gallery button
                    Material(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1.2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: isRec ? null : _openGallery,
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedImage01,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Shutter button
                    GestureDetector(
                      onTap: () {
                        if (_mode == 'PHOTO') {
                          _capturePhoto();
                        } else if (isRec) {
                          _stopVideoRecording();
                        } else {
                          _startVideoRecording();
                        }
                      },
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                            width: 3.5,
                          ),
                        ),
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            width: isRec ? 30 : 58,
                            height: isRec ? 30 : 58,
                            decoration: BoxDecoration(
                              color: _mode == 'VIDEO'
                                  ? Colors.redAccent
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(
                                isRec ? 9 : 29,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Flip camera button
                    _buildRoundActionButton(
                      tooltip: 'Flip camera',
                      size: 48,
                      fillColor: Colors.white.withValues(alpha: 0.12),
                      icon: AnimatedRotation(
                        turns: _flipTurns,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        child: const huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedCameraRotated01,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      onTap: _cameras.length < 2 || isRec
                          ? null
                          : _switchCamera,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildModeLabel(String title) {
    final isSelected = _mode == title;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_isRecording || _mode == title) return;
          HapticFeedback.selectionClick();
          setState(() => _mode = title);
        },
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              color: isSelected ? Colors.black : Colors.white,
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              letterSpacing: 1.0,
            ),
            child: Text(title),
          ),
        ),
      ),
    );
  }
}

class GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.32)
      ..strokeWidth = 0.8;

    canvas.drawLine(
      Offset(size.width / 3, 0),
      Offset(size.width / 3, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 2 / 3, 0),
      Offset(size.width * 2 / 3, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(0, size.height / 3),
      Offset(size.width, size.height / 3),
      paint,
    );
    canvas.drawLine(
      Offset(0, size.height * 2 / 3),
      Offset(size.width, size.height * 2 / 3),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
