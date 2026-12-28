const admin = require('firebase-admin');
const express = require('express');
const { checkApplication, needsCheck } = require('./lib/applications');
const { processOutboxMessage } = require('./lib/chat');
const { advanceSearch, processResponse } = require('./lib/matching');
const { trainFromOffers } = require('./lib/match_model');
const { createProfileSync } = require('./lib/profiles');
const { hasUnsentStep, processTimeline } = require('./lib/timeline');

// Initialize Express (required for Render/Fly health checks and port binding)
const app = express();
const PORT = process.env.PORT || 3000;

app.get('/', (req, res) => {
    res.send('Notification Bridge is Running 🚀');
});

// Initialize Firebase Admin
// Checks for Environment Variable first (Production), then local key (Development)
if (process.env.FIREBASE_SERVICE_ACCOUNT) {
    const serviceAccount = JSON.parse(Buffer.from(process.env.FIREBASE_SERVICE_ACCOUNT, 'base64').toString('ascii'));
    admin.initializeApp({
        credential: admin.credential.cert(serviceAccount)
    });
    console.log("Firebase Initialized with ENV variable");
} else {
    try {
        const serviceAccount = require('./assignmates-app-firebase-adminsdk-fbsvc-6ec1bc98a3.json');
        admin.initializeApp({
            credential: admin.credential.cert(serviceAccount)
        });
        console.log("Firebase Initialized with local file");
    } catch (e) {
        console.error("FATAL: No Firebase Service Account found. Set FIREBASE_SERVICE_ACCOUNT env var or add service-account.json");
        process.exit(1);
    }
}

const db = admin.firestore();

// --- Notification Listener ---
console.log("Starting Firestore Listener...");

// Listen to 'notifications' collection
// We assume documents have { targetUserId, title, body, status }
// We only process if status is NOT 'sent'
const unsubscribe = db.collection('notifications')
    .where('status', '!=', 'sent')
    .onSnapshot(async (snapshot) => {
        if (snapshot.empty) {
            return;
        }

        // Process each change
        for (const change of snapshot.docChanges()) {
            if (change.type === 'added' || change.type === 'modified') {
                const doc = change.doc;
                const data = doc.data();

                // Double check status to be safe
                if (data.status === 'sent') continue;

                const notificationId = doc.id;
                console.log(`Processing notification: ${notificationId} for user: ${data.targetUserId}`);

                await sendPushNotification(notificationId, data);
            }
        }
    }, (error) => {
        console.error("Firestore Listener Error:", error);
    });


// --- Request Listener (order timeline -> notifications) ---
db.collection('requests').onSnapshot((snapshot) => {
    for (const change of snapshot.docChanges()) {
        if (change.type === 'removed') continue;
        const { matching } = change.doc.data();
        if (matching && matching.state === 'searching') searchForWriter(change.doc.id);
        if (!hasUnsentStep(change.doc.data())) continue;
        processTimeline(db, change.doc.id)
            .catch((error) => console.error(`[Timeline] ${change.doc.id}:`, error));
    }
}, (error) => {
    console.error("Firestore Requests Listener Error:", error);
});

// --- Chat: check each message before the other person can read it ---
db.collection('chat_outbox').where('status', '==', 'pending').onSnapshot((snapshot) => {
    for (const change of snapshot.docChanges()) {
        if (change.type !== 'added') continue;
        // Never log message text.
        processOutboxMessage(db, change.doc.id)
            .then((result) => console.log(`[Chat] ${change.doc.id}: ${result}`))
            .catch((error) => console.error(`[Chat] ${change.doc.id}:`, error));
    }
}, (error) => {
    console.error("Firestore Chat Listener Error:", error);
});

// --- Writer applications: look for duplicate accounts, then tell the admins ---
db.collection('writer_applications').where('status', '==', 'pending').onSnapshot((snapshot) => {
    for (const change of snapshot.docChanges()) {
        if (change.type === 'removed' || !needsCheck(change.doc.data())) continue;
        checkApplication(db, change.doc.id)
            .then((result) => console.log(`[Application] ${change.doc.id}: ${result}`))
            .catch((error) => console.error(`[Application] ${change.doc.id}:`, error));
    }
}, (error) => {
    console.error("Firestore Applications Listener Error:", error);
});

// --- Public writer profiles, without personal details ---
const syncProfiles = createProfileSync(db);
db.collection('users').where('role', '==', 'writer').onSnapshot((snapshot) => {
    syncProfiles(snapshot).catch((error) => console.error('[Profiles]', error));
}, (error) => {
    console.error("Firestore Writers Listener Error:", error);
});

// --- Writer matching: offers, answers and time limits ---
let matchModel = null;

function searchForWriter(requestId) {
    return advanceSearch(db, requestId, { model: matchModel })
        .then((result) => { if (result !== 'waiting') console.log(`[Matching] ${requestId}: ${result}`); })
        .catch((error) => console.error(`[Matching] ${requestId}:`, error));
}

function handleAnswer(offerId) {
    return processResponse(db, offerId)
        .then((result) => console.log(`[Offer] ${offerId}: ${result}`))
        .catch((error) => console.error(`[Offer] ${offerId}:`, error));
}

const openOffers = db.collection('offers').where('status', '==', 'open');
openOffers.onSnapshot((snapshot) => {
    for (const change of snapshot.docChanges()) {
        if (change.type !== 'removed' && change.doc.data().response) handleAnswer(change.doc.id);
    }
}, (error) => {
    console.error("Firestore Offers Listener Error:", error);
});

// Every 30 seconds: finish rounds that ran out of time, and retry any answer
// that failed. Every 5 minutes: tell the admin screen that this service is alive.
let checking = false;
let lastSeenAt = 0;
setInterval(async () => {
    if (checking) return;
    checking = true;
    try {
        const answered = (await openOffers.get()).docs.filter((d) => d.data().response);
        for (const offer of answered) await handleAnswer(offer.id);
        const searching = await db.collection('requests').where('matching.state', '==', 'searching').get();
        for (const order of searching.docs) await searchForWriter(order.id);
        if (Date.now() - lastSeenAt > 5 * 60 * 1000) {
            lastSeenAt = Date.now();
            await db.collection('settings').doc('service_status').set({ aliveAt: lastSeenAt });
        }
    } catch (error) {
        console.error('[Check]', error);
    } finally {
        checking = false;
    }
}, 30 * 1000);

async function refreshModel() {
    try {
        const result = await trainFromOffers(db);
        matchModel = result.active ? result.model : null;
        console.log(`[Model] ${result.examples} answers, ${result.active ? 'in use' : `not in use: ${result.reason}`}`);
    } catch (error) {
        console.error('[Model]', error);
    }
}
refreshModel();
setInterval(refreshModel, 24 * 60 * 60 * 1000);

// Core Logic (adapted from original Cloud Function)
async function sendPushNotification(docId, data) {
    const targetUserId = data.targetUserId;
    const title = data.title;
    const body = data.body;
    let tokens = [];

    // NOTIFICATION STRATEGY:
    // 1. Admin: Send to ALL users with role='admin'
    // 2. Individual (Student/Writer): Send to specific fcmToken stored in user profile
    //
    // EVENTS HANDLED (Triggered by Frontend creating 'notifications' doc):
    // - New Order Request -> Notify Admin
    // - Writer Assigned -> Notify Student & Writer
    // - Status Change (e.g. 'Writing started') -> Notify Student
    // - Payment Required -> Notify Student
    // - Payment Received -> Notify Admin

    try {
        if (targetUserId === 'admin') {
            // Case 1: Notify All Admins (e.g. New Order Received, Payment Received)
            console.log(`[Notification] Broadcasting to ADMINS: ${title}`);
            const adminsSnapshot = await db.collection('users')
                .where('role', '==', 'admin')
                .get();

            adminsSnapshot.forEach(doc => {
                const userData = doc.data();
                if (userData.fcmToken) {
                    tokens.push(userData.fcmToken);
                }
            });
        } else {
            // Case 2: Notify Specific User (Student or Writer)
            // e.g. "Writer Assigned", "Order Completed", "Please Pay"
            console.log(`[Notification] Sending to USER ${targetUserId}: ${title}`);
            const userDoc = await db.collection('users')
                .doc(targetUserId)
                .get();

            if (userDoc.exists && userDoc.data().fcmToken) {
                tokens.push(userDoc.data().fcmToken);
            }
        }

        if (tokens.length === 0) {
            console.log(`[Notification] No tokens found for user ${targetUserId}. Marking as failed/skipped.`);
            // Mark as 'sent' with note to stop retry loop
            await db.collection('notifications').doc(docId).update({
                status: 'sent',
                sentAt: admin.firestore.FieldValue.serverTimestamp(),
                note: 'No tokens found (User has not logged in or granted permission)'
            });
            return;
        }

        // Construct FCM message
        // This structure works for both Android and iOS via Flutter Local Notifications
        const message = {
            notification: {
                title: title || 'Update from AssignMates',
                body: body || 'You have a new update regarding your assignment.',
            },
            data: {
                click_action: 'FLUTTER_NOTIFICATION_CLICK',
                notificationId: docId,
                targetUserId: targetUserId,
                type: data.type || 'general', // e.g. 'order_update', 'payment'
                ...data.payload // specific IDs like requestId
            },
            android: {
                notification: {
                    channelId: 'order_updates_channel', // Must match Flutter channel ID
                    priority: 'high',
                    defaultSound: true,
                    visibility: 'public',
                }
            },
            tokens: tokens, // Multicast processing
        };

        // Send via FCM
        const response = await admin.messaging().sendEachForMulticast(message);
        console.log(`[Notification] Success: ${response.successCount}, Failed: ${response.failureCount} for ID: ${docId}`);

        // Mark as SENT
        await db.collection('notifications').doc(docId).update({
            status: 'sent',
            sentAt: admin.firestore.FieldValue.serverTimestamp(),
            successCount: response.successCount,
            failureCount: response.failureCount
        });

    } catch (error) {
        console.error(`[Notification] FATAL ERROR for ${docId}:`, error);
        // Error handling: We leave status as != 'sent' so it might retry, 
        // OR we can mark as 'error' if we want to stop loops.
        // For now, logged error is enough.
    }
}

// Start Server
app.listen(PORT, () => {
    console.log(`Server listening on port ${PORT}`);
});
