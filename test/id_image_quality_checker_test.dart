import 'dart:typed_data';

import 'package:eco_connect/features/verification/models/id_image_quality.dart';
import 'package:eco_connect/features/verification/services/id_image_quality_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  const checker = IdImageQualityChecker();

  test('clear image passes quality checks and remains for manual review', () {
    final result = checker.check(_encode(_detailedImage()));

    expect(result.status, IdImageQualityStatus.pass);
    expect(result.qualityChecksPassed, isTrue);
    expect(result.issues, isEmpty);
    expect(result.width, 640);
    expect(result.height, 480);
    expect(
      result.documentReviewStatus,
      IdDocumentReviewStatus.needsManualReview,
    );
    expect(result.documentReviewMessage, contains('full ID is in frame'));
    expect(result.documentReviewMessage, contains('authentic'));
  });

  test('reports an image that cannot be decoded', () {
    final result = checker.check(Uint8List.fromList([1, 2, 3, 4]));

    expect(result.status, IdImageQualityStatus.retakeRequired);
    expect(result.issues, contains(IdImageQualityIssue.unreadable));
    expect(result.message, contains('could not be opened'));
  });

  test('reports resolution below the minimum', () {
    final result = checker.check(_encode(_detailedImage(320, 240)));

    expect(result.status, IdImageQualityStatus.retakeRequired);
    expect(result.issues, [IdImageQualityIssue.resolutionTooLow]);
    expect(result.message, contains('higher-resolution'));
  });

  test('reports a very dark image', () {
    final image = img.Image(width: 640, height: 480);
    img.fill(image, color: img.ColorRgb8(18, 18, 18));

    final result = checker.check(_encode(image));

    expect(result.status, IdImageQualityStatus.retakeRequired);
    expect(result.issues, contains(IdImageQualityIssue.tooDark));
    expect(result.message, contains('too dark'));
  });

  test('reports a large clipped highlight area', () {
    final image = img.Image(width: 640, height: 480);
    img.fill(image, color: img.ColorRgb8(110, 110, 110));
    img.fillRect(
      image,
      x1: 160,
      y1: 120,
      x2: 480,
      y2: 360,
      color: img.ColorRgb8(255, 255, 255),
    );

    final result = checker.check(_encode(image));

    expect(result.status, IdImageQualityStatus.retakeRequired);
    expect(result.issues, contains(IdImageQualityIssue.clippedGlare));
    expect(result.message, contains('glare'));
  });

  test('reports a blurred image', () {
    final blurred = img.gaussianBlur(_detailedImage(), radius: 12);

    final result = checker.check(_encode(blurred));

    expect(result.status, IdImageQualityStatus.retakeRequired);
    expect(result.issues, contains(IdImageQualityIssue.blurry));
    expect(result.message, contains('out of focus'));
  });
}

img.Image _detailedImage([int width = 640, int height = 480]) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final shade = ((x ~/ 12) + (y ~/ 12)).isEven ? 70 : 170;
      image.setPixelRgb(x, y, shade, shade, shade);
    }
  }
  return image;
}

Uint8List _encode(img.Image image) => Uint8List.fromList(img.encodePng(image));
