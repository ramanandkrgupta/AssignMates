// How well a writer fits an order. Every feature is between 0 and 1 and is
// saved with each offer, so match_model.js can learn from the answers.
const MAX_ACTIVE_ORDERS = 3;
const WEIGHTS = { nearness: 35, handwriting: 20, onTime: 20, acceptance: 15, capacity: 10 };
const CLOSED = ['completed', 'cancelled'];

const clean = (text) => String(text || '').trim().toLowerCase();
const same = (a, b) => clean(a) !== '' && clean(a) === clean(b);

function writerFeatures(writer, student, orders, offers) {
    const active = orders.filter((o) => !CLOSED.includes(o.status)).length;
    const done = orders.filter((o) => o.status === 'completed' && o.deliveryCompletedAt);
    const onTime = done.filter((o) => o.deliveryCompletedAt <= o.deadline).length;
    const answered = offers.filter((o) => ['accepted', 'declined', 'expired'].includes(o.status));
    const accepted = answered.filter((o) => o.status === 'accepted').length;
    const score = writer.handwriting && writer.handwriting.score;
    return {
        nearness: same(writer.collegeId, student.collegeId) ? 1 : (same(writer.city, student.city) ? 0.4 : 0),
        handwriting: score ? (score - 1) / 4 : 0.3, // Not reviewed yet: below average.
        // New writers start at 80% on time and 50% accepted; real results take over.
        onTime: (onTime + 4) / (done.length + 5),
        acceptance: (accepted + 2) / (answered.length + 4),
        capacity: Math.max(0, 1 - active / MAX_ACTIVE_ORDERS),
    };
}

/** 0 to 100. */
function scoreOf(features) {
    return Math.round(Object.entries(WEIGHTS)
        .reduce((sum, [name, weight]) => sum + weight * features[name], 0) * 10) / 10;
}

/** Whether a writer may get this order at all. */
function isEligible(writer, student, features) {
    if (writer.role !== 'writer' || writer.isAvailable !== true || features.capacity === 0) return false;
    // An unknown student city must not stop the search.
    return features.nearness > 0 || clean(student.city) === '';
}

module.exports = { MAX_ACTIVE_ORDERS, CLOSED, writerFeatures, scoreOf, isEligible };
