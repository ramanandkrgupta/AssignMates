// Compares cities and colleges that people type in different ways.
// notification-service/lib/place.js has the same rules; both are tested with
// test/fixtures/place_cases.json. Change them together.

const serviceCities = ['Indore', 'Bhopal'];

/// Letters and digits only: "S.G.S.I.T.S." and "sgsits" give the same key.
String placeKey(String? text) =>
    (text ?? '').toLowerCase().replaceAll('&', 'and').replaceAll(RegExp('[^a-z0-9\u0900-\u097f]'), '');

/// "indore ", "Indor" and "Indore Division" all become "Indore".
String canonicalCity(String? text) {
  final key = placeKey(text);
  if (key.startsWith('indor') || key == 'इंदौर') return 'Indore';
  if (key.startsWith('bhopal') || key == 'भोपाल') return 'Bhopal';
  return (text ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// The document ID of a college. The same college in another city is different.
String collegeKeyFor(String? name, String? city) {
  final key = placeKey(name);
  return key.isEmpty ? '' : '${placeKey(canonicalCity(city))}_$key';
}
