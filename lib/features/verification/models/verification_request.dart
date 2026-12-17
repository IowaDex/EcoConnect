import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/image_payload.dart';
import '../../auth/models/account_type.dart';
import 'id_verification_result.dart';

DateTime? _asDate(dynamic raw) => raw is Timestamp ? raw.toDate() : null;

IdVerificationStatus? _precheckStatus(dynamic raw) {
  if (raw is! String) return null;
  for (final status in IdVerificationStatus.values) {
    if (status.name == raw) return status;
  }
  return null;
}

Map<String, String>? _ocrFields(dynamic raw) {
  if (raw is! Map) return null;
  const allowedFields = {'name', 'birthdate', 'address'};
  final fields = <String, String>{
    for (final entry in raw.entries)
      if (entry.key is String &&
          allowedFields.contains(entry.key) &&
          entry.value is String)
        entry.key: entry.value as String,
  };
  return fields.isEmpty ? null : Map.unmodifiable(fields);
}

/// An identity document submitted for barangay review.
///
/// ID bytes and review metadata are admin-only. Residents read their status
/// and rejection reason from their own user profile.
class VerificationRequest {
  const VerificationRequest({
    required this.id,
    required this.userId,
    required this.name,
    required this.email,
    required this.accountType,
    this.phone,
    this.barangay,
    this.document,
    this.status = VerificationStatus.pending,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
    this.precheckStatus,
    this.precheckReason,
    this.ocrFields,
  });

  final String id;
  final String userId;
  final String name;
  final String email;
  final AccountType accountType;
  final String? phone;
  final String? barangay;
  final UploadPayload? document;
  final VerificationStatus status;
  final DateTime? submittedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? rejectionReason;
  final IdVerificationStatus? precheckStatus;
  final String? precheckReason;
  final Map<String, String>? ocrFields;

  static VerificationRequest fromDoc(String id, Map<String, dynamic> data) {
    return VerificationRequest(
      id: id,
      userId: (data['userId'] as String?) ?? '',
      name: (data['name'] as String?) ?? 'Applicant',
      email: (data['email'] as String?) ?? '',
      accountType: AccountTypeX.fromName(data['accountType'] as String?),
      phone: data['phone'] as String?,
      barangay: data['barangay'] as String?,
      document: UploadPayload.fromMap(data['document']),
      status: VerificationStatusX.fromName(data['status'] as String?),
      submittedAt: _asDate(data['submittedAt']),
      reviewedBy: data['reviewedBy'] as String?,
      reviewedAt: _asDate(data['reviewedAt']),
      rejectionReason: data['rejectionReason'] as String?,
      precheckStatus: _precheckStatus(data['precheckStatus']),
      precheckReason: data['precheckReason'] as String?,
      ocrFields: _ocrFields(data['ocrFields']),
    );
  }
}
