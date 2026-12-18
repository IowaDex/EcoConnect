/* EcoConnect web push service worker.
 *
 * Firebase Cloud Messaging needs a service worker at the site root so a push
 * can be displayed while the tab (or the whole site) is closed. The web app
 * reads its Firebase config from .env at build time, but a service worker
 * cannot read .env, so the placeholders below are replaced with the real
 * values by the Docker build (see Dockerfile). For a local release build, run
 * the substitution yourself before `flutter build web`.
 *
 * The Cloud Function sends a `notification` block, so the SDK displays it
 * automatically; this hook only keeps a log line for debugging.
 */
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: '__FIREBASE_API_KEY__',
  authDomain: '__FIREBASE_AUTH_DOMAIN__',
  projectId: '__FIREBASE_PROJECT_ID__',
  storageBucket: '__FIREBASE_STORAGE_BUCKET__',
  messagingSenderId: '__FIREBASE_MESSAGING_SENDER_ID__',
  appId: '__FIREBASE_APP_ID__',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  console.log('[firebase-messaging-sw.js] Background message', payload);
});
