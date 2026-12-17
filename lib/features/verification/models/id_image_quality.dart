/// Whether local image-quality checks passed or the image should be retaken.
enum IdImageQualityStatus { pass, retakeRequired }

/// Manual document review is always required; quality checks cannot confirm
/// that an ID is fully in frame or that it is authentic.
enum IdDocumentReviewStatus { needsManualReview }

/// Reasons an image may need to be retaken.
enum IdImageQualityIssue {
  unreadable,
  resolutionTooLow,
  tooDark,
  clippedGlare,
  blurry,
}

extension IdImageQualityIssueMessage on IdImageQualityIssue {
  String get message => switch (this) {
    IdImageQualityIssue.unreadable =>
      'This image could not be opened. Please choose another photo.',
    IdImageQualityIssue.resolutionTooLow =>
      'This photo is too small to read. Please upload a higher-resolution image.',
    IdImageQualityIssue.tooDark =>
      'This photo is too dark. Please retake it in brighter, even lighting.',
    IdImageQualityIssue.clippedGlare =>
      'Bright glare obscures too much of this photo. Please retake it without reflections.',
    IdImageQualityIssue.blurry =>
      'This photo looks out of focus. Please hold the camera steady and try again.',
  };
}

/// Result of local image-quality checks. No image bytes or document text are
/// retained in this result.
class IdImageQualityResult {
  const IdImageQualityResult({
    required this.status,
    required this.issues,
    required this.documentReviewStatus,
    required this.message,
    required this.documentReviewMessage,
    this.width,
    this.height,
  });

  final IdImageQualityStatus status;
  final List<IdImageQualityIssue> issues;
  final IdDocumentReviewStatus documentReviewStatus;
  final String message;
  final String documentReviewMessage;
  final int? width;
  final int? height;

  bool get qualityChecksPassed => status == IdImageQualityStatus.pass;
}
