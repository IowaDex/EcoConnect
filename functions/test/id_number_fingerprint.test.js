const test = require('node:test');
const assert = require('node:assert/strict');
const {createHmac} = require('node:crypto');
const {
  checkDuplicateId,
  fingerprintIdNumber,
  normalizeIdNumber,
} = require('../id_number_fingerprint');

const SECRET = 'a-test-secret-that-is-at-least-32-bytes-long';

function createError(code, message) {
  const error = new Error(message);
  error.code = code;
  return error;
}

function createHarness({
  existingUid,
  requestUserId = 'user-1',
  requestStatus = 'pending',
  consentVersion = 'consent-v1',
  consentAt = 'consent-timestamp',
} = {}) {
  const writes = [];
  const reads = [];
  const db = {
    collection(name) {
      return {
        doc(id) {
          return {collection: name, id};
        },
      };
    },
    async runTransaction(callback) {
      const transaction = {
        async get(ref) {
          reads.push(ref);
          if (ref.collection === 'verificationRequests') {
            return {
              exists: requestUserId !== null,
              data: () => requestUserId === null ? undefined : {
                userId: requestUserId,
                status: requestStatus,
                consentVersion,
                consentAt,
                precheckStatus: 'verified',
                precheckReason: 'Local OCR passed',
              },
            };
          }
          return {
            exists: existingUid !== undefined,
            data: () => existingUid === undefined ? undefined : {
              uid: existingUid,
            },
          };
        },
        update(ref, data) {
          writes.push({operation: 'update', ref, data});
        },
        create(ref, data) {
          writes.push({operation: 'create', ref, data});
        },
      };
      return callback(transaction);
    },
  };
  return {db, writes, reads};
}

function invoke({
  idNumber = 'AB-123 456',
  uid = 'user-1',
  precheckStatus,
  ...options
} = {}) {
  const harness = createHarness(options);
  return {
    ...harness,
    result: checkDuplicateId({
      request: {auth: {uid}, data: {idNumber, precheckStatus}},
      db: harness.db,
      getSecret: () => SECRET,
      serverTimestamp: () => 'server-timestamp',
      createError,
    }),
  };
}

test('normalizes equivalent ID spellings and rejects invalid or oversized input', () => {
  assert.equal(normalizeIdNumber(' ab-123 456 '), 'AB123456');
  assert.equal(normalizeIdNumber('ＡＢ１２３４５６'), 'AB123456');
  assert.equal(normalizeIdNumber('AB/123'), null);
  assert.equal(normalizeIdNumber(''), null);
  assert.equal(normalizeIdNumber('A'.repeat(129)), null);
  assert.equal(normalizeIdNumber('A'.repeat(65)), null);
});

test('fingerprints normalized IDs using HMAC-SHA-256', () => {
  const actual = fingerprintIdNumber('AB123456', SECRET);
  const expected = createHmac('sha256', SECRET)
      .update('AB123456')
      .digest('hex');
  assert.equal(actual, expected);
  assert.equal(actual.length, 64);
});

test('reserves a new fingerprint and applies the supplied local result', async () => {
  const {result, writes} = invoke({precheckStatus: 'verified'});
  assert.deepEqual(await result, {checked: true});
  assert.equal(writes.length, 2);
  assert.deepEqual(writes[0], {
    operation: 'update',
    ref: {collection: 'verificationRequests', id: 'user-1'},
    data: {precheckStatus: 'verified'},
  });
  assert.equal(writes[1].operation, 'create');
  assert.deepEqual(writes[1].data, {
    fingerprint: writes[1].ref.id,
    uid: 'user-1',
    createdAt: 'server-timestamp',
  });
  assert.equal(writes[1].ref.id, fingerprintIdNumber('AB123456', SECRET));
  assert.equal(JSON.stringify(writes).includes('AB-123 456'), false);
});

test('defaults the precheck to manual review and preserves its reason', async () => {
  const {result, writes} = invoke({existingUid: 'user-1'});
  assert.deepEqual(await result, {checked: true});
  assert.deepEqual(writes, [{
    operation: 'update',
    ref: {collection: 'verificationRequests', id: 'user-1'},
    data: {precheckStatus: 'needsManualReview'},
  }]);
});

test('marks duplicates for admin review without disclosing the result', async () => {
  const otherOwner = invoke({existingUid: 'user-2'});
  const duplicateResponse = await otherOwner.result;
  assert.deepEqual(duplicateResponse, {checked: true});
  assert.equal(Object.hasOwn(duplicateResponse, 'duplicate'), false);
  assert.equal(otherOwner.writes.length, 1);
  assert.deepEqual(otherOwner.writes[0], {
    operation: 'update',
    ref: {collection: 'verificationRequests', id: 'user-1'},
    data: {
      precheckStatus: 'needsManualReview',
      precheckReason:
        'Potential duplicate ID number; manual review required.',
    },
  });

  const sameOwner = invoke({
    existingUid: 'user-1',
    precheckStatus: 'verified',
  });
  assert.deepEqual(await sameOwner.result, {checked: true});
  assert.deepEqual(sameOwner.writes, [{
    operation: 'update',
    ref: {collection: 'verificationRequests', id: 'user-1'},
    data: {precheckStatus: 'verified'},
  }]);
});

test('requires a pending verification request owned by the caller', async () => {
  for (const options of [
    {requestUserId: null},
    {requestUserId: 'someone-else'},
    {requestStatus: 'verified'},
  ]) {
    const invalidRequest = invoke(options);
    await assert.rejects(invalidRequest.result, (error) => {
      assert.equal(error.code, 'failed-precondition');
      assert.equal(error.message.includes('AB-123 456'), false);
      return true;
    });
    assert.equal(invalidRequest.reads.length, 1);
    assert.equal(invalidRequest.writes.length, 0);
  }
});

test('requires recorded consent before reading or reserving a fingerprint', async () => {
  for (const options of [
    {consentVersion: null},
    {consentVersion: '  '},
    {consentAt: null},
    {consentAt: ''},
    {consentAt: false},
    {consentAt: {}},
  ]) {
    const missingConsent = invoke(options);
    await assert.rejects(missingConsent.result, (error) => {
      assert.equal(error.code, 'failed-precondition');
      assert.equal(error.message.includes('AB-123 456'), false);
      return true;
    });
    assert.equal(missingConsent.reads.length, 1);
    assert.equal(missingConsent.reads[0].collection, 'verificationRequests');
    assert.equal(missingConsent.writes.length, 0);
  }
});

test('requires authentication and reports missing or short secrets safely', async () => {
  const unauthenticated = checkDuplicateId({
    request: {data: {idNumber: 'private-id-123'}},
    db: createHarness().db,
    getSecret: () => SECRET,
    serverTimestamp: () => null,
    createError,
  });
  await assert.rejects(unauthenticated, (error) => {
    assert.equal(error.code, 'unauthenticated');
    assert.equal(error.message.includes('private-id-123'), false);
    return true;
  });

  for (const secret of [undefined, 'too-short']) {
    const invalidSecret = checkDuplicateId({
      request: {auth: {uid: 'user-1'}, data: {idNumber: 'private-id-123'}},
      db: createHarness().db,
      getSecret: () => secret,
      serverTimestamp: () => null,
      createError,
    });
    await assert.rejects(invalidSecret, (error) => {
      assert.equal(error.code, 'failed-precondition');
      assert.equal(error.message.includes('private-id-123'), false);
      return true;
    });
  }
});

test('invalid input errors do not echo the ID number', async () => {
  const invalid = checkDuplicateId({
    request: {auth: {uid: 'user-1'}, data: {idNumber: 'private-id/123'}},
    db: createHarness().db,
    getSecret: () => SECRET,
    serverTimestamp: () => null,
    createError,
  });
  await assert.rejects(invalid, (error) => {
    assert.equal(error.code, 'invalid-argument');
    assert.equal(error.message.includes('private-id/123'), false);
    return true;
  });
});

test('accepts only the supported local precheck statuses', async () => {
  const invalid = invoke({precheckStatus: 'rejected'});
  await assert.rejects(invalid.result, (error) => {
    assert.equal(error.code, 'invalid-argument');
    assert.equal(error.message.includes('rejected'), false);
    return true;
  });
  assert.equal(invalid.reads.length, 0);
});
