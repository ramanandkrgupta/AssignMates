// A small logistic regression that predicts whether a writer will accept an
// offer. It replaces only the "acceptance" part of the score, and only when it
// has enough answers and predicts recent ones better than a plain average.
const { FieldValue } = require('firebase-admin/firestore');

const MIN_EXAMPLES = 300;
const MIN_PER_ANSWER = 50;
const MIN_IMPROVEMENT = 0.05;
const DAY_MS = 24 * 60 * 60 * 1000;

const INPUTS = ['nearness', 'handwriting', 'onTime', 'acceptance', 'capacity', 'payPerPage', 'daysLeft'];

/** Everything the model may look at, from an offer and its saved features. */
function modelInputs(features, { payout, pageCount, deadline, createdAt }) {
    return {
        ...features,
        payPerPage: payout / Math.max(1, pageCount),
        daysLeft: Math.max(0, Math.min(14, (deadline - createdAt) / DAY_MS)),
    };
}

const sigmoid = (z) => 1 / (1 + Math.exp(-z));

function predict(model, inputs) {
    const z = INPUTS.reduce((sum, name, i) =>
        sum + model.weights[i] * ((inputs[name] - model.mean[i]) / model.std[i]), model.bias);
    return sigmoid(z);
}

function fit(examples, { rounds = 400, rate = 0.3, l2 = 0.01 } = {}) {
    const n = examples.length;
    const mean = INPUTS.map((name) => examples.reduce((s, e) => s + e.inputs[name], 0) / n);
    const std = INPUTS.map((name, i) =>
        Math.sqrt(examples.reduce((s, e) => s + (e.inputs[name] - mean[i]) ** 2, 0) / n) || 1);
    const rows = examples.map((e) => INPUTS.map((name, i) => (e.inputs[name] - mean[i]) / std[i]));
    const weights = INPUTS.map(() => 0);
    let bias = 0;
    for (let round = 0; round < rounds; round += 1) {
        const step = INPUTS.map(() => 0);
        let biasStep = 0;
        rows.forEach((row, r) => {
            const error = sigmoid(row.reduce((s, x, i) => s + x * weights[i], bias)) - examples[r].accepted;
            row.forEach((x, i) => { step[i] += error * x; });
            biasStep += error;
        });
        weights.forEach((w, i) => { weights[i] = w - rate * (step[i] / n + l2 * w); });
        bias -= rate * (biasStep / n);
    }
    return { weights, bias, mean, std };
}

function logLoss(examples, probability) {
    return -examples.reduce((sum, e) => {
        const p = Math.min(0.999, Math.max(0.001, probability(e)));
        return sum + Math.log(e.accepted ? p : 1 - p);
    }, 0) / examples.length;
}

/** Trains on the oldest 80% and checks on the newest 20%. [examples] is oldest first. */
function train(examples) {
    const accepted = examples.filter((e) => e.accepted).length;
    const report = { examples: examples.length, accepted, active: false };
    if (examples.length < MIN_EXAMPLES || Math.min(accepted, examples.length - accepted) < MIN_PER_ANSWER) {
        return { ...report, reason: 'not_enough_answers' };
    }
    const cut = Math.floor(examples.length * 0.8);
    const past = examples.slice(0, cut);
    const recent = examples.slice(cut);
    const average = past.reduce((s, e) => s + e.accepted, 0) / past.length;
    const model = fit(past);
    const loss = logLoss(recent, (e) => predict(model, e.inputs));
    const averageLoss = logLoss(recent, () => average);
    const active = loss < averageLoss * (1 - MIN_IMPROVEMENT);
    return { ...report, active, loss, averageLoss, reason: active ? 'better_than_average' : 'no_better_than_average', model };
}

/** Offers that say something about the writer's choice. */
function toExamples(offers) {
    return offers
        // Someone else was faster on a "taken" offer, so no answer there tells us nothing.
        .filter((o) => o.inputs && (o.response || o.status === 'expired'))
        .sort((a, b) => a.createdAt - b.createdAt)
        .map((o) => ({ inputs: o.inputs, accepted: o.response === 'accept' ? 1 : 0 }));
}

async function trainFromOffers(db) {
    const offers = await db.collection('offers').orderBy('createdAt', 'desc').limit(5000).get();
    const result = train(toExamples(offers.docs.map((d) => d.data())));
    await db.collection('match_models').doc('current').set({
        ...result, trainedAt: FieldValue.serverTimestamp(),
    });
    return result;
}

module.exports = { INPUTS, modelInputs, predict, train, toExamples, trainFromOffers };
