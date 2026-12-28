// Copies the safe part of a writer's record to `writer_profiles`, the only
// writer data a student can read. Never add a name, phone, email or address here.
const crypto = require('crypto');

function writerCode(uid) {
    return `W-${crypto.createHash('sha256').update(uid).digest('hex').slice(0, 6).toUpperCase()}`;
}

function toPublicProfile(uid, user) {
    const approved = new Set(user.approvedSampleUrls || []);
    const handwriting = user.handwriting || {};
    return {
        code: writerCode(uid),
        city: user.city || null,
        isAvailable: user.isAvailable === true,
        handwritingGrade: handwriting.grade || null,
        handwritingScore: handwriting.score || null,
        // Only photos an admin has checked: a sample can show a name or number.
        sampleWorkUrls: (user.sampleWorkUrls || []).filter((url) => approved.has(url)),
    };
}

/** Handles one snapshot of `users where role == writer`. */
async function syncWriterProfiles(db, snapshot, isFirst) {
    const profiles = db.collection('writer_profiles');
    if (isFirst) {
        // Remove people who stopped being writers while this service was down.
        const writers = new Set(snapshot.docs.map((d) => d.id));
        const existing = await profiles.get();
        await Promise.all(existing.docs.filter((d) => !writers.has(d.id)).map((d) => d.ref.delete()));
    }
    await Promise.all(snapshot.docChanges().map((change) => (change.type === 'removed'
        ? profiles.doc(change.doc.id).delete()
        : profiles.doc(change.doc.id).set(toPublicProfile(change.doc.id, change.doc.data())))));
}

/**
 * Handles snapshots one after another. Side by side, the clean-up for the first
 * one could delete the profile of a writer added a moment later.
 */
function createProfileSync(db) {
    let isFirst = true;
    let last = Promise.resolve();
    return (snapshot) => {
        last = last.catch(() => {}).then(async () => {
            await syncWriterProfiles(db, snapshot, isFirst);
            isFirst = false;
        });
        return last;
    };
}

module.exports = { writerCode, toPublicProfile, syncWriterProfiles, createProfileSync };
