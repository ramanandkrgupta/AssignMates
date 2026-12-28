// Offers an order to the best writers, round by round. The first one to accept
// gets it. All progress is in Firestore, so a restart continues the search.
const { FieldValue } = require('firebase-admin/firestore');
const { MAX_ACTIVE_ORDERS, CLOSED, writerFeatures, scoreOf, isEligible, canDo } = require('./scoring');
const { modelInputs, predict } = require('./match_model');

const MINUTE = 60 * 1000;
const ROUNDS = [
    { writers: 5, minutes: 10 },
    { writers: 10, minutes: 15 },
    { writers: Infinity, minutes: 20 },
];
// Under a day left, each round takes a third of the time.
const URGENT_MS = 24 * 60 * MINUTE;

function notification(targetUserId, title, body, requestId, type) {
    return {
        targetUserId, title, body, type, status: 'pending', isRead: false,
        createdAt: FieldValue.serverTimestamp(), payload: { requestId },
    };
}

const offersOf = (db, requestId, searchId) => db.collection('offers')
    .where('requestId', '==', requestId).where('searchId', '==', searchId);

/** Best first. [model] may be null. */
function rankCandidates(order, student, candidates, now, model) {
    return candidates.map(({ id, writer, orders, offers }) => {
        const features = writerFeatures(writer, student, orders, offers);
        const inputs = modelInputs(features, {
            payout: order.writerPayout, pageCount: order.pageCount, deadline: order.deadline, createdAt: now,
        });
        const acceptance = model ? predict(model, inputs) : features.acceptance;
        return { id, inputs, eligible: isEligible(writer, student, features) && canDo(writer, order, now), score: scoreOf({ ...features, acceptance }) };
    }).filter((c) => c.eligible).sort((a, b) => b.score - a.score || a.id.localeCompare(b.id));
}

async function loadCandidates(db, askedIds) {
    const writers = await db.collection('users').where('role', '==', 'writer').where('isAvailable', '==', true).get();
    return Promise.all(writers.docs.filter((d) => !askedIds.has(d.id)).map(async (doc) => {
        const [orders, offers] = await Promise.all([
            db.collection('requests').where('assignedWriterId', '==', doc.id).get(),
            db.collection('offers').where('writerId', '==', doc.id).get(),
        ]);
        return { id: doc.id, writer: doc.data(), orders: orders.docs.map((d) => d.data()), offers: offers.docs.map((d) => d.data()) };
    }));
}

const isSearching = (order) => order && order.matching && order.matching.state === 'searching';
const isOpenForWriters = (order) => isSearching(order) && order.status === 'verified' && !order.assignedWriterId;

/** Starts the next round when it is due, or ends the search. */
async function advanceSearch(db, requestId, { now = Date.now(), model = null } = {}) {
    const ref = db.collection('requests').doc(requestId);
    const before = (await ref.get()).data();
    if (!isSearching(before)) return 'not_searching';
    const { searchId } = before.matching;
    const round = before.matching.round || 0;

    if (isOpenForWriters(before) && (before.matching.nextRoundAt || 0) > now) return 'waiting';

    const asked = await offersOf(db, requestId, searchId).get();
    const askedIds = new Set(asked.docs.map((d) => d.data().writerId));
    let next = [];
    if (isOpenForWriters(before) && round < ROUNDS.length) {
        const student = (await db.collection('users').doc(before.studentId).get()).data() || {};
        next = rankCandidates(before, student, await loadCandidates(db, askedIds), now, model)
            .slice(0, ROUNDS[round].writers);
    }

    return db.runTransaction(async (tx) => {
        const order = (await tx.get(ref)).data();
        const offers = await tx.get(offersOf(db, requestId, searchId));
        // Someone else moved the search on while the writers were being ranked.
        if (!isSearching(order) || order.matching.searchId !== searchId || (order.matching.round || 0) !== round) return 'changed';

        const open = isOpenForWriters(order);
        const unanswered = offers.docs.filter((d) => d.data().status === 'open' && !d.data().response);
        const answering = offers.docs.some((d) => d.data().status === 'open' && d.data().response === 'accept');
        if (open && answering) return 'waiting'; // An accept is being processed.

        for (const offer of unanswered) tx.update(offer.ref, { status: open ? 'expired' : 'taken', closedAt: now });
        if (!open) {
            tx.update(ref, { 'matching.state': 'stopped' });
            return 'stopped';
        }
        if (next.length === 0) {
            tx.update(ref, { 'matching.state': 'needs_admin' });
            tx.set(db.collection('notifications').doc(`match_${requestId}_${searchId}`), notification('admin',
                'No writer found', `Order #${requestId.slice(0, 8)} needs you: ${askedIds.size} writers were asked.`,
                requestId, 'match_failed'));
            return 'needs_admin';
        }

        const minutes = ROUNDS[round].minutes / (order.deadline - now < URGENT_MS ? 3 : 1);
        const expiresAt = now + minutes * MINUTE;
        for (const { id, inputs, score } of next) {
            // Only what a writer needs to decide. Nothing about the student.
            tx.set(db.collection('offers').doc(`${requestId}_${searchId}_${id}`), {
                requestId, searchId, writerId: id, status: 'open', response: null, round: round + 1,
                score, inputs, usedModel: Boolean(model), createdAt: now, expiresAt,
                pageCount: order.pageCount, pageType: order.pageType, deadline: order.deadline,
                deliveryArea: order.deliveryArea || null, payout: order.writerPayout,
                instructions: String(order.instructions || '').slice(0, 300),
            });
            tx.set(db.collection('notifications').doc(`offer_${requestId}_${searchId}_${id}`), notification(id,
                `New order: you earn ₹${Math.round(order.writerPayout)}`,
                `${order.pageCount} pages. Accept within ${Math.round(minutes)} minutes.`, requestId, 'order_offer'));
        }
        tx.update(ref, {
            'matching.round': round + 1,
            'matching.asked': askedIds.size + next.length,
            'matching.nextRoundAt': expiresAt,
        });
        return 'offered';
    });
}

/** Handles a writer's answer. Two writers can never both get the order. */
async function processResponse(db, offerId, { now = Date.now() } = {}) {
    const offerRef = db.collection('offers').doc(offerId);
    return db.runTransaction(async (tx) => {
        const offer = (await tx.get(offerRef)).data();
        if (!offer || offer.status !== 'open' || !offer.response) return 'skipped';
        const { requestId, searchId, writerId } = offer;
        const ref = db.collection('requests').doc(requestId);
        const order = (await tx.get(ref)).data();
        const others = (await tx.get(offersOf(db, requestId, searchId))).docs
            .filter((d) => d.id !== offerId && d.data().status === 'open');
        const isCurrent = isOpenForWriters(order) && order.matching.searchId === searchId;

        if (offer.response !== 'accept') {
            tx.update(offerRef, { status: 'declined', closedAt: now });
            // Everyone has said no: do not wait for the round to end.
            if (isCurrent && others.length === 0) tx.update(ref, { 'matching.nextRoundAt': 0 });
            return 'declined';
        }

        const writer = (await tx.get(db.collection('users').doc(writerId))).data() || {};
        const writerOrders = await tx.get(db.collection('requests').where('assignedWriterId', '==', writerId));
        const active = writerOrders.docs.filter((d) => !CLOSED.includes(d.data().status)).length;
        const refuse = (status, body) => {
            tx.update(offerRef, { status, closedAt: now });
            tx.set(db.collection('notifications').doc(`answer_${offerId}`),
                notification(writerId, 'Order not assigned', body, requestId, 'offer_closed'));
            return status;
        };
        if (!isCurrent) return refuse('taken', 'Another writer accepted this order first, or it was cancelled.');
        if (writer.role !== 'writer' || active >= MAX_ACTIVE_ORDERS) {
            if (others.length === 0) tx.update(ref, { 'matching.nextRoundAt': 0 });
            return refuse('over_limit', `You already have ${active} active orders. Finish one to take more.`);
        }

        const price = Math.round(order.budget);
        tx.update(offerRef, { status: 'accepted', closedAt: now });
        for (const other of others) {
            // Keep an unprocessed accept open, so that writer is told it was taken.
            if (!other.data().response) tx.update(other.ref, { status: 'taken', closedAt: now });
        }
        tx.update(ref, {
            status: 'assigned',
            assignedWriterId: writerId,
            finalAmount: order.budget,
            'matching.state': 'found',
            timeline: FieldValue.arrayUnion({
                status: 'assigned', title: 'Writer Assigned', timestamp: now, isCompleted: true,
                description: `A writer accepted your order. Final price: ₹${price}. Please pay to start the work.`,
                roleMessages: {
                    admin: 'A writer accepted. Waiting for payment.',
                    writer: 'The order is yours. Please do not start until we tell you that the student has paid.',
                },
                notificationsSent: { student: false, admin: false, writer: false },
            }),
        });
        return 'accepted';
    });
}

module.exports = { ROUNDS, rankCandidates, advanceSearch, processResponse };
