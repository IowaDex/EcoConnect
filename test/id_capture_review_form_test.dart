import 'package:eco_connect/features/verification/widgets/id_capture_review_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('requires explicit privacy consent before opening capture', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdCaptureReviewForm(
            registeredName: 'Maria Santos',
            onChanged: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('Capture or choose an ID photo'));
    await tester.pumpAndSettle();

    expect(find.text('Privacy consent for ID verification'), findsOneWidget);
    expect(find.textContaining('RA 10173'), findsOneWidget);
    expect(find.text('I consent and continue'), findsOneWidget);
    expect(find.text('Capture resident ID'), findsNothing);
  });
}
