import 'care_suggestions.dart';
import 'models/care_task.dart';

/// Why words of a line that say when could not be followed.
enum CareDoubt {
  /// Several days, which one reminder cannot have: "on Mondays and Fridays".
  days,

  /// Only when it is needed, which has no time at all: "SOS".
  needed,

  /// Everything else, such as "every few days".
  words,
}

/// What one line such as "flea treatment every month at 8" says about a
/// reminder. Only a guess, so it must be shown before it is saved. People take
/// medicine by it: what is not clear is said in [unsureTimes], [guessesTimes],
/// [guessesRhythm] and [unclear], and never left out in silence.
class CareLine {
  const CareLine._({
    required this.title,
    this.every,
    this.unit,
    this.times,
    this.start,
    this.until,
    this.isByCalendar = false,
    this.unsureTimes = const <int>{},
    this.guessesTimes = false,
    this.guessesRhythm = false,
    this.unclear = const <String, CareDoubt>{},
  });

  /// Without the words for the rhythm. Empty if there are no others.
  final String title;

  /// Both or none of them.
  final int? every;
  final CareUnit? unit;

  /// In minutes after midnight, in order. Null if none was named.
  final List<int>? times;

  /// The first day, for example the next Monday, or the first moment for hours.
  /// What comes on the last day of each month begins on a 31st, which can be
  /// over already.
  final DateTime? start;

  /// The last day, for "for 7 days".
  final DateTime? until;

  /// Whether it names a day, such as "on Mondays", which has to stay the same.
  final bool isByCalendar;

  /// Those of [times] that could also be meant twelve hours earlier or later.
  final Set<int> unsureTimes;

  /// Whether some of [times] stand for words such as "at night" or "twice a day".
  final bool guessesTimes;

  /// Whether only a day was named, "on 5 March", and not that it comes again.
  final bool guessesRhythm;

  /// The words that say when, but that no reminder can follow or that were not
  /// understood. Mostly they stay in [title].
  final Map<String, CareDoubt> unclear;

  bool get hasRhythm => unit != null;

  /// [uses24Hours] is how the phone shows the time: there "3:00" is at night.
  static CareLine read(String line, DateTime now, {bool uses24Hours = false}) =>
      _Reader(line, now, uses24Hours: uses24Hours).read();
}

/// Stands where words were taken out, so that nothing across it seems to belong
/// together.
const String _gap = '\u0001';

const List<String> _digits = <String>[
  'one|ek|okati', 'two|do|rendu', 'three|teen|moodu|mudu', //
  'four|cha+r|nalugu', 'five|pa+nch|aidu', 'six|che+|chhe+|aaru',
  'seven|sa+t|edu', 'eight|a+th|enimidi', 'nine|nau|tommidi',
  'ten|das|dus|padi', 'eleven|gya+rah', 'twelve|ba+rah',
];
final String _numberWord = _digits.join('|');
final String _number = '(?:\\d{1,3}|$_numberWord)';

const List<String> _units = <String>[
  r'hours?|hrs?|ghant[ae]|ghanton|gantal[ua]|gantalaku|gantalaki',
  r'days?|din|dino[mn]?|roju(?:lu|la)?',
  r'weeks?|wks?|haft[ae]|hafton|varam|va+ralu',
  r'months?|mahin[ae]|mahino[mn]?|nela|nelalu',
  r'years?|yrs?|sa+l|sa+lon|samvatsaram',
];
final String _unit = '(?:${_units.join('|')})';
const String _every = '(?:every single|every|each|har|prat[ih]+i?)';
const String _each = '(?:an?|per|every|each|in an?|in|har|/)';
const String _count = '(?:x|×|times?|ba+r|sa+rlu)';

const String _longDay = '(?:monday|tuesday|wednesday|thursday|friday|saturday|'
    'sunday|'
    'somw?va+r|somwa+r|mangalw?va+r|mangalwa+r|budhw?va+r|budhwa+r|guruva+r|'
    'guruwa+r|veerva+r|brihaspativa+r|shukrava+r|shukrawa+r|shaniva+r|'
    'shaniwa+r|raviva+r|raviwa+r|itva+r|itwa+r|'
    'somava+ram|mangalava+ram|budhava+ram|guruva+ram|sh?ukrava+ram|'
    'sh?aniva+ram|a+diva+ram)';
const String _anyDay = '(?:$_longDay|mon|tues?|wed|thu(?:rs?)?|fri|sat|sun)';
const List<String> _dayStarts = <String>[
  'mon|som', 'tue|mang', 'wed|budh', 'thu|guru|veer|brih', //
  'fri|sh?uk', 'sat|sh?an', 'sun|rav|it|a+d',
];

const List<String> _months = <String>[
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];
const String _month =
    r'(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
    r'aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|'
    r'dec(?:ember)?)';

/// "5 March 2028", but not the "50" of "5 March 50 rupees".
const String _year = r"(?:,? ?(?:19|20|21)\d\d(?![\w:]| ?(?:hrs|hours))|"
    r"(?:[/-]'?\d\d| (?:'\d\d|2[5-9]|[3-9]\d))(?=\s*(?:$|[,;)@\u0001]|"
    r"(?:at|by|in|on|from|for|around|to|till?|until|every|each|daily|weekly|"
    r"monthly|yearly)\b|\d{1,2}(?:[:.]\d\d)? ?(?:[ap]\.?m|baje)\b|"
    r"\d{1,2}:\d\d|"
    '$_anyPart\\b)))';
const String _nth = r'(?:\d{1,2}(?:st|nd|rd|th))';
const String _date = '(?:\\d{1,2}(?:st|nd|rd|th)?(?: of |[ /-])?$_month$_year?|'
    '$_month[ -]?\\d{1,2}(?:st|nd|rd|th)?(?![\\d:]| ?[ap]\\.?m\\b)$_year?)';
const String _numbers =
    r'(?:\d{1,2}/\d{1,2}/(?:\d{4}|\d\d)|\d{1,2}-\d{1,2}-(?:\d{4}|\d\d)|'
    r'\d{1,2}\.\d{1,2}\.(?:\d{4}|\d\d)|\d{4}-\d{1,2}-\d{1,2})';
const String _shortDate = r'(?:\d{1,2}[/-]\d{1,2}(?![/-]?\d))';
const String _endOfMonth = '(?:(?:the )?last (?:day|date) of (?:the|this) month|'
    '(?:the )?end of (?:the|this) month|(?:the )?month[- ]?end)';

/// A single day in any form.
const String _aDay = '(?:$_date|$_numbers|$_shortDate|day after tomorrow|today|'
    'tomorrow|aaj|kal|parson?|repu|repati|(?:next |this |coming )?$_anyDay|'
    '$_nth(?: of (?:this|the|next) month)?|$_endOfMonth)';

const String _clock = r'\d{1,2}(?:[:.][0-5]\d)?(?: ?[ap]\.?m\b\.?)?';
const String _surely = '(?: ?[ap]\\.?m\\b\\.?| ?(?:baje|o\'?clock))';

/// What may follow words for a time that have no "at" before them.
const String _end = '(?=\\s*(?:\$|[,;.)&+/$_gap\uE000-\uF8FF]|(?:and|aur|or|'
    'mariyu|with|after|before|for|from|till?|until|khane|ke|only|sharp)\\b))';

const String _anyPart =
    r'(?:mornings?|subah|savere|sawere|uda?yam|poddunn?a|poddunne|'
    r'noon|mid ?day|afternoons?|dopa?ha?r|dopeher|madhya+h?nam|'
    r'evenings?|sha+m|sa+yanth?ram|'
    r'nights?|tonight|ra+t|ra+th?ri|bed ?time|mid ?night)';

/// "1 tablet", "10 units" and "one and a half", which are no times.
const String _doseUnits = r'(?:tablets?|tabs?|pills?|caps?|capsules?|drops?|'
    r'puffs?|units?|doses?|spoons?|goli(?:ya+n)?|ml|iu)';
final String _dose = '(?:(?:\\d{1,3}(?:[./]\\d{1,2})?|half|$_numberWord)'
    '(?: ?(?:and )?(?:an? )?half)?(?: ?$_doseUnits)?)';

/// What is counted in high numbers: "insulin 10" is no 10 o'clock.
final RegExp _measured = _words('insulin|\\d* ?(?:units?|iu|drops?|puffs?|ml|spoons?)');

/// "First" to "thirty-first", in order.
const List<String> _ordinals = <String>[
  'first|pa?e?hli', 'second|doosri|dusri', 'third|teesri|tisri', 'fourth',
  'fifth', 'sixth', 'seventh', 'eighth', 'ninth', 'tenth', 'eleventh',
  'twelfth', 'thirteenth', 'fourteenth', 'fifteenth', 'sixteenth',
  'seventeenth', 'eighteenth', 'nineteenth', 'twentieth', //
  'twenty[- ]first', 'twenty[- ]second', 'twenty[- ]third', 'twenty[- ]fourth',
  'twenty[- ]fifth', 'twenty[- ]sixth', 'twenty[- ]seventh', 'twenty[- ]eighth',
  'twenty[- ]ninth', 'thirtieth', 'thirty[- ]first', //
];
final String _ordinal = '(?:${_ordinals.reversed.join('|')})';

RegExp _words(String pattern) =>
    RegExp('(?<![\\w-])(?:$pattern)(?![\\w-])', caseSensitive: false);

/// The whole of a text, for telling what was found.
bool _isAll(String pattern, String text) =>
    RegExp('^(?:$pattern)\$', caseSensitive: false).hasMatch(text);

final RegExp _begin = RegExp(
    r'^\s*(?:please )?(?:remind me|set (?:a |an )?(?:reminder|alarm)) '
    r'(?:to |of |about |for )?',
    caseSensitive: false);

/// Words that make a line one about medicine. Then "BD" is no birthday, and
/// "night" at its end is a time.
final RegExp _medicine = _words(r'medicines?|medication|meds|medicament|tabs?|'
    r'tablets?|pills?|caps?|capsules?|syrup|drops?|dawa+(?:i|iya+n)?|dava+i?|'
    r'goli(?:ya+n)?|mandu(?:lu)?|ma+tra(?:lu)?|insulin|injections?|antibiotics?|'
    r'vitamins?|inhaler|puffs?|ointment|cream|dose|doses|supplements?|'
    r'omega|fish oil|multi ?vitamins?|zinc|biotin|kadha|'
    r'\d+ ?(?:mg|mcg|ml|iu|units?)|(?:before|after) (?:food|meals?|eating)|'
    r'khane ke ba+d|khane se pehle|empty stomach|bp|thyroid|sugar|steroid|'
    r'crocin|dolo|calpol|paracetamol|combiflam|ibuprofen|aspirin|ecosprin|'
    r'metformin|glycomet|thyronorm|eltroxin|telma|telmisartan|amlodipine|'
    r'atorvastatin|azithromycin|amoxicillin|augmentin|cetirizine|montair|pan ?d|'
    r'pan ?40|pantoprazole|omez|omeprazole|rantac|shelcal|calcium|iron|folic|'
    r'methotrexate|warfarin|prednisolone|levothyroxine');
final RegExp _eye = _words('eyes?|a+nkh');

/// "File TDS" is about tax, and "OD interest" about a bank.
final RegExp _money = _words(r'tax|taxes|file|filing|pay|payment|returns?|'
    r'deposit|challan|certificates?|refund|interest|account|loan|limit|bank|'
    r'form|salary|gst|gift');
final RegExp _doses = RegExp(
    r'(?<![\w.+/-])([0-4]) ?[-–+] ?([0-4]) ?[-–+] ?([0-4])(?: ?[-–+] ?([0-4]))?'
    r'(?![\w+/-]|\.\d)');
final RegExp _short = _words(r'(?:O\.?D|B\.?D|B\.?I\.?D|T\.?D\.?S|T\.?I\.?D|'
    r'Q\.?I\.?D|Q\.?D\.?S)\b\.?');

/// At bedtime, which can stand beside the others: "OD HS".
final RegExp _bedtime = _words(r'H\.?S\b\.?');

final RegExp _sos = _words(r'S\.?O\.?S\b\.?|PRN');
final RegExp _needed = _words(
    r'(?:only )?(?:as and when|as|if|when|whenever) (?:needed|required|necessary)|'
    r'(?:only )?(?:if|when|for|in case of) (?:there is |i have |in )?'
    r'(?:fever|pain|headache|acidity|cough|cold|vomiting)|'
    r'(?:jab |agar )?zar[ou]+rat (?:ho|pade|padne par)|avasaram (?:unte|aithe)');

/// Several days of a week, in a row or as a list.
final RegExp _manyDays = _words('(?:(?:on|only on|every|each|har|from|$_every) )?'
    '${_anyDay}s?(?:(?: ?[,/&+–-] ?(?:and |& )?| (?:and|aur|to|thru|through|till|'
    'or|&) | )(?:(?:on|every|each|har) )?${_anyDay}s?)+|'
    '(?:(?:on|every|each|only on|all) )?(?:weekdays|weekends|working days?)|'
    '(?:on|every|each) (?:weekday|weekend)|weekday(?= $_anyPart)|MWF');
final RegExp _exceptDays = _words(
    '(?:except|excluding|but not|other than|leaving)(?: on| for| every)? '
    '(?:the )?(?:${_anyDay}s?|weekends?|weekdays?|holidays?)'
    '(?:(?: ?[,/&] ?| and )${_anyDay}s?)*');

/// "Every second Saturday" is the second of the month for a bank, and every
/// other one for somebody else.
final RegExp _nthWeekday = _words('(?:(?:on|every|the|each) )*'
    '(?:first|second|third|fourth|fifth|last|[1-5](?:st|nd|rd|th))'
    '(?: (?:and|&) (?:second|third|fourth|last|[1-5](?:st|nd|rd|th)))? '
    '${_anyDay}s?(?: (?:of |in )?(?:the|each|every) month)?');
final RegExp _manyDates = _words('(?:on )?(?:the )?(?:'
    '$_nth(?:(?: ?[,&-] ?| and | to )(?:the )?$_nth)+'
    '(?: (?:of )?(?:the |each |every )?month)?|'
    '\\d{1,2}(?:st|nd|rd|th)?(?:(?: ?[,&-] ?| and | to | aur )\\d{1,2}'
    '(?:st|nd|rd|th)?)+ (?:(?:of )?(?:the|each|every) month|ta+ri+kh|monthly)|'
    '$_date(?:(?: ?[,&] ?| and )$_date)+)');
final String _times = '(?:once|twice|thrice|$_number ?$_count)';
final RegExp _timesALongTime = _words('($_times) (?:$_each ?(?:alternate |other |second )?(?:$_number )?)?'
    '($_unit|weekly|monthly|yearly|$_longDay)(?: (?:mein|me|lo))?|'
    '(?:$_every |in a )?'
    '(?:${_units[2]}|${_units[3]}|${_units[4]}|weekly|monthly|yearly)'
    '(?: (?:mein|me|lo))? ($_times)');

/// "3 days a week" and "for 5 days every month".
final RegExp _daysInEach = _words('(?:for )?$_number days (?:$_each|of) ?(?:the )?'
    '(?:$_number )?(?:${_units[2]}|${_units[3]}|${_units[4]})');
final RegExp _strangeRhythm = _words(
    '$_every (?:\\d+ ?(?:-|–|to|or) ?\\d+ $_unit|(?:$_number |half (?:an? )?|'
    'few )?(?:minutes?|mins?|half[- ]hour|hour and a half)|'
    '0+ $_unit|(?:few|couple of|some|so many) $_unit|now and then|so often)|'
    '(?:$_number )?minutes? once|every ?now and then|'
    '\\d+ ?(?:-|–|to) ?\\d+ times (?:a |per )?$_unit|'
    'for \\d+(?:\\.\\d+| ?(?:-|–|to|or) ?\\d+|(?: $_unit)? and (?:a )?half) ?$_unit|'
    'before (?:$_date|$_numbers|$_clock)|$_anyPart or (?:at )?$_anyPart|'
    'bi-?(?:weekly|monthly|annual(?:ly)?)|semi-?(?:weekly|monthly)|'
    '$_every $_month(?! ?\\d)|(?:in|by) $_month(?: ?(?:19|20|21)\\d\\d|(?! ?\\d))');
final RegExp _clockRange = _words(
    'between $_clock ?(?:and|to|-|–) ?$_clock(?:$_surely)?|'
    "(?:from|at) $_clock(?: ?(?:baje|o'?clock))? ?(?:to|till|until|-|–|se)"
    " ?$_clock(?:$_surely)?(?! ?(?:of )?$_month)(?! ?$_unit)|"
    '$_clock ?(?:to|till|until|se|-|–) ?\\d{1,2}(?:[:.][0-5]\\d)?$_surely|'
    '(?:at )?$_clock or (?:at )?$_clock(?:$_surely)?|'
    '(?:until|till|upto|up to) \\d{1,2}(?:[:.][0-5]\\d)?$_surely|'
    '(?:until|till) (?:the )?$_anyPart');

/// Parts of the day, from which on the usual time of [_usual] is taken.
enum _Part { morning, noon, afternoon, evening, night, midnight }

const Map<_Part, int> _usual = <_Part, int>{
  _Part.morning: 8 * 60,
  _Part.noon: 12 * 60,
  _Part.afternoon: 14 * 60,
  _Part.evening: 20 * 60,
  _Part.night: 22 * 60,
  _Part.midnight: 0,
};

/// When [count] times a day are.
List<int>? _usualTimes(int count) => switch (count) {
      2 => const <int>[8 * 60, 20 * 60],
      3 => const <int>[8 * 60, 14 * 60, 20 * 60],
      4 => const <int>[8 * 60, 12 * 60, 16 * 60, 20 * 60],
      _ => null,
    };

typedef _Moment = ({_Part part, int usual, bool isMeal});

/// Words for a time: a clock such as "at 8:30 pm", or parts of the day.
class _Piece {
  _Piece(this.start, this.end,
      {this.hour = -1,
      this.minute = 0,
      this.half,
      this.isExact = false,
      this.isBare = false,
      this.hasLead = false,
      this.parts = const <_Moment>[],
      required this.isStrong});

  final int start;
  final int end;
  final int hour;
  final int minute;

  /// "a" or "p".
  final String? half;

  /// Whether it can only be one time of the 24 hours.
  final bool isExact;

  /// Whether it is only a number, and whether it has an "at".
  final bool isBare;
  final bool hasLead;

  /// "After lunch and dinner" are two.
  final List<_Moment> parts;

  /// Whether the words alone say that it is a time.
  final bool isStrong;
  bool isTaken = false;

  /// "2 at night" is how much, and not when.
  bool isAmount = false;

  /// Whether it also belongs to the name: "2 in the morning and 1 at night".
  bool stays = false;

  /// What it was found to be, if that is certain.
  int? time;

  bool get isClock => hour >= 0;
  bool get isMeal => parts.any((_Moment m) => m.isMeal);

  /// The first half of the day, as it stands.
  int get plain => hour * 60 + minute;
}

class _Reader {
  _Reader(String line, this.now, {required this.uses24Hours})
      : typed = line
            .replaceAll(RegExp('[\u0001\uE000-\uF8FF]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll(RegExp('[’`]'), "'")
            .trim()
            .replaceFirst(_begin, '');

  final DateTime now;
  final bool uses24Hours;
  final String typed;

  late String rest = typed;
  late final DateTime today = DateTime(now.year, now.month, now.day);
  late final bool isMedicine =
      _medicine.hasMatch(typed) || _doses.hasMatch(typed);

  int? every;
  CareUnit? unit;

  /// How often a day.
  int? count;
  List<_Moment> doses = const <_Moment>[];

  /// The first day, which can be before today, see [CareLine.start].
  DateTime? start;

  /// The text of the last day, and of "for 7 days".
  String? untilText;
  (int, CareUnit)? span;
  bool isByCalendar = false;
  bool guessesRhythm = false;
  bool guessesTimes = false;

  /// The words for the first day, and that day if it is over: "from 28 Dec" of a
  /// course that goes on.
  String? startText;
  DateTime? began;

  /// Whether a dose at bedtime comes on top of [count].
  bool isAlsoAtBed = false;
  Set<int> times = <int>{};
  final Set<int> unsure = <int>{};
  final List<String> kept = <String>[];
  final Map<String, CareDoubt> unclear = <String, CareDoubt>{};

  /// Takes the first of [pattern] out of the line that [use] does not refuse,
  /// and leaves [leave] of it.
  bool take(RegExp pattern, bool Function(RegExpMatch match) use,
      {String Function(RegExpMatch match)? leave}) {
    for (final RegExpMatch match in pattern.allMatches(rest)) {
      if (!use(match)) continue;
      rest = '${rest.substring(0, match.start)} $_gap '
          '${leave == null ? '' : leave(match)}${rest.substring(match.end)}';
      return true;
    }
    return false;
  }

  /// Leaves words of [pattern] in the name, and keeps all that follows away from
  /// them.
  void keep(RegExp pattern, CareDoubt? doubt,
      [bool Function(RegExpMatch match)? test]) {
    rest = rest.replaceAllMapped(pattern, (Match match) {
      final String text = match[0]!;
      if (test != null && !test(match as RegExpMatch)) return text;
      if (doubt != null) unclear[_restored(text).trim()] = doubt;
      kept.add(text);
      return String.fromCharCode(0xE000 + kept.length - 1);
    });
  }

  String _restored(String text) => text.replaceAllMapped(
      RegExp('[\uE000-\uF8FF]'),
      (Match m) => _restored(kept[m[0]!.codeUnitAt(0) - 0xE000]));

  bool rhythm(int? number, CareUnit found) {
    if (unit != null || number == null || number < 1) return false;
    every = number;
    unit = found;
    return true;
  }

  static int? _numberOf(String? text) {
    if (text == null) return null;
    final int? number = int.tryParse(text);
    if (number != null) return number;
    final int i =
        _digits.indexWhere((String words) => _isAll(words, text));
    return i < 0 ? null : i + 1;
  }

  static CareUnit _unitOf(String text) => CareUnit
      .values[_units.indexWhere((String words) => _isAll(words, text))];

  /// 2 for "twice" and "2 times".
  static int? _timesOf(String text) => switch (text.toLowerCase()) {
        'once' => 1,
        'twice' => 2,
        'thrice' => 3,
        final String other => _numberOf(
            RegExp('^$_number', caseSensitive: false).stringMatch(other)),
      };

  static int _weekdayOf(String text) =>
      1 +
      _dayStarts.indexWhere((String starts) =>
          RegExp('^(?:$starts)', caseSensitive: false).hasMatch(text));

  CareLine read() {
    _writeClocks();
    _setAside();
    _readSpans();
    _placeStart();
    _readRhythm();
    _goOn();
    _readDays();
    _readTimes();
    return _result();
  }

  /// "Half past 8", "saade 8 baje", "0830 hrs" and "at eight" as "at 8:30" and
  /// "at 8".
  void _writeClocks() {
    String clock(int minutes) =>
        'at ${minutes ~/ 60}.${'${minutes % 60}'.padLeft(2, '0')}';
    void write(String pattern, String? Function(Match m) text) =>
        rest = rest.replaceAllMapped(
            _words(pattern), (Match m) => text(m) ?? m[0]!);
    write(r'(?:at )?([01]\d|2[0-3])[:.]?([0-5]\d) ?(?:hrs|hours)',
        (Match m) => 'at ${m[1]!.padLeft(2, '0')}:${m[2]}');
    write('(?:at )?(half past|quarter past|quarter to) ($_number)', (Match m) {
      final int? hour = _numberOf(m[2]);
      if (hour == null || hour < 1 || hour > 12) return null;
      return switch (m[1]!.toLowerCase()) {
        'half past' => clock(hour * 60 + 30),
        'quarter past' => clock(hour * 60 + 15),
        _ => clock((hour == 1 ? 13 : hour) * 60 - 15),
      };
    });
    write('(sa+r?dh?e|sava+|sawa+|paune) ($_number)(?: baje)?', (Match m) {
      final int? hour = _numberOf(m[2]);
      if (hour == null || hour < 1 || hour > 12) return null;
      final String word = m[1]!.toLowerCase();
      return clock(word == 'paune'
          ? (hour == 1 ? 13 : hour) * 60 - 15
          : hour * 60 + (word.contains('d') ? 30 : 15));
    });
    String digits(String text) => text.replaceAllMapped(_words(_ordinal), (Match m) {
          final int day =
              1 + _ordinals.indexWhere((String words) => _isAll(words, m[0]!));
          return '$day${switch (day) {
            1 || 21 || 31 => 'st',
            2 || 22 => 'nd',
            3 || 23 => 'rd',
            _ => 'th',
          }}';
        });
    // "On the first of every month", but not "the first Monday of".
    const String month = '(?:month|mahin[ae])';
    write(
        '$_ordinal(?:(?: ?[,&]| and| to)(?: the)? $_ordinal)*'
        '(?=(?: day| date)? (?:(?:of |in )?(?:$_every|the|this|next) $month|monthly)|'
        ' ta+ri+kh| (?:of )?$_month)|'
        '(?:$_every $month|monthly|$month k[ie])(?: on| by| ki| ke)*(?: the)? $_ordinal(?: day| date)?$_end|'
        '(?:on|by)(?: the)? $_ordinal$_end',
        (Match m) => digits(m[0]!));
    write('($_anyPart)-($_anyPart)', (Match m) => '${m[1]} and ${m[2]}');
    write('(dedh|dha+i) baje',
        (Match m) => clock(m[1]!.toLowerCase() == 'dedh' ? 90 : 150));
    write("($_numberWord)( ?(?:baje|o'?clock|[ap]\\.?m\\b\\.?))",
        (Match m) => '${_numberOf(m[1])}${m[2]}');
    write('at ($_numberWord)(?:$_end|(?= (?:in|at|on|$_every|daily|tonight)\\b))', (Match m) => 'at ${_numberOf(m[1])}');
  }

  /// What no reminder can do is not half understood.
  void _setAside() {
    keep(
        _sos,
        CareDoubt.needed,
        (_) =>
            isMedicine ||
            !_words('$_every|daily|weekly|monthly|yearly|on').hasMatch(rest));
    keep(_needed, CareDoubt.needed);
    // The amounts belong to the name, but "1-0-1" is only a rhythm.
    take(_doses, (RegExpMatch m) {
      final List<int> all = <int>[
        for (int i = 1; i <= 4; i++)
          if (m[i] != null) int.parse(m[i]!),
      ];
      if (all.every((int amount) => amount == 0)) return false;
      final List<int> hours = _usualTimes(all.length)!;
      const Map<int, _Part> parts = <int, _Part>{
        8 * 60: _Part.morning,
        12 * 60: _Part.noon,
        14 * 60: _Part.afternoon,
        16 * 60: _Part.evening,
        20 * 60: _Part.evening,
      };
      doses = <_Moment>[
        for (int i = 0; i < all.length; i++)
          if (all[i] > 0)
            (part: parts[hours[i]]!, usual: hours[i], isMeal: false),
      ];
      count = doses.length;
      return rhythm(1, CareUnit.days);
    },
        leave: (RegExpMatch m) =>
            RegExp('[2-4]').hasMatch(m[0]!) ? _keepText(m[0]!) : '');
    keep(_exceptDays, CareDoubt.days);
    keep(_nthWeekday, CareDoubt.days);
    keep(_manyDays, CareDoubt.days, (RegExpMatch m) {
      final Set<int> days = <int>{
        for (final RegExpMatch day in RegExp(_anyDay, caseSensitive: false)
            .allMatches(m[0]!))
          _weekdayOf(day[0]!),
      };
      return days.length != 1 || m[0]!.toLowerCase().contains('week');
    });
    keep(_manyDates, CareDoubt.days);
    keep(_timesALongTime, CareDoubt.days, (RegExpMatch m) {
      if (m[1] == null) return (_timesOf(m[3]!) ?? 2) != 1;
      final int? number = _timesOf(m[1]!);
      final String span = m[2]!;
      final bool isDay = _isAll(_units[1], span);
      // "Twice in 10 days" is no "twice a day".
      final bool isMany =
          _words('$_number $_unit|(?:alternate|other|second) $_unit')
              .hasMatch(m[0]!.substring(m[1]!.length));
      return number != 1 && (!isDay || isMany);
    });
    keep(_daysInEach, CareDoubt.days);
    keep(_strangeRhythm, CareDoubt.words);
    keep(_clockRange, CareDoubt.words);
  }

  String _keepText(String text) {
    kept.add(text);
    return String.fromCharCode(0xE000 + kept.length - 1);
  }

  /// From when, until when and for how long.
  void _readSpans() {
    const String dated = '(?:$_date|$_numbers)';
    take(
        // Two single days were set aside before.
        _words('(?:from |between )?($dated) ?(?:to|till|until|-|–|and) ?($dated)|'
            'from ($_shortDate) ?(?:to|till|until|-|–) ?($_shortDate)'),
        (RegExpMatch m) =>
            _dayOf(m[2] ?? m[4]!, today) != null &&
            _begins(m[1] ?? m[3]!) &&
            _ends(m[2] ?? m[4]!));
    take(
        _words('(?:from )?(\\d{1,2})(?:st|nd|rd|th)? ?(?:to|-|–) ?'
            '(\\d{1,2}(?:st|nd|rd|th)? ?($_month$_year?))'),
        (RegExpMatch m) =>
            start == null &&
            _dayOf(m[2]!, today) != null &&
            _begins(_firstOf(m[1]!, m[2]!, m[3]!)) &&
            _ends(m[2]!));
    take(
        _words('(?:until|till|upto|up to|through|ending on|ending|ends on)'
            '(?: the)? ($_aDay)|($_aDay) (?:tak|varaku)'),
        (RegExpMatch m) => untilText == null && _ends(m[1] ?? m[2]!));
    take(
        _words('(?:starting from|starting on|starting|start from|start on|from|'
            'beginning on|beginning|since|wef|w\\.e\\.f\\.?)(?: the)? ($_aDay)'
            '(?: onwards?)?(?! (?:of )?(?:the |each |every )?month)|'
            '($_aDay) (?:se|onwards?|nundi|nunchi)|(next $_anyDay)'),
        (RegExpMatch m) => start == null && _begins(m[1] ?? m[2] ?? m[3]!));
    take(
        _words('(?:for|x|×) ?(?:the )?(?:next )?(an?|$_number)? ?($_unit)'
            '(?: course| only)?|'
            '($_number)[ -]?($_unit) (?:course|tak|ke liye|pa+tu|only)|'
            '($_number) (rojulu|rojula)'), (RegExpMatch m) {
      final String? number = m[1] ?? m[3] ?? m[5];
      final int? length = number != null && _isAll('an?', number)
          ? 1
          : _numberOf(number);
      return _lasts(length, m[2] ?? m[4] ?? m[6]!);
    });
    if (isMedicine) {
      take(RegExp('(?<![\\w-])($_number) (days|weeks|months|din)$_end',
              caseSensitive: false),
          (RegExpMatch m) =>
              !RegExp('(?:every|each|har|in|after|once)\\s*\$',
                      caseSensitive: false)
                  .hasMatch(rest.substring(0, m.start)) &&
              _lasts(_numberOf(m[1]), m[2]!));
    }
    // "Dentist in 2 weeks" is one day.
    take(_words('(?<!once |times |every )(?:in|after) (an?|$_number) ($_unit)'), (RegExpMatch m) {
      final int? number =
          _isAll('an?', m[1]!) ? 1 : _numberOf(m[1]);
      final CareUnit found = _unitOf(m[2]!);
      if (start != null || number == null || found == CareUnit.hours) {
        return false;
      }
      start = _after(today, number, found);
      return true;
    });
  }

  bool _lasts(int? length, String unitText) {
    final CareUnit found = _unitOf(unitText);
    if (span != null || length == null || length < 1 || found == CareUnit.hours) {
      return false;
    }
    span = (length, found);
    return true;
  }

  bool _begins(String text) {
    final ({DateTime day, bool hasYear})? found = _dayOf(text, today);
    if (found == null) return false;
    start = found.day;
    startText = text;
    isByCalendar = true;
    return true;
  }

  /// "28 to 5 January" begins in December.
  static String _firstOf(String day, String last, String month) {
    final int end = int.parse(RegExp(r'^\d+').stringMatch(last)!);
    if (int.parse(day) <= end || RegExp(r'\d').hasMatch(month)) {
      return '$day $month';
    }
    final int i = _months.indexOf(month.toLowerCase().substring(0, 3));
    return '$day ${_months[(i + 11) % 12]}';
  }

  /// Whether a course that is typed today has begun already: "from 28 December
  /// to 5 January" on 30 December, and not in a year.
  void _placeStart() {
    final String? text = startText;
    if (text == null) return;
    final ({DateTime day, bool hasYear}) next = _dayOf(text, today)!;
    if (next.hasYear) {
      if (next.day.isBefore(today)) began = next.day;
      return;
    }
    final bool isNth = RegExp('^$_nth').hasMatch(text.trim());
    final bool isDate = _isAll('$_date|$_numbers|$_shortDate', text.trim());
    if (!isNth && !isDate || !next.day.isAfter(today)) return;
    final DateTime last = isNth
        ? DateTime(next.day.year, next.day.month - 1, next.day.day)
        : DateTime(next.day.year - 1, next.day.month, next.day.day);
    if (last.day != next.day.day || !last.isBefore(today)) return;
    final int ago = today.difference(last).inDays;
    if (untilText case final String until) {
      final ({DateTime day, bool hasYear})? end = _dayOf(until, today);
      if (end == null ||
          end.day.isBefore(today) ||
          !end.day.isBefore(next.day)) {
        return;
      }
      // Nearly a year is rather a slip: "from 10 to 5 January".
      if (ago > 300) unclear[text] = CareDoubt.words;
    } else if (span case (final int length, final CareUnit of)) {
      if (!_after(last, length, of).isAfter(today)) {
        // It is over, or meant for next time.
        if (ago < 60) unclear[text] = CareDoubt.words;
        return;
      }
    } else if (ago > (isNth ? 7 : 60) ||
        !isMedicine &&
            !_words('$_every|daily|weekly|fortnightly|monthly|yearly|annually|'
                    'quarterly|roz|roju|alternate|once|twice|thrice')
                .hasMatch(rest)) {
      return;
    }
    start = began = last;
  }

  /// From the first day on which it began to the next one from today on, in the
  /// same rhythm.
  void _goOn() {
    final DateTime? first = began;
    if (first == null || start != first || unit == CareUnit.hours) return;
    if (unit == null || unit == CareUnit.days && every == 1) {
      start = today;
      return;
    }
    DateTime next = first;
    for (int i = 1; next.isBefore(today); i++) {
      next = _after(first, i * every!, unit!);
    }
    start = next;
  }

  bool _ends(String text) {
    if (_dayOf(text, today) == null) return false;
    untilText = text;
    return true;
  }

  void _readRhythm() {
    // "Once in 3 months", and "once a day".
    take(
        _words('(?:once|$_number $_count)(?: $_each| every)? ?($_number)? ?'
            '($_unit)|(?:$_every )?($_unit)(?: (?:mein|me|ki|ku|lo))? '
            '(?:once|(?:1|ek|one|oka) ?$_count)|once (daily|weekly|monthly|yearly)|'
            '(daily|weekly|monthly|yearly) once'),
        (RegExpMatch m) {
      bool once(CareUnit found) {
        if (!rhythm(1, found)) return false;
        if (found == CareUnit.days) count = 1;
        return true;
      }

      if (m[4] ?? m[5] case final String adverb) {
        return once(_adverbs[adverb.toLowerCase()]!.$2);
      }
      if (m[3] != null) return once(_unitOf(m[3]!));
      final String text = m[0]!.toLowerCase();
      if (!text.startsWith('once') &&
          _timesOf(text.split(RegExp(' ?$_each? ')).first) != 1) {
        return false;
      }
      return m[1] == null
          ? once(_unitOf(m[2]!))
          : rhythm(_numberOf(m[1]), _unitOf(m[2]!));
    });
    bool often(String text) {
      final int? number = _timesOf(text);
      if (count != null || number == null || number < 1) return false;
      if (unit != null && (unit != CareUnit.days || every != 1)) return false;
      if (number > 1 && _usualTimes(number) == null) return false;
      count = number;
      every = 1;
      unit = CareUnit.days;
      return true;
    }

    take(
        _words('($_times)(?: $_each ?| ?/ ?| )(?:${_units[1]}|daily|roza+na)|'
            '(?:$_every (?:${_units[1]})|a day|per day|daily|roz|roza+na|'
            'everyday|din|roju|rojuki|rojuku)(?: (?:mein|me|ki|ku|lo))? ($_times)'),
        (RegExpMatch m) => often(m[1] ?? m[2]!));
    final bool isAtBed = isMedicine && _bedtime.hasMatch(rest);
    take(_short, (RegExpMatch m) {
      final String text = m[0]!.replaceAll('.', '');
      final String name = text.toUpperCase();
      final bool isSure = isMedicine && !(name == 'OD' && _eye.hasMatch(typed));
      if (!isSure) {
        // The right eye, a birthday, or the tax. Asked only if it could be ours.
        if (text == name &&
            unit == null &&
            !_money.hasMatch(typed) &&
            !_words('$_date|$_every').hasMatch(rest)) {
          unclear[m[0]!] = CareDoubt.words;
        }
        return false;
      }
      return often(switch (name) {
        'OD' => 'once',
        'BD' || 'BID' => 'twice',
        'TDS' || 'TID' => 'thrice',
        _ => '4 times',
      });
    });
    if (isAtBed) {
      isAlsoAtBed = (count ?? 1) > 1;
      if (count == 1 &&
          _words('(?:O\\.?D\\.?|once(?: a day| daily)?) ?(?:and|[&+,]) ?H\\.?S')
              .hasMatch(typed)) {
        // One dose, or one more?
        unclear[typed] = CareDoubt.words;
      }
      rhythm(1, CareUnit.days);
      take(_bedtime, (_) => true, leave: (_) => isAlsoAtBed ? '' : 'at night');
    }
    // "On alternate Mondays".
    take(
        _words('(?:on |$_every )?(?:alternate|alternative|other) '
            '(?:($_unit)|($_anyDay|$_anyPart)s?)'),
        (RegExpMatch m) {
      if (RegExp(r'^other', caseSensitive: false).hasMatch(m[0]!)) return false;
      if (m[1] != null) return rhythm(2, _unitOf(m[1]!));
      return rhythm(
          2,
          _isAll(_anyDay, m[2]!) ? CareUnit.weeks : CareUnit.days);
    },
        leave: (RegExpMatch m) => m[2] == null
            ? ''
            : _isAll(_anyDay, m[2]!)
                ? 'every ${m[2]}'
                : 'at ${m[2]}');
    take(
        _words('(?:e+k|one) din chh?od ?(?:kar|ke)|roju vidichi roju|'
            '$_every (second|2nd|doosre|dusre|third|3rd|teesre|tisre|'
            '\\d{1,3}(?:st|nd|rd|th)) ($_unit)'), (RegExpMatch m) {
      if (m[1] == null) return rhythm(2, CareUnit.days);
      final int number = switch (m[1]!.toLowerCase()) {
        'second' || 'doosre' || 'dusre' => 2,
        'third' || 'teesre' || 'tisre' => 3,
        final String other => int.parse(other.replaceAll(RegExp(r'\D'), '')),
      };
      return rhythm(number, _unitOf(m[2]!));
    });
    take(
        _words('(?:of )?$_every ($_number) ?($_unit)(?: once| okasari| mein ek ba+r)?|'
            'q ?(\\d{1,2}) ?h(?:rs?|ourly)?|'
            // Not the "8 daily" of "at 8 daily".
            '(?<!at |by |[@:.])($_number)[ -]?(hourly|weekly|monthly|yearly)'),
        (RegExpMatch m) {
      if (m[3] != null) return rhythm(int.parse(m[3]!), CareUnit.hours);
      if (m[4] != null) {
        return rhythm(_numberOf(m[4]), _adverbs[m[5]!.toLowerCase()]!.$2);
      }
      return rhythm(_numberOf(m[1]), _unitOf(m[2]!));
    });
    _readDayOfMonth();
    take(
        _words('(?:of |on )?$_every ($_unit)|everyday|all days|$_every quarter|'
            '(?:$_every |on )?quarterly|(?:$_every )?half[- ]?yearly'),
        (RegExpMatch m) {
      final String text = m[0]!.toLowerCase();
      if (text.contains('quarter')) return rhythm(3, CareUnit.months);
      if (text.contains('half')) return rhythm(6, CareUnit.months);
      return rhythm(1, m[1] == null ? CareUnit.days : _unitOf(m[1]!));
    });
    take(_words(_adverbs.keys.join('|')), (RegExpMatch m) {
      final (int number, CareUnit found) = _adverbs[m[0]!.toLowerCase()]!;
      return rhythm(number, found);
    }, leave: (RegExpMatch m) =>
        m[0]!.toLowerCase() == 'nightly' ? 'at night' : '');
    // The time of "every evening at 8" is in the evening.
    take(
        _words('$_every ($_anyPart)'),
        (_) => rhythm(1, CareUnit.days) || unit == CareUnit.days,
        leave: (RegExpMatch m) => 'at ${m[1]}');
    // "Tablet twice".
    if (isMedicine) {
      take(RegExp('(?<![\\w-])($_times)$_end', caseSensitive: false),
          (RegExpMatch m) => often(m[1]!));
    }
  }

  static const Map<String, (int, CareUnit)> _adverbs =
      <String, (int, CareUnit)>{
    'hourly': (1, CareUnit.hours),
    'daily': (1, CareUnit.days),
    'nightly': (1, CareUnit.days),
    'rozana': (1, CareUnit.days),
    'rozaana': (1, CareUnit.days),
    'roz': (1, CareUnit.days),
    'pratidin': (1, CareUnit.days),
    'roju': (1, CareUnit.days),
    'weekly': (1, CareUnit.weeks),
    'fortnightly': (2, CareUnit.weeks),
    'monthly': (1, CareUnit.months),
    'yearly': (1, CareUnit.years),
    'annually': (1, CareUnit.years),
  };

  /// "1st of every month", "every month on 5" and "month end".
  void _readDayOfMonth() {
    const String every = '(?:of |in )?(?:every|each|har|the) (?:month|mahin[ae])';
    final bool isEnd = take(
        _words('(?:on |at |by )?(?:the )?(?:'
            '(?:last (?:day|date)|end)(?: of| in)? (?:every|each|the) month|'
            '(?:every |each )?month[- ]?end|last (?:day|date) monthly)|'
            '$every(?: on| at| by| ke| ki)*(?: the)? '
            '(?:last (?:day|date)|end|a+khri din)|'
            '(?:every )?monthly (?:on )?(?:the )?last (?:day|date)'),
        (RegExpMatch m) {
      if (start != null ||
          unit != null && unit != CareUnit.months) {
        return false;
      }
      _onDay(31, isNamed: RegExp('every|each|har|monthly', caseSensitive: false)
          .hasMatch(m[0]!));
      return true;
    });
    if (isEnd) return;
    const String day = r'(\d{1,2})(?:st|nd|rd|th|va|ve)?';
    bool on(RegExpMatch m, {required bool isNamed}) {
      final int number = int.parse(m[1] ?? m[2]!);
      if (start != null && !isNamed ||
          number < 1 ||
          number > 31 ||
          unit != null && unit != CareUnit.months) {
        return false;
      }
      _onDay(number, isNamed: isNamed);
      return true;
    }

    final bool isFound = take(
        _words('(?:$_every )?(?:on )?(?:the )?$day(?: ta+ri+kh(?: ko)?| day| date)? '
            '(?:$every|monthly)|'
            '(?:$every|monthly)(?: on| by| ki| ke)*(?: the)? $day'
            '(?: ta+ri+kh(?: ko)?)?(?![\\w:.]| ?(?:[ap]\\.?m|baje|$_unit|times?))'),
        (RegExpMatch m) => on(m,
            isNamed: unit != null ||
                !RegExp('of the month|in the month|on the month',
                        caseSensitive: false)
                    .hasMatch(m[0]!) ||
                RegExp('^$_every ', caseSensitive: false).hasMatch(m[0]!)));
    if (isFound) return;
    // Not the "1st" of "on 1st March".
    take(
        _words('(?:on|by|$_every)(?: the)? (\\d{1,2})(?:st|nd|rd|th)'
            '(?! (?:of )?$_month)|(\\d{1,2})(?:st|nd|rd|th)? ta+ri+kh(?: ko)?'),
        (RegExpMatch m) => on(m,
            isNamed: unit != null || !RegExp('^(?:on|by)', caseSensitive: false).hasMatch(m[0]!)));
  }

  void _onDay(int day, {required bool isNamed}) {
    if (unit == null) {
      rhythm(1, CareUnit.months);
      guessesRhythm = !isNamed;
    }
    isByCalendar = true;
    final DateTime from = start ?? today;
    // In a month that has no such day it is the last one, which a start on a
    // shorter day would make of all months.
    if (every == 1 && DateTime(from.year, from.month + 1, 0).day < day) {
      start = DateTime(from.year, from.month - 1, day);
      if (start!.day != day) start = DateTime(from.year, from.month - 2, day);
      return;
    }
    start = _nextNth(day, from);
  }

  static DateTime _nextNth(int day, DateTime from) {
    int month = from.month;
    DateTime next = DateTime(from.year, month, day);
    while (next.isBefore(from) || next.day != day) {
      next = DateTime(from.year, ++month, day);
    }
    return next;
  }

  void _readDays() {
    take(
        _words('(?:$_every )?(?:on |by |dated? )?(?:the )?($_date|$_numbers)'
            '(?: ko)?|(?:on|by) ($_shortDate)'), (RegExpMatch m) {
      if (start != null ||
          unit != null && unit != CareUnit.years && unit != CareUnit.months) {
        return false;
      }
      final ({DateTime day, bool hasYear})? found =
          _dayOf(m[1] ?? m[2]!, today);
      if (found == null) return false;
      start = found.day;
      // "5 March 28 renew passport" can be a year, "5 March 50 rupees" not.
      final RegExpMatch? year = RegExp(r'^ (?:2[5-9]|[3-9]\d)(?![\w:.%/-])')
          .firstMatch(rest.substring(m.end));
      if (!found.hasYear &&
          year != null &&
          !_amount.hasMatch(rest.substring(m.end + year.end))) {
        unclear['${m[1] ?? m[2]}${year[0]}'] = CareDoubt.words;
      }
      // In other years it is the last day of February.
      if (!found.hasYear && start!.month == 2 && start!.day == 29) {
        start = DateTime(start!.year - 4, 2, 29);
      }
      isByCalendar = true;
      if (unit == null) {
        rhythm(1, CareUnit.years);
        guessesRhythm =
            !RegExp('^$_every ', caseSensitive: false).hasMatch(m[0]!);
      }
      // Later than what is over: the next one of the same rhythm.
      while (start!.isBefore(today)) {
        final DateTime later = _after(start!, every!, unit!);
        if (later.day != start!.day) break;
        start = later;
      }
      return true;
    });
    final bool hasDay = take(
        _words('(on|$_every|every) ($_anyDay)(s)?(?: ko)?|($_longDay)(s)|'
            '($_longDay) ko'), (RegExpMatch m) {
      if (start != null && !isByCalendar) return false;
      if (unit != null && unit != CareUnit.weeks) return false;
      final int day = _weekdayOf(m[2] ?? m[4] ?? m[6]!);
      start = _nextWeekday(day, start ?? today);
      isByCalendar = true;
      if (unit == null) {
        rhythm(1, CareUnit.weeks);
        guessesRhythm = m[3] == null &&
            m[5] == null &&
            (m[6] != null || m[1]!.toLowerCase() == 'on');
      }
      return true;
    });
    if (unit == CareUnit.weeks && !hasDay) {
      // "Weekly Sunday 9 pm".
      final bool isNamed = take(
          RegExp('(?<=$_gap\\s*)($_anyDay)s?(?![\\w-])'
              '(?=\\s*(?:at|@|by|in|$_anyPart|\\d)|$_end)',
              caseSensitive: false), (RegExpMatch m) {
        if (start != null && !isByCalendar) return false;
        start = _nextWeekday(_weekdayOf(m[1]!), start ?? today);
        return isByCalendar = true;
      });
      // "Sunday roast every week".
      final Set<int> days = <int>{
        for (final RegExpMatch m in _words(_longDay).allMatches(rest))
          _weekdayOf(m[0]!),
      };
      if (!isNamed && start == null && days.length == 1) {
        start = _nextWeekday(days.single, today);
        isByCalendar = true;
      }
    }
    take(
        _words('(?:on )?(today|tomorrow|day after tomorrow|repu)|aaj|(kal)'
            '(?= (?:$_anyPart|at|$_clock)|\\s*[,$_gap]|\\s*\$)'),
        (RegExpMatch m) {
      if (start != null) return false;
      start = _dayOf(m[0]!.replaceFirst(RegExp('^on ', caseSensitive: false), ''),
              today)
          ?.day;
      return start != null;
    });
    if (start == null && RegExp(r'\btonight\b', caseSensitive: false).hasMatch(rest)) {
      start = today;
    }
  }

  static DateTime _nextWeekday(int day, DateTime from) =>
      DateTime(from.year, from.month, from.day + (day - from.weekday) % 7);

  static DateTime _after(DateTime day, int number, CareUnit unit) =>
      switch (unit) {
        CareUnit.weeks => DateTime(day.year, day.month, day.day + 7 * number),
        CareUnit.months => _clamped(day.year, day.month + number, day.day),
        CareUnit.years => _clamped(day.year + number, day.month, day.day),
        _ => DateTime(day.year, day.month, day.day + number),
      };

  static DateTime _clamped(int year, int month, int day) {
    final int last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day < last ? day : last);
  }

  /// The day that [text] names, the first one from [from] on if it has no year.
  /// Null if there is none, as for 31 April. The day comes before the month, as
  /// people write it in India.
  static ({DateTime day, bool hasYear})? _dayOf(String text, DateTime from) {
    final String name = text.toLowerCase().trim();
    ({DateTime day, bool hasYear})? of(int day, int month, int? year) {
      if (month < 1 || month > 12 || day < 1) return null;
      // In a leap year, as it may be 29 February.
      if (day > DateTime(2024, month + 1, 0).day) return null;
      if (year != null) {
        final DateTime found =
            DateTime(year < 100 ? 2000 + year : year, month, day);
        return found.day == day ? (day: found, hasYear: true) : null;
      }
      DateTime next = DateTime(from.year, month, day);
      for (int year = from.year;
          next.isBefore(from) || next.day != day;
          next = DateTime(++year, month, day)) {}
      return (day: next, hasYear: false);
    }

    ({DateTime day, bool hasYear}) plain(DateTime day) =>
        (day: day, hasYear: false);
    final RegExpMatch? month =
        RegExp('(?<![a-z])$_month(?![a-z])').firstMatch(name);
    if (month != null) {
      final List<int> numbers = <int>[
        for (final RegExpMatch m in RegExp(r'\d+').allMatches(name))
          int.parse(m[0]!),
      ];
      return numbers.isEmpty
          ? null
          : of(
              numbers.first,
              1 + _months.indexOf(month[0]!.substring(0, 3)),
              numbers.elementAtOrNull(1));
    }
    if (_isAll('$_numbers|$_shortDate', name)) {
      final List<String> parts = name.split(RegExp('[/.-]'));
      final List<int> numbers = parts.map(int.parse).toList();
      return parts.first.length == 4
          ? of(numbers[2], numbers[1], numbers[0])
          : of(numbers[0], numbers[1], numbers.elementAtOrNull(2));
    }
    final DateTime now = from;
    DateTime inDays(int days) =>
        DateTime(now.year, now.month, now.day + days);
    switch (name) {
      case 'today' || 'aaj':
        return plain(from);
      case 'tomorrow' || 'kal' || 'repu' || 'repati':
        return plain(inDays(1));
      case 'day after tomorrow' || 'parso' || 'parson':
        return plain(inDays(2));
    }
    if (_isAll(_endOfMonth, name)) {
      return plain(DateTime(from.year, from.month + 1, 0));
    }
    if (RegExp('^$_nth').hasMatch(name)) {
      final int day = int.parse(RegExp(r'^\d+').stringMatch(name)!);
      if (day < 1 || day > 31) return null;
      return plain(_nextNth(
          day,
          name.contains('next month')
              ? DateTime(from.year, from.month + 1)
              : from));
    }
    final String weekday =
        name.replaceFirst(RegExp('^(?:next|this|coming) '), '');
    if (_isAll(_anyDay, weekday)) {
      return plain(_nextWeekday(_weekdayOf(weekday),
          name.startsWith('next') ? inDays(1) : from));
    }
    return null;
  }

  static _Moment _momentOf(String text, {bool isEarly = false}) {
    final String word = text.toLowerCase().replaceAll(RegExp('^12| '), '');
    final _Part part = _isAll('mornings?|subah|sa[vw]ere|ud.*|pod.*', word)
        ? _Part.morning
        : _isAll('noon|midday', word)
            ? _Part.noon
            : _isAll('afternoons?|dop.*|madh.*', word)
                ? _Part.afternoon
                : _isAll('evenings?|sha+m|sa+y.*', word)
                    ? _Part.evening
                    : word == 'midnight'
                        ? _Part.midnight
                        : _Part.night;
    return (
      part: part,
      usual: isEarly && part == _Part.morning ? 6 * 60 : _usual[part]!,
      isMeal: false
    );
  }

  static const String _meal = '(?:breakfast|nashta|lunch|dinner|supper)';

  static _Moment _mealOf(String meal, String before) {
    final bool isBefore = before.toLowerCase().contains(RegExp('before|pre'));
    final bool isAfter = before.toLowerCase().contains(RegExp('after|post'));
    int hour(int early, int then, int late) =>
        (isBefore ? early : isAfter ? late : then) * 60;
    return switch (meal.toLowerCase()) {
      'breakfast' ||
      'nashta' =>
        (part: _Part.morning, usual: hour(7, 8, 9), isMeal: true),
      'lunch' => (part: _Part.afternoon, usual: hour(12, 13, 14), isMeal: true),
      _ => (part: _Part.night, usual: hour(19, 20, 21), isMeal: true),
    };
  }

  /// [hour] of twelve in this [part] of the day, or null if it has none.
  static int? _fit(_Part part, int hour, int minute) {
    final int? found = switch (part) {
      _Part.morning => hour <= 11 ? hour : null,
      _Part.noon || _Part.afternoon => hour == 12
          ? 12
          : hour <= 6
              ? hour + 12
              : null,
      _Part.evening => hour >= 3 && hour <= 11 ? hour + 12 : null,
      _Part.night => hour == 12
          ? 0
          : hour >= 6
              ? hour + 12
              : hour <= 4
                  ? hour
                  : null,
      _Part.midnight => hour == 12 ? 0 : null,
    };
    return found == null ? null : found * 60 + minute;
  }

  static bool _isIn(_Part part, int time) {
    final int hour = time ~/ 60;
    return switch (part) {
      _Part.morning => hour >= 3 && hour < 12,
      _Part.noon || _Part.afternoon => hour >= 11 && hour < 18,
      _Part.evening => hour >= 15,
      _Part.night => hour >= 18 || hour < 5,
      _Part.midnight => hour == 0,
    };
  }

  static final RegExp _clockPiece = RegExp(
      r'(?<![\w.:-])(?<!\d[/+])(?<lead>(?:(?:starting|start|from)(?: at| from)?|at|by|'
      r'around|about|@) ?)?(?<h>\d{1,2})(?:(?<sep>[:.])(?<m>[0-5]\d))?'
      r'(?![\d:%°]|[./-]\d)(?: ?(?<half>[ap])\.?m\b\.?)?'
      "(?<word> ?(?:o'?clock|baje|gantalak[ui]|gantalki|hrs))?"
      r'(?: sharp)?(?: ko\b)?(?!\w)',
      caseSensitive: false);
  static final RegExp _partPiece = _words(
      '(?<prep>(?:(?:early |late )?(?:in|during) the |in |at |this )?'
      '(?:the )?(?:early |late )?)'
      '(?<part>(?:12 ?)?(?:noon|mid ?night)|$_anyPart|before (?:bed|sleep(?:ing)?|going to bed)|'
      'sone se pehle)(?<ko> time| ko| mein| me| lo| pu+ta)?');
  static final RegExp _mealPiece = _words(
      '(?<prep>(?:before|after|with|at|during|pre|post)[ -])?'
      '(?:(?:my|your|the) )?(?<meals>$_meal(?:(?: ?[,&/] ?(?:and )?| and )'
      '$_meal)*)(?: time)?');
  static final RegExp _joined =
      RegExp('^[\\s,&+/–$_gap-]*(?:and|aur|mariyu|phir|then)?[\\s,$_gap]*\$',
          caseSensitive: false);
  static final RegExp _endsHere = RegExp('^$_end', caseSensitive: false);

  /// "At 8 km" is no time.
  static final RegExp _amount = RegExp(
      r'^ ?(?:km|kms|mg|mcg|ml|kg|g|l|percent|tablets?|tabs?|pills?|drops?|'
      r'puffs?|units?|glass(?:es)?|cups?|spoons?|rupees|rs|minutes?|mins?|'
      '$_unit)\\b',
      caseSensitive: false);

  List<_Piece> _pieces() {
    final List<_Piece> found = <_Piece>[
      for (final RegExpMatch m in _clockPiece.allMatches(rest)) _clockOf(m),
      for (final RegExpMatch m in _partPiece.allMatches(rest))
        _Piece(m.start, m.end,
            parts: <_Moment>[
              _momentOf(m.namedGroup('part')!,
                  isEarly: m.namedGroup('prep')!.toLowerCase().contains('early'))
            ],
            isStrong: RegExp(r'\b(?:in|at|during|this) ', caseSensitive: false)
                    .hasMatch(m.namedGroup('prep')!) ||
                m.namedGroup('ko') != null ||
                _isAll('tonight|before .*|sone .*', m.namedGroup('part')!)),
      for (final RegExpMatch m in _mealPiece.allMatches(rest))
        _Piece(m.start, m.end,
            parts: <_Moment>[
              for (final RegExpMatch meal
                  in RegExp(_meal, caseSensitive: false)
                      .allMatches(m.namedGroup('meals')!))
                _mealOf(meal[0]!, m.namedGroup('prep') ?? ''),
            ],
            isStrong: m.namedGroup('prep') != null),
    ]..sort((_Piece a, _Piece b) {
        // "At 12 noon" says more than "at 12".
        final int byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : b.end.compareTo(a.end);
      });
    int end = 0;
    return <_Piece>[
      for (final _Piece piece in found)
        if (piece.start >= end)
          () {
            end = piece.end;
            return piece;
          }(),
    ];
  }

  _Piece _clockOf(RegExpMatch m) {
    final int typedHour = int.parse(m.namedGroup('h')!);
    final String? half = m.namedGroup('half')?.toLowerCase();
    final String? minutes = m.namedGroup('m');
    final String lead = (m.namedGroup('lead') ?? '').trim().toLowerCase();
    final bool isValid =
        typedHour < 24 && (half == null || typedHour >= 1 && typedHour <= 12);
    final bool hasColon = m.namedGroup('sep') == ':';
    final String after = rest.substring(m.end);
    final bool ends = _endsHere.hasMatch(after);
    return _Piece(m.start, m.end,
        hour: isValid ? typedHour : 99,
        minute: int.parse(minutes ?? '0'),
        half: half,
        isBare: half == null &&
            minutes == null &&
            m.namedGroup('word') == null &&
            lead.isEmpty,
        hasLead: lead.isNotEmpty,
        isExact: typedHour > 12 ||
            typedHour == 0 ||
            half == null &&
                (m.namedGroup('h')!.startsWith('0') || uses24Hours && hasColon),
        isStrong: isValid &&
            (half != null ||
                hasColon ||
                m.namedGroup('word') != null ||
                lead.isNotEmpty &&
                    !_amount.hasMatch(after) &&
                    (ends || lead == 'at' || lead == '@')));
  }

  void _readTimes() {
    final List<_Piece> all = _pieces();
    String between(int i) => rest.substring(all[i].end, all[i + 1].start);
    bool isAlone(int i) => RegExp('$_gap\\s*\$')
        .hasMatch(rest.substring(0, all[i].start));
    bool ends(int i) =>
        _endsHere.hasMatch(rest.substring(all[i].end)) ||
        i + 1 < all.length && _joined.hasMatch(between(i));

    /// Whether the clock [c] stands behind the part of the day [p] and fits it.
    /// "Morning 1, night 1" are amounts, and so is the "8" of "insulin 8 in the
    /// evening".
    bool belongs(int p, int c) {
      final _Piece clock = all[c];
      if (clock.hour < 1 || clock.hour > 12 || clock.half != null) return false;
      final int? time = _fit(all[p].parts.last.part, clock.hour, clock.minute);
      return time != null &&
          (clock.hour >= 4 || _isIn(_Part.afternoon, time)) &&
          RegExp('^[\\s,$_gap]*\$').hasMatch(between(p));
    }

    _findAmounts(all, belongs, ends, isAlone);

    /// Whether the parts of the day [i] and [k] make a list, also with how much
    /// each time: "1 morning, 1 noon".
    bool isList(int i, int k) {
      if (i < 0 || k >= all.length) return false;
      final String text = rest.substring(all[i].end, all[k].start);
      return _joined.hasMatch(text) ||
          isMedicine &&
              _joined.hasMatch(text.replaceFirst(_words(_dose), ''));
    }

    int partBefore(int i) =>
        all.lastIndexWhere((_Piece p) => !p.isClock, i - 1);
    int partAfter(int i) {
      final int k = all.indexWhere((_Piece p) => !p.isClock, i + 1);
      return k < 0 ? all.length : k;
    }

    for (int i = 0; i < all.length; i++) {
      all[i].isTaken = all[i].isTaken || all[i].isStrong;
    }
    for (bool goesOn = true; goesOn;) {
      goesOn = false;
      for (int i = 0; i < all.length; i++) {
        final _Piece piece = all[i];
        if (piece.isTaken || piece.isAmount || piece.hour == 99) continue;
        final bool isJoined =
            i > 0 && all[i - 1].isTaken && _joined.hasMatch(between(i - 1)) ||
                i + 1 < all.length &&
                    all[i + 1].isTaken &&
                    _joined.hasMatch(between(i));
        final bool isListed = !piece.isClock &&
            (i > 0 && isList(partBefore(i), i) || isList(i, partAfter(i)));
        final bool isTime = piece.isMeal
            ? false
            : piece.isClock
                ? ends(i) &&
                    (isAlone(i) ||
                        i > 0 &&
                            (all[i - 1].isClock
                                ? all[i - 1].isTaken &&
                                    _joined.hasMatch(between(i - 1))
                                // "At 8 in the morning and 8 at night".
                                : belongs(i - 1, i) ||
                                    all[i - 1].isTaken &&
                                        _joined.hasMatch(between(i - 1)) &&
                                        all.take(i).any((_Piece p) =>
                                            p.isClock && p.isTaken)))
                : isJoined ||
                    isListed ||
                    i + 1 < all.length &&
                        all[i + 1].isClock &&
                        !all[i + 1].isAmount &&
                        ends(i + 1) &&
                        belongs(i, i + 1) ||
                    ends(i) &&
                        (isAlone(i) ||
                            isMedicine ||
                            _isAll('(?:12 ?)?(?:noon|mid ?night|mid ?day)',
                                rest.substring(piece.start, piece.end)));
        if (isTime) piece.isTaken = goesOn = true;
      }
    }
    final List<_Piece> taken = <_Piece>[
      for (final _Piece piece in all)
        if (piece.isTaken) piece,
    ];
    if (unit == CareUnit.hours) {
      _startHours(taken);
      return;
    }
    // The words around a time can say which half of the day: "Evening walk at 6".
    final List<_Piece> hints = <_Piece>[
      for (final _Piece piece in all)
        if (!piece.isTaken && !piece.isClock) piece,
    ];
    _workOut(taken, hints);
    _keepAmounts(all, taken);
    for (final _Piece piece in taken.reversed) {
      if (piece.isMeal) continue;
      final String text = piece.stays
          ? _keepText(rest.substring(piece.start, piece.end))
          : ' $_gap ';
      rest = '${rest.substring(0, piece.start)}$text'
          '${rest.substring(piece.end)}';
    }
  }

  /// Tells how much from when, for numbers that have no "at", "am" or "baje".
  void _findAmounts(List<_Piece> all, bool Function(int p, int c) belongs,
      bool Function(int i) ends, bool Function(int i) isAlone) {
    final bool isMeasured = _measured.hasMatch(typed);
    bool isBare(int i) => i < all.length && all[i].isBare;
    bool isPart(int i) => i < all.length && !all[i].isClock;
    bool isBeside(int i) =>
        i + 1 < all.length &&
        RegExp('^[\\s$_gap]*\$')
            .hasMatch(rest.substring(all[i].end, all[i + 1].start));
    // Nobody takes eight tablets, but eight units.
    bool canBeDose(int i) => isMeasured || all[i].hour <= 4;
    final RegExp doseAtEnd = RegExp(
        '(?<![\\w.-])(?:(\\d{1,3}|half|$_numberWord)|\\S+ ?$_doseUnits)\\s*\$',
        caseSensitive: false);

    /// "1 tablet at 8 am": the clock [i] has its amount before it.
    bool hasDose(int i) {
      final RegExpMatch? m =
          doseAtEnd.firstMatch(rest.substring(0, all[i].start));
      if (m == null) return false;
      final int? number = m[1] == null ? null : _numberOf(m[1]);
      return number == null || number <= 4 || isMeasured;
    }

    /// Whether [i] ends "at 8 am" or "at 8 in the morning".
    bool isInMorning(int i) => all[i].isClock
        ? all[i].half == 'a'
        : i > 0 && all[i - 1].isStrong && all[i].parts.last.part == _Part.morning;

    for (int i = 0; i < all.length; i++) {
      if (!isBare(i)) continue;
      final String after = rest.substring(all[i].end);
      if (RegExp(r'^ ?(?:and )?(?:an? )?half\b', caseSensitive: false)
              .hasMatch(after) ||
          // "1 at 8 am and 2 at 9 pm".
          isBeside(i) && all[i + 1].isClock && all[i + 1].hasLead) {
        all[i].isAmount = true;
      } else if (i > 0 &&
          isBeside(i) &&
          isPart(i + 1) &&
          canBeDose(i) &&
          (all[i - 1].isClock && all[i - 1].isStrong && hasDose(i - 1) ||
              // Not 2 o'clock at night after 8 am, but after 10 pm.
              isMedicine &&
                  all[i].hour <= 4 &&
                  all[i + 1].parts.last.part == _Part.night &&
                  isInMorning(i - 1) ||
              i > 1 && isPart(i - 1) && all[i - 2].isAmount)) {
        all[i].isAmount = true;
      }
    }
    // "1 morning 1 night" and "morning 1 night 1".
    for (int i = 0; i < all.length;) {
      final List<(int, int)> pairs = <(int, int)>[];
      int k = i;
      final bool isBehind = isPart(i);
      while (isBeside(k) &&
          !all[k].isAmount &&
          !all[k + 1].isAmount &&
          (isBehind
              ? isPart(k) && all[k + 1].isClock && !all[k + 1].isStrong && ends(k + 1)
              : all[k].isClock && !all[k].isStrong && isPart(k + 1))) {
        pairs.add(isBehind ? (k + 1, k) : (k, k + 1));
        k += 2;
        if (k >= all.length ||
            !_joined.hasMatch(rest.substring(all[k - 1].end, all[k].start))) {
          break;
        }
      }
      if (pairs.isEmpty) {
        // "At 8 in the morning" is done.
        i += all[i].isClock && isBeside(i) && isPart(i + 1) ? 2 : 1;
        continue;
      }
      if (!isBehind && k < all.length && isBare(k) && ends(k) && isBeside(k - 1)) {
        // The numbers stand behind: "Vitamin B 12 morning 8 night 9".
        if (pairs.length > 1) all[i].isAmount = true;
        i++;
        continue;
      }
      i = k;
      if (pairs.length == 1) {
        final _Piece clock = all[pairs.single.$1];
        if (!clock.isBare || !isBehind && !isAlone(pairs.single.$1)) continue;
        if (isMedicine && clock.hour <= 3 || isMeasured && !isBehind) {
          clock.isAmount = true;
        } else if (isMeasured) {
          guessesTimes = true;
        }
        continue;
      }
      final bool areTimes = pairs.every(((int, int) pair) {
        final _Piece clock = all[pair.$1];
        return isBehind
            ? belongs(pair.$2, pair.$1) && !(isMeasured && clock.isBare)
            : clock.hour >= (clock.isBare ? 5 : 4) &&
                clock.hour <= 12 &&
                clock.half == null &&
                !(isMeasured && clock.isBare) &&
                _fit(all[pair.$2].parts.last.part, clock.hour, clock.minute) !=
                    null;
      });
      for (final (int c, int p) in pairs) {
        if (!areTimes) {
          all[c].isAmount = all[c].isBare;
        } else if (!isBehind) {
          all[c].isTaken = all[p].isTaken = true;
          if (all[c].isBare) {
            // Most likely, but the words stay.
            all[c].stays = all[p].stays = true;
            guessesTimes = true;
          }
        }
      }
    }
  }

  /// How much belongs to which time must not get lost.
  void _keepAmounts(List<_Piece> all, List<_Piece> taken) {
    final RegExp amount = RegExp('\\d|\\bhalf\\b|\\b(?:$_numberWord)\\b',
        caseSensitive: false);
    for (int i = 1; i < taken.length; i++) {
      if (amount.hasMatch(rest.substring(taken[i - 1].end, taken[i].start))) {
        taken[i - 1].stays = taken[i].stays = true;
      }
    }
    for (int i = 1; i < all.length; i++) {
      final _Piece number = all[i - 1];
      if (number.isClock &&
          !number.isTaken &&
          all[i].isTaken &&
          RegExp(r'^\s*$').hasMatch(rest.substring(number.end, all[i].start))) {
        all[i].stays = true;
      }
    }
    // "Subah 8 baje aur 1 goli raat 9 baje" stays as a whole.
    for (final bool isBack in const <bool>[false, true]) {
      for (int n = 1; n < taken.length; n++) {
        final int i = isBack ? taken.length - n : n;
        if (taken[i - 1].stays != taken[i].stays &&
            RegExp(r'^\s*$')
                .hasMatch(rest.substring(taken[i - 1].end, taken[i].start))) {
          taken[i - 1].stays = taken[i].stays = true;
        }
      }
    }
  }

  void _workOut(List<_Piece> taken, List<_Piece> hints) {
    final List<_Piece> clocks = <_Piece>[
      for (final _Piece piece in taken)
        if (piece.isClock) piece,
    ];
    final List<_Piece> places = <_Piece>[
      for (final _Piece piece in taken)
        if (!piece.isClock) piece,
    ];
    final List<_Moment> named = <_Moment>[
      for (final _Piece piece in places) ...piece.parts,
    ];
    // "At night after dinner" is one time.
    final List<_Moment> parts = <_Moment>[];
    for (final _Moment m in named) {
      final bool isSaid = named.any((_Moment meal) =>
          meal.isMeal &&
          !m.isMeal &&
          (_isIn(m.part, meal.usual) || meal.part == m.part));
      if (!isSaid && !parts.any((_Moment p) => p.part == m.part)) parts.add(m);
    }
    if (clocks.isEmpty) {
      final List<_Moment> found = parts.isNotEmpty
          ? parts
          : doses.isNotEmpty
              ? doses
              // "Night tablet daily".
              : isMedicine && count == null
                  ? <_Moment>[
                      for (final _Piece hint in hints)
                        if (!hint.isMeal) ...hint.parts,
                    ]
                  : const <_Moment>[];
      for (final _Moment m in found) {
        times.add(m.usual);
        if (m.isMeal || m.part != _Part.noon && m.part != _Part.midnight) {
          guessesTimes = true;
        }
      }
      _fill();
      return;
    }
    // Each clock with its part of the day.
    final bool is24 = clocks.any((_Piece c) => c.hour > 12);
    final List<_Piece> open = <_Piece>[];
    for (final _Piece clock in clocks) {
      if (clock.half != null) {
        clock.time = (clock.hour % 12 + (clock.half == 'p' ? 12 : 0)) * 60 +
            clock.minute;
      } else if (clock.isExact && !(clock.hour <= 12 && parts.isNotEmpty) ||
          is24) {
        clock.time = clock.plain;
      } else {
        open.add(clock);
      }
    }
    // The 8 of "at 8 in the morning and 2 at night" is only in the morning.
    final bool hasDoses = RegExp(r'\d').hasMatch(<String>[
      for (int i = 1; i < taken.length; i++)
        rest.substring(taken[i - 1].end, taken[i].start),
    ].join());
    if (clocks.length == 1 &&
        open.length == 1 &&
        parts.length > 1 &&
        !hasDoses) {
      // "Morning and evening at 8".
      for (final _Moment m in parts) {
        final int? time = _fit(m.part, clocks.single.hour, clocks.single.minute);
        times.add(time ?? m.usual);
        if (time == null && m.part != _Part.noon) guessesTimes = true;
      }
      _fill();
      return;
    }
    final Map<_Piece, _Piece> placeOf =
        _placesOf(clocks, places.isNotEmpty ? places : hints);
    for (final _Piece clock in open.toList()) {
      final _Piece? place = placeOf[clock];
      if (place == null) continue;
      final int? time =
          _fit(place.parts.first.part, clock.hour, clock.minute);
      if (time == null) {
        if (places.isNotEmpty) {
          unclear[_text(place.start < clock.start ? place : clock,
              place.start < clock.start ? clock : place)] = CareDoubt.words;
        }
        continue;
      }
      clock.time = time;
      open.remove(clock);
    }
    // "At night at 10 and 2" goes past midnight.
    for (int i = 1; i < clocks.length; i++) {
      final _Piece? place = placeOf[clocks[i - 1]];
      if (place == null ||
          !open.contains(clocks[i]) ||
          place.parts.first.part != _Part.night ||
          clocks[i - 1].time! < 18 * 60) {
        continue;
      }
      final int? time = _fit(_Part.night, clocks[i].hour, clocks[i].minute);
      if (time != null && time < 5 * 60) {
        clocks[i].time = time;
        open.remove(clocks[i]);
      }
    }
    _settle(clocks);
    times.addAll(clocks.map((_Piece c) => c.time!));
    if (times.length < clocks.length && unclear.isEmpty) {
      // One of them got lost, as in "at 8 pm and 20:00".
      unclear[_text(taken.first, taken.last)] = CareDoubt.words;
    }
    for (final _Moment m in parts) {
      if (times.any((int time) => _isIn(m.part, time))) continue;
      if (clocks.length == 1 &&
          parts.length == 1 &&
          !RegExp(r'[,&+]|\band\b|\baur\b', caseSensitive: false)
              .hasMatch(rest.substring(taken.first.end, taken.last.start))) {
        // "In the morning at 8 pm".
        if (unclear.isEmpty) {
          unclear[_text(taken.first, taken.last)] = CareDoubt.words;
        }
      } else if (count == null || times.length < count!) {
        times.add(m.usual);
        guessesTimes = true;
      }
    }
    _fill();
  }

  /// Which part of the day belongs to which clock. Each has only one: the second
  /// 8 of "at 8 in the morning and 8" is not in the morning.
  Map<_Piece, _Piece> _placesOf(List<_Piece> clocks, List<_Piece> places) {
    final Map<_Piece, _Piece> found = <_Piece, _Piece>{};
    final List<_Piece> left = <_Piece>[];
    bool isBeside(_Piece a, _Piece b) =>
        a.end <= b.start &&
        RegExp('^[\\s$_gap]*\$').hasMatch(rest.substring(a.end, b.start));
    for (final _Piece place in places) {
      final _Piece? clock = clocks
              .where((_Piece c) => !found.containsKey(c) && isBeside(c, place))
              .firstOrNull ??
          clocks
              .where((_Piece c) => !found.containsKey(c) && isBeside(place, c))
              .firstOrNull;
      if (clock == null) {
        left.add(place);
      } else {
        found[clock] = place;
      }
    }
    if (clocks.length == places.length && found.isEmpty) {
      return Map<_Piece, _Piece>.fromIterables(clocks, places);
    }
    int distance(_Piece a, _Piece b) =>
        a.start < b.start ? b.start - a.end : a.start - b.end;
    final RegExp list = RegExp(r'[,&+]|\b(?:and|aur|mariyu)\b',
        caseSensitive: false);
    for (final _Piece place in left) {
      final List<_Piece> free = <_Piece>[
        for (final _Piece c in clocks)
          if (!found.containsKey(c) &&
              (found.isEmpty ||
                  !list.hasMatch(c.start < place.start
                      ? rest.substring(c.end, place.start)
                      : rest.substring(place.end, c.start))))
            c,
      ];
      if (free.isEmpty) continue;
      found[free.reduce((_Piece a, _Piece b) =>
          distance(a, place) <= distance(b, place) ? a : b)] = place;
    }
    return found;
  }

  String _text(_Piece from, _Piece to) =>
      _restored(rest.substring(from.start, to.end)).replaceAll(_gap, ' ')
          .replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Finds out which half of the day the clocks are in that do not say it. In
  /// "8, 2 and 8" they can only follow each other in one way.
  void _settle(List<_Piece> clocks) {
    final List<int> open = <int>[
      for (int i = 0; i < clocks.length; i++)
        if (clocks[i].time == null) i,
    ];
    if (open.isEmpty) return;
    int early(_Piece c) => c.hour % 12 * 60 + c.minute;

    /// "At 3" is hardly ever in the night.
    int usual(_Piece c) =>
        c.hour == 12 || c.hour <= 5 ? early(c) + 720 : early(c);
    List<List<int>> ways = <List<int>>[];
    if (clocks.length > 1 && open.length <= 6) {
      for (int bits = 0; bits < 1 << open.length; bits++) {
        final List<int> way = <int>[
          for (int i = 0; i < clocks.length; i++)
            clocks[i].time ??
                early(clocks[i]) +
                    (bits >> open.indexOf(i) & 1 == 1 ? 720 : 0),
        ];
        bool isWay = true;
        for (int i = 0; i < way.length; i++) {
          isWay = isWay &&
              (i == 0 || way[i] > way[i - 1]) &&
              (clocks[i].time != null || way[i] >= 5 * 60);
        }
        if (isWay) ways.add(way);
      }
    }
    if (ways.isEmpty) {
      ways = <List<int>>[
        for (final int more in const <int>[0, 720])
          <int>[
            for (final _Piece c in clocks)
              c.time ?? (usual(c) + more) % 1440,
          ],
      ]..sort((List<int> a, List<int> b) =>
          b.toSet().length.compareTo(a.toSet().length));
    } else {
      int span(List<int> way) => way.last - way.first;
      int strange(List<int> way) => <int>[
            for (final int i in open)
              if (way[i] != usual(clocks[i])) i,
          ].length;
      // "Twice a day at 8 and 9" are far apart, "at 8 and 9" are not.
      final int sign = (count ?? 1) > 1 ? -1 : 1;
      ways.sort((List<int> a, List<int> b) {
        final int bySpan = sign * span(a).compareTo(span(b));
        return bySpan != 0 ? bySpan : strange(a).compareTo(strange(b));
      });
    }
    for (final int i in open) {
      clocks[i].time = ways.first[i];
      if (ways.any((List<int> way) => way[i] != ways.first[i])) {
        unsure.add(ways.first[i]);
      }
    }
  }

  /// "Twice a day at 9" has another time.
  void _fill() {
    final int? wanted = count;
    if (isAlsoAtBed && times.length <= wanted!) {
      // "BD and HS": twice a day, and once more at bedtime.
      isAlsoAtBed = false;
      final bool isThere = times.any((int time) => time >= 21 * 60);
      _fill();
      if (!isThere || times.length < wanted + 1) {
        times.add(22 * 60);
        guessesTimes = true;
      }
      return;
    }
    if (wanted == null ||
        times.length == wanted + (isAlsoAtBed ? 1 : 0)) {
      return;
    }
    if (times.length > wanted) {
      // "Once a day" is not at two times.
      unclear[typed] = CareDoubt.words;
      return;
    }
    if (times.isEmpty && wanted == 1) return;
    guessesTimes = true;
    if (wanted == 2 && times.length == 1) {
      // Whichever half of the day was meant, the other time is in the other.
      times.add((times.single + 720) % 1440);
      unsure.clear();
      return;
    }
    final List<int> usual = _usualTimes(wanted)!.toList();
    for (final int time in times) {
      usual.remove(usual.reduce((int a, int b) =>
          (a - time).abs() <= (b - time).abs() ? a : b));
    }
    times.addAll(usual);
  }

  /// The first moment of something that comes every few hours.
  void _startHours(List<_Piece> taken) {
    final DateTime? day = start;
    start = null;
    int? minutes;
    if (taken.length == 1 && taken.single.isClock) {
      final _Piece clock = taken.single;
      if (clock.half != null) {
        minutes = (clock.hour % 12 + (clock.half == 'p' ? 12 : 0)) * 60 +
            clock.minute;
      } else if (clock.isExact) {
        minutes = clock.plain;
      }
      if (minutes != null) {
        rest = '${rest.substring(0, clock.start)} $_gap '
            '${rest.substring(clock.end)}';
      }
    }
    if (minutes == null && taken.isNotEmpty) {
      unclear[_text(taken.first, taken.last)] = CareDoubt.words;
    }
    if (minutes == null) {
      if (day == null || !day.isAfter(today)) return;
      minutes = 8 * 60;
      guessesTimes = true;
    }
    final DateTime first = day ?? today;
    DateTime moment = DateTime(
        first.year, first.month, first.day, minutes ~/ 60, minutes % 60);
    while (moment.isBefore(now)) {
      moment = moment.add(Duration(hours: every!));
    }
    start = moment;
  }

  /// Words that speak of a time and were not used.
  static final RegExp _leftOver = RegExp(
      '(?<![\\w-])(?:'
      '$_every (?:alternate|every other|\\d+|$_number|$_nth|$_unit|$_anyPart|${_anyDay}s?)|'
      'every\$|(?:twice|thrice|$_number ?$_count)(?: $_each ?$_unit)?|alternate (?:$_unit|$_anyDay)|'
      '(?:until|till|upto|from|on|by|starting) (?:$_aDay|\\d+)|'
      '(?:in|after) $_number (?:hours?|hrs?|minutes?|mins?)|(?:this |next )?$_longDay\$|'
      '$_nth\$|\\d{1,2}(?:[:.]\\d\\d)? ?[ap]\\.?m|\\d{1,2}:\\d\\d|'
      "\\d+(?:[:.]\\d\\d)? (?:baje|o'?clock)|at \\d{1,2}\$|"
      '$_numbers|(?:on )?$_date|(?:on|every) ${_anyDay}s?|'
      '(?:kal|parson?) (?:se|tak)|'
      // Three times, or three at once?
      '$_number(?: ?$_doseUnits)? ?(?:an? |per |each |every |/ ?)(?:day|din|roju))(?![\\w-])|'
      r'\d ?(?:बजे|గంట|மணி)|रोज़?|प्रतिदिन|రోజూ|ప్రతి|தினமும்|हर ',
      caseSensitive: false);
  static final RegExp _leftOfMedicine = _words('$_longDay|$_number doses|daily|weekly|monthly|hourly|'
      'for (?:$_number|few|some|a few|the next)? ?(?:$_unit|doses|times)|'
      '$_number (?:days|weeks|months)|alternate \\w+|OD|BD|BID|TDS|TID|QID|QDS|HS');

  static final RegExp _dangling = RegExp(
      '[\\s,;:–$_gap-]+\$|\\s+(?:every|each|at|and|&|\\+|/|aur|ko)\$',
      caseSensitive: false);

  CareLine _result() {
    final String before = rest;
    rest = rest.replaceAll(RegExp(r'\(\s*\)'), ' ');
    final RegExp joint = RegExp(
        '$_gap[\\s$_gap]*(?:[,&+/]|and\\b|aur\\b|mariyu\\b)[\\s,]*(?=$_gap)',
        caseSensitive: false);
    while (joint.hasMatch(rest)) {
      rest = rest.replaceFirst(joint, '');
    }
    String clean = rest
        .replaceAll(RegExp('\\([\\s$_gap,]*\\)'), ' ')
        .replaceAll(_gap, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\s+(?=[,.!?)])'), '')
        .replaceAll(RegExp(r'(?<=\()\s+'), '')
        .replaceAll(RegExp(r',(?:\s*,)+'), ',')
        .replaceFirst(RegExp(r'^[\s,;:.–-]+'), '')
        .trim();
    // The point after "daily.", but not that of "Dr.".
    if (RegExp('$_gap\\s*\\.\\s*\$').hasMatch(before)) {
      clean = clean.replaceFirst(RegExp(r'[,.]+$'), '');
    }
    while (clean.contains(_dangling)) {
      clean = clean.replaceFirst(_dangling, '');
    }
    for (final RegExp left in <RegExp>[
      _leftOver,
      if (isMedicine) _leftOfMedicine,
    ]) {
      for (final RegExpMatch m in left.allMatches(clean)) {
        final String text = _restored(m[0]!).trim();
        // The "Sunday tablet" that comes on Sundays.
        if (unit == CareUnit.weeks &&
            start != null &&
            _isAll(_longDay, text)) {
          continue;
        }
        if (!unclear.keys.any((String known) => known.contains(text))) {
          unclear[text] = CareDoubt.words;
        }
      }
    }
    // The word that a line ends with while it is typed, or for good.
    if (every == null && _words(r'every\s*').allMatches(typed).lastOrNull?.end ==
        typed.length) {
      unclear['every'] = CareDoubt.words;
    }
    final String title = _restored(clean);
    final DateTime? until = _untilFor(title);
    return CareLine._(
      title: title.isEmpty
          ? ''
          : title.substring(0, 1).toUpperCase() + title.substring(1),
      every: every,
      unit: unit,
      times: times.isEmpty ? null : (times.toList()..sort()),
      start: start,
      until: until,
      isByCalendar: isByCalendar,
      unsureTimes: unsure,
      guessesTimes: guessesTimes,
      guessesRhythm: guessesRhythm,
      unclear: unclear,
    );
  }

  /// The last day, of which the first one counts as one.
  DateTime? _untilFor(String title) {
    final (int, CareUnit)? lasts = span;
    final String? text = untilText;
    if (lasts == null && text == null) return null;
    // A course is taken daily.
    if (unit == null && unclear.isEmpty) rhythm(1, CareUnit.days);
    final List<int> known = times.isNotEmpty
        ? times.toList()
        : CareSuggestion.forTitle(title)?.suggestion.times ?? const <int>[];
    final int minutes = now.hour * 60 + now.minute;
    DateTime first = start == null || start!.isBefore(today)
        ? today
        : DateTime(start!.year, start!.month, start!.day);
    // All times of today are over, and a course has its full length.
    if (start == null &&
        unit == CareUnit.days &&
        known.isNotEmpty &&
        known.every((int time) => time < minutes)) {
      first = DateTime(today.year, today.month, today.day + 1);
    }
    if (text != null) {
      // The end of a course that goes on counts from today, not from the next
      // time it comes.
      final DateTime? last = _dayOf(text, began == null ? first : today)?.day;
      if (last != null && !last.isBefore(first)) return last;
      unclear[text] = CareDoubt.words;
      return null;
    }
    final (int length, CareUnit of) = lasts!;
    final DateTime after = _after(began ?? first, length, of);
    final DateTime end = DateTime(after.year, after.month, after.day - 1);
    if (!end.isBefore(first)) return end;
    unclear[startText ?? typed] = CareDoubt.words;
    return null;
  }
}
