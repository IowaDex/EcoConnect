enum IdVerificationStatus { verified, needsManualReview, rejected }

/// Result of a local OCR text pre-screen; `verified` is not staff approval.
class IdVerificationResult {
  const IdVerificationResult({
    required this.status,
    required this.reason,
    required this.confidence,
    this.extractedName,
    this.extractedIdNumber,
    this.extractedBirthdate,
    this.extractedAddress,
  });

  final IdVerificationStatus status;
  final String reason;
  final double confidence;
  final String? extractedName;
  final String? extractedIdNumber;
  final String? extractedBirthdate;
  final String? extractedAddress;

  bool get passedLocalPrescreen => status == IdVerificationStatus.verified;
}

enum IdVerificationCorrectionStatus {
  readyForSubmission,
  needsManualReview,
  rejected,
}

/// Validation outcome for corrected fields; sensitive field values are not
/// copied into this object.
class IdVerificationCorrectionValidation {
  const IdVerificationCorrectionValidation({
    required this.status,
    required this.reason,
  });

  final IdVerificationCorrectionStatus status;
  final String reason;

  bool get canSubmit =>
      status == IdVerificationCorrectionStatus.readyForSubmission;
}
