const test = require('node:test');
const assert = require('node:assert');
const { writerFeatures, scoreOf, isEligible } = require('../lib/scoring');
const { INPUTS, train, predict, toExamples } = require('../lib/match_model');
const { rankCandidates } = require('../lib/matching');

const DAY = 24 * 60 * 60 * 1000;
const now = Date.UTC(2027, 0, 1);
const student = { collegeId: 'IIT Indore', city: 'Indore' };
const order = { writerPayout: 200, pageCount: 10, deadline: now + 3 * DAY };
const writer = (data = {}) => ({ role: 'writer', isAvailable: true, collegeId: 'Other', city: 'Indore', ...data });
const candidate = (id, data, orders = [], offers = []) => ({ id, writer: writer(data), orders, offers });
const rank = (list) => rankCandidates(order, student, list, now, null).map((c) => c.id);

test('same college comes before same city, and other cities are left out', () => {
    assert.deepEqual(rank([
        candidate('city'), candidate('far', { city: 'Bhopal' }), candidate('college', { collegeId: ' iit indore ' }),
    ]), ['college', 'city']);
});

test('better handwriting, punctuality and acceptance win when all else is equal', () => {
    const done = (late) => Array(10).fill({ status: 'completed', deadline: 10, deliveryCompletedAt: late ? 11 : 9 });
    assert.deepEqual(rank([candidate('b', { handwriting: { score: 2 } }), candidate('a', { handwriting: { score: 4.5 } })]), ['a', 'b']);
    assert.deepEqual(rank([candidate('late', {}, done(true)), candidate('ontime', {}, done(false))]), ['ontime', 'late']);
    const answers = (status) => Array(10).fill({ status });
    assert.deepEqual(rank([candidate('no', {}, [], answers('declined')), candidate('yes', {}, [], answers('accepted'))]), ['yes', 'no']);
});

test('busy, unavailable and demoted writers get no offers', () => {
    const busy = Array(3).fill({ status: 'in_progress' });
    assert.deepEqual(rank([
        candidate('busy', {}, busy), candidate('off', { isAvailable: false }), candidate('student', { role: 'student' }),
        candidate('ok', {}, [...busy.slice(1), { status: 'completed' }, { status: 'cancelled' }]),
    ]), ['ok']);
});

test('one bad answer does not ruin a new writer, and scores stay in range', () => {
    const one = writerFeatures(writer(), student, [], [{ status: 'declined' }]);
    assert.ok(one.acceptance > 0.35);
    assert.equal(scoreOf({ nearness: 1, handwriting: 1, onTime: 1, acceptance: 1, capacity: 1 }), 100);
    assert.ok(isEligible(writer({ city: null }), { city: null }, writerFeatures(writer({ city: null }), {}, [], [])));
});

// Repeatable random numbers.
function random(seed) {
    let s = seed;
    return () => { s = (s * 16807) % 2147483647; return s / 2147483647; };
}
function examples(n, chance, seed = 7) {
    const r = random(seed);
    return Array.from({ length: n }, () => {
        const inputs = Object.fromEntries(INPUTS.map((name) => [name, r()]));
        return { inputs, accepted: r() < chance(inputs) ? 1 : 0 };
    });
}

test('the model stays off without enough answers', () => {
    assert.equal(train(examples(299, () => 0.5)).reason, 'not_enough_answers');
    assert.equal(train(examples(600, () => 0.02)).reason, 'not_enough_answers');
});

test('the model stays off when answers follow no pattern', () => {
    for (let seed = 1; seed <= 20; seed += 1) {
        assert.equal(train(examples(400, () => 0.5, seed)).active, false, `seed ${seed}`);
    }
});

test('the model turns on when it learns a real pattern', () => {
    const result = train(examples(600, (i) => (i.payPerPage > 0.5 ? 0.9 : 0.15)));
    assert.equal(result.active, true);
    const at = (payPerPage) => predict(result.model, { ...Object.fromEntries(INPUTS.map((n) => [n, 0.5])), payPerPage });
    assert.ok(at(0.9) > 0.7 && at(0.1) < 0.35);
});

test('only offers that show a choice are used for learning', () => {
    const o = (status, response, createdAt) => ({ status, response, createdAt, inputs: {} });
    assert.deepEqual(toExamples([
        o('taken', null, 1), o('taken', 'accept', 4), o('expired', null, 3), o('declined', 'decline', 2), o('open', null, 5),
    ]).map((e) => e.accepted), [0, 0, 1]);
});

test('spelling does not hide a writer, and skills and speed are respected', () => {
    assert.deepEqual(rank([
        candidate('same', { collegeId: 'I.I.T. Indore', city: ' INDORE city' }),
        candidate('key', { collegeKey: 'indore_iitindore', collegeId: 'renamed' }),
        candidate('drawing', { pageTypes: ['EdSheet'] }), // The order has no page type: not left out.
        candidate('slow', { pagesPerDay: 3 }), // 9 pages in 3 days, and 10 are needed.
        candidate('fast', { pagesPerDay: 4 }),
    ]).sort(), ['drawing', 'fast', 'key', 'same']);
    const a4 = { ...order, pageType: 'A4' };
    assert.deepEqual(rankCandidates(a4, student, [candidate('drawing', { pageTypes: ['EdSheet'] })], now, null), []);
});
