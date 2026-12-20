/// The code of a language that a person or a model named, such as `bn` for
/// `Bengali`, or null if we do not know it.
String? languageCode(String name) {
  final wanted = name.trim().toLowerCase();
  if (_names.containsKey(wanted)) return wanted;
  for (final MapEntry(key: code, value: names) in _names.entries) {
    if (names.contains(wanted)) return code;
  }
  return null;
}

/// The English name of the language [code], such as `Bengali` for `bn`.
String languageName(String code) {
  final name = _names[code]?.first ?? code;
  return name[0].toUpperCase() + name.substring(1);
}

/// The languages that [text] asks for by name, in English or in Bengali.
///
/// English itself only counts in phrases such as "in English".
Set<String> languagesNamedIn(String text) => {
  for (final MapEntry(key: code, value: names) in _names.entries)
    if (code != 'en' &&
        names.any(
          // With its capital letter: to polish something is not Polish.
          (n) => RegExp(
            '\\b${n[0].toUpperCase()}${n.substring(1)}\\b',
          ).hasMatch(text),
        ))
      code,
  for (final MapEntry(key: name, value: code) in _bengaliNames.entries)
    // With its ending, because Bangladesh is not a language.
    if (RegExp('$name(?:তে|\u09df|\u09af\u09bc)').hasMatch(text)) code,
  if (RegExp(
    r'\b(?:in|into|to) english\b',
    caseSensitive: false,
  ).hasMatch(text))
    'en',
};

/// Whether [text] seems to ask for a translation, or for a text in some
/// language. Says yes too often rather than too rarely.
bool mentionsLanguage(String text) =>
    languagesNamedIn(text).isNotEmpty ||
    RegExp(
      r'translat|traduc|tradui|übersetz|अनुवाद|অনুবাদ|তরজমা',
      caseSensitive: false,
    ).hasMatch(text);

const _bengaliNames = {
  'বাংলা': 'bn',
  'ইংরেজি': 'en',
  'ইংলিশ': 'en',
  'হিন্দি': 'hi',
  'আরবি': 'ar',
  'উর্দু': 'ur',
  'ফারসি': 'fa',
  'জাপানি': 'ja',
  'চীনা': 'zh',
  'কোরিয়ান': 'ko',
  'ফরাসি': 'fr',
  'জার্মান': 'de',
  'স্প্যানিশ': 'es',
  'ইতালীয়': 'it',
  'রুশ': 'ru',
  'মালয়': 'ms',
};

/// Which language [text] is probably in, from its letters alone. Latin letters
/// count as English, because they tell too little.
String guessLanguage(String text) => _script(text) ?? 'en';

/// Whether [text] can be in the language [code], as far as its letters tell:
/// `hello` cannot be Bengali, but it could be Spanish.
bool couldBe(String code, String text) {
  final wanted = _sameLetters[code] ?? code;
  final found = _script(text);
  return found == null ||
      found == wanted ||
      code == 'ja' && found == 'zh' ||
      !_scripts.any((script) => script.$3 == wanted);
}

String? _script(String text) {
  final counts = <String, int>{};
  for (final rune in text.runes) {
    for (final (from, to, code) in _scripts) {
      if (rune < from || rune > to) continue;
      counts[code] = (counts[code] ?? 0) + 1;
      break;
    }
  }
  // Japanese mixes its own letters with Chinese ones.
  if (counts.containsKey('ja')) counts.remove('zh');
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// All numbers in [text], whatever digits it uses.
List<double> numbersIn(String text) {
  final plain = StringBuffer();
  for (final rune in text.runes) {
    final zero = _zeros.where((z) => rune >= z && rune < z + 10).firstOrNull;
    plain.writeCharCode(zero == null ? rune : 0x30 + rune - zero);
  }
  return [
    for (final m in RegExp(
      r'\d+(?:\.\d+)?',
    ).allMatches('$plain'.replaceAll(RegExp(r'(?<=\d),(?=\d\d)'), '')))
      double.parse(m[0]!),
  ];
}

const _names = {
  'af': ['afrikaans'],
  'am': ['amharic'],
  'ar': ['arabic', 'العربية'],
  'as': ['assamese'],
  'az': ['azerbaijani'],
  'bg': ['bulgarian'],
  'bn': ['bengali', 'bangla', 'বাংলা'],
  'bs': ['bosnian'],
  'ca': ['catalan'],
  'cs': ['czech'],
  'da': ['danish'],
  'de': ['german', 'deutsch'],
  'el': ['greek'],
  'en': ['english'],
  'es': ['spanish', 'español'],
  'et': ['estonian'],
  'eu': ['basque'],
  'fa': ['persian', 'farsi'],
  'fi': ['finnish'],
  'fil-PH': ['filipino', 'tagalog'],
  'fr': ['french', 'français'],
  'ga': ['irish'],
  'gl': ['galician'],
  'gu': ['gujarati'],
  'ha': ['hausa'],
  'he': ['hebrew'],
  'hi': ['hindi', 'हिन्दी'],
  'hr': ['croatian'],
  'hu': ['hungarian'],
  'hy': ['armenian'],
  'id': ['indonesian'],
  'ig': ['igbo'],
  'is': ['icelandic'],
  'it': ['italian', 'italiano'],
  'ja': ['japanese'],
  'ka': ['georgian'],
  'kk': ['kazakh'],
  'km': ['khmer', 'central khmer'],
  'kn': ['kannada'],
  'ko': ['korean'],
  'lo': ['lao'],
  'lt': ['lithuanian'],
  'lv': ['latvian'],
  'mk': ['macedonian'],
  'ml': ['malayalam'],
  'mn': ['mongolian'],
  'mr': ['marathi'],
  'ms': ['malay'],
  'my': ['burmese'],
  'ne': ['nepali'],
  'nl': ['dutch'],
  'no': ['norwegian'],
  'pa': ['punjabi'],
  'pl': ['polish'],
  'ps': ['pashto'],
  'pt': ['portuguese'],
  'ro': ['romanian'],
  'ru': ['russian'],
  'si': ['sinhala'],
  'sk': ['slovak'],
  'sl': ['slovenian'],
  'so': ['somali'],
  'sq': ['albanian'],
  'sr': ['serbian'],
  'sv': ['swedish'],
  'sw': ['swahili'],
  'ta': ['tamil'],
  'te': ['telugu'],
  'th': ['thai'],
  'tr': ['turkish'],
  'uk': ['ukrainian'],
  'ur': ['urdu'],
  'uz': ['uzbek'],
  'vi': ['vietnamese'],
  'yo': ['yoruba'],
  'zh': ['chinese', 'mandarin'],
  'zu': ['zulu'],
};

/// The first and last letter of a script, and the language it stands for.
const _scripts = [
  (0x41, 0x5a, 'en'),
  (0x61, 0x7a, 'en'),
  (0xc0, 0x24f, 'en'),
  (0x370, 0x3ff, 'el'),
  (0x400, 0x52f, 'ru'),
  (0x530, 0x58f, 'hy'),
  (0x590, 0x5ff, 'he'),
  (0x600, 0x6ff, 'ar'),
  (0x900, 0x97f, 'hi'),
  (0x980, 0x9ff, 'bn'),
  (0xa00, 0xa7f, 'pa'),
  (0xa80, 0xaff, 'gu'),
  (0xb80, 0xbff, 'ta'),
  (0xc00, 0xc7f, 'te'),
  (0xc80, 0xcff, 'kn'),
  (0xd00, 0xd7f, 'ml'),
  (0xd80, 0xdff, 'si'),
  (0xe00, 0xe7f, 'th'),
  (0xe80, 0xeff, 'lo'),
  (0x1000, 0x109f, 'my'),
  (0x10a0, 0x10ff, 'ka'),
  (0x1100, 0x11ff, 'ko'),
  (0x1200, 0x137f, 'am'),
  (0x1780, 0x17ff, 'km'),
  (0x3040, 0x30ff, 'ja'),
  (0x4e00, 0x9fff, 'zh'),
  (0xac00, 0xd7af, 'ko'),
];

/// Languages that are written with the letters of another one. Those that are
/// not here or above, such as Spanish and Serbian, are never ruled out.
const _sameLetters = {
  'as': 'bn',
  'bg': 'ru',
  'fa': 'ar',
  'mk': 'ru',
  'mr': 'hi',
  'ne': 'hi',
  'ps': 'ar',
  'uk': 'ru',
  'ur': 'ar',
};

/// The digit zero of each script that has its own digits.
const _zeros = [
  0x660, 0x6f0, 0x966, 0x9e6, 0xa66, 0xae6, 0xbe6, 0xc66, 0xce6, 0xd66, //
  0xe50, 0xed0, 0x1040, 0x17e0, 0xff10,
];
