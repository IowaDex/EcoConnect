import 'package:eco_connect/features/verification/models/id_verification_result.dart';
import 'package:eco_connect/features/verification/services/id_verification_text_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const analyzer = IdVerificationTextAnalyzer();
  const registeredName = 'Maria Clara Santos';

  String validText({
    String address = '123 Sample Road, Brgy. Batasan Hills, Quezon City',
    String name = 'SANTOS, MARIA CLARA',
  }) =>
      '''
Philippine Identification Card
Name: $name
ID No.: 1234-5678-9012
Date of Birth: 12/03/1995
Address: $address
''';

  group('IdVerificationTextAnalyzer', () {
    test('estimates text readability conservatively without engine data', () {
      expect(estimateTextConfidence(validText()), greaterThanOrEqualTo(0.8));
      expect(estimateTextConfidence(''), 0);
      expect(
        estimateTextConfidence('Name 123'),
        lessThan(IdVerificationTextAnalyzer.minimumConfidence),
      );
      expect(
        estimateTextConfidence(
          validText().replaceFirst('12/03/1995', '31/02/1995'),
        ),
        lessThan(IdVerificationTextAnalyzer.minimumConfidence),
      );
    });

    test(
      'accepts corrected matching fields without returning the ID number',
      () {
        final result = analyzer.validateCorrectedFields(
          correctedName: 'SANTOS, MARIA CLARA',
          correctedIdNumber: '1234-5678-9012',
          correctedBirthdate: '12/03/1995',
          correctedAddress: '123 Sample Road, Batasan Hills Quezon City',
          registeredName: registeredName,
        );

        expect(
          result.status,
          IdVerificationCorrectionStatus.readyForSubmission,
        );
        expect(result.canSubmit, isTrue);
        expect(result.toString(), isNot(contains('1234-5678-9012')));
      },
    );

    test(
      'requires review for corrected name mismatch or invalid birthdate',
      () {
        final mismatchedName = analyzer.validateCorrectedFields(
          correctedName: 'SANTOS, MARIA CAROL',
          correctedIdNumber: '1234-5678-9012',
          correctedBirthdate: '12/03/1995',
          correctedAddress: 'Batasan Hills, Quezon City',
          registeredName: registeredName,
        );
        final invalidBirthdate = analyzer.validateCorrectedFields(
          correctedName: 'SANTOS, MARIA CLARA',
          correctedIdNumber: '1234-5678-9012',
          correctedBirthdate: '31/02/1995',
          correctedAddress: 'Batasan Hills, Quezon City',
          registeredName: registeredName,
        );

        expect(
          mismatchedName.status,
          IdVerificationCorrectionStatus.needsManualReview,
        );
        expect(
          invalidBirthdate.status,
          IdVerificationCorrectionStatus.needsManualReview,
        );
      },
    );

    test('requires review when the corrected ID number is malformed', () {
      final result = analyzer.validateCorrectedFields(
        correctedName: 'SANTOS, MARIA CLARA',
        correctedIdNumber: '12A',
        correctedBirthdate: '12/03/1995',
        correctedAddress: 'Batasan Hills, Quezon City',
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationCorrectionStatus.needsManualReview);
    });

    test('rejects corrected address outside the served area', () {
      final result = analyzer.validateCorrectedFields(
        correctedName: 'SANTOS, MARIA CLARA',
        correctedIdNumber: '1234-5678-9012',
        correctedBirthdate: '12/03/1995',
        correctedAddress: 'Brgy. Commonwealth, Quezon City',
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationCorrectionStatus.rejected);
      expect(result.canSubmit, isFalse);
    });

    test('passes a clear Batasan Hills ID text pre-screen', () {
      final result = analyzer.analyze(
        recognizedText: validText(),
        ocrConfidence: 0.95,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.verified);
      expect(result.passedLocalPrescreen, isTrue);
      expect(result.extractedName, 'SANTOS, MARIA CLARA');
      expect(result.extractedIdNumber, '1234-5678-9012');
      expect(result.extractedBirthdate, '12/03/1995');
      expect(result.extractedAddress, contains('Batasan Hills'));
      expect(result.reason, contains('staff'));
    });

    test('recognizes supported Batasan Hills locality variations', () {
      for (final address in [
        'Brgy. Batasan Hills, QC',
        'Batasan, Q.C.',
        'Batasan Hills, Quezon City',
        '55 Road, Batasan Hills Quezon City',
        '55 Road, Batasan Hills, Quezon City, Metro Manila',
      ]) {
        final result = analyzer.analyze(
          recognizedText: validText(address: address),
          ocrConfidence: 0.9,
          registeredName: registeredName,
        );
        expect(result.status, IdVerificationStatus.verified, reason: address);
      }
    });

    test('rejects a Batasan address containing a conflicting city', () {
      for (final address in [
        '123 Sample Road, Batasan Hills, Quezon City, Makati',
        '123 Sample Road, Batasan Hills, Cebu City',
      ]) {
        final result = analyzer.analyze(
          recognizedText: validText(address: address),
          ocrConfidence: 0.9,
          registeredName: registeredName,
        );
        final corrected = analyzer.validateCorrectedFields(
          correctedName: 'SANTOS, MARIA CLARA',
          correctedIdNumber: '1234-5678-9012',
          correctedBirthdate: '12/03/1995',
          correctedAddress: address,
          registeredName: registeredName,
        );

        expect(result.status, IdVerificationStatus.rejected, reason: address);
        expect(
          corrected.status,
          IdVerificationCorrectionStatus.rejected,
          reason: address,
        );
        expect(
          corrected.reason,
          'This ID is not registered to Batasan Hills.',
        );
      }
    });

    test('sends low-confidence OCR to manual review', () {
      final result = analyzer.analyze(
        recognizedText: validText(address: 'Brgy. Commonwealth, Quezon City'),
        ocrConfidence: 0.79,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.needsManualReview);
      expect(result.confidence, 0.79);
    });

    test('rejects a clearly non-Batasan barangay address', () {
      final result = analyzer.analyze(
        recognizedText: validText(address: 'Brgy. Commonwealth, Quezon City'),
        ocrConfidence: 0.9,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.rejected);
      expect(result.reason, 'This ID is not registered to Batasan Hills.');
    });

    test('rejects clearly non-ID text', () {
      final result = analyzer.analyze(
        recognizedText: 'Official Receipt\nInvoice No: 2045\nAmount: 100.00',
        ocrConfidence: 0.95,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.rejected);
      expect(result.extractedIdNumber, isNull);
    });

    test('rejects recognized non-ID text despite low heuristic confidence', () {
      const text = 'Official Receipt\nInvoice No: 2045\nAmount: 100.00';
      final confidence = estimateTextConfidence(text);
      final result = analyzer.analyze(
        recognizedText: text,
        ocrConfidence: confidence,
        registeredName: registeredName,
      );

      expect(
        confidence,
        lessThan(IdVerificationTextAnalyzer.minimumConfidence),
      );
      expect(result.status, IdVerificationStatus.rejected);
    });

    test('keeps blank OCR at manual review', () {
      final result = analyzer.analyze(
        recognizedText: '',
        ocrConfidence: estimateTextConfidence(''),
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.needsManualReview);
    });

    test('requests review when required fields are missing', () {
      final result = analyzer.analyze(
        recognizedText: 'National ID\nName: Maria Clara Santos',
        ocrConfidence: 0.9,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.needsManualReview);
    });

    test('does not pass a name with a material mismatch', () {
      final result = analyzer.analyze(
        recognizedText: validText(name: 'SANTOS, MARIA CAROL'),
        ocrConfidence: 0.9,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.needsManualReview);
      expect(result.reason, contains('name'));
    });

    test('allows one conservative OCR character substitution in a name', () {
      final result = analyzer.analyze(
        recognizedText: validText(name: 'SANT0S, MARIA CLARA'),
        ocrConfidence: 0.9,
        registeredName: registeredName,
      );

      expect(result.status, IdVerificationStatus.verified);
    });

    test('clamps out-of-range confidence and still extracts the ID number', () {
      final result = analyzer.analyze(
        recognizedText: validText(),
        ocrConfidence: 2,
        registeredName: registeredName,
      );

      expect(result.confidence, 1.0);
      expect(result.extractedIdNumber, '1234-5678-9012');
    });
  });
}
