/// The words of a search, for names that people write in many ways: without
/// regard to case, accents, dots, spaces and the order of the words, and with
/// the usual spellings of Indian names taken as one ("Sankranthi", "Sankranti").
class SearchWords {
  SearchWords(String query) : _words = _wordsOf(query);

  final List<_Word> _words;
  late final _Word _joined = (
    plain: _words.map((_Word word) => word.plain).join(),
    sound: _words.map((_Word word) => word.sound).join(),
  );

  bool get isEmpty => _words.isEmpty;

  /// Whether there is something like "2027" besides a name.
  late final bool hasYear = _words.any((_Word w) => _isYear.hasMatch(w.plain)) &&
      _words.any((_Word w) => !_isNumber.hasMatch(w.plain));

  /// Whether all the words are in [text].
  bool isIn(String text) => isInText(SearchText(text));

  /// With [year], that may be one of the words.
  bool isInText(SearchText text, {int? year}) {
    if (isEmpty) return false;
    return _words.every((_Word wanted) =>
            text._words.any((_Word word) => _isLike(word, wanted)) ||
            year != null && hasYear && '$year'.startsWith(wanted.plain)) ||
        _isJoined(text, _joined.plain, (_Word word) => word.plain) ||
        _isJoined(text, _joined.sound, (_Word word) => word.sound);
  }

  static bool _isLike(_Word word, _Word wanted) {
    // As it is written, so that nothing goes away while it is being typed.
    if (word.plain.startsWith(wanted.plain)) return true;
    // Not "pi" in "spirit".
    if (wanted.plain.length > 3 && word.plain.contains(wanted.plain)) {
      return true;
    }
    // Little is left of short words: "Ann" would be in "and", "Lee" in "list".
    final int length = wanted.sound.length;
    return length > 3 &&
        (word.sound == wanted.sound ||
            // Nor "Harry" in "Haryana".
            (length > 4 || !_twice.hasMatch(wanted.plain)) &&
                word.sound.startsWith(wanted.sound) ||
            length > 4 && word.sound.contains(wanted.sound));
  }

  /// "APJ" for "A. P. J.", and "Eid ul Fitr" as one word. From the beginning of
  /// a word. A short name must not come together from others: "Ada" in "a day",
  /// "Ina" in "in a".
  static bool _isJoined(
      SearchText text, String wanted, String Function(_Word word) of) {
    if (wanted.length < 3) return false;
    for (int first = 0; first < text._words.length; first++) {
      String rest = wanted;
      int initials = 0;
      for (int i = first; i < text._words.length; i++) {
        final String word = of(text._words[i]);
        if (rest.length <= word.length) {
          if (!word.startsWith(rest)) break;
          if (word.length == 1) initials++;
          if (initials > 1 ||
              wanted.length > 5 ||
              wanted.length == 5 && rest == word) {
            return true;
          }
          break;
        }
        if (!rest.startsWith(word)) break;
        if (word.length == 1) initials++;
        rest = rest.substring(word.length);
      }
    }
    return false;
  }
}

/// A text to search in, prepared once.
class SearchText {
  SearchText(String text) : _words = _wordsOf(text);

  final List<_Word> _words;
}

/// A word as it is written, and as it sounds.
typedef _Word = ({String plain, String sound});

final RegExp _isYear = RegExp(r'^(1|2)\d{0,3}$');
final RegExp _isNumber = RegExp(r'^\d+$');
final RegExp _apart = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
final RegExp _twice = RegExp(r'([a-z])\1');

List<_Word> _wordsOf(String text) {
  final StringBuffer plain = StringBuffer();
  for (final int rune in text.toLowerCase().runes) {
    final String letter = String.fromCharCode(rune);
    // "Mum's" is one word.
    if (letter == '\'' || letter == '\u2019') continue;
    plain.write(_letters[letter] ?? letter);
  }
  return <_Word>[
    for (final String word in plain.toString().split(_apart))
      if (word.isNotEmpty) (plain: word, sound: _sound(word)),
  ];
}

/// "Shivaratri" and "Sivarathri", "Diwali" and "Divali", "Holee" and "Holi".
String _sound(String word) => word
    .replaceAll('th', 't')
    .replaceAll('sh', 's')
    .replaceAll('w', 'v')
    .replaceAll('ee', 'i')
    .replaceAll('oo', 'u')
    .replaceAllMapped(_twice, (Match m) => m[1]!);

const Map<String, String> _letters = <String, String>{
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'å': 'a', 'ã': 'a', 'ą': 'a', //
  'ă': 'a', 'ā': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ě': 'e',
  'ę': 'e', 'í': 'i', 'ï': 'i', 'î': 'i', 'ī': 'i', 'ó': 'o', 'ö': 'o',
  'ô': 'o', 'ø': 'o', 'ő': 'o', 'õ': 'o', 'ō': 'o', 'ú': 'u', 'ü': 'u',
  'û': 'u', 'ů': 'u', 'ū': 'u', 'ñ': 'n', 'ń': 'n', 'ç': 'c', 'č': 'c',
  'ć': 'c', 'ř': 'r', 'š': 's', 'ś': 's', 'ž': 'z', 'ż': 'z', 'ł': 'l',
  'ý': 'y', 'ß': 'ss',
};

/// What else a great day is called, by the begin of its series. All that fit
/// count.
const Map<String, String> _otherNames = <String, String>{
  'eclipse-sun': 'solar eclipse, sun eclipse, surya grahan, surya grahanam',
  'eclipse-moon':
      'lunar eclipse, moon eclipse, blood moon, chandra grahan, chandra '
          'grahanam',
  'kumbh': 'kumbh mela, maha kumbh mela, kumbha mela, kumbhamela, simhastha',
  'pushkaralu': 'pushkaram, river festival',
  'pushkaralu-ganga': 'ganges',
  'pushkaralu-kaveri': 'cauvery',
  'pushkaralu-sindhu': 'indus',
  'mahamaham': 'kumbakonam, mahamagam',
  'medaram-jatara': 'sammakka saralamma jathara',
  'mahamastakabhisheka': 'gomateshwara, bahubali',
  'neelakurinji': 'kurinji',
  'ugadi': 'yugadi, telugu new year, kannada new year',
  'gudi-padwa': 'marathi new year',
  'rama-navami': 'ram navami, ramnavami',
  'hanuman-jayanti': 'anjaneya',
  'akshaya-tritiya': 'akha teej',
  'buddha-purnima': 'vesak, buddha jayanti',
  'rath-yatra': 'ratha yatra, jagannath',
  'varalakshmi-vratam': 'varamahalakshmi, vara lakshmi, vratham',
  'raksha-bandhan': 'rakhi, rakhi purnima',
  'janmashtami': 'krishnashtami, gokulashtami, krishna jayanthi',
  'ganesh-chaturthi': 'ganesh chaturthi, vinayaka chaturthi, ganesha, vinayagar',
  'anant-chaturdashi': 'ganesh visarjan, nimajjanam',
  'navratri': 'navaratri, golu, bommala koluvu',
  'durga-puja': 'pujo, durga pooja',
  'dasara': 'dussehra, dasera, vijayadashami, vijaya dashami, dushera',
  'diwali': 'deepavali, deepawali, dipawali, lakshmi puja, festival of lights',
  'naraka-chaturdashi': 'chhoti diwali, choti diwali',
  'govardhan-puja': 'padwa, annakut',
  'bhai-dooj': 'bhau beej, bhai phota, bhai tika',
  'chhath-puja': 'chath',
  'dev-deepawali': 'kartik purnima, karthika pournami, dev diwali',
  'guru-nanak-jayanti': 'gurpurab',
  'vasant-panchami': 'basant panchami, saraswati puja, sri panchami',
  'maha-shivaratri': 'mahashivratri, shivratri, shivarathri',
  'holi': 'festival of colours, colors, dolyatra',
  'sankranti': 'makar sankranti, makara sankranthi, uttarayan, maghi',
  'pongal': 'thai pongal',
  'tamil-new-year': 'puthandu, varusha pirappu',
  'vishu': 'kerala new year, malayalam new year',
  'vaisakhi': 'baisakhi, punjabi new year',
  'pohela-boishakh': 'poila baisakh, bengali new year',
  'onam': 'thiruvonam',
  'ramadan': 'ramzan, ramazan',
  'eid-al-fitr': 'eid ul fitr, ramzan eid, id',
  'eid-al-adha': 'eid ul adha, bakrid, bakra eid, bakr id',
  'ashura': 'muharram, moharram',
  'milad': 'mawlid, eid e milad, prophets birthday',
  'christmas': 'xmas',
  'lunar-new-year': 'chinese new year',
  'parsi-new-year': 'navroz, nowruz',
  'meteors': 'meteor shower, shooting stars',
};

/// The [series] of a great day in words, with all other names of it.
String namesOfSeries(String series) => <String>[
      series.replaceAll('-', ' '),
      for (final MapEntry<String, String> e in _otherNames.entries)
        if (series == e.key || series.startsWith('${e.key}-')) e.value,
    ].join(', ');
