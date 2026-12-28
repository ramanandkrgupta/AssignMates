// Chat moderation. The app writes to `chat_outbox`; only this service can write
// to `requests/{id}/messages`, which is what the other person reads.
const { FieldValue } = require('firebase-admin/firestore');
const { findContactInfo, hasSplitPhone } = require('./contact_filter');

const MAX_LENGTH = 1000;
const SPLIT_WINDOW_MS = 10 * 60 * 1000;
const STRIKES_BEFORE_ALERT = 3;
const CLOSED = ['completed', 'cancelled'];

function pendingNotification(targetUserId, title, body, requestId) {
    return {
        targetUserId, title, body, status: 'pending', type: 'chat_message',
        createdAt: FieldValue.serverTimestamp(), payload: { requestId }, isRead: false,
    };
}

async function processOutboxMessage(db, outboxId) {
    const outboxRef = db.collection('chat_outbox').doc(outboxId);

    return db.runTransaction(async (tx) => {
        const outbox = await tx.get(outboxRef);
        if (!outbox.exists || outbox.data().status !== 'pending') return 'skipped';
        const { requestId, senderId } = outbox.data();
        const text = String(outbox.data().text || '').trim();

        const requestRef = db.collection('requests').doc(requestId);
        const request = await tx.get(requestRef);
        const order = request.data() || {};
        const sender = await tx.get(db.collection('users').doc(senderId));

        // The role comes from the order, never from the app.
        let role = null;
        if (senderId === order.studentId) role = 'student';
        else if (senderId === order.assignedWriterId) role = 'writer';
        else if (sender.exists && sender.data().role === 'admin') role = 'admin';

        const recent = await tx.get(
            requestRef.collection('messages').orderBy('createdAt', 'desc').limit(20));
        const since = Date.now() - SPLIT_WINDOW_MS;
        const previousTexts = recent.docs.map((d) => d.data())
            .filter((m) => m.senderId === senderId && m.createdAt && m.createdAt.toMillis() >= since)
            .map((m) => m.text).reverse();

        const safetyRef = db.collection('chat_safety').doc(senderId);
        const safety = await tx.get(safetyRef);

        const reject = (reason) => {
            tx.update(outboxRef, { status: 'blocked', reason });
            return 'blocked';
        };
        if (!request.exists || role === null) return reject('not_participant');
        if (role !== 'admin' && CLOSED.includes(order.status)) return reject('order_closed');
        if (!text || text.length > MAX_LENGTH) return reject('invalid');

        if (role !== 'admin') {
            const kinds = findContactInfo(text);
            if (hasSplitPhone(previousTexts, text)) kinds.push('split_phone');
            if (kinds.length > 0) {
                const strikes = ((safety.data() || {}).strikes || 0) + 1;
                tx.set(safetyRef, {
                    strikes, role, lastRequestId: requestId, lastAt: FieldValue.serverTimestamp(),
                }, { merge: true });
                tx.set(db.collection('contact_flags').doc(outboxId), {
                    requestId, senderId, senderRole: role, kinds, text, at: FieldValue.serverTimestamp(),
                });
                if (strikes % STRIKES_BEFORE_ALERT === 0) {
                    tx.set(db.collection('notifications').doc(`flag_${outboxId}`), pendingNotification(
                        'admin', 'Contact sharing attempt',
                        `The ${role} on order #${requestId.slice(0, 8)} has tried to share contact details ${strikes} times.`,
                        requestId));
                }
                return reject('contact_info');
            }
        }

        tx.set(requestRef.collection('messages').doc(outboxId), {
            senderId, senderRole: role, text, createdAt: FieldValue.serverTimestamp(),
        });
        tx.delete(outboxRef);

        const targets = [];
        if (role !== 'student') targets.push(order.studentId);
        if (role !== 'writer' && order.assignedWriterId) targets.push(order.assignedWriterId);
        if (role === 'student' && !order.assignedWriterId) targets.push('admin');
        const from = { student: 'the student', writer: 'your writer', admin: 'AssignMates support' }[role];
        for (const target of targets) {
            tx.set(db.collection('notifications').doc(`chat_${outboxId}_${target}`), pendingNotification(
                target, `New message from ${from}`, text.slice(0, 80), requestId));
        }
        return 'delivered';
    });
}

module.exports = { processOutboxMessage };
