import '../models/id_verification_result.dart';

/// Conservatively evaluates OCR text only; it does not inspect the ID image.
class IdVerificationTextAnalyzer {
  const IdVerificationTextAnalyzer();

  static const double minimumConfidence = 0.8;

  /// Rechecks user-corrected values before submission without retaining them.
  ///
  /// The ID number is validated locally and is not included in the returned
  /// result. An out-of-area address is rejected; unclear fields need review.
  IdVerificationCorrectionValidation validateCorrectedFields({
    required String correctedName,
    required String correctedIdNumber,
    required String correctedBirthdate,
    required String correctedAddress,
    required String registeredName,
  }) {
    IdVerificationCorrectionValidation result(
      IdVerificationCorrectionStatus status,
      String reason,
    ) => IdVerificationCorrectionValidation(status: status, reason: reason);

    final addressStatus = _classifyAddress(correctedAddress);
    if (addressStatus == _AddressStatus.outsideArea) {
      return result(
        IdVerificationCorrectionStatus.rejected,
        'This ID is not registered to Batasan Hills.',
      );
    }

    if (correctedName.trim().isEmpty ||
        correctedIdNumber.trim().isEmpty ||
        correctedBirthdate.trim().isEmpty ||
        correctedAddress.trim().isEmpty ||
        registeredName.trim().isEmpty ||
        addressStatus == _AddressStatus.unknown ||
        !_isValidIdNumber(correctedIdNumber) ||
        !_isValidBirthdate(correctedBirthdate)) {
      return result(
        IdVerificationCorrectionStatus.needsManualReview,
        'Corrected fields are missing, invalid, or have an unclear address.',
      );
    }

    if (!_namesMatch(correctedName, registeredName)) {
      return result(
        IdVerificationCorrectionStatus.needsManualReview,
        'The corrected name does not clearly match the registered name.',
      );
    }

    return result(
      IdVerificationCorrectionStatus.readyForSubmission,
      'Corrected fields meet the local pre-submission checks.',
    );
  }

  IdVerificationResult analyze({
    required String recognizedText,
    required double ocrConfidence,
    required String registeredName,
  }) {
    final confidence = ocrConfidence.isNaN
        ? 0.0
        : ocrConfidence.clamp(0.0, 1.0).toDouble();
    final lines = recognizedText
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    final name = _extractLabeledValue(lines, _nameLabel);
    final idNumber = _extractIdNumber(lines);
    final birthdate = _extractBirthdate(lines);
    final address = _extractAddress(lines);

    IdVerificationResult result(IdVerificationStatus status, String reason) =>
        IdVerificationResult(
          status: status,
          reason: reason,
          confidence: confidence,
          extractedName: name,
          extractedIdNumber: idNumber,
          extractedBirthdate: birthdate,
          extractedAddress: address,
        );

    if (_obviousNonIdText.hasMatch(recognizedText)) {
      return result(
        IdVerificationStatus.rejected,
        'The recognized text does not appear to be from an identity document.',
      );
    }

    if (confidence < minimumConfidence) {
      return result(
        IdVerificationStatus.needsManualReview,
        'OCR confidence is below 0.8; staff review is required.',
      );
    }

    final addressStatus = _classifyAddress(address);
    if (addressStatus == _AddressStatus.outsideArea) {
      return result(
        IdVerificationStatus.rejected,
        'This ID is not registered to Batasan Hills.',
      );
    }

    final hasIdCue =
        idNumber != null || _idDocumentCue.hasMatch(recognizedText);
    if (!hasIdCue ||
        name == null ||
        idNumber == null ||
        birthdate == null ||
        !_isValidBirthdate(birthdate) ||
        address == null ||
        addressStatus == _AddressStatus.unknown ||
        registeredName.trim().isEmpty) {
      return result(
        IdVerificationStatus.needsManualReview,
        'The text is missing or unclear on one or more required ID fields.',
      );
    }

    if (!_namesMatch(name, registeredName)) {
      return result(
        IdVerificationStatus.needsManualReview,
        'The extracted name does not clearly match the registered name.',
      );
    }

    return result(
      IdVerificationStatus.verified,
      'Local text pre-screen passed; staff must make the final account decision.',
    );
  }
}

/// Estimates text readability and field structure, not OCR-engine confidence.
///
/// This heuristic is intentionally conservative and is not calibrated or a
/// substitute for an OCR engine's confidence score. Use an engine score when
/// available; otherwise this can provide the `ocrConfidence` input to
/// [IdVerificationTextAnalyzer.analyze].
double estimateTextConfidence(String text) {
  final nonWhitespace = text.replaceAll(RegExp(r'\s'), '');
  if (nonWhitespace.isEmpty) return 0.0;

  final alphanumericCount = RegExp(
    r'[A-Za-z0-9]',
  ).allMatches(nonWhitespace).length;
  final readableRatio = alphanumericCount / nonWhitespace.length;
  final lines = text.split(RegExp(r'[\r\n]+'));
  final fieldCount = [
    _nameLabel,
    _idNumberLabel,
    _birthdateLabel,
    _addressLabel,
  ].where((label) => lines.any(label.hasMatch)).length;
  final hasUsableFieldValues =
      _nameTokens(_extractLabeledValue(lines, _nameLabel) ?? '').length >= 2 &&
      _extractIdNumber(lines) != null &&
      _isValidBirthdate(_extractBirthdate(lines) ?? '') &&
      _extractAddress(lines) != null;

  final lengthScore = (nonWhitespace.length / 100).clamp(0.0, 1.0) * 0.25;
  final readabilityScore = readableRatio * 0.3;
  final fieldScore = fieldCount * 0.1;
  final documentCueScore = _idDocumentCue.hasMatch(text) ? 0.05 : 0.0;
  final score = (lengthScore + readabilityScore + fieldScore + documentCueScore)
      .clamp(0.0, 1.0)
      .toDouble();

  if (fieldCount < 4 ||
      !hasUsableFieldValues ||
      nonWhitespace.length < 60 ||
      readableRatio < 0.6) {
    return score < IdVerificationTextAnalyzer.minimumConfidence
        ? score
        : IdVerificationTextAnalyzer.minimumConfidence - 0.01;
  }
  return score;
}

final RegExp _nameLabel = RegExp(
  r"^(?:full\s+name|name\s+of\s+holder|cardholder(?:'s)?\s+name|holder(?:'s)?\s+name|name)\b\s*[:\-]?\s*(.*)$",
  caseSensitive: false,
);

final RegExp _idNumberLabel = RegExp(
  r'^(?:id\s*(?:card\s*)?(?:no\.?|number)|id\s*#|card\s*(?:no\.?|number)|document\s*(?:no\.?|number))\b\s*[:#\-]?\s*(.*)$',
  caseSensitive: false,
);

final RegExp _birthdateLabel = RegExp(
  r'^(?:date\s+of\s+birth|birth\s*date|dob)\b\s*[:\-]?\s*(.*)$',
  caseSensitive: false,
);

final RegExp _addressLabel = RegExp(
  r'^(?:registered\s+address|residential\s+address|home\s+address|address)\b\s*[:\-]?\s*(.*)$',
  caseSensitive: false,
);

final RegExp _anyFieldLabel = RegExp(
  r"^(?:full\s+name|name\s+of\s+holder|cardholder(?:'s)?\s+name|holder(?:'s)?\s+name|name|id\s*(?:card\s*)?(?:no\.?|number)|id\s*#|card\s*(?:no\.?|number)|document\s*(?:no\.?|number)|date\s+of\s+birth|birth\s*date|dob|registered\s+address|residential\s+address|home\s+address|address)\b",
  caseSensitive: false,
);

final RegExp _idDocumentCue = RegExp(
  r"\b(?:philippine\s+identification|philsys|national\s+id|umid|driver[’']?s?\s+licen[cs]e|voter[’']?s?\s+id|barangay\s+id|passport|philhealth\s+id|postal\s+id|senior\s+citizen\s+id|pwd\s+id)\b",
  caseSensitive: false,
);

final RegExp _obviousNonIdText = RegExp(
  r'\b(?:invoice|sales\s+receipt|official\s+receipt|utility\s+bill|bank\s+statement|school\s+transcript|certificate\s+of\s+registration)\b',
  caseSensitive: false,
);

final RegExp _datePattern = RegExp(
  r'\b(?:\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{4}[./-]\d{1,2}[./-]\d{1,2}|\d{1,2}\s+(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+\d{4})\b',
  caseSensitive: false,
);

String? _extractLabeledValue(List<String> lines, RegExp label) {
  for (var index = 0; index < lines.length; index++) {
    final match = label.firstMatch(lines[index]);
    if (match == null) continue;

    final inlineValue = _cleanValue(match.group(1) ?? '');
    if (inlineValue.isNotEmpty) return inlineValue;
    if (index + 1 < lines.length &&
        !_anyFieldLabel.hasMatch(lines[index + 1])) {
      return _cleanValue(lines[index + 1]);
    }
  }
  return null;
}

String? _extractIdNumber(List<String> lines) {
  final raw = _extractLabeledValue(lines, _idNumberLabel);
  if (raw == null) return null;
  final match = RegExp(
    r'[A-Z0-9][A-Z0-9-]{3,23}',
    caseSensitive: false,
  ).firstMatch(raw);
  if (match == null || !_isValidIdNumber(match.group(0)!)) return null;
  return match.group(0);
}

String? _extractBirthdate(List<String> lines) {
  final raw = _extractLabeledValue(lines, _birthdateLabel);
  return raw == null ? null : _datePattern.firstMatch(raw)?.group(0);
}

bool _isValidIdNumber(String idNumber) {
  final value = idNumber.trim();
  return RegExp(
        r'^[A-Z0-9][A-Z0-9-]{3,23}$',
        caseSensitive: false,
      ).hasMatch(value) &&
      RegExp(r'\d{4}').hasMatch(value);
}

bool _isValidBirthdate(String birthdate) {
  final value = _datePattern.firstMatch(birthdate.trim())?.group(0);
  if (value == null || value != birthdate.trim()) return false;

  int? year;
  int? month;
  int? day;
  final yearFirst = RegExp(
    r'^(\d{4})[./-](\d{1,2})[./-](\d{1,2})$',
  ).firstMatch(value);
  final numeric = RegExp(
    r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$',
  ).firstMatch(value);
  final textual = RegExp(
    r'^(\d{1,2})\s+([a-z]+)\s+(\d{4})$',
    caseSensitive: false,
  ).firstMatch(value);

  if (yearFirst != null) {
    year = int.tryParse(yearFirst.group(1)!);
    month = int.tryParse(yearFirst.group(2)!);
    day = int.tryParse(yearFirst.group(3)!);
  } else if (numeric != null) {
    day = int.tryParse(numeric.group(1)!);
    month = int.tryParse(numeric.group(2)!);
    year = int.tryParse(numeric.group(3)!);
  } else if (textual != null) {
    day = int.tryParse(textual.group(1)!);
    month = _monthNumbers[textual.group(2)!.toLowerCase()];
    year = int.tryParse(textual.group(3)!);
  }
  if (year == null || month == null || day == null) return false;

  final date = DateTime.utc(year, month, day);
  final now = DateTime.now().toUtc();
  return date.year == year &&
      date.month == month &&
      date.day == day &&
      !date.isAfter(DateTime.utc(now.year, now.month, now.day));
}

const Map<String, int> _monthNumbers = {
  'jan': 1,
  'january': 1,
  'feb': 2,
  'february': 2,
  'mar': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'may': 5,
  'jun': 6,
  'june': 6,
  'jul': 7,
  'july': 7,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'september': 9,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'dec': 12,
  'december': 12,
};

String? _extractAddress(List<String> lines) {
  for (var index = 0; index < lines.length; index++) {
    final match = _addressLabel.firstMatch(lines[index]);
    if (match == null) continue;
    final parts = <String>[];
    final inlineValue = _cleanValue(match.group(1) ?? '');
    if (inlineValue.isNotEmpty) parts.add(inlineValue);

    for (
      var next = index + 1;
      next < lines.length && parts.length < 3;
      next++
    ) {
      if (_anyFieldLabel.hasMatch(lines[next])) break;
      if (parts.isEmpty || !_addressLabel.hasMatch(lines[next])) {
        parts.add(lines[next]);
      }
    }
    return parts.isEmpty ? null : parts.join(', ');
  }
  return null;
}

String _cleanValue(String value) =>
    value.trim().replaceAll(RegExp(r'^[\s:#\-]+|[\s;]+$'), '').trim();

enum _AddressStatus { inArea, outsideArea, unknown }

_AddressStatus _classifyAddress(String? address) {
  if (address == null || address.trim().isEmpty) return _AddressStatus.unknown;

  final cityCheckText = address.replaceAll(
    RegExp(r'\bmetro\s+manila\b', caseSensitive: false),
    ' ',
  );
  final conflictingCity = RegExp(
    r'\b([a-z]+)\s+city\b',
    caseSensitive: false,
  ).allMatches(cityCheckText).any(
    (match) => match.group(1)!.trim().toLowerCase() != 'quezon',
  );
  if (conflictingCity) return _AddressStatus.outsideArea;

  if (RegExp(
    r'\b(?:makati|manila|pasig|taguig|parañaque|paranaque|las\s+piñas|las\s+pinas|mandaluyong|marikina|pasay|caloocan|malabon|navotas|valenzuela|san\s+juan)\b',
    caseSensitive: false,
  ).hasMatch(cityCheckText)) {
    return _AddressStatus.outsideArea;
  }

  final barangay = RegExp(
    r'\b(?:brgy\.?|barangay)\s+([a-z][a-z\s-]*?)(?=,|\b(?:quezon|qc|city|metro|manila)\b|\d|$)',
    caseSensitive: false,
  ).firstMatch(address);
  if (barangay != null) {
    final name = barangay.group(1)!.trim().toLowerCase();
    if (name.isNotEmpty && name != 'batasan hills') {
      return _AddressStatus.outsideArea;
    }
  }

  final normalized = address
      .toLowerCase()
      .replaceAll(RegExp(r'[.,()]'), ' ')
      .replaceAll(RegExp(r'\b(?:brgy|barangay)\b'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  if (RegExp(r'\bbatasan\s+hills\b').hasMatch(normalized) ||
      RegExp(r'\bbatasan\s+q\s*c\b').hasMatch(normalized) ||
      RegExp(r'\bbatasan\s+qc\b').hasMatch(normalized)) {
    return _AddressStatus.inArea;
  }

  return _AddressStatus.unknown;
}

bool _namesMatch(String extracted, String registered) {
  final extractedTokens = _nameTokens(extracted);
  final registeredTokens = _nameTokens(registered);
  if (extractedTokens.length < 2 || registeredTokens.length < 2) return false;

  if (!_tokensClearlyMatch(extractedTokens.first, registeredTokens.first) ||
      !_tokensClearlyMatch(extractedTokens.last, registeredTokens.last)) {
    return false;
  }

  final extractedMiddle = extractedTokens.sublist(
    1,
    extractedTokens.length - 1,
  );
  final registeredMiddle = registeredTokens.sublist(
    1,
    registeredTokens.length - 1,
  );
  if (extractedMiddle.isNotEmpty && registeredMiddle.isNotEmpty) {
    return extractedMiddle.any(
      (left) =>
          registeredMiddle.any((right) => _tokensClearlyMatch(left, right)),
    );
  }
  return true;
}

List<String> _nameTokens(String name) {
  var normalized = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9,\s]'), ' ');
  if (normalized.contains(',')) {
    final pieces = normalized.split(',');
    if (pieces.length == 2) {
      normalized = '${pieces[1]} ${pieces[0]}';
    }
  }
  return normalized
      .replaceAll(',', ' ')
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty && !_nameSuffixes.contains(token))
      .toList();
}

const Set<String> _nameSuffixes = {'jr', 'sr', 'ii', 'iii', 'iv'};

bool _tokensClearlyMatch(String left, String right) {
  if (left == right) return true;
  if (left.length == 1 || right.length == 1) {
    return left.length == 1 && right.startsWith(left) ||
        right.length == 1 && left.startsWith(right);
  }
  if (left.length < 5 || right.length < 5) return false;
  return _editDistance(left, right) <= 1;
}

int _editDistance(String left, String right) {
  final previous = List<int>.generate(right.length + 1, (index) => index);
  for (var i = 1; i <= left.length; i++) {
    var diagonal = previous[0];
    previous[0] = i;
    for (var j = 1; j <= right.length; j++) {
      final above = previous[j];
      final substitutionCost = left[i - 1] == right[j - 1] ? 0 : 1;
      previous[j] = [
        previous[j] + 1,
        previous[j - 1] + 1,
        diagonal + substitutionCost,
      ].reduce((a, b) => a < b ? a : b);
      diagonal = above;
    }
  }
  return previous[right.length];
}
