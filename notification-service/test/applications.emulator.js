// Run with: npm run test:emulator
const test = require('node:test');
const assert = require('node:assert');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { checkApplication } = require('../lib/applications');

assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Refusing to run without the emulator');
initializeApp({ projectId: 'demo-applications' });
const db = getFirestore();

const save = (uid, data = {}) => db.doc(`writer_applications/${uid}`).set({
    uid, fullName: `Name ${uid}`, collegeName: 'SGSITS', phone: `phone-${uid}`, upiId: `upi-${uid}`,
    device: { id: `device-${uid}` }, status: 'pending', submittedAt: 1, ...data,
}, { merge: true });
const read = async (uid) => (await db.doc(`writer_applications/${uid}`).get()).data();
const alerts = async (uid) => (await db.collection('notifications').where('payload.applicantId', '==', uid).get()).docs.map((d) => d.data());

test('a new person is clear, and admins hear about it once', async () => {
    await save('a1');
    assert.deepEqual((await Promise.all([checkApplication(db, 'a1'), checkApplication(db, 'a1')])).filter((r) => r === 'clear').length, 1);
    assert.deepEqual((await read('a1')).flags, []);
    assert.equal(await checkApplication(db, 'a1'), 'skipped');
    const [alert, ...more] = await alerts('a1');
    assert.equal(more.length, 0);
    assert.equal(alert.targetUserId, 'admin');
});

test('finds a stopped writer who comes back with the same phone, UPI or device', async () => {
    await save('b1', { status: 'suspended' });
    await save('b2', { device: { id: 'device-b1' }, upiId: 'upi-b1' });
    assert.equal(await checkApplication(db, 'b2'), 'flagged');
    assert.deepEqual((await read('b2')).flags.map((f) => [f.reason, f.applicantId, f.status]),
        [['upi', 'b1', 'suspended'], ['device', 'b1', 'suspended']]);
});

test('an edited application is checked again, and missing details never match', async () => {
    await save('c1', { device: null });
    await save('c2', { device: { id: '' } });
    await save('c3', { device: null });
    assert.equal(await checkApplication(db, 'c1'), 'clear');
    await save('c1', { phone: 'phone-c2', submittedAt: 2 });
    assert.equal(await checkApplication(db, 'c1'), 'flagged');
    assert.equal((await alerts('c1')).length, 2);
});
