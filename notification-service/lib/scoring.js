// How well a writer fits an order. Every feature is between 0 and 1 and is
// saved with each offer, so match_model.js can learn from the answers.
const { placeKey, canonicalCity, collegeKeyFor } = require('./place');

const MAX_ACTIVE_ORDERS = 3;
const WEIGHTS = { nearness: 35, handwriting: 20, onTime: 20, acceptance: 15, capacity: 10 };
const CLOSED = ['completed', 'cancelled'];

const collegeOf = (user) => user.collegeKey || collegeKeyFor(user.collegeId, user.city);
const cityOf = (user) => placeKey(canonicalCity(user.city));
const same = (a, b) => a !== '' && a === b;

function writerFeatures(writer, student, orders, offers) {
    const active = orders.filter((o) => !CLOSED.includes(o.status)).length;
    const done = orders.filter((o) => o.status === 'completed' && o.deliveryCompletedAt);
    const onTime = done.filter((o) => o.deliveryCompletedAt <= o.deadline).length;
    const answered = offers.filter((o) => ['accepted', 'declined', 'expired'].includes(o.status));
    const accepted = answered.filter((o) => o.status === 'accepted').length;
    const score = writer.handwriting && writer.handwriting.score;
    return {
        nearness: same(collegeOf(writer), collegeOf(student)) ? 1 : (same(cityOf(writer), cityOf(student)) ? 0.4 : 0),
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

/** Whether the writer does this kind of page, and can finish in time. */
function canDo(writer, order, now) {
    if (writer.pageTypes && order.pageType && !writer.pageTypes.includes(order.pageType)) return false;
    if (!writer.pagesPerDay || order.pageType === 'EdSheet') return true; // Pages per day is for A4.
    const days = Math.max(1, Math.ceil((order.deadline - now) / (24 * 60 * 60 * 1000)));
    return order.pageCount <= writer.pagesPerDay * days;
}

/** Whether a writer may get this order at all. */
function isEligible(writer, student, features) {
    if (writer.role !== 'writer' || writer.isAvailable !== true || features.capacity === 0) return false;
    // An unknown student city must not stop the search.
    return features.nearness > 0 || cityOf(student) === '';
}

module.exports = { MAX_ACTIVE_ORDERS, CLOSED, writerFeatures, scoreOf, isEligible, canDo };
