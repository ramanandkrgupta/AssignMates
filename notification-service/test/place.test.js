const test = require('node:test');
const assert = require('node:assert');
const { canonicalCity, collegeKeyFor } = require('../lib/place');
const cases = require('../../test/fixtures/place_cases.json');

test('cities and colleges in any spelling, the same as in the app', () => {
    for (const [text, city] of cases.cities) assert.equal(canonicalCity(text), city);
    for (const [name, city, key] of cases.keys) assert.equal(collegeKeyFor(name, city), key);
});
