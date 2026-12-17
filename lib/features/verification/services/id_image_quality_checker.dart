import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/id_image_quality.dart';

/// Deterministic, on-device image-quality checks for resident ID photos.
///
/// This checker does not identify documents, assess cropping, read text, or
/// establish authenticity. A human must review every image that passes.
class IdImageQualityChecker {
  const IdImageQualityChecker({
    this.minimumLongEdge = 640,
    this.minimumShortEdge = 400,
    this.darkLuminanceThreshold = 55,
    this.clippedGlareFractionThreshold = 0.20,
    this.blurVarianceThreshold = 35,
    this.maximumMetricDimension = 320,
  });

  final int minimumLongEdge;
  final int minimumShortEdge;
  final double darkLuminanceThreshold;
  final double clippedGlareFractionThreshold;
  final double blurVarianceThreshold;
  final int maximumMetricDimension;

  static const _documentReviewMessage =
      'Photo quality checks cannot confirm that the full ID is in frame or '
      'that it is authentic. A reviewer must check the document.';

  IdImageQualityResult check(Uint8List bytes) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (_) {
      return _result(issues: const [IdImageQualityIssue.unreadable]);
    }

    if (decoded == null) {
      return _result(issues: const [IdImageQualityIssue.unreadable]);
    }

    final width = decoded.width;
    final height = decoded.height;
    final longEdge = width > height ? width : height;
    final shortEdge = width < height ? width : height;
    if (longEdge < minimumLongEdge || shortEdge < minimumShortEdge) {
      return _result(
        issues: const [IdImageQualityIssue.resolutionTooLow],
        width: width,
        height: height,
      );
    }

    final sampleWidth = _sampleDimension(width);
    final sampleHeight = _sampleDimension(height);
    final luminance = List<double>.filled(sampleWidth * sampleHeight, 0);
    var luminanceTotal = 0.0;
    var clippedPixelCount = 0;

    for (var y = 0; y < sampleHeight; y++) {
      final sourceY = _sourceCoordinate(y, sampleHeight, height);
      for (var x = 0; x < sampleWidth; x++) {
        final sourceX = _sourceCoordinate(x, sampleWidth, width);
        final pixel = decoded.getPixel(sourceX, sourceY);
        final red = pixel.r.toDouble();
        final green = pixel.g.toDouble();
        final blue = pixel.b.toDouble();
        final value = _luminance(red, green, blue);
        luminance[y * sampleWidth + x] = value;
        luminanceTotal += value;
        if (red >= 250 && green >= 250 && blue >= 250) {
          clippedPixelCount++;
        }
      }
    }

    final pixelCount = luminance.length;
    final meanLuminance = luminanceTotal / pixelCount;
    final clippedFraction = clippedPixelCount / pixelCount;
    final blurVariance = _laplacianVariance(
      luminance,
      sampleWidth,
      sampleHeight,
    );

    final issues = <IdImageQualityIssue>[];
    if (meanLuminance < darkLuminanceThreshold) {
      issues.add(IdImageQualityIssue.tooDark);
    }
    if (clippedFraction >= clippedGlareFractionThreshold) {
      issues.add(IdImageQualityIssue.clippedGlare);
    }
    if (blurVariance < blurVarianceThreshold) {
      issues.add(IdImageQualityIssue.blurry);
    }

    return _result(issues: issues, width: width, height: height);
  }

  int _sampleDimension(int dimension) =>
      dimension < maximumMetricDimension ? dimension : maximumMetricDimension;

  int _sourceCoordinate(int sample, int sampleSize, int sourceSize) =>
      ((sample + 0.5) * sourceSize / sampleSize).floor();

  double _luminance(double red, double green, double blue) =>
      0.2126 * red + 0.7152 * green + 0.0722 * blue;

  double _laplacianVariance(List<double> values, int width, int height) {
    if (width < 3 || height < 3) return 0;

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

  IdImageQualityResult _result({
    required List<IdImageQualityIssue> issues,
    int? width,
    int? height,
  }) {
    final immutableIssues = List<IdImageQualityIssue>.unmodifiable(issues);
    final status = issues.isEmpty
        ? IdImageQualityStatus.pass
        : IdImageQualityStatus.retakeRequired;
    final message = issues.isEmpty
        ? 'Photo quality looks suitable for review.'
        : issues.map((issue) => issue.message).join(' ');
    return IdImageQualityResult(
      status: status,
      issues: immutableIssues,
      documentReviewStatus: IdDocumentReviewStatus.needsManualReview,
      message: message,
      documentReviewMessage: _documentReviewMessage,
      width: width,
      height: height,
    );
  }
}
