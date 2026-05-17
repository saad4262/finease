/**
 * Import function triggers from their respective submodules:
 *
 * const {onCall} = require("firebase-functions/v2/https");
 * const {onDocumentWritten} = require("firebase-functions/v2/firestore");
 *
 * See a full list of supported triggers at https://firebase.google.com/docs/functions
 */

const {setGlobalOptions} = require("firebase-functions");
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

// For cost control, you can set the maximum number of containers that can be
// running at the same time. This helps mitigate the impact of unexpected
// traffic spikes by instead downgrading performance. This limit is a
// per-function limit. You can override the limit for each function using the
// `maxInstances` option in the function's options, e.g.
// `onRequest({ maxInstances: 5 }, (req, res) => { ... })`.
// NOTE: setGlobalOptions does not apply to functions using the v1 API. V1
// functions should each use functions.runWith({ maxInstances: 10 }) instead.
// In the v1 API, each function can only serve one request per container, so
// this will be the maximum concurrent request count.
setGlobalOptions({ maxInstances: 10 });

const ADMIN_EMAIL = "admin@finease.app";

function assertAdminRequest(data) {
  if (data.requestedByEmail !== ADMIN_EMAIL) {
    throw new Error("Only the FinEase admin account can run this action.");
  }
}

function userRecordToProfile(userRecord) {
  const providerIds = userRecord.providerData.map((provider) => provider.providerId);
  return {
    authUid: userRecord.uid,
    email: userRecord.email || "",
    fullName: userRecord.displayName || userRecord.email || "FinEase user",
    photoURL: userRecord.photoURL || "",
    phoneNumber: userRecord.phoneNumber || "",
    emailVerified: userRecord.emailVerified,
    authDisabled: userRecord.disabled,
    providerIds,
    role: userRecord.email === ADMIN_EMAIL ? "admin" : "user",
    accountStatus: userRecord.disabled ? "suspended" : "active",
    authCreatedAt: userRecord.metadata.creationTime || "",
    lastLoginAt: userRecord.metadata.lastSignInTime || "",
    authSyncedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
}

exports.syncFirebaseAuthUsers = onDocumentCreated(
  "admin_user_sync_requests/{requestId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const request = snap.data();
    const db = admin.firestore();

    try {
      assertAdminRequest(request);
      await snap.ref.set({
        status: "running",
        startedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});

      let nextPageToken;
      let synced = 0;
      do {
        const result = await admin.auth().listUsers(1000, nextPageToken);
        const batch = db.batch();
        for (const userRecord of result.users) {
          const userRef = db.collection("users").doc(userRecord.uid);
          batch.set(userRef, userRecordToProfile(userRecord), {merge: true});
          synced += 1;
        }
        await batch.commit();
        nextPageToken = result.pageToken;
      } while (nextPageToken);

      await snap.ref.set({
        status: "completed",
        synced,
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
    } catch (error) {
      await snap.ref.set({
        status: "failed",
        error: error.message,
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
    }
  },
);

exports.processAdminUserAction = onDocumentCreated(
  "admin_user_actions/{actionId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const actionDoc = snap.data();
    const db = admin.firestore();
    const uid = actionDoc.uid;
    const action = actionDoc.action;
    const payload = actionDoc.payload || {};

    try {
      assertAdminRequest(actionDoc);
      if (!uid || typeof uid !== "string") {
        throw new Error("Missing Firebase Auth uid.");
      }

      await snap.ref.set({
        status: "running",
        startedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});

      if (action === "disableAuth") {
        await admin.auth().updateUser(uid, {disabled: true});
        await db.collection("users").doc(uid).set({
          authDisabled: true,
          accountStatus: "suspended",
          authActionStatus: "completed",
          authActionCompletedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, {merge: true});
      } else if (action === "enableAuth") {
        await admin.auth().updateUser(uid, {disabled: false});
        await db.collection("users").doc(uid).set({
          authDisabled: false,
          accountStatus: "active",
          authActionStatus: "completed",
          authActionCompletedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, {merge: true});
      } else if (action === "setRole") {
        const role = payload.role === "admin" ? "admin" : payload.role === "demo" ? "demo" : "user";
        await admin.auth().setCustomUserClaims(uid, {role});
        await db.collection("users").doc(uid).set({
          role,
          customClaimsSyncedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, {merge: true});
      } else if (action === "deleteAuth") {
        await admin.auth().deleteUser(uid);
        await db.collection("users").doc(uid).set({
          accountStatus: "deleted",
          authDeletedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, {merge: true});
      } else {
        throw new Error(`Unsupported admin action: ${action}`);
      }

      await snap.ref.set({
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
    } catch (error) {
      await snap.ref.set({
        status: "failed",
        error: error.message,
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
      if (uid) {
        await db.collection("users").doc(uid).set({
          authActionStatus: "failed",
          authActionError: error.message,
          authActionCompletedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, {merge: true});
      }
    }
  },
);

// ─── Overspending Push Notification ──────────────────────────────────────────
//
// Trigger: fires every time a new document appears in
//   users/{uid}/transactions/{txnId}
//
// Logic:
//   1. Skip income transactions — only expense ones can cause overspending.
//   2. Read the user's monthly summary to get the up-to-date totalExpenses
//      and monthlyIncome (the Firestore transaction that created this doc also
//      updated the summary atomically, so values are already current).
//   3. If (totalExpenses > monthlyIncome) AND the user has an FCM token saved,
//      send a high-priority push notification via Firebase Cloud Messaging.
//   4. Write a lightweight record to users/{uid}/notifications/{id} so the
//      in-app notification centre can show it even without FCM.
//
// FCM token storage:
//   The Flutter NotificationService saves the token under
//   users/{uid}.fcmToken on every sign-in and on token refresh.

exports.checkOverspendingAlert = onDocumentCreated(
  "users/{uid}/transactions/{txnId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return null;

    const txn = snap.data();
    const uid = event.params.uid;

    // Only expense transactions can push spending over income.
    if (!txn || txn.type !== "expense") return null;

    const db = admin.firestore();

    // Derive the month key (YYYY-MM) from the transaction date.
    // Firestore Timestamps expose .toDate(); plain JS Date objects are also ok.
    const txnDate =
      txn.date && typeof txn.date.toDate === "function"
        ? txn.date.toDate()
        : new Date();
    const monthKey = `${txnDate.getFullYear()}-${String(
      txnDate.getMonth() + 1
    ).padStart(2, "0")}`;

    // Fetch the monthly summary and user profile in parallel for speed.
    const [summarySnap, userSnap] = await Promise.all([
      db
        .collection("users")
        .doc(uid)
        .collection("monthly_summaries")
        .doc(monthKey)
        .get(),
      db.collection("users").doc(uid).get(),
    ]);

    if (!summarySnap.exists) return null;

    const summary = summarySnap.data();
    const totalExpenses = summary.totalExpenses ?? 0;
    const monthlyIncome = summary.monthlyIncome ?? 0;

    // No income recorded or still within budget — nothing to alert.
    if (monthlyIncome <= 0 || totalExpenses <= monthlyIncome) return null;

    const overage = totalExpenses - monthlyIncome;
    const category = txn.category ?? "Unknown";
    const formattedOverage = `PKR ${Math.round(overage).toLocaleString("en-PK")}`;

    const notificationTitle = "⚠️ Overspending Alert";
    const notificationBody =
      `Your ${category} expense pushed spending ${formattedOverage} ` +
      `over your income. Review your budget to stay on track.`;

    // ── 1. Send FCM push notification ────────────────────────────────────────
    const fcmToken = userSnap.data()?.fcmToken;
    if (fcmToken) {
      try {
        await admin.messaging().send({
          token: fcmToken,
          notification: {
            title: notificationTitle,
            body: notificationBody,
          },
          // Carry structured data so the Flutter app can deep-link.
          data: {
            type: "overspend_alert",
            uid: uid,
            category: category,
            overage: overage.toFixed(2),
            monthKey: monthKey,
          },
          android: {
            priority: "high",
            notification: {
              channelId: "overspend_alerts", // matches Flutter channel id
              sound: "default",
              priority: "max",
              defaultVibrateTimings: true,
            },
          },
          apns: {
            headers: {"apns-priority": "10"},
            payload: {
              aps: {
                sound: "default",
                badge: 1,
                "content-available": 1,
              },
            },
          },
        });
      } catch (fcmError) {
        // Log but do not throw — token may be stale; still write in-app record.
        console.error("[FCM] Send failed for uid=" + uid, fcmError.message);
      }
    } else {
      console.warn("[FCM] No token found for uid=" + uid);
    }

    // ── 2. Write an in-app notification record ────────────────────────────────
    // The app's notification centre (if present) can query this sub-collection.
    await db
      .collection("users")
      .doc(uid)
      .collection("notifications")
      .add({
        type: "overspend_alert",
        title: notificationTitle,
        body: notificationBody,
        category: category,
        overage: overage,
        monthKey: monthKey,
        read: false,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

    console.log(
      `[FinEase] Overspending alert sent for uid=${uid}. ` +
      `Expenses ${totalExpenses} > Income ${monthlyIncome}. Overage ${overage}.`
    );
    return null;
  }
);
