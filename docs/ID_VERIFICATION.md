# Resident ID verification

EcoConnect runs image-quality checks and English OCR locally before sending a
resident ID to the Barangay Batasan Hills review queue. These checks are a
pre-screen only: the account remains pending until authorized staff approve or
reject it.

## Data flow and privacy

- Residents must accept the ID-processing notice before opening the camera or
  gallery picker. The request records the notice version and consent time.
- Camera and gallery images pass local resolution, blur, brightness and glare
  checks. OCR runs on the device. On web, the Tesseract runtime code is fetched
  from jsDelivr, but the ID image and recognized text are not sent to that
  provider.
- The applicant can review and correct the OCR name, birthdate and address.
  Those reviewed fields and the image are stored in the admin-readable
  `verificationRequests/{uid}` document. Firestore encrypts data in transit and
  at rest; the rules deny residents and non-admin roles access to ID requests.
- The ID number is sent over HTTPS only to EcoConnect's `checkDuplicateId`
  callable for duplicate checking. The callable stores a server-keyed HMAC
  fingerprint, never a separate plaintext copy of the OCR number, and does not
  return whether a duplicate was found. The number remains visible in the
  admin-only ID image; neither the app nor the callable logs it. A duplicate or
  unavailable check leaves the request for staff review.
- The HMAC fingerprint is retained while its account exists to prevent repeated
  registration with the same ID. Account deletion removes that account's
  fingerprints.
- When staff make a final decision, the image request is scheduled for deletion
  30 days later. Firestore TTL is asynchronous and may take up to 24 hours after
  the deadline to remove the document.

These are technical controls, not a legal-compliance certification under
Republic Act No. 10173 (the Data Privacy Act of 2012). Before production use,
confirm the consent language, lawful basis, data-subject processes and
retention policy with EcoConnect's privacy officer.

## Firebase production setup

The app and Functions code do not deploy automatically. Before accepting real
IDs:

1. Deploy the Firestore rules:

   ```powershell
   firebase deploy --only firestore:rules
   ```

2. Generate a high-entropy secret locally and set it in Firebase Secret Manager.
   The secret must contain at least 32 UTF-8 bytes; do not commit or share it.

   ```powershell
   node -e "console.log(require('node:crypto').randomBytes(32).toString('base64url'))"
   firebase functions:secrets:set ID_NUMBER_HMAC_SECRET
   firebase deploy --only functions:checkDuplicateId
   ```

3. Enable Firestore TTL for final-decision cleanup:

   ```powershell
   gcloud firestore fields ttls update retentionDeleteAt `
     --collection-group=verificationRequests `
     --enable-ttl `
     --project=YOUR_FIREBASE_PROJECT_ID
   ```

Without the Functions secret/deployment or TTL configuration, the duplicate
check will fall back to staff review and ID images will not be automatically
deleted. Do not use real identity documents until these production
prerequisites are complete.

## Pre-screen limitations

The quality checker does not detect card edges, cropping, screenshots,
alterations, expired IDs, multiple cards or a missing back/front. OCR text
patterns and address/name checks are heuristic, and the confidence estimate is
not an OCR-engine score. Those cases must be checked by staff against the
admin-only image; no local pre-screen result activates an account.
