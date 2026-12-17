import 'package:eco_connect/core/utils/image_payload.dart';
import 'package:eco_connect/features/auth/models/account_type.dart';
import 'package:eco_connect/features/auth/providers/auth_provider.dart';
import 'package:eco_connect/features/staff/widgets/resident_review_sheet.dart';
import 'package:eco_connect/features/verification/models/id_verification_result.dart';
import 'package:eco_connect/features/verification/models/verification_request.dart';
import 'package:eco_connect/features/verification/services/verification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

// A 1x1 PNG, enough to prove the ID image is laid out and drawn.
const _png =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

class _FakeVerification extends Fake implements VerificationService {
  _FakeVerification(this.document, {this.precheckStatus, this.ocrFields});

  final UploadPayload? document;
  final IdVerificationStatus? precheckStatus;
  final Map<String, String>? ocrFields;
  String? savedReason;

  @override
  Future<VerificationRequest?> fetchForUser(String userId) async =>
      VerificationRequest(
        id: userId,
        userId: userId,
        name: 'Ken',
        email: 'ken@example.com',
        accountType: AccountType.resident,
        document: document,
        precheckStatus: precheckStatus,
        ocrFields: ocrFields,
      );

  @override
  Future<void> setUserVerification({
    required String userId,
    required VerificationStatus status,
    required String reviewerId,
    required String reviewerName,
    String? reason,
  }) async {
    savedReason = reason;
  }
}

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  AppUser? get currentUser =>
      AppUser(uid: 'staff-1', displayName: 'Barangay staff');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  _FakeVerification fake, {
  Map<String, dynamic>? account,
  AuthProvider? authProvider,
}) async {
  Widget app = MaterialApp(
    home: Scaffold(
      body: ResidentReviewSheet(
        account:
            account ??
            {
              'uid': 'ken',
              'name': 'Ken',
              'email': 'ken@example.com',
              'phone': '+639171234567',
              'barangay': 'Batasan Hills',
              'accountStatus': 'pending',
              'emailVerified': true,
            },
        verification: fake,
      ),
    ),
  );
  if (authProvider != null) {
    app = ChangeNotifierProvider<AuthProvider>.value(
      value: authProvider,
      child: app,
    );
  }
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the resident\'s ID photo is shown with their details', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeVerification(
        const UploadPayload(
          dataUrl: _png,
          fileName: 'id.png',
          mimeType: 'image/png',
          bytes: 68,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('ken@example.com'), findsOneWidget);
    expect(find.text('Batasan Hills'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
  });

  testWidgets('a missing ID says so instead of showing nothing', (
    tester,
  ) async {
    await _pump(tester, _FakeVerification(null));

    expect(find.text('This resident did not upload an ID.'), findsOneWidget);
    expect(find.text('Needs manual review'), findsOneWidget);
  });

  testWidgets('reviewed OCR fields are shown without the full ID number', (
    tester,
  ) async {
    final request = VerificationRequest.fromDoc('ken', {
      'userId': 'ken',
      'ocrFields': {
        'name': 'Ken Resident',
        'birthdate': '1995-02-03',
        'address': 'Batasan Hills, Quezon City',
        'idNumber': '123456789',
      },
    });
    expect(request.ocrFields, isNot(contains('idNumber')));

    await _pump(
      tester,
      _FakeVerification(
        const UploadPayload(
          dataUrl: _png,
          fileName: 'id.png',
          mimeType: 'image/png',
          bytes: 68,
        ),
        ocrFields: request.ocrFields,
      ),
    );

    expect(
      find.text('Applicant-reviewed OCR fields · not independently verified'),
      findsOneWidget,
    );
    expect(find.text('Name: Ken Resident'), findsOneWidget);
    expect(find.textContaining('123456789'), findsNothing);
  });

  testWidgets('a verified precheck is labeled as local text, not approval', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeVerification(null, precheckStatus: IdVerificationStatus.verified),
    );

    expect(
      find.text('Local text pre-screen passed — not staff approval'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Staff must make the final verified or rejected decision.',
      ),
      findsOneWidget,
    );
    expect(find.text('Approve'), findsOneWidget);
  });

  testWidgets('a manual-review precheck remains pending staff decision', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeVerification(
        null,
        precheckStatus: IdVerificationStatus.needsManualReview,
      ),
    );

    expect(find.text('Needs manual review'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
  });

  testWidgets('an unknown precheck result defaults to manual review', (
    tester,
  ) async {
    final request = VerificationRequest.fromDoc('kim', {
      'userId': 'kim',
      'precheckStatus': 'futureUnknownResult',
    });
    await _pump(
      tester,
      _FakeVerification(null, precheckStatus: request.precheckStatus),
    );

    expect(request.precheckStatus, isNull);
    expect(find.text('Needs manual review'), findsOneWidget);
  });

  testWidgets('a rejected precheck is presented as requiring staff review', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeVerification(null, precheckStatus: IdVerificationStatus.rejected),
    );

    expect(
      find.text('Pre-screen flagged — staff review required'),
      findsOneWidget,
    );
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
  });

  testWidgets('rejection requires a listed reason and appends Barangay help', (
    tester,
  ) async {
    final fake = _FakeVerification(null);
    await _pump(tester, fake, authProvider: _FakeAuthProvider());

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();

    expect(
      find.text('For help, please visit Barangay Batasan Hills.'),
      findsOneWidget,
    );
    final rejectDialogButton = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Reject'),
    );
    await tester.tap(rejectDialogButton);
    await tester.pumpAndSettle();

    expect(find.text('Select a reason to continue.'), findsOneWidget);
    expect(fake.savedReason, isNull);

    await tester.tap(find.byKey(const ValueKey('rejection-reason-dropdown')));
    await tester.pumpAndSettle();
    expect(
      find.text('Image is not a supported government or official ID').last,
      findsOneWidget,
    );
    expect(
      find.text('ID front is missing or multiple IDs are visible').last,
      findsOneWidget,
    );
    expect(
      find.text('ID appears altered or does not match the document').last,
      findsOneWidget,
    );
    await tester.tap(find.text('Address is not in Batasan Hills').last);
    await tester.pumpAndSettle();
    await tester.tap(rejectDialogButton);
    await tester.pumpAndSettle();

    expect(
      fake.savedReason,
      'Address is not in Batasan Hills\n\n'
      'For help, please visit Barangay Batasan Hills.',
    );
  });

  testWidgets('approve works even when the confirmation email never arrived', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeVerification(null),
      account: {
        'uid': 'kim',
        'name': 'Kim',
        'accountStatus': 'pending',
        'emailVerified': false,
      },
    );

    final approve = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Approve'),
    );
    expect(approve.onPressed, isNotNull);
    expect(
      find.text('Approve unlocks once the resident confirms their email.'),
      findsNothing,
    );
  });

  testWidgets('an approved resident has no Approve button left', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeVerification(null),
      account: {
        'uid': 'ana',
        'name': 'Ana',
        'accountStatus': 'active',
        'verificationStatus': 'verified',
        'emailVerified': true,
      },
    );

    expect(find.text('Approve'), findsNothing);
    expect(find.text('Reject'), findsOneWidget);
  });

  testWidgets('removing asks for confirmation before deleting anything', (
    tester,
  ) async {
    await _pump(tester, _FakeVerification(null));

    await tester.tap(find.text('Remove resident'));
    await tester.pumpAndSettle();

    expect(find.text('Remove this resident?'), findsOneWidget);
    expect(find.text('Remove account'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Remove this resident?'), findsNothing);
  });
}
