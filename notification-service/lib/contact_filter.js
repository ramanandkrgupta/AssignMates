// Finds contact details in chat text. Keep the rules in step with
// lib/src/utils/contact_filter.dart; both are tested with
// test/fixtures/contact_cases.json.

const NUMBER_WORDS = {
    zero: '0', shunya: '0', one: '1', ek: '1', two: '2', do: '2', three: '3', teen: '3',
    four: '4', char: '4', chaar: '4', five: '5', paanch: '5', panch: '5', six: '6', che: '6',
    chhe: '6', chah: '6', seven: '7', saat: '7', sat: '7', eight: '8', aath: '8', ath: '8',
    nine: '9', nau: '9',
    'शून्य': '0', 'एक': '1', 'दो': '2', 'तीन': '3', 'चार': '4', 'पांच': '5', 'पाँच': '5',
    'छह': '6', 'छः': '6', 'सात': '7', 'आठ': '8', 'नौ': '9',
};
const REPEATS = { double: 2, triple: 3 };

const APPS = '(?:whats?\\s?app|wats\\s?app|telegram|insta|instagram|snapchat|snap|facebook|fb|paytm|phone\\s?pe|g\\s?pay|google\\s?pay)';
const INTENT = '(?:id|number|no|msg|message|dm|call|text|ping|pay|add|contact|handle|username|par|pe|karo|kar)';
const RULES = [
    ['email', /[a-z0-9._%+-]+\s*(?:@|\(at\)|\[at\])\s*[a-z0-9-]+\s*(?:\.|\(dot\)|\[dot\]|\sdot\s)\s*[a-z]{2,}/],
    ['email', /[a-z0-9._%+-]+\s+at\s+[a-z0-9-]+\s+dot\s+[a-z]{2,}/],
    ['email', /\bg\s?mail\b/],
    ['payment_id', /[a-z0-9._-]{2,}@[a-z]{2,}/],
    ['social', /(?:^|\s)@[a-z0-9_.]{3,}/],
    ['link', /https?:\/\/|\bwww\.|\bwa\.me\b|\bt\.me\b|\b[a-z0-9-]+\.(?:com|net|org|app|link|ly)\b/],
    ['social', new RegExp(`\\b${APPS}\\b(?:\\s+\\S+){0,2}\\s+${INTENT}\\b|\\b${INTENT}\\b(?:\\s+\\S+){0,2}\\s+${APPS}\\b`)],
    ['off_platform', /\b(?:call me|(?:my|mera|your|apna|aapka|tumhara) (?:phone |mobile |contact |whatsapp )?(?:number|no)|(?:phone|mobile|contact) number|number (?:do|dedo|de do|bhejo|send)|direct(?:ly)? (?:deal|contact|pay|payment)|(?:outside|without) (?:the |this )?app|app ke bina|bina app)\b/],
];

function normalise(text) {
    return String(text)
        .replace(/[\u200b-\u200f\u2060\ufeff\u00ad]/g, '')
        .replace(/[\u0966-\u096f]/g, (c) => String(c.charCodeAt(0) - 0x0966))
        .replace(/[\uff10-\uff19]/g, (c) => String(c.charCodeAt(0) - 0xff10))
        .replace(/\uff20/g, '@')
        .toLowerCase();
}

/** Digits of one word, or null when the word is not a number. */
function tokenDigits(token) {
    if (/^[0-9]+$/.test(token)) return token;
    if (token in NUMBER_WORDS) return NUMBER_WORDS[token];
    // Letters typed in place of digits, such as 98765o4321.
    if (/^[0-9oil]+$/.test(token) && (token.match(/[0-9]/g) || []).length >= 5) {
        return token.replace(/o/g, '0').replace(/[il]/g, '1');
    }
    return null;
}

function tokenise(text) {
    return normalise(text)
        // Dates and times are not phone numbers.
        .replace(/\b\d{1,2}[/-]\d{1,2}[/-]\d{2,4}\b|\b\d{1,2}:\d{2}\b/g, ' break ')
        .split(/[^a-z0-9\u0900-\u097f]+/)
        .filter(Boolean);
}

function isPhone(run) {
    const digits = run.join('');
    if (!/[6-9][0-9]{9}/.test(digits)) return false;
    // Page or question lists: 9 10 11 12 45. Always increasing, short numbers.
    const isList = run.length >= 4 && run.every((t) => t.length <= 3)
        && run.every((t, i) => i === 0 || Number(t) > Number(run[i - 1]));
    return !isList;
}

function hasPhone(text) {
    let run = [];
    let repeat = 1;
    for (const token of [...tokenise(text), 'break']) {
        if (REPEATS[token]) { repeat = REPEATS[token]; continue; }
        const digits = tokenDigits(token);
        if (digits === null) {
            if (isPhone(run)) return true;
            run = [];
        } else {
            run.push(digits.length === 1 ? digits.repeat(repeat) : digits);
        }
        repeat = 1;
    }
    return false;
}

/** Kinds of contact details found in [text]; empty when it is clean. */
function findContactInfo(text) {
    const clean = normalise(text);
    const kinds = new Set(RULES.filter(([, re]) => re.test(clean)).map(([kind]) => kind));
    if (hasPhone(text)) kinds.add('phone');
    return [...kinds];
}

function isMostlyNumbers(text) {
    const tokens = tokenise(text);
    return tokens.length > 0 && tokens.filter((t) => tokenDigits(t) !== null).length / tokens.length >= 0.6;
}

/** True when a phone number is completed over several messages, oldest first. */
function hasSplitPhone(previousTexts, text) {
    if (!isMostlyNumbers(text)) return false;
    return hasPhone([...previousTexts.filter(isMostlyNumbers), text].join(' '));
}

module.exports = { findContactInfo, hasSplitPhone };
