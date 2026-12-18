const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
const {logger} = require('firebase-functions');
const {onDocumentCreated} = require('firebase-functions/v2/firestore');

initializeApp();

// --- Device push notifications -------------------------------------------------
// Every in-app notification is a Firestore document. This trigger turns it
// into a device push: a personal alert goes to that user's device tokens, a
// desk channel goes to every active account on that desk.

const DESK_ROLES = {
  staff: 'admin',
  cityHall: 'cityHall',
  iswim: 'iswim',
  districtOfficer: 'districtOfficer',
};

async function deviceTokensFor(uid) {
  const snap = await getFirestore()
      .collection('users')
      .doc(uid)
      .collection('devices')
      .get();
  return snap.docs
      .map((doc) => ({ref: doc.ref, token: doc.data().token}))
      .filter((entry) => typeof entry.token === 'string' && entry.token);
}

async function targetUids(userId) {
  const deskRole = DESK_ROLES[userId];
  if (!deskRole) return [userId];
  const users = await getFirestore()
      .collection('users')
      .where('role', '==', deskRole)
      .get();
  return users.docs
      .filter((doc) => (doc.data().accountStatus || 'active') === 'active')
      .map((doc) => doc.id);
}

exports.pushNotification = onDocumentCreated(
    {document: 'notifications/{notificationId}', retry: true},
    async (event) => {
      const snapshot = event.data;
      if (!snapshot) return;
      const notification = snapshot.data();
      const userId = notification.userId;
      if (typeof userId !== 'string' || !userId) return;

      const uids = await targetUids(userId);
      const entries = [];
      for (const uid of uids) {
        entries.push(...await deviceTokensFor(uid));
      }
      if (entries.length === 0) return;

      const tokens = [...new Set(entries.map((entry) => entry.token))];
      const data = {};
      for (const [key, value] of Object.entries(notification.data || {})) {
        if (value !== null && value !== undefined) data[key] = String(value);
      }
      data.notificationId = event.params.notificationId;
      data.type = notification.type || 'system';

      const response = await getMessaging().sendEachForMulticast({
        tokens,
        notification: {
          title: notification.title || 'EcoConnect',
          body: notification.body || '',
        },
        data,
        android: {
          priority: 'high',
          // An incoming call uses the channel MainActivity creates: maximum
          // importance, the phone's ringtone and a repeating vibration
          // pattern. Every other notification keeps the default channel.
          ...(notification.type === 'call'
            ? {
                notification: {
                  channelId: 'ecoconnect_calls',
                  priority: 'max',
                  sound: 'default',
                },
              }
            : {}),
        },
        apns: {payload: {aps: {sound: 'default'}}},
      });

      // Remove tokens FCM no longer recognises, so the list does not grow.
      const stale = new Set();
      response.responses.forEach((result, index) => {
        if (result.success) return;
        const code = result.error?.code || '';
        if (code === 'messaging/registration-token-not-registered' ||
            code === 'messaging/invalid-argument' ||
            code === 'messaging/invalid-registration-token') {
          stale.add(tokens[index]);
        }
      });
      if (stale.size > 0) {
        const batch = getFirestore().batch();
        for (const entry of entries) {
          if (stale.has(entry.token)) batch.delete(entry.ref);
        }
        await batch.commit();
      }

      logger.info('Push sent', {
        notificationId: event.params.notificationId,
        success: response.successCount,
        failure: response.failureCount,
      });
    },
);
