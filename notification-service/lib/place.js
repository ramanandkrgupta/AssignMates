// Compares cities and colleges typed in different ways. lib/src/utils/place.dart
// has the same rules; both are tested with test/fixtures/place_cases.json.
const placeKey = (text) => String(text || '').toLowerCase().replace(/&/g, 'and')
    .replace(/[^a-z0-9\u0900-\u097f]/g, '');

function canonicalCity(text) {
    const key = placeKey(text);
    if (key.startsWith('indor') || key === 'इंदौर') return 'Indore';
    if (key.startsWith('bhopal') || key === 'भोपाल') return 'Bhopal';
    return String(text || '').trim().replace(/\s+/g, ' ');
}

function collegeKeyFor(name, city) {
    const key = placeKey(name);
    return key ? `${placeKey(canonicalCity(city))}_${key}` : '';
}

module.exports = { placeKey, canonicalCity, collegeKeyFor };
