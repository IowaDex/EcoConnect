import 'package:eco_connect/features/verification/models/id_verification_result.dart';
import 'package:eco_connect/features/verification/services/verification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'submission metadata keeps manual precheck and only reviewed OCR fields',
    () {
      final metadata = VerificationService.buildSubmissionMetadata(
        ocrFields: {
          'name': ' Maria Santos ',
          'birthdate': '12/03/1995',
          'address': 'Batasan Hills, Quezon City',
          'idNumber': '1234-5678-9012',
          'unknown': 'must not be persisted',
        },
        consentVersion: '1',
      );

      expect(
        metadata['precheckStatus'],
        IdVerificationStatus.needsManualReview.name,
      );
      expect(metadata['ocrFields'], {
        'name': 'Maria Santos',
        'birthdate': '12/03/1995',
        'address': 'Batasan Hills, Quezon City',
      });
      expect(metadata['consentVersion'], '1');
      expect(metadata['consentAt'], isNotNull);
    },
  );
}
