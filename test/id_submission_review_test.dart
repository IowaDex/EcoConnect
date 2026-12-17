import 'package:eco_connect/core/utils/image_payload.dart';
import 'package:eco_connect/features/verification/models/id_submission_review.dart';
import 'package:eco_connect/features/verification/models/id_verification_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const document = UploadPayload(
    dataUrl: 'data:image/jpeg;base64,',
    fileName: 'id.jpg',
    mimeType: 'image/jpeg',
    bytes: 0,
  );
  const extracted = IdVerificationResult(
    status: IdVerificationStatus.verified,
    reason: 'Local text pre-screen passed.',
    confidence: 0.9,
    extractedName: 'Maria Clara Santos',
    extractedIdNumber: '1234-5678-9012',
    extractedBirthdate: '12/03/1995',
    extractedAddress: 'Batasan Hills, Quezon City',
  );

  IdSubmissionReview review({
    String idNumber = '1234-5678-9012',
    String name = 'Maria Clara Santos',
    String birthdate = '12/03/1995',
    String address = 'Batasan Hills, Quezon City',
    IdVerificationResult initialResult = extracted,
  }) => IdSubmissionReview(
    document: document,
    idNumber: idNumber,
    name: name,
    birthdate: birthdate,
    address: address,
    initialResult: initialResult,
    registeredName: 'Maria Clara Santos',
  );

  test('keeps only reviewed OCR fields and passes unchanged clear values', () {
    final submission = review();

    expect(submission.localResultStatus, IdVerificationStatus.verified);
    expect(submission.ocrFields, {
      'name': 'Maria Clara Santos',
      'birthdate': '12/03/1995',
      'address': 'Batasan Hills, Quezon City',
    });
    expect(submission.ocrFields.keys, isNot(contains('idNumber')));
    expect(submission.toString(), isNot(contains('1234-5678-9012')));
  });

  test('sends corrected or ambiguous values to staff review', () {
    final corrected = review(
      address: '12 Sample St, Batasan Hills, Quezon City',
    );
    final ambiguous = review(
      initialResult: const IdVerificationResult(
        status: IdVerificationStatus.needsManualReview,
        reason: 'Unclear OCR.',
        confidence: 0.4,
      ),
    );

    expect(corrected.fieldsWereCorrected, isTrue);
    expect(corrected.localResultStatus, IdVerificationStatus.needsManualReview);
    expect(ambiguous.localResultStatus, IdVerificationStatus.needsManualReview);
  });

  test('rechecks the ID name against the final signup name', () {
    final submission = review().forRegisteredName('A different person');

    expect(
      submission.localResultStatus,
      IdVerificationStatus.needsManualReview,
    );
  });

  test(
    'rejects a corrected outside-area address with the required message',
    () {
      final submission = review(address: 'Brgy. Commonwealth, Quezon City');

      expect(
        submission.correctionValidation.status,
        IdVerificationCorrectionStatus.rejected,
      );
      expect(
        submission.correctionValidation.reason,
        'This ID is not registered to Batasan Hills.',
      );
    },
  );

  test('does not require a missing ID number to leave manual review', () {
    final submission = review(idNumber: '');

    expect(submission.hasIdNumber, isFalse);
    expect(
      submission.localResultStatus,
      IdVerificationStatus.needsManualReview,
    );
  });
}
