import 'package:eco_connect/features/verification/models/rejection_reason.dart';
import 'package:eco_connect/features/verification/widgets/rejection_reason_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the rejection dialog from a plain button and exposes whatever the
/// dialog returned.
Future<void> _openDialog(
  WidgetTester tester,
  void Function(RejectionChoice?) onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                onResult(
                  await showRejectionReasonDialog(
                    context,
                    title: 'Reject this registration?',
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(find.byType(DropdownButtonFormField<RejectionReason>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  group('RejectionReason', () {
    test('every preset has a label, advice and unique code', () {
      final codes = <String>{};
      final labels = <String>{};
      for (final reason in RejectionReason.presets) {
        expect(reason.code.trim(), isNotEmpty);
        expect(reason.label.trim(), isNotEmpty);
        expect(reason.advice.trim(), isNotEmpty);
        expect(codes.add(reason.code), isTrue);
        expect(labels.add(reason.label), isTrue);
      }
    });

    test('options offer the presets plus Other', () {
      expect(
        RejectionReason.options.length,
        RejectionReason.presets.length + 1,
      );
      expect(RejectionReason.options.last, RejectionReason.other);
      expect(RejectionReason.other.code, RejectionReason.otherCode);
    });

    test('a stored preset label recovers its advice', () {
      final reason = RejectionReason.presets.firstWhere(
        (r) => r.code == 'address',
      );
      expect(RejectionReason.match(reason.label), reason);
      expect(RejectionReason.adviceFor(reason.label), reason.advice);
    });

    test('a typed Other reason falls back to visiting the barangay', () {
      expect(RejectionReason.match('My own reason'), isNull);
      expect(
        RejectionReason.adviceFor('My own reason'),
        RejectionReason.fallbackAdvice,
      );
      expect(RejectionReason.adviceFor(null), RejectionReason.fallbackAdvice);
      expect(RejectionReason.adviceFor('   '), RejectionReason.fallbackAdvice);
    });

    test('messageFor puts the reason before the advice', () {
      final reason = RejectionReason.presets.firstWhere(
        (r) => r.code == 'name_mismatch',
      );
      expect(
        RejectionReason.messageFor(reason.label),
        '${reason.label}. ${reason.advice}',
      );
      expect(
        RejectionReason.messageFor('Typed reason.'),
        'Typed reason. ${RejectionReason.fallbackAdvice}',
      );
      expect(RejectionReason.messageFor('  '), RejectionReason.fallbackAdvice);
    });
  });

  group('rejection reason dialog', () {
    testWidgets('refuses Reject until a preset is picked, then returns it', (
      tester,
    ) async {
      RejectionChoice? result;
      var answered = false;
      await _openDialog(tester, (choice) {
        result = choice;
        answered = true;
      });

      expect(find.text('Reject this registration?'), findsOneWidget);
      expect(find.text('Select a reason'), findsOneWidget);

      // No reason picked yet.
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(find.text('Pick a reason first.'), findsOneWidget);
      expect(answered, isFalse);

      final blurry = RejectionReason.presets.first;
      await _pick(tester, blurry.label);
      expect(find.text(blurry.advice), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(answered, isTrue);
      expect(result!.reason, blurry.label);
      expect(result!.advice, blurry.advice);
      expect(find.text('Reject this registration?'), findsNothing);
    });

    testWidgets('Other reveals a text field and uses the typed reason', (
      tester,
    ) async {
      RejectionChoice? result;
      await _openDialog(tester, (choice) => result = choice);

      await _pick(tester, RejectionReason.other.label);
      expect(find.byType(TextField), findsOneWidget);

      // Other with nothing typed is refused.
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(find.text('Type the reason for the resident.'), findsOneWidget);
      expect(result, isNull);

      await tester.enterText(find.byType(TextField), 'Wrong person in photo');
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();
      expect(result!.reason, 'Wrong person in photo');
      expect(result!.advice, RejectionReason.fallbackAdvice);
    });

    testWidgets('Cancel closes without a reason', (tester) async {
      RejectionChoice? result;
      var closed = false;
      await _openDialog(tester, (choice) {
        result = choice;
        closed = true;
      });

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(result, isNull);
      expect(find.text('Reject this registration?'), findsNothing);
    });
  });
}
