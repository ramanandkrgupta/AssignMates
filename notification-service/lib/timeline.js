// Turns new order timeline steps into notifications.
const { FieldValue } = require('firebase-admin/firestore');

const TITLES = { admin: 'New Request Update', student: 'Order Update', writer: 'Assignment Update' };

/** Each role can have its own wording, so a writer never sees the student's price. */
function messageFor(step, role) {
    return (step.roleMessages && step.roleMessages[role]) || step.description;
}

function hasUnsentStep(order) {
    return (order.timeline || []).some((step) => Object.entries(step.notificationsSent || {})
        .some(([role, sent]) => sent === false && targetFor(order, role)));
}

function targetFor(order, role) {
    return { admin: 'admin', student: order.studentId, writer: order.assignedWriterId }[role];
}

/** Runs in a transaction so a step added at the same moment is not overwritten. */
async function processTimeline(db, requestId) {
    const ref = db.collection('requests').doc(requestId);
    return db.runTransaction(async (tx) => {
        const order = (await tx.get(ref)).data();
        if (!order || !hasUnsentStep(order)) return 0;
        let count = 0;
        const timeline = order.timeline.map((step) => {
            const sent = { ...(step.notificationsSent || {}) };
            for (const role of Object.keys(TITLES)) {
                const target = targetFor(order, role);
                if (sent[role] !== false || !target) continue;
                const text = messageFor(step, role);
                tx.set(db.collection('notifications').doc(), {
                    targetUserId: target,
                    title: `${TITLES[role]}: ${step.title}`,
                    body: role === 'admin' ? `Request #${requestId}: ${text}` : text,
                    status: 'pending',
                    createdAt: FieldValue.serverTimestamp(),
                    type: 'request_update',
                    payload: { requestId },
                    isRead: false,
                });
                sent[role] = true;
                count += 1;
            }
            return { ...step, notificationsSent: sent };
        });
        tx.update(ref, { timeline });
        return count;
    });
}

module.exports = { processTimeline, hasUnsentStep, messageFor };
