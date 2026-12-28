const test = require('node:test');
const assert = require('node:assert');
const { findContactInfo, hasSplitPhone } = require('../lib/contact_filter');
const cases = require('../../test/fixtures/contact_cases.json');

for (const text of cases.blocked) {
    test(`blocks: ${text}`, () => assert.notDeepStrictEqual(findContactInfo(text), []));
}
for (const text of cases.allowed) {
    test(`allows: ${text}`, () => assert.deepStrictEqual(findContactInfo(text), []));
}
test('blocks a phone number split over messages', () => {
    assert.ok(hasSplitPhone(['98765'], '43210'));
    assert.ok(hasSplitPhone(['987', 'ok thanks for the update', '654'], '3210'));
    assert.ok(!hasSplitPhone(['98765'], 'thanks, page 43210 is fine for me'));
    assert.ok(!hasSplitPhone([], '43210'));
});
