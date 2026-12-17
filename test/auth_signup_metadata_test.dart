import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eco_connect/features/auth/services/auth_service.dart';
import 'package:eco_connect/features/verification/models/id_verification_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('signup verification metadata', () {
    test('persists typed status and only reviewed identity fields', () {
      final metadata = AuthService.buildSignupVerificationMetadata(
        precheckStatus: IdVerificationStatus.needsManualReview,
        precheckReason: 'Check the name manually.',
        reviewedOcrFields: {
          'name': 'Resident Name',
          'birthdate': '1990-01-02',
          'address': 'Batasan Hills',
          'idNumber': '123456789',
          'extractedIdNumber': '987654321',
        },
      );

      expect(metadata['precheckStatus'], 'needsManualReview');
      expect(metadata['precheckReason'], 'Check the name manually.');
      expect(metadata['ocrFields'], {
        'name': 'Resident Name',
        'birthdate': '1990-01-02',
        'address': 'Batasan Hills',
      });
      expect(metadata, isNot(contains('consentVersion')));
      expect(metadata, isNot(contains('consentAt')));
    });

    test('writes a consent timestamp only with a consent version', () {
      final metadata = AuthService.buildSignupVerificationMetadata(
        consentVersion: 'id-prescreen-v1',
      );

      expect(metadata['consentVersion'], 'id-prescreen-v1');
      expect(metadata['consentAt'], isA<FieldValue>());
      expect(
        AuthService.buildSignupVerificationMetadata(),
        isNot(contains('consentAt')),
      );
    });
  });
}
