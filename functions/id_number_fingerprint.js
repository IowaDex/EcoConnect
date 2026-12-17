const {createHmac} = require('node:crypto');

const MAX_INPUT_LENGTH = 128;
const MAX_NORMALIZED_LENGTH = 64;
const MIN_SECRET_BYTES = 32;
const DUPLICATE_PRECHECK_REASON =
  'Potential duplicate ID number; manual review required.';

function normalizeIdNumber(value) {
  if (typeof value !== 'string' || value.length === 0 ||
      value.length > MAX_INPUT_LENGTH) {
    return null;
  }

  const normalized = value
      .normalize('NFKC')
      .trim()
      .replace(/[\s-]/gu, '')
      .toUpperCase();
  if (normalized.length === 0 ||
      normalized.length > MAX_NORMALIZED_LENGTH ||
      !/^[A-Z0-9]+$/.test(normalized)) {
    return null;
  }
  return normalized;
}

function fingerprintIdNumber(normalizedIdNumber, secret) {
  return createHmac('sha256', secret)
      .update(normalizedIdNumber, 'utf8')
      .digest('hex');
}

function hasConsentAt(value) {
  if (typeof value === 'string') return value.trim().length > 0;
  if (value instanceof Date) return !Number.isNaN(value.getTime());
  return value !== null &&
    typeof value === 'object' &&
    typeof value.toMillis === 'function';
}

async function checkDuplicateId({
  request,
  db,
  getSecret,
  serverTimestamp,
  createError,
}) {
  const uid = request.auth?.uid;
  if (typeof uid !== 'string' || uid.length === 0) {
    throw createError('unauthenticated', 'Authentication is required.');
  }

  const suppliedPrecheckStatus = request.data?.precheckStatus;
  if (suppliedPrecheckStatus !== undefined &&
      suppliedPrecheckStatus !== 'verified' &&
      suppliedPrecheckStatus !== 'needsManualReview') {
    throw createError(
        'invalid-argument',
        'A valid precheck status is required.',
    );
  }
  const localPrecheckStatus =
    suppliedPrecheckStatus ?? 'needsManualReview';
  const requestRef = db
      .collection('verificationRequests')
      .doc(uid);

  let secret;
  try {
    secret = await getSecret();
  } catch (_) {
    throw createError(
        'failed-precondition',
        'ID number verification is not configured.',
    );
  }
  if (typeof secret !== 'string' ||
      Buffer.byteLength(secret, 'utf8') < MIN_SECRET_BYTES) {
    throw createError(
        'failed-precondition',
        'ID number verification is not configured.',
    );
  }

  let safeTransactionError;
  try {
    return await db.runTransaction(async (transaction) => {
      const requestSnapshot = await transaction.get(requestRef);
      const verificationRequest = requestSnapshot.exists
        ? requestSnapshot.data()
        : null;
      if (verificationRequest?.userId !== uid ||
          verificationRequest?.status !== 'pending' ||
          typeof verificationRequest?.consentVersion !== 'string' ||
          verificationRequest.consentVersion.trim().length === 0 ||
          !hasConsentAt(verificationRequest.consentAt)) {
        safeTransactionError = createError(
            'failed-precondition',
            'A pending verification request with recorded consent is required.',
        );
        throw safeTransactionError;
      }

      const normalizedIdNumber = normalizeIdNumber(request.data?.idNumber);
      if (normalizedIdNumber === null) {
        safeTransactionError = createError(
            'invalid-argument',
            'A valid ID number is required.',
        );
        throw safeTransactionError;
      }

      const fingerprint = fingerprintIdNumber(normalizedIdNumber, secret);
      const fingerprintRef = db
          .collection('idNumberFingerprints')
          .doc(fingerprint);
      const snapshot = await transaction.get(fingerprintRef);
      const duplicate = snapshot.exists &&
        snapshot.data()?.uid !== uid;

      if (duplicate) {
        transaction.update(requestRef, {
          precheckStatus: 'needsManualReview',
          precheckReason: DUPLICATE_PRECHECK_REASON,
        });
      } else {
        transaction.update(requestRef, {
          precheckStatus: localPrecheckStatus,
        });
        if (!snapshot.exists) {
          transaction.create(fingerprintRef, {
            fingerprint,
            uid,
            createdAt: serverTimestamp(),
          });
        }
      }

      return {checked: true};
    });
  } catch (error) {
    if (error === safeTransactionError) throw error;
    throw createError('internal', 'Unable to check this ID number right now.');
  }
}

module.exports = {
  checkDuplicateId,
  fingerprintIdNumber,
  normalizeIdNumber,
};
