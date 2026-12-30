import '../models/event_model.dart';
import '../models/suggestion_result.dart';
import 'event_rules_data.dart';
/// Lightweight, fully offline suggestion engine.
/// Call [SuggestionEngine.analyze] on every debounce tick (300 ms).
/// Runs in < 1 ms on the main isolate — pure in-memory const list scan.
/// "Wedding day", "Our wedding day", "Mum and Dad's marriage day": as people name
/// their anniversary. Not "Wedding day shopping". And what is over for sure.
final RegExp _weddingDay = RegExp(
    r"^(?:(?:(?:our|my)|.+['’]s?) )?(?:wedding|marriage|engagement) day$|"
    r'^(?:(?:we|i) )?(?:got |are )?married(?: day)?$',
    caseSensitive: false);

final RegExp _deathAnniversary =
    RegExp(r'\b(?:death|remembrance) ?anniversary\b', caseSensitive: false);

final RegExp _otherRhythm = RegExp(
    r'\b(?:every (?:other|\d+|two|three|four|five|six)|leave|report|day)\b',
    caseSensitive: false);

/// "Annual checkup", "monthly meeting" or "gym every week". Null if the name does
/// not say, or says something else, such as "every 3 months".
EventRecurrence? _saidRepeat(String title) {
  if (_otherRhythm.hasMatch(title)) return null;
  bool has(String words) =>
      RegExp('\\b(?:$words)\\b', caseSensitive: false).hasMatch(title);
  if (has('annual|annually|yearly|(?:every|each) year')) {
    return EventRecurrence.yearly;
  }
  if (has('monthly|(?:every|each) month')) return EventRecurrence.monthly;
  return has('weekly|(?:every|each) (?:week|(?:mon|tues|wednes|thurs|fri|satur|sun)day)')
      ? EventRecurrence.weekly
      : null;
}

class SuggestionEngine {
  const SuggestionEngine._();

  /// Whether an event of this [category] on [date] comes back every year without
  /// saying so. Birthdays do, also those that only have a name such as "Amma":
  /// with the year of birth they would be over otherwise. So does the day of a
  /// wedding that has been. One that is still to come happens once.
  static bool isEveryYear(String? category, DateTime date) {
    final DateTime now = DateTime.now();
    return category == 'Birthday' ||
        category == 'Anniversary' &&
            date.isBefore(DateTime(now.year, now.month, now.day));
  }

  /// Analyses [title] and returns a [SuggestionResult], or null when the
  /// title is too short, abstract, or scores below the minimum threshold.
  static SuggestionResult? analyze(String title) {
    final String t = title.trim();
    if (t.length < 3) return null;
    final String words = _resolveAliases(
        _words(_persons.hasMatch(t) ? '$t birthday' : t));
    final List<_Hit> hits = <_Hit>[];
    for (final CategoryRule rule in kEventRules) {
      final bool isWhole = _hasWord(words, rule.keyword);
      if (isWhole || _endsWithBeginningOf(words, rule.keyword)) {
        hits.add(_Hit(rule, (isWhole ? 1.0 : 0.85) * rule.baseScore, isWhole));
      }
    }
    if (hits.isEmpty) return null;
    // Whole words first, then by score DESC; on ties, prefer the more specific
    // (longer) keyword.
    hits.sort((_Hit a, _Hit b) {
      if (a.isWhole != b.isWhole) return a.isWhole ? -1 : 1;
      final int scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      return b.rule.keyword.length.compareTo(a.rule.keyword.length);
    });
    final double topScore = hits.first.score.clamp(0.0, 1.0);
    if (topScore < 0.30) return null;
    final CategoryRule top = hits.first.rule;
    // Ambiguity: top-two within 0.15 of each other. A part of a word does not
    // compete with a whole one, nor "anniversary" with "wedding anniversary".
    final bool isAmbiguous = hits.length > 1 &&
        hits[1].isWhole == hits.first.isWhole &&
        hits[1].rule.categoryId != top.categoryId &&
        !top.keyword.contains(hits[1].rule.keyword) &&
        (topScore - hits[1].score) < 0.15;
    final List<String> disambig = isAmbiguous
        ? <String>[hits[1].rule.categoryId]
        : <String>[];
    // Secondary labels (deduplicated, primary removed)
    final Set<String> secondary = <String>{...top.secondaryCategories};
    if (isAmbiguous) secondary.add(hits[1].rule.categoryId);
    secondary.remove(top.categoryId);

    // Sorted, deduplicated reminder days from the matched rule
    final List<int> reminders =
        top.reminderDays.toSet().toList(growable: false)..sort();

    // These come back every year. A wedding is in the Anniversary category too,
    // but happens once, so its own rule decides, unless it is called the day.
    final bool isLongTerm = _hasWord(words, 'anniversary') ||
        _hasWord(words, 'birthday') ||
        _weddingDay.hasMatch(title.trim());

    // What the name says itself counts more than what is usual.
    final EventRecurrence? said = _saidRepeat(t);
    final EventRecurrence finalRecurrence =
        isLongTerm || _deathAnniversary.hasMatch(t)
            ? EventRecurrence.yearly
            : said ?? (top.recurrence != EventRecurrence.yearly &&
                    _onceWords.any((String w) => words.contains(' $w ')) &&
                    // "Rent on the first of the month".
                    !RegExp(r' (every|each|month|monthly|week|weekly) ')
                        .hasMatch(words)
                ? EventRecurrence.once
                : top.recurrence);

    final List<int> finalReminders = isLongTerm
        ? (<int>{0, 1, 7, ...reminders}.toList()..sort())
        : reminders;

    if (isLongTerm) {
      secondary.add('Milestone');
      if (top.categoryId != 'Anniversary' && _hasWord(words, 'anniversary')) {
        secondary.add('Anniversary');
      }
    }
    secondary.remove(top.categoryId);

    final (DateTime?, String?) named =
        dateIn(t, comesBack: finalRecurrence == EventRecurrence.yearly);

    bool hasAny(List<String> keywords) =>
        keywords.any((String k) => _hasWord(words, k));

    // Predict mood/energy level
    String? mood;
    if (hasAny(const <String>['concert', 'party', 'gym', 'workout', 'run',
        'running', 'dance', 'dancing', 'festival', 'sport'])) {
      mood = 'High Energy';
    } else if (hasAny(const <String>['reading', 'meditation', 'sleep', 'nap',
        'chill', 'relax', 'library', 'study'])) {
      mood = 'Low Energy';
    }

    // Smart Preparation Checklists
    final List<String> checklist = <String>[];
    // Papers are not a journey yet.
    final bool isJourney = top.categoryId == 'Travel' &&
        top.keyword != 'passport' && top.keyword != 'visa';
    if (isJourney || hasAny(const <String>['trip', 'flight'])) {
      checklist.addAll(['Passport', 'Charger', 'Toiletries', 'Tickets']);
    } else if (top.categoryId == 'Birthday' || _hasWord(words, 'birthday')) {
      checklist.addAll(['Buy gift', 'Order cake', 'Send invites']);
    } else if (hasAny(const <String>['meeting', 'interview', 'presentation',
        'conference', 'workshop', 'project', 'launch'])) {
      checklist.addAll(['Prepare agenda', 'Take notes', 'Follow up']);
    }

    // Smart Time-to-Leave & Travel
    final bool requiresTravel = isJourney ||
        hasAny(const <String>['coffee', 'dinner', 'meeting', 'gym', 'concert',
            'party', 'airport', 'office']);

    // AI-Generated Visual Theme keyword
    String? visualTheme;
    if (_hasWord(words, 'beach')) visualTheme = 'ocean_waves';
    // "Hike" is a trek after the synonyms.
    if (hasAny(const <String>['forest', 'trek'])) visualTheme = 'pine_trees';
    if (_hasWord(words, 'coffee')) visualTheme = 'coffee_steam';

    // Time-Block Prediction
    Duration? suggestedDuration;
    if (hasAny(const <String>['meeting', 'call', 'coffee'])) {
      suggestedDuration = const Duration(minutes: 30);
    } else if (hasAny(const <String>['movie', 'concert', 'dinner', 'party'])) {
      suggestedDuration = const Duration(hours: 2, minutes: 30);
    } else if (hasAny(const <String>['gym', 'workout', 'run', 'running'])) {
      suggestedDuration = const Duration(hours: 1);
    }

    return SuggestionResult(
      primaryCategory: top.categoryId,
      secondaryLabels: secondary.toList(growable: false),
      emoji: top.emoji,
      primaryColor: top.primaryColor,
      suggestedRecurrence: finalRecurrence,
      suggestedReminderDays: finalReminders,
      suggestedDate: named.$1,
      suggestedMood: mood,
      cleanedTitle: named.$2,
      suggestedChecklist: checklist,
      requiresTravel: requiresTravel,
      suggestedVisualTheme: visualTheme,
      suggestedDuration: suggestedDuration,
      isWholeWord: hits.first.isWhole,
      keyword: top.keyword,
      disambiguationOptions: disambig,
    );
  }

  /// "Anna's 30th", but not "Exam 30th March" nor "Tom's 21st lesson".
  static final RegExp _persons = RegExp(
      "\\p{L}['’]s \\d{1,3}$_ordinal( party| bash)?"
      '(\$|,| \\d| (on|at|in|today|tomorrow|next|this)(?![\\p{L}\\p{N}]))',
      caseSensitive: false,
      unicode: true);

  /// Rent comes every month, but its increase does not. What comes every year
  /// has to be renewed when it ends.
  static const List<String> _onceWords = <String>[
    'start', 'starts', 'started', 'since', 'first', 'last', 'ends', //
    'ended', 'expires', 'expired', 'paid off', 'cancel', //
    'cancelled', 'increase',
  ];

  /// The date that [title] names, and the rest of the name if there is one.
  /// Both are null if no date is clear: a wrong one is worse than none.
  /// [comesBack] is for what happens every year, such as a birthday. With
  /// [dayFirst], the order in which the phone writes a date, "5/1" is one too.
  static (DateTime?, String?) dateIn(String title,
      {bool comesBack = false, bool? dayFirst}) {
    final String line = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    final _Written? written = _writtenIn(line, dayFirst);
    if (written != null) {
      final DateTime? date = _dayOf(written, line, comesBack: comesBack);
      return date == null
          ? (null, null)
          : (
              date,
              _cleanTitle(line.substring(0, written.start)
                      .replaceFirst(_ledToDate, '') +
                  line.substring(written.end))
            );
    }
    final DateTime? date = _extractDate(line);
    return date == null ? (null, null) : (date, _cleanTitle(line));
  }

  /// Strips temporal metadata from the title.
  static String? _cleanTitle(String title) {
    String cleaned = title;
    final List<String> patterns = [
      r'\b(the )?day after tomorrow\b',
      r'today',
      r'tomorrow',
      r'\bat \d{1,2}(:\d{2})?\s*(am|pm)\b',
      r'\bat \d{1,2}:\d{2}\b',
      r'\bin \d+ days?\b',
      r'\bin \d+ weeks?\b',
      r'\bin \d+ months?\b',
      r'next (monday|tuesday|wednesday|thursday|friday|saturday|sunday)',
      r'this (monday|tuesday|wednesday|thursday|friday|saturday|sunday)',
      r'\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
    ];

    for (final pattern in patterns) {
      cleaned = cleaned.replaceAll(RegExp(pattern, caseSensitive: false), '');
    }

    // Clean up extra spaces
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    return cleaned.isEmpty ? null : cleaned;
  }

  static const String _weekday =
      '(?:mon|tues|wednes|thurs|fri|satur|sun)day';

  static const List<String> _weekdays = <String>[
    'monday', 'tuesday', 'wednesday', 'thursday', 'friday', //
    'saturday', 'sunday',
  ];

  /// Up to four digits: more would lead beyond the years that DateTime knows.
  static final RegExp _dateWords = RegExp(
      '\\b(?:(?<after>(?:the )?day after tomorrow)|(?<tomorrow>tomorrow)|'
      '(?<today>today)|in (?<count>\\d{1,4}) (?<unit>day|week|month)s?|'
      '(?:(?:next|this) )?(?<weekday>$_weekday)s?)\\b');

  /// "Before Friday" is another day, and "last Friday" is over.
  static final RegExp _otherDay = RegExp(
      r'\b(after|before|until|till|til|to|through|since|last|not|except|week) '
      r'(the )?$');

  /// "Good Friday" and "First Monday of the month" are not the next one.
  static final RegExp _namedDay = RegExp(
      r'\b(good|black|easter|ash|palm|cyber|shrove|fat|maundy|holy|whit|giving|'
      r'first|second|third|fourth|other) $');

  static const String _ordinal = '(?:st|nd|rd|th)';

  /// What follows a number that is no day: "June 2 weeks", "May 5 pm".
  static const String _measure = '(?:k?m|miles?|mi|kg|days?|weeks?|months?|'
      'years?|yrs?|nights?|hours?|hrs?|h|min(?:ute)?s?|people|guests?|%|[ap]m)';

  /// "28 Feb", "28th of February 2027", "5-8 March". Not "2.5 Mar" nor
  /// "Covid-19 March".
  static final RegExp _dayFirst = RegExp(
      '(?<![\\p{L}\\p{N}.,:/#\$£€-])(?<day>\\d{1,2})$_ordinal?'
      '(?<more>(?: ?(?:[-–/&+]| to | until | till | and ) ?\\d{1,2}$_ordinal?)*)'
      '(?: of |[ -]?)(?<month>$_month)(?![\\p{L}\\p{N}])\\.?'
      '(?:[ ,-] ?(?<year>\\d{4})(?![\\p{L}\\p{N}]))?',
      caseSensitive: false,
      unicode: true);

  /// "Feb 28", "February 28th, 2027", "March 5-8".
  static final RegExp _monthFirst = RegExp(
      '(?<![\\p{L}\\p{N}])(?<month>$_month)\\.? (?:the )?(?<day>\\d{1,2})'
      '$_ordinal?(?! ?$_month(?![\\p{L}\\p{N}]))'
      '(?<more>(?: ?(?:[-–/&+]| to | until | till | and ) ?'
      '\\d{1,2}$_ordinal?(?! ?$_month(?![\\p{L}\\p{N}])))*)'
      '(?![\\p{L}\\p{N}]|[:.]\\d| ?$_measure(?![\\p{L}\\p{N}]))'
      '(?:,? (?<year>\\d{4})(?![\\p{L}\\p{N}]))?',
      caseSensitive: false,
      unicode: true);

  /// "2027-03-14".
  static final RegExp _yearFirst = RegExp(
      r'(?<![\p{L}\p{N}.,:/-])(?<year>\d{4})-(?<month>\d{1,2})-(?<day>\d{1,2})'
      r'(?![\p{L}\p{N}-])',
      unicode: true);

  /// "25/12/2027". Without a year it may be a score or a fraction.
  static final RegExp _numbers = RegExp(
      r'(?<![\p{L}\p{N}.,:/-])(?<one>\d{1,2})([/.-])(?<two>\d{1,2})\2'
      r'(?<year>\d{4})(?![\p{L}\p{N}/-])',
      unicode: true);

  /// "5/1", "5/1/27" and "5.1.2027", where the order of day and month is known.
  static final RegExp _shortNumbers = RegExp(
      r'(?<![\p{L}\p{N}.,:/-])(?<one>\d{1,2})(?:(?:/(?<two>\d{1,2}))|'
      r'(?<sign>[/.-])(?<other>\d{1,2})\k<sign>(?<year>\d{4}|\d{2}))'
      r'(?![\p{L}\p{N}/-])',
      unicode: true);

  /// The number after these belongs to them: "Top 10 Mar", "Room 12 December".
  static final RegExp _counted = RegExp(
      r'(?<![\p{L}\p{N}])(top|room|version|chapter|level|page|gate|platform|'
      r'number|no\.?|suite|unit|apt|grade|season|episode|highway|route|seat) $',
      caseSensitive: false,
      unicode: true);

  /// "Room 12 December Ave".
  static final RegExp _street = RegExp(
      r'^ ((ave|avenue|street|lane|boulevard)(?![\p{L}\p{N}])|'
      r'(st|rd|road|drive|court|close|square)\.?($|,))',
      caseSensitive: false,
      unicode: true);

  /// "Plan 2 may change".
  static final RegExp _maybe = RegExp(
      r'^ (be|not|have|change|need|come|go|still|get|take|happen)'
      r'(?![\p{L}\p{N}])',
      caseSensitive: false,
      unicode: true);

  /// "April 30th birthday" may be the 30th birthday of April.
  static final RegExp _personsBirthday = RegExp(
      r'^(april|may|june|august) \d+(st|nd|rd|th) (birthday|bday|anniversary)',
      caseSensitive: false);

  /// "After 5 March" is another day. "Until 5 March" is the one to count to.
  static final RegExp _notThatDay = RegExp(
      r'(?<![\p{L}\p{N}])(after|before|not|except|last)( the)? $',
      caseSensitive: false,
      unicode: true);

  /// The words before a date that go with it: "on Sat, the".
  static final RegExp _ledToDate = RegExp(
      r'(?<![\p{L}\p{N}])((on|by) )?((mon|tues?|wed|thu(rs?)?|fri|sat|sun)\.?,? )?'
      r'(the )?$',
      caseSensitive: false,
      unicode: true);

  /// What a name in the past tense says is over.
  static final RegExp _isOver = RegExp(
      r'(?<![\p{L}\p{N}])(since|born|was|were|started|quit|stopped|engaged|met|'
      r'died|joined|bought|passed|moved in|sober|(?<!getting |get |be )married|'
      r'smoke free|last (cigarette|drink))(?![\p{L}\p{N}])',
      caseSensitive: false,
      unicode: true);

  static const List<String> _months = <String>[
    'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
  ];

  /// The first written date in [line], whether there is such a day or not.
  static _Written? _writtenIn(String line, [bool? dayFirst]) {
    final List<_Written> all = <_Written>[
      for (final RegExp pattern in <RegExp>[_dayFirst, _monthFirst])
        for (final RegExpMatch m in pattern.allMatches(line))
          if (!_counted.hasMatch(line.substring(0, m.start)) &&
              !_street.hasMatch(line.substring(m.end)) &&
              !_personsBirthday.hasMatch(line.substring(m.start)) &&
              !(m.namedGroup('month')!.toLowerCase() == 'may' &&
                  _maybe.hasMatch(line.substring(m.end))))
            _Written(
              m,
              year: int.tryParse(m.namedGroup('year') ?? ''),
              month: 1 +
                  _months.indexOf(
                      m.namedGroup('month')!.toLowerCase().substring(0, 3)),
              day: int.parse(m.namedGroup('day')!),
              more: m.namedGroup('more')!,
            ),
      for (final RegExpMatch m in _yearFirst.allMatches(line))
        _Written(
          m,
          year: int.parse(m.namedGroup('year')!),
          month: int.parse(m.namedGroup('month')!),
          day: int.parse(m.namedGroup('day')!),
        ),
      if (dayFirst == null)
        for (final RegExpMatch m in _numbers.allMatches(line))
          if (_ofNumbers(m) case final _Written written) written,
      if (dayFirst != null)
        for (final RegExpMatch m in _shortNumbers.allMatches(line))
          _inOrder(m, dayFirst),
    ]..sort((_Written a, _Written b) => a.start.compareTo(b.start));
    return all.firstOrNull;
  }

  /// Null for "3/4/2027": who wrote it may mean March or April.
  static _Written? _ofNumbers(RegExpMatch m) {
    final int one = int.parse(m.namedGroup('one')!);
    final int two = int.parse(m.namedGroup('two')!);
    if (one <= 12 && two <= 12 && one != two) return null;
    return _Written(
      m,
      year: int.parse(m.namedGroup('year')!),
      month: one > 12 ? two : one,
      day: one > 12 ? one : two,
    );
  }

  static _Written _inOrder(RegExpMatch m, bool dayFirst) {
    final int one = int.parse(m.namedGroup('one')!);
    final int two = int.parse(m.namedGroup('two') ?? m.namedGroup('other')!);
    // "25/12" can only be read in one way.
    final bool isDay = one > 12 || (two <= 12 && dayFirst);
    int? year = int.tryParse(m.namedGroup('year') ?? '');
    if (year != null && year < 100) {
      // "60" was long ago, and "31" is still to come.
      year += year > DateTime.now().year % 100 + 20 ? 1900 : 2000;
    }
    return _Written(m,
        year: year, month: isDay ? two : one, day: isDay ? one : two);
  }

  /// The day of [written], the first one in [line]. Null if it does not exist
  /// or if something else in the name speaks against it.
  static DateTime? _dayOf(_Written written, String line,
      {required bool comesBack}) {
    final String before = line.substring(0, written.start);
    final String after = line.substring(written.end);
    if (_notThatDay.hasMatch(before) ||
        // "3 or 5 March", "5, 6 and 7 March", and "5 March or Friday".
        RegExp(r'\d(st|nd|rd|th)? or $', caseSensitive: false)
            .hasMatch(before) ||
        written.more.isNotEmpty && RegExp(r'\d, ?$').hasMatch(before) ||
        RegExp(r'^ or (\d|the \d)', caseSensitive: false).hasMatch(after) ||
        RegExp(r'^.*\bor\b', caseSensitive: false).hasMatch(after) &&
            mentionsDate(after) ||
        // "5 March 19", or the year is still being typed.
        written.year == null && RegExp(r"^,? ['’]?\d{1,3}$").hasMatch(after)) {
      return null;
    }
    // "28 to 3 March" begins in another month.
    final int? last = int.tryParse(
        RegExp(r'\d+').allMatches(written.more).lastOrNull?[0] ?? '');
    if (last != null && last <= written.day) return null;

    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    DateTime? inYear(int year) {
      final DateTime date = DateTime(year, written.month, written.day);
      return date.month == written.month && date.day == written.day
          ? date
          : null;
    }

    final DateTime? date;
    if (written.year case final int year) {
      date = year < 1900 || year > 2100 ? null : inYear(year);
    } else {
      // A birthday on February 29 has its next time in every year, so it begins
      // with one that there was. Anything else waits for the next such day.
      final bool isPast = _isOver.hasMatch(line) ||
          comesBack && written.month == 2 && written.day == 29;
      date = <DateTime?>[
        for (int i = 0; i <= 8; i++) inYear(now.year + (isPast ? -i : i)),
      ].nonNulls.where((DateTime d) {
        return isPast ? !d.isAfter(today) : !d.isBefore(today);
      }).firstOrNull;
      // "World Cup 2030 on 8 June".
      final RegExpMatch? year =
          RegExp(r'(?<!\d)(19|20)\d\d(?!\d)').firstMatch(before + after);
      if (date != null && year != null && int.parse(year[0]!) != date.year) {
        return null;
      }
    }
    if (date == null) return null;

    // "Friday 15 January" and "tomorrow, 5 March" have to agree.
    final String rest = _oneLine('$before $after');
    final List<RegExpMatch> others = _dateWords.allMatches(rest).toList();
    final List<int> weekdays = <int>[
      for (final RegExpMatch m in others)
        if (m.namedGroup('weekday') case final String day)
          1 + _weekdays.indexOf(day),
      // "Sat 5 March".
      if (_ledToDate.firstMatch(before)?[4] case final String day)
        1 +
            _weekdays.indexWhere(
                (String d) => d.startsWith(day.toLowerCase().substring(0, 3))),
    ];
    if (weekdays.isNotEmpty && !weekdays.contains(date.weekday)) return null;
    if (others.any((RegExpMatch m) => m.namedGroup('weekday') == null) &&
        _extractDate(rest) != date) {
      return null;
    }
    return date;
  }

  static const String _month = '(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|'
      'apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|'
      'nov(?:ember)?|dec(?:ember)?)';

  /// "15.1.", "Friday the 13th" and "Friday next week": dates that are not
  /// worked out from the words for a day alone.
  static final RegExp _fullDate = RegExp(
      '\\b\\d{1,2}(st|nd|rd|th)?( of)? $_month\\b|\\b$_month \\d|'
      r'\b\d{1,2}/\d{1,2}\b|\b\d{1,2}\.\d{1,2}\.|\b\d{4}-\d{1,2}-\d|'
      '$_weekday,? (the )?\\d{1,2}(st|nd|rd|th)\\b(?! (birthday|anniversary))|'
      '$_weekday (week|after next)\\b|'
      r'\b(next|last) (week|month|year|weekend)\b');

  /// Whether [title] speaks of a day, although it may not be clear which one.
  static bool mentionsDate(String title) {
    final String text = _oneLine(title);
    return _dateWords.hasMatch(text) ||
        _fullDate.hasMatch(text) ||
        _writtenIn(text) != null;
  }

  static String _oneLine(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The first day that the words of [title] such as "tomorrow" and "Friday"
  /// name, from today on. Null if it is not clear.
  static DateTime? _extractDate(String title) {
    final String text = _oneLine(title);
    final List<RegExpMatch> found = _dateWords.allMatches(text).toList();
    if (found.isEmpty || _fullDate.hasMatch(text)) return null;
    final RegExpMatch first = found.first;
    final String before = text.substring(0, first.start);
    if (_otherDay.hasMatch(before) || _namedDay.hasMatch(before)) return null;
    // "Friday or Saturday", and "Friday in 3 weeks".
    if (found.length > 1 &&
        (RegExp(r'\bor\b')
                .hasMatch(text.substring(first.end, found.last.start)) ||
            found.any((RegExpMatch m) => m.namedGroup('count') != null))) {
      return null;
    }

    final DateTime now = DateTime.now();
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    if (first.namedGroup('after') != null) return inDays(2);
    if (first.namedGroup('tomorrow') != null) return inDays(1);
    if (first.namedGroup('today') != null) return inDays(0);
    if (first.namedGroup('count') case final String digits) {
      final int count = int.parse(digits);
      switch (first.namedGroup('unit')) {
        case 'day':
          return inDays(count);
        case 'week':
          return inDays(7 * count);
      }
      // January 31 plus a month is the end of February.
      final int lastDay = DateTime(now.year, now.month + count + 1, 0).day;
      return DateTime(now.year, now.month + count,
          now.day > lastDay ? lastDay : now.day);
    }
    final int days = (_weekdays.indexOf(first.namedGroup('weekday')!) +
            1 -
            now.weekday) %
        7;
    // On a Friday, the next one is a week away.
    return inDays(days == 0 && first[0]!.startsWith('next') ? 7 : days);
  }

  // ── Private helpers ────────────────────────────────────────────────────
  /// The words of [text] with one space around each, as in " pay rent ".
  static String _words(String text) {
    final Iterable<String> words = text
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
        .where((String w) => w.isNotEmpty);
    return ' ${words.join(' ')} ';
  }
  static String _resolveAliases(String words) {
    String out = words;
    for (final MapEntry<String, String> entry in kAliasMap.entries) {
      final String alias = _words(entry.key).trim();
      final String word = ' ${_words(entry.value).trim()} ';
      out = out
          .replaceAll(' $alias ', word)
          .replaceAll(' ${_plural(alias)} ', word);
    }
    return out;
  }
  /// Whether [keyword] stands in [words] as a whole, also in the plural.
  static bool _hasWord(String words, String keyword) {
    final String word = _words(keyword).trim();
    return words.contains(' $word ') || words.contains(' ${_plural(word)} ');
  }
  static String _plural(String word) {
    if (RegExp(r'[^aeiou]y$').hasMatch(word)) {
      return '${word.substring(0, word.length - 1)}ies';
    }
    return RegExp(r'(s|x|z|ch|sh)$').hasMatch(word) ? '${word}es' : '${word}s';
  }
  /// Whether the last word is most of [keyword] and still being typed, as in
  /// "Mum's birthd". Shorter beginnings say little: "Train" is not training.
  static bool _endsWithBeginningOf(String words, String keyword) {
    final String last = words.trim().split(' ').last;
    return last.length >= 5 &&
        last.length >= keyword.length * 0.75 &&
        keyword.startsWith(last);
  }
}
class _Hit {
  const _Hit(this.rule, this.score, this.isWhole);
  final CategoryRule rule;
  final double score;
  final bool isWhole;
}

/// A date as it stands in a name, which may not exist.
class _Written {
  _Written(RegExpMatch match,
      {required this.year,
      required this.month,
      required this.day,
      this.more = ''})
      : start = match.start,
        end = match.end;

  final int start;
  final int end;

  /// Null if none is written.
  final int? year;
  final int month;

  /// The first one of "5-8 March", and "-8" as [more].
  final int day;
  final String more;
}
