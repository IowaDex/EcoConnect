import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/id_capture_result.dart';
import '../models/id_image_quality.dart';
import '../services/id_camera_frame_analyzer.dart';
import '../services/id_image_quality_checker.dart';
import 'web_blob_url_releaser_stub.dart'
    if (dart.library.js_interop) 'web_blob_url_releaser_web.dart'
    as blob_url_releaser;

/// Captures a resident ID locally and returns it only after image-quality
/// checks pass. The caller can then run OCR or pass it for staff review.
class IdCaptureScreen extends StatefulWidget {
  const IdCaptureScreen({super.key});

  @override
  State<IdCaptureScreen> createState() => _IdCaptureScreenState();
}

class _IdCaptureScreenState extends State<IdCaptureScreen>
    with WidgetsBindingObserver {
  final IdImageQualityChecker _qualityChecker = const IdImageQualityChecker();
  final IdCameraFrameAnalyzer _frameAnalyzer = IdCameraFrameAnalyzer();
  final ImagePicker _imagePicker = ImagePicker();

  CameraController? _controller;
  Timer? _webProbeTimer;
  String _guidance = 'Align your ID inside the frame';
  String? _cameraError;
  bool _isInitializing = false;
  bool _isCapturing = false;
  bool _isWebProbing = false;
  bool _captureAccepted = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_disposeCamera());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_initializeCamera());
    }
  }

  Future<void> _initializeCamera() async {
    if (_isInitializing || _disposed || _controller != null) return;
    _isInitializing = true;
    if (mounted) setState(() => _cameraError = null);

    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('NoCamera', 'No camera was found.');
      }
      final camera = cameras.firstWhere(
        (description) => description.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      _controller = controller;
      await controller.initialize();
      if (!mounted || _disposed) return;
      setState(() {});

      if (kIsWeb) {
        _webProbeTimer?.cancel();
        _webProbeTimer = Timer.periodic(
          const Duration(milliseconds: 1100),
          (_) => unawaited(_probeWebCamera()),
        );
      } else {
        try {
          await controller.startImageStream(_processCameraFrame);
        } on CameraException {
          _setGuidance(
            'Auto-capture is unavailable. Use Capture ID or upload a photo.',
          );
        }
      }
    } on CameraException catch (error) {
      if (mounted && !_disposed) {
        setState(() {
          _cameraError = _cameraErrorMessage(error);
        });
      }
      if (controller != null && identical(_controller, controller)) {
        _controller = null;
        await controller.dispose();
      }
    } catch (_) {
      if (mounted && !_disposed) {
        setState(() {
          _cameraError =
              'Camera is unavailable. You can still upload a photo of your ID.';
        });
      }
      if (controller != null && identical(_controller, controller)) {
        _controller = null;
        await controller.dispose();
      }
    } finally {
      _isInitializing = false;
    }
  }

  String _cameraErrorMessage(CameraException error) => switch (error.code) {
    'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt' =>
      'Camera access is off. Allow camera access in your device or browser settings, or upload a photo.',
    'CameraAccessRestricted' =>
      'Camera access is restricted on this device. You can upload a photo instead.',
    _ => 'Camera is unavailable. You can still upload a photo of your ID.',
  };

  void _processCameraFrame(CameraImage frame) {
    if (_isCapturing || _disposed) return;
    final luminance = _sampleCameraLuminance(frame);
    if (luminance == null) return;
    final assessment = _frameAnalyzer.inspectLuminanceFrame(
      luminance,
      width: 80,
      height: 60,
    );
    _setGuidance(_messageForFrame(assessment.guidance));
    if (assessment.isReady) {
      unawaited(_captureFromCamera());
    }
  }

  Uint8List? _sampleCameraLuminance(CameraImage frame) {
    if (frame.planes.isEmpty) return null;
    final plane = frame.planes.first;
    final bytesPerPixel = plane.bytesPerPixel ?? 1;
    final isBgra = frame.format.group == ImageFormatGroup.bgra8888;
    const sampleWidth = 80;
    const sampleHeight = 60;
    final sampled = Uint8List(sampleWidth * sampleHeight);

    for (var y = 0; y < sampleHeight; y++) {
      final sourceY = ((y + 0.5) * frame.height / sampleHeight).floor();
      for (var x = 0; x < sampleWidth; x++) {
        final sourceX = ((x + 0.5) * frame.width / sampleWidth).floor();
        final offset = sourceY * plane.bytesPerRow + sourceX * bytesPerPixel;
        if (offset >= plane.bytes.length) return null;
        if (isBgra && bytesPerPixel >= 3 && offset + 2 < plane.bytes.length) {
          final blue = plane.bytes[offset].toDouble();
          final green = plane.bytes[offset + 1].toDouble();
          final red = plane.bytes[offset + 2].toDouble();
          sampled[y * sampleWidth + x] =
              (0.2126 * red + 0.7152 * green + 0.0722 * blue).round();
        } else {
          sampled[y * sampleWidth + x] = plane.bytes[offset];
        }
      }
    }
    return sampled;
  }

  Future<void> _probeWebCamera() async {
    final controller = _controller;
    if (!kIsWeb ||
        controller == null ||
        !controller.value.isInitialized ||
        !_frameAnalyzer.isAutoCaptureArmed ||
        _isCapturing ||
        _isWebProbing ||
        _disposed) {
      return;
    }

    _isWebProbing = true;
    XFile? probe;
    try {
      probe = await controller.takePicture();
      final bytes = await probe.readAsBytes();
      if (_isCapturing ||
          _captureAccepted ||
          _disposed ||
          !_frameAnalyzer.isAutoCaptureArmed ||
          !identical(controller, _controller)) {
        _releaseProbe(probe);
        return;
      }
      final quality = _qualityChecker.check(bytes);
      if (quality.status == IdImageQualityStatus.retakeRequired) {
        _disarmAutoCapture(guidance: _messageForQuality(quality));
        _releaseProbe(probe);
        return;
      }

      final assessment = _frameAnalyzer.inspectImageBytes(bytes);
      _setGuidance(_messageForFrame(assessment.guidance));
      if (assessment.isReady) {
        _completeCapture(probe, bytes);
        probe = null;
      } else {
        _releaseProbe(probe);
      }
    } catch (_) {
      _disarmAutoCapture(
        guidance:
            'Use Capture ID if automatic capture is unavailable in this browser.',
      );
      if (probe != null) _releaseProbe(probe);
    } finally {
      _isWebProbing = false;
    }
  }

  void _releaseProbe(XFile file) {
    if (kIsWeb) blob_url_releaser.revokeBlobUrl(file.path);
  }

  Future<void> _captureFromCamera() async {
    final controller = _controller;
    if (_isCapturing || controller == null || !controller.value.isInitialized) {
      return;
    }
    _isCapturing = true;
    _disarmAutoCapture();
    _webProbeTimer?.cancel();
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (await _checkAndComplete(file, bytes)) return;
    } catch (_) {
      if (mounted) {
        _setGuidance('Could not capture that image. Please try again.');
      }
    } finally {
      _isCapturing = false;
      if (mounted && !_disposed && !_captureAccepted) {
        _frameAnalyzer.reset();
        _restartAutomaticCapture();
      }
    }
  }

  Future<bool> _checkAndComplete(XFile file, Uint8List bytes) async {
    final quality = _qualityChecker.check(bytes);
    if (quality.status == IdImageQualityStatus.retakeRequired) {
      _disarmAutoCapture(guidance: _messageForQuality(quality));
      if (kIsWeb) _releaseProbe(file);
      return false;
    }
    _completeCapture(file, bytes);
    return true;
  }

  void _completeCapture(XFile file, Uint8List bytes) {
    if (!mounted) return;
    _captureAccepted = true;
    _webProbeTimer?.cancel();
    Navigator.of(context).pop(
      IdCaptureResult(sourcePath: file.path, bytes: bytes, filename: file.name),
    );
  }

  Future<void> _chooseFromGallery() async {
    if (_isCapturing) return;
    _isCapturing = true;
    _disarmAutoCapture();
    _webProbeTimer?.cancel();
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      await _checkAndComplete(file, bytes);
    } catch (_) {
      if (mounted) {
        _setGuidance('Could not open that photo. Please choose another one.');
      }
    } finally {
      _isCapturing = false;
      if (mounted && !_disposed && !_captureAccepted) {
        _frameAnalyzer.reset();
        _restartAutomaticCapture();
      }
    }
  }

  void _restartAutomaticCapture() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (kIsWeb) {
      _webProbeTimer?.cancel();
      _webProbeTimer = Timer.periodic(
        const Duration(milliseconds: 1100),
        (_) => unawaited(_probeWebCamera()),
      );
      return;
    }
    if (!controller.value.isStreamingImages) {
      unawaited(
        controller.startImageStream(_processCameraFrame).catchError((_) {
          if (mounted) {
            _setGuidance(
              'Auto-capture is unavailable. Use Capture ID or upload a photo.',
            );
          }
        }),
      );
    }
  }

  String _messageForFrame(IdCameraFrameGuidance guidance) => switch (guidance) {
    IdCameraFrameGuidance.tooBlurry => 'Too blurry',
    IdCameraFrameGuidance.tooDark => 'Too dark',
    IdCameraFrameGuidance.reduceGlare => 'Reduce glare',
    IdCameraFrameGuidance.holdStill =>
      'Hold still while the camera checks the image',
    IdCameraFrameGuidance.ready => 'Align your ID inside the frame',
  };

  String _messageForQuality(IdImageQualityResult quality) {
    if (quality.issues.contains(IdImageQualityIssue.blurry)) {
      return 'Too blurry';
    }
    if (quality.issues.contains(IdImageQualityIssue.tooDark)) {
      return 'Too dark';
    }
    if (quality.issues.contains(IdImageQualityIssue.clippedGlare)) {
      return 'Reduce glare';
    }
    if (quality.issues.contains(IdImageQualityIssue.resolutionTooLow)) {
      return 'Move closer or choose a higher-resolution photo.';
    }
    return 'Could not read that image. Please choose another photo.';
  }

  void _setGuidance(String value) {
    if (!mounted || _guidance == value) return;
    setState(() => _guidance = value);
  }

  void _disarmAutoCapture({String? guidance}) {
    final wasArmed = _frameAnalyzer.isAutoCaptureArmed;
    _frameAnalyzer.disarmAutoCapture();
    if (guidance != null) {
      final guidanceChanged = _guidance != guidance;
      _setGuidance(guidance);
      if (wasArmed && !guidanceChanged && mounted) setState(() {});
    } else if (wasArmed && mounted) {
      setState(() {});
    }
  }

  void _toggleAutoCapture() {
    if (_frameAnalyzer.isAutoCaptureArmed) {
      _disarmAutoCapture(guidance: 'Align your ID inside the frame');
      return;
    }
    _frameAnalyzer.armAutoCapture();
    const guidance = 'Hold still while the camera checks the image';
    final guidanceChanged = _guidance != guidance;
    _setGuidance(guidance);
    if (!guidanceChanged && mounted) setState(() {});
  }

  Future<void> _disposeCamera() async {
    _webProbeTimer?.cancel();
    _webProbeTimer = null;
    _frameAnalyzer.disarmAutoCapture();
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      await controller.dispose();
    } catch (_) {
      // Camera resources may already have been released by the platform.
    }
    if (mounted && !_disposed) setState(() {});
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeCamera());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final cameraReady = controller != null && controller.value.isInitialized;
    return Scaffold(
      appBar: AppBar(title: const Text('Capture resident ID')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            children: [
              const Text(
                'Align your ID inside the frame',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                'Keep the full card visible and avoid reflections. You can also upload a photo.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 700),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              if (cameraReady)
                                CameraPreview(controller)
                              else
                                const ColoredBox(
                                  color: Color(0xFF202722),
                                  child: Center(
                                    child: Icon(
                                      Icons.photo_camera_outlined,
                                      color: Colors.white54,
                                      size: 54,
                                    ),
                                  ),
                                ),
                              CustomPaint(
                                painter: _IdCardGuidePainter(),
                                size: Size(
                                  constraints.maxWidth,
                                  constraints.maxHeight,
                                ),
                              ),
                              Positioned(
                                left: 16,
                                right: 16,
                                bottom: 18,
                                child: _GuidanceLabel(
                                  text: _cameraError ?? _guidance,
                                  isError:
                                      _cameraError != null ||
                                      _guidance == 'Too blurry' ||
                                      _guidance == 'Too dark' ||
                                      _guidance == 'Reduce glare',
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: cameraReady && !_isCapturing
                      ? _captureFromCamera
                      : null,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Capture ID'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: cameraReady && !_isCapturing
                      ? _toggleAutoCapture
                      : null,
                  icon: Icon(
                    _frameAnalyzer.isAutoCaptureArmed
                        ? Icons.pause_circle_outline
                        : Icons.auto_awesome_outlined,
                  ),
                  label: Text(
                    _frameAnalyzer.isAutoCaptureArmed
                        ? 'Auto-capture armed — tap to disarm'
                        : 'Arm auto-capture',
                  ),
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isCapturing ? null : _chooseFromGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Upload from gallery'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Auto-capture stays off until you arm it after aligning your ID. It then waits for a stable, sharp, well-lit image.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuidanceLabel extends StatelessWidget {
  const _GuidanceLabel({required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: isError ? Colors.black87 : Colors.black54,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _IdCardGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final width = math.min(size.width * 0.88, size.height * 1.586);
    final height = width / 1.586;
    final card = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: width,
        height: height,
      ),
      const Radius.circular(14),
    );
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(card);
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawRRect(
      card,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
    _drawCornerMarks(canvas, card.outerRect);
  }

  void _drawCornerMarks(Canvas canvas, Rect rect) {
    const length = 22.0;
    final paint = Paint()
      ..color = const Color(0xFFB7F36B)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (final (start, end) in <(Offset, Offset)>[
      (rect.topLeft, rect.topLeft + const Offset(length, 0)),
      (rect.topLeft, rect.topLeft + const Offset(0, length)),
      (rect.topRight, rect.topRight + const Offset(-length, 0)),
      (rect.topRight, rect.topRight + const Offset(0, length)),
      (rect.bottomLeft, rect.bottomLeft + const Offset(length, 0)),
      (rect.bottomLeft, rect.bottomLeft + const Offset(0, -length)),
      (rect.bottomRight, rect.bottomRight + const Offset(-length, 0)),
      (rect.bottomRight, rect.bottomRight + const Offset(0, -length)),
    ]) {
      canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
