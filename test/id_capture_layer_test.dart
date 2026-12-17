import 'dart:typed_data';

import 'package:eco_connect/features/verification/models/id_capture_result.dart';
import 'package:eco_connect/features/verification/screens/id_capture_screen.dart';
import 'package:eco_connect/features/verification/services/id_camera_frame_analyzer.dart';
import 'package:eco_connect/features/verification/services/id_ocr_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('capture screen offers camera and gallery fallbacks', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: IdCaptureScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Capture ID'), findsOneWidget);
    expect(find.text('Arm auto-capture'), findsOneWidget);
    expect(find.text('Upload from gallery'), findsOneWidget);
    expect(
      find.text('Align your ID inside the frame'),
      findsAtLeastNWidgets(1),
    );
  });

  group('IdCameraFrameAnalyzer', () {
    test('sharp stationary background does not auto-capture by default', () {
      final analyzer = IdCameraFrameAnalyzer(requiredStableFrames: 2);
      final backgroundTexture = _backgroundTexture();
      IdCameraFrameAssessment? lastAssessment;

      for (var frame = 0; frame < 12; frame++) {
        lastAssessment = analyzer.inspectLuminanceFrame(
          backgroundTexture,
          width: 80,
          height: 60,
        );
        expect(lastAssessment.isReady, isFalse);
      }
      expect(lastAssessment!.sharpness, greaterThanOrEqualTo(28));
      expect(lastAssessment.stableFrameCount, greaterThanOrEqualTo(2));
      expect(lastAssessment.meanLuminance, greaterThan(55));
      expect(lastAssessment.meanLuminance, lessThan(225));
      expect(lastAssessment.clippedGlareFraction, lessThan(0.2));
      expect(lastAssessment.guidance, IdCameraFrameGuidance.holdStill);
      expect(analyzer.isAutoCaptureArmed, isFalse);
    });

    test('waits for stable, sharp, exposed frames before becoming ready', () {
      final analyzer = IdCameraFrameAnalyzer(requiredStableFrames: 3);
      analyzer.armAutoCapture();
      final sharpFrame = _sharpFrame();

      expect(
        analyzer
            .inspectLuminanceFrame(sharpFrame, width: 80, height: 60)
            .isReady,
        isFalse,
      );
      expect(
        analyzer
            .inspectLuminanceFrame(sharpFrame, width: 80, height: 60)
            .guidance,
        IdCameraFrameGuidance.holdStill,
      );
      expect(
        analyzer
            .inspectLuminanceFrame(sharpFrame, width: 80, height: 60)
            .guidance,
        IdCameraFrameGuidance.holdStill,
      );
      expect(
        analyzer
            .inspectLuminanceFrame(sharpFrame, width: 80, height: 60)
            .guidance,
        IdCameraFrameGuidance.ready,
      );
    });

    test('reports dark, glare, and blurry frames for retakes', () {
      final analyzer = IdCameraFrameAnalyzer();

      expect(
        analyzer
            .inspectLuminanceFrame(_flatFrame(18), width: 80, height: 60)
            .guidance,
        IdCameraFrameGuidance.tooDark,
      );
      expect(
        analyzer
            .inspectLuminanceFrame(_flatFrame(255), width: 80, height: 60)
            .guidance,
        IdCameraFrameGuidance.reduceGlare,
      );
      expect(
        analyzer
            .inspectLuminanceFrame(_flatFrame(130), width: 80, height: 60)
            .guidance,
        IdCameraFrameGuidance.tooBlurry,
      );
    });
  });

  test('capture result carries a web-style path and local image bytes', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final result = IdCaptureResult(
      sourcePath: 'blob:https://example.test/local-image',
      bytes: bytes,
      filename: 'resident-id.jpg',
    );

    expect(result.sourcePath, startsWith('blob:'));
    expect(result.bytes, bytes);
    expect(result.filename, 'resident-id.jpg');
  });

  test(
    'OCR service returns text only and passes the local source path',
    () async {
      String? receivedPath;
      final service = IdOcrService(
        textExtractor: (path) async {
          receivedPath = path;
          return 'Recognized ID text';
        },
      );

      final text = await service.recognizeText(
        IdCaptureResult(
          sourcePath: '/local/resident-id.jpg',
          bytes: Uint8List(0),
          filename: 'resident-id.jpg',
        ),
      );

      expect(receivedPath, '/local/resident-id.jpg');
      expect(text, 'Recognized ID text');
    },
  );
}

Uint8List _flatFrame(int value) =>
    Uint8List(80 * 60)..fillRange(0, 80 * 60, value);

Uint8List _sharpFrame() {
  final frame = Uint8List(80 * 60);
  for (var y = 0; y < 60; y++) {
    for (var x = 0; x < 80; x++) {
      frame[y * 80 + x] = (x + y).isEven ? 110 : 170;
    }
  }
  return frame;
}

Uint8List _backgroundTexture() {
  final frame = Uint8List(80 * 60);
  for (var y = 0; y < 60; y++) {
    for (var x = 0; x < 80; x++) {
      frame[y * 80 + x] = (x ~/ 5 + y ~/ 5).isEven ? 105 : 175;
    }
  }
  return frame;
}
