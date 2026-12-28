// Run with: npm run test:emulator
const test = require('node:test');
const assert = require('node:assert');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { processOutboxMessage } = require('../lib/chat');
const { createProfileSync, syncWriterProfiles, toPublicProfile } = require('../lib/profiles');
const { processTimeline } = require('../lib/timeline');

assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Refusing to run without the emulator');
initializeApp({ projectId: 'demo-service' });
const db = getFirestore();

let n = 0;
async function order(data = {}) {
    const id = `order${++n}`;
    await db.doc(`requests/${id}`).set({
        studentId: `student${n}`, assignedWriterId: `writer${n}`, status: 'in_progress', timeline: [], ...data,
    });
    return { id, student: `student${n}`, writer: `writer${n}` };
}
async function send(requestId, senderId, text) {
    const ref = await db.collection('chat_outbox').add({ requestId, senderId, text, status: 'pending', createdAt: new Date() });
    const result = await processOutboxMessage(db, ref.id);
    return { result, ref };
}
const messages = async (id) => (await db.collection(`requests/${id}/messages`).get()).docs.map((d) => d.data());
const notifications = async (id) => (await db.collection('notifications').get()).docs.map((d) => d.data())
    .filter((d) => d.payload && d.payload.requestId === id);

test('delivers a clean message and notifies only the other person', async () => {
    const o = await order();
    const { result, ref } = await send(o.id, o.student, 'Please use blue pen');
    assert.equal(result, 'delivered');
    assert.equal((await ref.get()).exists, false);
    assert.deepEqual((await messages(o.id)).map((m) => [m.senderRole, m.text]), [['student', 'Please use blue pen']]);
    assert.deepEqual((await notifications(o.id)).map((x) => x.targetUserId), [o.writer]);
    assert.equal(await processOutboxMessage(db, ref.id), 'skipped');
});

test('blocks contact details, flags them, and alerts an admin on the third try', async () => {
    const o = await order();
    for (const text of ['9876543210', 'ravi@gmail.com', 'message me on whatsapp']) {
        const { result, ref } = await send(o.id, o.writer, text);
        assert.equal(result, 'blocked');
        assert.equal((await ref.get()).data().reason, 'contact_info');
    }
    assert.equal((await messages(o.id)).length, 0);
    assert.equal((await db.doc(`chat_safety/${o.writer}`).get()).data().strikes, 3);
    assert.deepEqual((await notifications(o.id)).map((x) => x.targetUserId), ['admin']);
});

test('blocks a number split over two messages', async () => {
    const o = await order();
    assert.equal((await send(o.id, o.writer, '98765')).result, 'delivered');
    assert.equal((await send(o.id, o.writer, '43210')).result, 'blocked');
});

test('blocks outsiders, replaced writers and closed orders', async () => {
    const o = await order();
    assert.equal((await send(o.id, 'stranger', 'hello')).result, 'blocked');
    await db.doc(`requests/${o.id}`).update({ assignedWriterId: 'newWriter' });
    assert.equal((await send(o.id, o.writer, 'hello')).result, 'blocked');
    await db.doc(`requests/${o.id}`).update({ status: 'completed' });
    assert.equal((await send(o.id, o.student, 'hello')).result, 'blocked');
    await db.doc('users/admin1').set({ role: 'admin' });
    assert.equal((await send(o.id, 'admin1', 'Call us on 9876543210')).result, 'delivered');
});

test('messages an admin when no writer is assigned yet', async () => {
    const o = await order({ assignedWriterId: null, status: 'created' });
    await send(o.id, o.student, 'How long will it take?');
    assert.deepEqual((await notifications(o.id)).map((x) => x.targetUserId), ['admin']);
});

test('public profile has no personal details and only approved samples', async () => {
    const profile = toPublicProfile('w1', {
        role: 'writer', displayName: 'Ravi Sharma', email: 'r@x.in', phoneNumber: '9876543210', location: 'Hostel 4',
        fcmToken: 't', photoURL: 'p', collegeId: 'SGSITS', city: 'Indore', isAvailable: true,
        sampleWorkUrls: ['a', 'b'], approvedSampleUrls: ['b', 'deleted'], handwriting: { grade: 'A', score: 4.5, note: 'private' },
    });
    assert.deepEqual(Object.keys(profile).sort(),
        ['city', 'code', 'handwritingGrade', 'handwritingScore', 'isAvailable', 'sampleWorkUrls']);
    assert.deepEqual(profile.sampleWorkUrls, ['b']);
    assert.match(profile.code, /^W-[0-9A-F]{6}$/);
});

test('profile sync adds writers and removes former writers', async () => {
    await db.doc('writer_profiles/former').set({ code: 'x' });
    await db.doc('users/w9').set({ role: 'writer', displayName: 'Name' });
    await syncWriterProfiles(db, await db.collection('users').where('role', '==', 'writer').get(), true);
    assert.equal((await db.doc('writer_profiles/former').get()).exists, false);
    assert.equal((await db.doc('writer_profiles/w9').get()).exists, true);
});

test('timeline: each role gets its own wording, once, even when run twice at once', async () => {
    const o = await order({ timeline: [{
        status: 'in_progress', title: 'Payment Received', description: 'We received ₹500',
        roleMessages: { writer: 'You can start now.' },
        notificationsSent: { student: false, admin: false, writer: false },
    }] });
    await Promise.all([processTimeline(db, o.id), processTimeline(db, o.id)]);
    const sent = await notifications(o.id);
    assert.equal(sent.length, 3);
    assert.equal(sent.find((x) => x.targetUserId === o.writer).body, 'You can start now.');
    assert.equal(sent.find((x) => x.targetUserId === o.student).body, 'We received ₹500');
});

test('email clean-up changes only the emails, and only with --apply', async () => {
    const { removeEmails } = require('../scripts/remove-payment-emails');
    const o = await order({ payments: [{ amount: 50, metadata: { userEmail: 'a@b.in', paymentType: 'half' } }] });
    assert.equal(await removeEmails(db, false), 1);
    assert.equal((await db.doc(`requests/${o.id}`).get()).data().payments[0].metadata.userEmail, 'a@b.in');
    assert.equal(await removeEmails(db, true), 1);
    assert.deepEqual((await db.doc(`requests/${o.id}`).get()).data().payments,
        [{ amount: 50, metadata: { paymentType: 'half' } }]);
    assert.equal(await removeEmails(db, true), 0);
});

test('a writer added while the service starts keeps their profile', async () => {
    const doc = { id: 'joined-at-start', data: () => ({ role: 'writer' }) };
    const empty = { docs: [], docChanges: () => [] };
    const added = { docs: [doc], docChanges: () => [{ type: 'added', doc }] };
    // Slow clean-up: the list of profiles is read after the new one is saved.
    const slow = {
        collection: (name) => {
            const real = db.collection(name);
            return { doc: (id) => real.doc(id), get: async () => { await new Promise((r) => setTimeout(r, 200)); return real.get(); } };
        },
    };
    const sync = createProfileSync(slow);
    await Promise.all([sync(empty), sync(added)]);
    assert.equal((await db.doc('writer_profiles/joined-at-start').get()).exists, true);
});
