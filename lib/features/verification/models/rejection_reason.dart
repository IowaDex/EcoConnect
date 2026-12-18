/// Pre-made reasons barangay staff pick when rejecting a resident's ID.
///
/// Each reason carries the advice the resident reads, because "upload a
/// clearer photo" is wrong advice when the problem is the address on the ID.
/// The label is what gets stored in `rejectionReason` (no schema change), so
/// [adviceFor] can recover the advice from the stored text alone.
class RejectionReason {
  const RejectionReason({
    required this.code,
    required this.label,
    required this.advice,
  });

  final String code;

  /// Shown to the resident as the reason their ID was rejected.
  final String label;

  /// What the resident should do next, shown under the reason.
  final String advice;

  /// "Other (specify)": staff type the reason; the resident gets
  /// [fallbackAdvice].
  static const String otherCode = 'other';

  /// Advice for a typed "Other" reason or a record written before the
  /// dropdown existed.
  static const String fallbackAdvice =
      'Visit the Barangay Hall with your original ID for clarification.';

  static const List<RejectionReason> presets = [
    RejectionReason(
      code: 'unreadable',
      label: 'The ID photo is blurry or unreadable',
      advice: 'Upload a clearer photo of your ID.',
    ),
    RejectionReason(
      code: 'incomplete',
      label: 'Part of the ID is cropped, covered or glared',
      advice: 'Upload a photo showing the whole ID without glare.',
    ),
    RejectionReason(
      code: 'name_mismatch',
      label: 'The name on the ID does not match your account',
      advice:
          'Visit the Barangay Hall with your original ID so staff can '
          'correct your record.',
    ),
    RejectionReason(
      code: 'address',
      label: 'The address on the ID is not in Barangay Batasan Hills',
      advice:
          'Visit the Barangay Hall with proof of residence in Batasan Hills.',
    ),
    RejectionReason(
      code: 'expired',
      label: 'The ID is expired or not a valid government ID',
      advice:
          'Upload a valid, unexpired ID or visit the Barangay Hall for help.',
    ),
    RejectionReason(
      code: 'wrong_document',
      label: 'The uploaded document is not an ID or proof of residence',
      advice: 'Upload a barangay ID, government ID or proof of residence.',
    ),
    RejectionReason(
      code: 'duplicate',
      label: 'An account already exists for this resident',
      advice:
          'Visit the Barangay Hall so staff can help you recover your '
          'account.',
    ),
  ];

  static const RejectionReason other = RejectionReason(
    code: otherCode,
    label: 'Other (specify)',
    advice: fallbackAdvice,
  );

  /// Every option the dropdown shows: the presets, then "Other".
  static const List<RejectionReason> options = [...presets, other];

  /// The preset that produced [reasonText], or null for a typed "Other"
  /// reason or a record written before the dropdown existed.
  static RejectionReason? match(String? reasonText) {
    final text = reasonText?.trim() ?? '';
    if (text.isEmpty) return null;
    for (final reason in presets) {
      if (reason.label == text) return reason;
    }
    return null;
  }

  /// Advice shown to the resident for a stored rejection reason.
  static String adviceFor(String? reasonText) =>
      match(reasonText)?.advice ?? fallbackAdvice;

  /// The stored reason plus its advice as one sentence. An empty reason gives
  /// the advice alone.
  static String messageFor(String? reasonText) {
    final reason = reasonText?.trim() ?? '';
    final advice = adviceFor(reason);
    if (reason.isEmpty) return advice;
    final trimmed = reason.endsWith('.')
        ? reason.substring(0, reason.length - 1)
        : reason;
    return '$trimmed. $advice';
  }
}
