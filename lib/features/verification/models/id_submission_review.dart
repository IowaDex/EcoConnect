import '../../../core/utils/image_payload.dart';
import 'id_verification_result.dart';
import '../services/id_verification_text_analyzer.dart';

/// User-reviewed, in-memory ID data prepared for submission.
///
/// The ID number is deliberately excluded from [ocrFields]; it is only kept
/// long enough to make the private duplicate check after submission.
class IdSubmissionReview {
  IdSubmissionReview({
    required this.document,
    required this.idNumber,
    required this.name,
    required this.birthdate,
    required this.address,
    required this.initialResult,
    required this.registeredName,
  }) : correctionValidation = const IdVerificationTextAnalyzer()
           .validateCorrectedFields(
             correctedName: name,
             correctedIdNumber: idNumber,
             correctedBirthdate: birthdate,
             correctedAddress: address,
             registeredName: registeredName,
           );

  final UploadPayload document;
  final String idNumber;
  final String name;
  final String birthdate;
  final String address;
  final IdVerificationResult initialResult;
  final String registeredName;
  final IdVerificationCorrectionValidation correctionValidation;

  IdSubmissionReview forRegisteredName(String name) => IdSubmissionReview(
    document: document,
    idNumber: idNumber,
    name: this.name,
    birthdate: birthdate,
    address: address,
    initialResult: initialResult,
    registeredName: name,
  );

  bool get fieldsWereCorrected =>
      name.trim() != (initialResult.extractedName ?? '').trim() ||
      idNumber.trim() != (initialResult.extractedIdNumber ?? '').trim() ||
      birthdate.trim() != (initialResult.extractedBirthdate ?? '').trim() ||
      address.trim() != (initialResult.extractedAddress ?? '').trim();

  /// A local pass is retained only when all extracted values were accepted
  /// unchanged. Missing, ambiguous, or user-corrected values require review.
  IdVerificationStatus get localResultStatus =>
      initialResult.status == IdVerificationStatus.verified &&
          !fieldsWereCorrected &&
          correctionValidation.canSubmit
      ? IdVerificationStatus.verified
      : IdVerificationStatus.needsManualReview;

  /// Only reviewed OCR fields are persisted. The full ID number is excluded.
  Map<String, String> get ocrFields => Map.unmodifiable({
    if (name.trim().isNotEmpty) 'name': name.trim(),
    if (birthdate.trim().isNotEmpty) 'birthdate': birthdate.trim(),
    if (address.trim().isNotEmpty) 'address': address.trim(),
  });

  bool get hasIdNumber => idNumber.trim().isNotEmpty;
}
