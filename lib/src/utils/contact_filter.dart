/// Finds contact details in chat text, so the user gets an answer immediately.
/// The server checks again and has the final say.
///
/// Keep the rules in step with notification-service/lib/contact_filter.js; both
/// are tested with test/fixtures/contact_cases.json.
library;

const _numberWords = {
  'zero': '0', 'shunya': '0', 'one': '1', 'ek': '1', 'two': '2', 'do': '2', 'three': '3', 'teen': '3',
  'four': '4', 'char': '4', 'chaar': '4', 'five': '5', 'paanch': '5', 'panch': '5', 'six': '6', 'che': '6',
  'chhe': '6', 'chah': '6', 'seven': '7', 'saat': '7', 'sat': '7', 'eight': '8', 'aath': '8', 'ath': '8',
  'nine': '9', 'nau': '9',
  'शून्य': '0', 'एक': '1', 'दो': '2', 'तीन': '3', 'चार': '4', 'पांच': '5', 'पाँच': '5',
  'छह': '6', 'छः': '6', 'सात': '7', 'आठ': '8', 'नौ': '9',
};
const _repeats = {'double': 2, 'triple': 3};

const _apps =
    r'(?:whats?\s?app|wats\s?app|telegram|insta|instagram|snapchat|snap|facebook|fb|paytm|phone\s?pe|g\s?pay|google\s?pay)';
const _intent = r'(?:id|number|no|msg|message|dm|call|text|ping|pay|add|contact|handle|username|par|pe|karo|kar)';

final _rules = [
  RegExp(r'[a-z0-9._%+-]+\s*(?:@|\(at\)|\[at\])\s*[a-z0-9-]+\s*(?:\.|\(dot\)|\[dot\]|\sdot\s)\s*[a-z]{2,}'),
  RegExp(r'[a-z0-9._%+-]+\s+at\s+[a-z0-9-]+\s+dot\s+[a-z]{2,}'),
  RegExp(r'\bg\s?mail\b'),
  RegExp(r'[a-z0-9._-]{2,}@[a-z]{2,}'),
  RegExp(r'(?:^|\s)@[a-z0-9_.]{3,}'),
  RegExp(r'https?://|\bwww\.|\bwa\.me\b|\bt\.me\b|\b[a-z0-9-]+\.(?:com|net|org|app|link|ly)\b'),
  RegExp('\\b$_apps\\b(?:\\s+\\S+){0,2}\\s+$_intent\\b|\\b$_intent\\b(?:\\s+\\S+){0,2}\\s+$_apps\\b'),
  RegExp(r'\b(?:call me|(?:my|mera|your|apna|aapka|tumhara) (?:phone |mobile |contact |whatsapp )?(?:number|no)|(?:phone|mobile|contact) number|number (?:do|dedo|de do|bhejo|send)|direct(?:ly)? (?:deal|contact|pay|payment)|(?:outside|without) (?:the |this )?app|app ke bina|bina app)\b'),
];

String _normalise(String text) => text
    .replaceAll(RegExp('[\u200b-\u200f\u2060\ufeff\u00ad]'), '')
    .replaceAllMapped(RegExp('[\u0966-\u096f]'), (m) => '${m[0]!.codeUnitAt(0) - 0x0966}')
    .replaceAllMapped(RegExp('[\uff10-\uff19]'), (m) => '${m[0]!.codeUnitAt(0) - 0xff10}')
    .replaceAll('\uff20', '@')
    .toLowerCase();

String? _tokenDigits(String token) {
  if (RegExp(r'^[0-9]+$').hasMatch(token)) return token;
  final word = _numberWords[token];
  if (word != null) return word;
  // Letters typed in place of digits, such as 98765o4321.
  if (RegExp(r'^[0-9oil]+$').hasMatch(token) && RegExp('[0-9]').allMatches(token).length >= 5) {
    return token.replaceAll('o', '0').replaceAll(RegExp('[il]'), '1');
  }
  return null;
}

bool _isPhone(List<String> run) {
  if (!RegExp(r'[6-9][0-9]{9}').hasMatch(run.join())) return false;
  // Page or question lists: 9 10 11 12 45. Always increasing, short numbers.
  var isList = run.length >= 4 && run.every((t) => t.length <= 3);
  for (var i = 1; isList && i < run.length; i++) {
    isList = int.parse(run[i]) > int.parse(run[i - 1]);
  }
  return !isList;
}

bool _hasPhone(String text) {
  final tokens = _normalise(text)
      // Dates and times are not phone numbers.
      .replaceAll(RegExp(r'\b\d{1,2}[/-]\d{1,2}[/-]\d{2,4}\b|\b\d{1,2}:\d{2}\b'), ' break ')
      .split(RegExp('[^a-z0-9\u0900-\u097f]+'))
      .where((t) => t.isNotEmpty);
  var run = <String>[];
  var repeat = 1;
  for (final token in [...tokens, 'break']) {
    if (_repeats[token] case final times?) {
      repeat = times;
      continue;
    }
    final digits = _tokenDigits(token);
    if (digits == null) {
      if (_isPhone(run)) return true;
      run = [];
    } else {
      run.add(digits.length == 1 ? digits * repeat : digits);
    }
    repeat = 1;
  }
  return false;
}

bool containsContactInfo(String text) {
  final clean = _normalise(text);
  return _rules.any((rule) => rule.hasMatch(clean)) || _hasPhone(text);
}

const contactInfoMessage =
    'For your privacy, phone numbers, emails, links and social or payment IDs cannot be shared here. '
    'Please remove them and try again.';
