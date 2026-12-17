import 'package:cloud_functions/cloud_functions.dart';

import '../models/id_verification_result.dart';

class IdNumberFingerprintService {
  IdNumberFingerprintService({FirebaseFunctions? functions})
    : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  Future<void> check(
    String idNumber, {
    required IdVerificationStatus precheckStatus,
  }) async {
    if (idNumber.trim().isEmpty) {
      throw ArgumentError.value(idNumber, 'idNumber', 'Must not be empty.');
    }
    if (precheckStatus == IdVerificationStatus.rejected) {
      throw ArgumentError.value(
        precheckStatus,
        'precheckStatus',
        'Rejected IDs must not be submitted.',
      );
    }

    final response = await _functions
        .httpsCallable('checkDuplicateId')
        .call({
          'idNumber': idNumber,
          'precheckStatus': precheckStatus.name,
        });
    final data = response.data;
    if (data is! Map || data['checked'] != true) {
      throw const FormatException(
        'The duplicate-ID check returned an invalid response.',
      );
    }
  }
}
