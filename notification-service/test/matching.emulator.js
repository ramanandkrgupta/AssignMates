// Run with: npm run test:emulator
const test = require('node:test');
const assert = require('node:assert');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { advanceSearch, processResponse } = require('../lib/matching');
const { trainFromOffers } = require('../lib/match_model');

assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Refusing to run without the emulator');
initializeApp({ projectId: 'demo-matching' });
const db = getFirestore();

const MINUTE = 60 * 1000;
const now = Date.now();
let n = 0;

/** A new city for each test, so the tests cannot share writers. */
async function setUp({ writers = 7, order = {} } = {}) {
    n += 1;
    const city = `city${n}`;
    const id = `order-000${n}`;
    const names = Array.from({ length: writers }, (_, i) => `${city}-w${i}`);
    await db.doc(`users/${city}-student`).set({ role: 'student', displayName: 'Secret Student', phoneNumber: '9876543210', city });
    for (const [i, name] of names.entries()) {
        await db.doc(`users/${name}`).set({ role: 'writer', isAvailable: true, city, handwriting: { score: 5 - i * 0.2 } });
    }
    await db.doc(`requests/${id}`).set({
        studentId: `${city}-student`, assignedWriterId: null, status: 'verified', budget: 300, writerPayout: 200,
        pageCount: 10, pageType: 'A4', deadline: now + 72 * 60 * MINUTE, deliveryArea: city, instructions: 'Neat',
        timeline: [], matching: { searchId: 's1', state: 'searching', round: 0, asked: 0, nextRoundAt: 0 }, ...order,
    });
    return {
        id, names,
        order: async () => (await db.doc(`requests/${id}`).get()).data(),
        offer: async (w) => (await db.doc(`offers/${id}_s1_${w}`).get()).data(),
        offers: async (status) => (await db.collection('offers').where('requestId', '==', id).get()).docs
            .map((d) => d.data()).filter((o) => !status || o.status === status),
        answer: (w, response) => db.doc(`offers/${id}_s1_${w}`).update({ response }),
        process: (w) => processResponse(db, `${id}_s1_${w}`),
        advance: (at = now) => advanceSearch(db, id, { now: at }),
    };
}

test('asks the best five first, then the rest, then an admin', async () => {
    const s = await setUp();
    assert.equal(await s.advance(), 'offered');
    assert.deepEqual((await s.offers()).map((o) => o.writerId).sort(), s.names.slice(0, 5));
    assert.equal(await s.advance(now + 9 * MINUTE), 'waiting');
    assert.equal(await s.advance(now + 10 * MINUTE), 'offered');
    assert.deepEqual((await s.offers('open')).map((o) => o.writerId).sort(), s.names.slice(5));
    assert.equal((await s.offers('expired')).length, 5);
    assert.equal(await s.advance(now + 60 * MINUTE), 'needs_admin');
    const { matching } = await s.order();
    assert.deepEqual([matching.state, matching.asked], ['needs_admin', 7]);
    assert.equal((await s.offers('open')).length, 0);
    assert.equal((await db.doc(`notifications/match_${s.id}_s1`).get()).data().targetUserId, 'admin');
});

test('offers and notifications say nothing about the student', async () => {
    const s = await setUp({ writers: 1 });
    await s.advance();
    const [offer] = await s.offers();
    const push = (await db.doc(`notifications/offer_${s.id}_s1_${s.names[0]}`).get()).data();
    const text = JSON.stringify([offer, push]);
    for (const secret of ['Secret Student', '9876543210', '-student']) assert.ok(!text.includes(secret), secret);
    // The student's price is 300. Compare whole values: a timestamp can contain "300".
    assert.ok(!Object.values(offer).includes(300));
    assert.ok(!`${push.title} ${push.body}`.includes('300'));
    assert.deepEqual(Object.keys(offer).sort(), ['createdAt', 'deadline', 'deliveryArea', 'expiresAt', 'inputs', 'instructions',
        'pageCount', 'pageType', 'payout', 'requestId', 'response', 'round', 'score', 'searchId', 'status', 'usedModel', 'writerId']);
});

test('two writers accept at the same moment: exactly one gets the order', async () => {
    const s = await setUp();
    await s.advance();
    const [a, b] = s.names;
    await Promise.all([s.answer(a, 'accept'), s.answer(b, 'accept')]);
    const results = await Promise.all([s.process(a), s.process(b)]);
    assert.deepEqual(results.sort(), ['accepted', 'taken']);
    const order = await s.order();
    assert.equal(order.status, 'assigned');
    assert.equal((await s.offer(order.assignedWriterId)).status, 'accepted');
    assert.equal((await s.offers('accepted')).length, 1);
    assert.equal((await s.offers('open')).length, 0);
    assert.equal(order.timeline.length, 1);
    assert.ok(!order.timeline[0].roleMessages.writer.includes('300'));
    assert.equal(await s.process(a), 'skipped');
});

test('starts the next round at once when everyone declines', async () => {
    const s = await setUp();
    await s.advance();
    for (const w of s.names.slice(0, 5)) {
        await s.answer(w, 'decline');
        assert.equal(await s.process(w), 'declined');
    }
    assert.equal(await s.advance(now + MINUTE), 'offered');
    assert.equal((await s.order()).matching.round, 2);
});

test('an accept waiting to be processed is not expired', async () => {
    const s = await setUp();
    await s.advance();
    await s.answer(s.names[0], 'accept');
    assert.equal(await s.advance(now + 11 * MINUTE), 'waiting');
    assert.equal(await s.process(s.names[0]), 'accepted');
    assert.equal(await s.advance(now + 12 * MINUTE), 'not_searching');
});

test('cancelling or assigning by hand withdraws the offers', async () => {
    for (const change of [{ status: 'cancelled' }, { status: 'assigned', assignedWriterId: 'someone' }]) {
        const s = await setUp({ writers: 3 });
        await s.advance();
        await db.doc(`requests/${s.id}`).update(change);
        await s.answer(s.names[0], 'accept');
        assert.equal(await s.process(s.names[0]), 'taken');
        assert.equal(await s.advance(), 'stopped');
        assert.equal((await s.offers('open')).length, 0);
        const { status, assignedWriterId = null } = await s.order();
        assert.deepEqual([status, assignedWriterId], [change.status, change.assignedWriterId || null]);
    }
});

test('a writer cannot go over the limit by accepting several offers', async () => {
    const s = await setUp({ writers: 1 });
    await s.advance();
    for (let i = 0; i < 3; i += 1) await db.collection('requests').add({ assignedWriterId: s.names[0], status: 'in_progress', timeline: [] });
    await s.answer(s.names[0], 'accept');
    assert.equal(await s.process(s.names[0]), 'over_limit');
    assert.equal((await s.order()).status, 'verified');
    assert.equal(await s.advance(now + MINUTE), 'needs_admin');
});

test('rounds are shorter for urgent orders, and two checks at once send one round', async () => {
    const s = await setUp({ order: { deadline: now + 5 * 60 * MINUTE } });
    const results = await Promise.all([s.advance(), s.advance()]);
    assert.ok(results.includes('offered'));
    assert.equal((await s.offers()).length, 5);
    assert.ok((await s.order()).matching.nextRoundAt < now + 4 * MINUTE);
});

test('saves why the model is off', async () => {
    await trainFromOffers(db);
    assert.equal((await db.doc('match_models/current').get()).data().reason, 'not_enough_answers');
});
