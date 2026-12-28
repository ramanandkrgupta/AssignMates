// Run with: npm run test:emulator
const test = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const { initializeTestEnvironment, assertFails, assertSucceeds } = require('@firebase/rules-unit-testing');
const {
    doc, getDoc, getDocs, setDoc, addDoc, updateDoc, collection, query, where, orderBy, arrayUnion, increment,
} = require('firebase/firestore');

let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const step = { status: 'x', title: 't' };
const base = {
    studentId: 'stu', assignedWriterId: 'wri', status: 'assigned', budget: 100, paidAmount: 0,
    payments: [], timeline: [step], createdAt: 1,
};
const setOrder = (data = {}) => env.withSecurityRulesDisabled((c) =>
    setDoc(doc(c.firestore(), 'requests/o1'), { ...base, ...data }));

test.before(async () => {
    env = await initializeTestEnvironment({
        projectId: 'demo-rules',
        firestore: { rules: fs.readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8') },
    });
    await env.withSecurityRulesDisabled(async (c) => {
        const db = c.firestore();
        await setDoc(doc(db, 'users/stu'), { role: 'student', phoneNumber: '1' });
        await setDoc(doc(db, 'users/wri'), { role: 'writer', phoneNumber: '2' });
        await setDoc(doc(db, 'users/adm'), { role: 'admin' });
        await setDoc(doc(db, 'writer_profiles/wri'), { code: 'W-1' });
        await setDoc(doc(db, 'requests/o1/messages/m1'), { text: 'hi', createdAt: 1 });
        await setDoc(doc(db, 'chat_outbox/x1'), { requestId: 'o1', senderId: 'wri', status: 'blocked', text: '98' });
        await setDoc(doc(db, 'notifications/n1'), { targetUserId: 'stu', isRead: false });
        await setDoc(doc(db, 'notifications/n2'), { targetUserId: 'admin', isRead: false });
    });
    await setOrder();
});
test.after(() => env.cleanup());

test('personal details are private in both directions', async () => {
    await assertFails(getDoc(doc(as('stu'), 'users/wri')));
    await assertFails(getDoc(doc(as('wri'), 'users/stu')));
    await assertFails(getDocs(query(collection(as('stu'), 'users'), where('role', '==', 'writer'))));
    await assertSucceeds(getDoc(doc(as('stu'), 'users/stu')));
    await assertSucceeds(getDocs(collection(as('adm'), 'users')));
    await assertSucceeds(getDocs(collection(as('stu'), 'writer_profiles')));
    await assertFails(setDoc(doc(as('wri'), 'writer_profiles/wri'), { code: 'call 98' }));
});

test('users cannot promote or approve themselves', async () => {
    await assertFails(updateDoc(doc(as('stu'), 'users/stu'), { role: 'admin' }));
    await assertFails(updateDoc(doc(as('wri'), 'users/wri'), { approvedSampleUrls: ['a'] }));
    await assertFails(updateDoc(doc(as('wri'), 'users/wri'), { handwriting: { grade: 'A' } }));
    await assertSucceeds(updateDoc(doc(as('wri'), 'users/wri'), { sampleWorkUrls: ['a'], isAvailable: false }));
    await assertFails(setDoc(doc(as('new'), 'users/new'), { role: 'writer' }));
    await assertSucceeds(setDoc(doc(as('new'), 'users/new'), { role: 'student', isWriterApproved: false, rating: 0 }));
    await assertSucceeds(updateDoc(doc(as('adm'), 'users/stu'), { role: 'student' }));
});

test('orders: only participants can read, and the app queries work', async () => {
    await assertFails(getDoc(doc(as('other'), 'requests/o1')));
    await assertSucceeds(getDocs(query(collection(as('stu'), 'requests'), where('studentId', '==', 'stu'), orderBy('createdAt', 'desc'))));
    await assertSucceeds(getDocs(query(collection(as('wri'), 'requests'), where('assignedWriterId', '==', 'wri'))));
    await assertFails(getDocs(collection(as('wri'), 'requests')));
    await assertSucceeds(getDocs(collection(as('adm'), 'requests')));
    const fresh = { ...base, assignedWriterId: null, status: 'created', budget: 0 };
    await assertSucceeds(setDoc(doc(as('stu'), 'requests/o2'), fresh));
    await assertFails(setDoc(doc(as('stu'), 'requests/o3'), { ...fresh, paidAmount: 50 }));
});

test('orders: student moves', async () => {
    const o = () => doc(as('stu'), 'requests/o1');
    const move = (status, extra = {}) => updateDoc(o(), { status, timeline: arrayUnion({ ...step, status }), ...extra });
    await setOrder();
    await assertFails(updateDoc(o(), { budget: 1 }));
    await assertFails(move('delivering'));
    await assertFails(move('in_progress'));
    await assertFails(updateDoc(o(), { timeline: [] }));
    await assertSucceeds(move('in_progress', { paidAmount: increment(50), payments: arrayUnion({ a: 1 }) }));
    await assertFails(move('cancelled'));
    await setOrder({ status: 'review_pending', paidAmount: 50 });
    await assertFails(move('delivering'));
    await assertSucceeds(move('in_progress', { revisionNote: 'fix', revisionCount: 1 }));
    await setOrder({ status: 'review_pending', paidAmount: 50 });
    await assertSucceeds(move('payment_remaining_pending'));
    await assertSucceeds(move('delivering', { paidAmount: increment(50) }));
    await setOrder();
    await assertSucceeds(move('cancelled', { cancelledBy: 'user' }));
});

test('orders: an already installed student app can still pay', async () => {
    await setOrder();
    const o = doc(as('stu'), 'requests/o1');
    await assertSucceeds(updateDoc(o, { payments: arrayUnion({ a: 1 }), paymentStatus: 'paid', paidAmount: increment(50) }));
    await assertSucceeds(updateDoc(o, { isHalfPayment: true }));
    await assertSucceeds(updateDoc(o, { status: 'in_progress', timeline: arrayUnion({ ...step, status: 'in_progress' }) }));
});

test('orders: writer moves', async () => {
    const o = () => doc(as('wri'), 'requests/o1');
    const proof = { status: 'review_pending', timeline: arrayUnion({ ...step, status: 'r' }) };
    await setOrder();
    await assertFails(updateDoc(o(), { status: 'in_progress' }));
    await setOrder({ status: 'in_progress' });
    await assertFails(updateDoc(o(), { ...proof, verificationPhotos: ['a'] }));
    await setOrder({ status: 'in_progress', paidAmount: 50 });
    await assertFails(updateDoc(o(), { ...proof, verificationPhotos: [] }));
    await assertFails(updateDoc(o(), { writerPayout: 999 }));
    await assertSucceeds(updateDoc(o(), { ...proof, verificationPhotos: ['a'] }));
});

test('chat: messages can only be sent through the checked route', async () => {
    await setOrder();
    const msg = (requestId, senderId, extra = {}) => ({ requestId, senderId, text: 'hi', status: 'pending', createdAt: 1, ...extra });
    await assertFails(addDoc(collection(as('wri'), 'requests/o1/messages'), { text: '98' }));
    await assertSucceeds(getDocs(query(collection(as('stu'), 'requests/o1/messages'), orderBy('createdAt'))));
    await assertFails(getDocs(collection(as('other'), 'requests/o1/messages')));
    await assertSucceeds(addDoc(collection(as('wri'), 'chat_outbox'), msg('o1', 'wri')));
    await assertFails(addDoc(collection(as('other'), 'chat_outbox'), msg('o1', 'other')));
    await assertFails(addDoc(collection(as('wri'), 'chat_outbox'), msg('o1', 'stu')));
    await assertFails(addDoc(collection(as('wri'), 'chat_outbox'), msg('o1', 'wri', { status: 'delivered' })));
    await assertFails(getDoc(doc(as('stu'), 'chat_outbox/x1')));
    await assertSucceeds(getDocs(query(collection(as('wri'), 'chat_outbox'), where('requestId', '==', 'o1'), where('senderId', '==', 'wri'))));
    await assertSucceeds(getDocs(query(collection(as('adm'), 'chat_outbox'), where('requestId', '==', 'o1'))));
});

test('notifications: only your own', async () => {
    await assertSucceeds(getDocs(query(collection(as('stu'), 'notifications'), where('targetUserId', 'in', ['stu']))));
    await assertSucceeds(getDocs(query(collection(as('adm'), 'notifications'), where('targetUserId', 'in', ['adm', 'admin']))));
    await assertFails(getDoc(doc(as('stu'), 'notifications/n2')));
    await assertSucceeds(updateDoc(doc(as('stu'), 'notifications/n1'), { isRead: true }));
    await assertFails(setDoc(doc(as('stu'), 'notifications/n3'), { targetUserId: 'wri', body: 'call 98' }));
    await assertSucceeds(setDoc(doc(as('stu'), 'notifications/n4'), { targetUserId: 'admin' }));
});

test('a writer can answer only their own open offer, once', async () => {
    const offer = { requestId: 'o1', writerId: 'wri', status: 'open', response: null, payout: 100 };
    await env.withSecurityRulesDisabled(async (c) => {
        await setDoc(doc(c.firestore(), 'offers/f1'), offer);
        await setDoc(doc(c.firestore(), 'offers/f2'), { ...offer, status: 'taken' });
        await setDoc(doc(c.firestore(), 'offers/f3'), { ...offer, writerId: 'other' });
    });
    await assertSucceeds(getDocs(query(collection(as('wri'), 'offers'), where('writerId', '==', 'wri'), where('status', '==', 'open'))));
    await assertFails(getDoc(doc(as('stu'), 'offers/f1')));
    await assertFails(getDoc(doc(as('wri'), 'offers/f3')));
    await assertFails(updateDoc(doc(as('wri'), 'offers/f1'), { payout: 900 }));
    await assertFails(updateDoc(doc(as('wri'), 'offers/f1'), { response: 'accept', status: 'accepted' }));
    await assertFails(updateDoc(doc(as('wri'), 'offers/f2'), { response: 'accept' }));
    await assertFails(updateDoc(doc(as('wri'), 'offers/f3'), { response: 'accept' }));
    await assertFails(setDoc(doc(as('wri'), 'offers/f9'), offer));
    await assertSucceeds(updateDoc(doc(as('wri'), 'offers/f1'), { response: 'accept' }));
    await assertFails(updateDoc(doc(as('wri'), 'offers/f1'), { response: 'decline' }));
});

test('students and writers cannot start or change a writer search', async () => {
    await setOrder({ status: 'verified', assignedWriterId: null });
    for (const user of ['stu', 'wri']) {
        await assertFails(updateDoc(doc(as(user), 'requests/o1'), { matching: { state: 'searching' }, writerPayout: 90 }));
        await assertFails(updateDoc(doc(as(user), 'requests/o1'), { assignedWriterId: 'wri' }));
    }
    await assertSucceeds(updateDoc(doc(as('adm'), 'requests/o1'), { matching: { state: 'searching' }, writerPayout: 90 }));
});

const application = {
    uid: 'app', fullName: 'Test Applicant', phone: '9876543210', collegeName: 'SGSITS', collegeKey: 'indore_sgsits',
    city: 'Indore', course: 'B.Tech', pageTypes: ['A4'], pagesPerDay: 10, upiId: 'a@okaxis', sampleUrls: ['a', 'b'],
    codePhotoUrl: 'c', device: { id: 'd1' }, status: 'pending', submittedAt: 1,
};

test('writer applications: only the applicant and admins, and nobody approves themselves', async () => {
    const mine = doc(as('app'), 'writer_applications/app');
    await assertSucceeds(getDoc(mine));
    await assertFails(setDoc(mine, { ...application, status: 'approved' }));
    await assertFails(setDoc(mine, { ...application, flags: [], checkedAt: 1 }));
    await assertFails(setDoc(mine, { ...application, phone: '123' }));
    await assertFails(setDoc(doc(as('app'), 'writer_applications/stu'), { ...application, uid: 'stu' }));
    await assertSucceeds(setDoc(mine, application));
    await assertFails(getDoc(doc(as('stu'), 'writer_applications/app')));
    await assertFails(getDocs(collection(as('app'), 'writer_applications')));
    await assertSucceeds(getDocs(query(collection(as('adm'), 'writer_applications'), orderBy('submittedAt', 'desc'))));
    await assertFails(setDoc(mine, { ...application, phone: '9876543211' }, { merge: true })); // Old check would stay.
    await assertSucceeds(setDoc(mine, { ...application, phone: '9876543211', submittedAt: 2 }, { merge: true }));

    const review = doc(as('adm'), 'writer_applications/app');
    await assertSucceeds(updateDoc(review, { status: 'changes_needed', note: 'x', reviewedBy: 'adm' }));
    await assertSucceeds(setDoc(mine, { ...application, submittedAt: 3 }, { merge: true }));
    for (const status of ['approved', 'rejected', 'suspended']) {
        await assertSucceeds(updateDoc(review, { status }));
        await assertFails(setDoc(mine, { ...application, submittedAt: 4 }, { merge: true }));
    }
    await assertFails(updateDoc(doc(as('stu'), 'users/stu'), { isWriterApproved: true }));
    await assertFails(updateDoc(doc(as('wri'), 'users/wri'), { pagesPerDay: 99 }));
    await assertSucceeds(updateDoc(doc(as('stu'), 'users/stu'), { collegeKey: 'indore_sgsits', fcmToken: null }));
});

test('colleges: anyone adds, only admins publish', async () => {
    const add = (who, data) => setDoc(doc(as(who), 'colleges/indore_x'), { name: 'College X', city: 'Indore', status: 'new', addedBy: who, createdAt: 1, ...data });
    await assertFails(add('stu', { status: 'verified' }));
    await assertFails(add('stu', { addedBy: 'wri' }));
    await assertSucceeds(add('stu', {}));
    await assertFails(add('wri', { name: 'Vandalised' }));
    await assertSucceeds(getDoc(doc(as('wri'), 'colleges/indore_x')));
    await assertFails(getDocs(collection(as('stu'), 'colleges')));
    await assertSucceeds(getDocs(collection(as('adm'), 'colleges')));
    await assertSucceeds(updateDoc(doc(as('adm'), 'colleges/indore_x'), { status: 'verified' }));
    await assertSucceeds(getDocs(query(collection(as('stu'), 'colleges'), where('status', '==', 'verified'))));
});
