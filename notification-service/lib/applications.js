// Looks for other applications with the same phone number, UPI ID or device, so
// that one person cannot quietly open several writer accounts.
const { FieldValue } = require('firebase-admin/firestore');

const FIELDS = [['phone', 'phone'], ['upi', 'upiId'], ['device', 'device.id']];

const needsCheck = (application) => application.status === 'pending'
    && application.checkedAt !== application.submittedAt;

async function checkApplication(db, uid) {
    const applications = db.collection('writer_applications');
    const ref = applications.doc(uid);
    const application = (await ref.get()).data();
    if (!application || !needsCheck(application)) return 'skipped';

    const flags = [];
    for (const [reason, field] of FIELDS) {
        const value = field.split('.').reduce((data, key) => (data || {})[key], application);
        if (!value) continue;
        const matches = await applications.where(field, '==', value).get();
        for (const doc of matches.docs) {
            if (doc.id === uid) continue;
            flags.push({ reason, applicantId: doc.id, name: doc.data().fullName || 'another account', status: doc.data().status });
        }
    }

    return db.runTransaction(async (tx) => {
        const latest = (await tx.get(ref)).data();
        // Edited while we were looking: that edit starts its own check.
        if (!needsCheck(latest) || latest.submittedAt !== application.submittedAt) return 'changed';
        tx.update(ref, { flags, checkedAt: application.submittedAt });
        tx.set(db.collection('notifications').doc(`application_${uid}_${application.submittedAt}`), {
            targetUserId: 'admin',
            title: 'New writer application',
            body: `${application.fullName}, ${application.collegeName}.${flags.length ? ' It matches another account: check carefully.' : ''}`,
            type: 'writer_application', status: 'pending', isRead: false,
            createdAt: FieldValue.serverTimestamp(), payload: { applicantId: uid },
        });
        return flags.length ? 'flagged' : 'clear';
    });
}

module.exports = { checkApplication, needsCheck };
