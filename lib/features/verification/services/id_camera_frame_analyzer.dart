import 'dart:typed_data';

import 'package:image/image.dart' as img;

enum IdCameraFrameGuidance { holdStill, tooBlurry, tooDark, reduceGlare, ready }

class IdCameraFrameAssessment {
  const IdCameraFrameAssessment({
    required this.guidance,
    required this.stableFrameCount,
    required this.sharpness,
    required this.meanLuminance,
    required this.clippedGlareFraction,
  });

  final IdCameraFrameGuidance guidance;
  final int stableFrameCount;
  final double sharpness;
  final double meanLuminance;
  final double clippedGlareFraction;

  bool get isReady => guidance == IdCameraFrameGuidance.ready;
}

/// Checks sampled grayscale camera frames for exposure, focus, and stability.
///
/// Call [reset] when the camera is restarted or the user changes capture mode.
class IdCameraFrameAnalyzer {
  IdCameraFrameAnalyzer({
    this.minimumSharpness = 28,
    this.minimumLuminance = 55,
    this.maximumLuminance = 225,
    this.maximumGlareFraction = 0.2,
    this.maximumFrameDifference = 6,
    this.requiredStableFrames = 6,
  });

  final double minimumSharpness;
  final double minimumLuminance;
  final double maximumLuminance;
  final double maximumGlareFraction;
  final double maximumFrameDifference;
  final int requiredStableFrames;

  Uint8List? _previousFrame;
  int _stableFrameCount = 0;
  bool _autoCaptureArmed = false;

  bool get isAutoCaptureArmed => _autoCaptureArmed;

  void reset() {
    _previousFrame = null;
    _stableFrameCount = 0;
  }

  /// Requires an explicit user action before stable frames can auto-capture.
  void armAutoCapture() {
    reset();
    _autoCaptureArmed = true;
  }

  void disarmAutoCapture() {
    _autoCaptureArmed = false;
    reset();
  }

  /// Inspects a tightly-packed, 8-bit grayscale frame.
  IdCameraFrameAssessment inspectLuminanceFrame(
    Uint8List luminance, {
    required int width,
    required int height,
  }) {
    if (width < 3 || height < 3 || luminance.length < width * height) {
      reset();
      return const IdCameraFrameAssessment(
        guidance: IdCameraFrameGuidance.holdStill,
        stableFrameCount: 0,
        sharpness: 0,
        meanLuminance: 0,
        clippedGlareFraction: 0,
      );
    }

    final pixelCount = width * height;
    var luminanceTotal = 0.0;
    var clippedCount = 0;
    for (var index = 0; index < pixelCount; index++) {
      final value = luminance[index];
      luminanceTotal += value;
      if (value >= 250) clippedCount++;
    }
    final meanLuminance = luminanceTotal / pixelCount;
    final clippedFraction = clippedCount / pixelCount;
    final sharpness = _laplacianVariance(luminance, width, height);
    final frame = Uint8List.sublistView(luminance, 0, pixelCount);
    final frameDifference = _frameDifference(frame);

    if (frameDifference != null && frameDifference <= maximumFrameDifference) {
      _stableFrameCount++;
    } else {
      _stableFrameCount = 0;
    }
    _previousFrame = Uint8List.fromList(frame);

    final guidance = _guidance(
      meanLuminance: meanLuminance,
      clippedFraction: clippedFraction,
      sharpness: sharpness,
    );
    final isReady =
        _autoCaptureArmed &&
        guidance == IdCameraFrameGuidance.holdStill &&
        _stableFrameCount >= requiredStableFrames;

    return IdCameraFrameAssessment(
      guidance: isReady ? IdCameraFrameGuidance.ready : guidance,
      stableFrameCount: _stableFrameCount,
      sharpness: sharpness,
      meanLuminance: meanLuminance,
      clippedGlareFraction: clippedFraction,
    );
  }

  /// Decodes a web camera probe image and samples it for the same checks.
  IdCameraFrameAssessment inspectImageBytes(Uint8List bytes) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      reset();
      return const IdCameraFrameAssessment(
        guidance: IdCameraFrameGuidance.holdStill,
        stableFrameCount: 0,
        sharpness: 0,
        meanLuminance: 0,
        clippedGlareFraction: 0,
      );
    }

    const sampleWidth = 80;
    const sampleHeight = 60;
    final sampled = Uint8List(sampleWidth * sampleHeight);
    for (var y = 0; y < sampleHeight; y++) {
      final sourceY = ((y + 0.5) * decoded.height / sampleHeight).floor();
      for (var x = 0; x < sampleWidth; x++) {
        final sourceX = ((x + 0.5) * decoded.width / sampleWidth).floor();
        final pixel = decoded.getPixel(sourceX, sourceY);
        sampled[y * sampleWidth +
            x] = (0.2126 * pixel.r + 0.7152 * pixel.g + 0.0722 * pixel.b)
            .round()
            .clamp(0, 255)
            .toInt();
      }
    }
    return inspectLuminanceFrame(
      sampled,
      width: sampleWidth,
      height: sampleHeight,
    );
  }

  double? _frameDifference(Uint8List frame) {
    final previous = _previousFrame;
    if (previous == null || previous.length != frame.length) return null;
    var difference = 0.0;
    for (var index = 0; index < frame.length; index++) {
      difference += (frame[index] - previous[index]).abs();
    }
    return difference / frame.length;
  }

  IdCameraFrameGuidance _guidance({
    required double meanLuminance,
    required double clippedFraction,
    required double sharpness,
  }) {
    if (meanLuminance < minimumLuminance) {
      return IdCameraFrameGuidance.tooDark;
    }
    if (clippedFraction >= maximumGlareFraction ||
        meanLuminance > maximumLuminance) {
      return IdCameraFrameGuidance.reduceGlare;
    }
    if (sharpness < minimumSharpness) {
      return IdCameraFrameGuidance.tooBlurry;
    }
    return IdCameraFrameGuidance.holdStill;
  }

  double _laplacianVariance(Uint8List values, int width, int height) {
    var sum = 0.0;
    var squaredSum = 0.0;
    var count = 0;
    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        final index = y * width + x;
        final laplacian =
            values[index - width] +
            values[index - 1] +
            values[index + 1] +
            values[index + width] -
            4 * values[index];
        sum += laplacian;
        squaredSum += laplacian * laplacian;
        count++;
      }
    }
    final mean = sum / count;
    return squaredSum / count - mean * mean;
  }
}
