import 'package:intl/intl.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../looks/look_views.dart' show EventCount, longDate;
import '../looks/views/scene_art.dart' show Scene;

/// What the card of an event looks like.
enum CardKind {
  /// A wedding, an anniversary and what is about two people.
  rings('Rings'),
  cake('Cake'),
  ticket('Ticket'),

  /// One dot for each day.
  dots('Dots'),

  /// A baby, with the zeros of the number as windows.
  windows('Baby'),

  /// The scenery of the event.
  scene('Picture'),

  /// A death or another hard time: only quiet words and one picture.
  calm('Quiet');

  const CardKind(this.label);

  final String label;
}

/// What the words that can be changed are.
enum CardField {
  names('Names'),
  name('Name'),
  company('With'),
  own('Your own words');

  const CardField(this.label);

  final String label;
}

/// The sentence of a card: "1000", "days married", "Meera & Arjun", "Since 7
/// April 2024". It says nothing that is not known.
class CardWords {
  const CardWords({
    required this.number,
    this.line = '',
    this.name = '',
    this.date = '',
  });

  /// "1000", or "Today".
  final String number;
  final String line;
  final String name;
  final String date;

  bool get isToday => number == 'Today';

  /// For screen readers.
  String get sentence => <String>[
        if (line.isEmpty) number else '$number $line',
        name,
        date,
      ].where((String s) => s.isNotEmpty).join(', ');
}

/// What the days style shows: [count] of dots, one for each [unit].
typedef CardDots = ({int count, CardWords words});

/// All words for the cards of one event, or of one of its milestones.
class ShareWords {
  ShareWords._({
    required this.kind,
    required this.field,
    required this.suggested,
    required this.typed,
    required this.words,
    this.head = '',
    this.stack = '',
    this.place = '',
    this.company = '',
    this.suggestedPlace,
    this.when = '',
    this.dots,
  });

  /// [typed] are the words that the user has written, or null if they have not
  /// touched them. The same for [typedPlace], which only a ticket has. Without
  /// [countIn] it counts as the app does, and a milestone keeps its own number.
  factory ShareWords.of(EventModel event,
          {Milestone? milestone,
          required DateTime today,
          String? typed,
          String? typedPlace,
          CountIn? countIn}) =>
      _Writer(event, milestone, DateHelpers.normalizeDay(today), _tidy(typed),
              _tidy(typedPlace), countIn)
          .write();

  static String? _tidy(String? text) =>
      text?.trim().replaceAll(RegExp(r'\s+'), ' ');

  final CardKind kind;
  final CardField field;

  /// What is in the field until the user changes it.
  final String suggested;
  final String? typed;

  /// For every style.
  final CardWords words;

  /// Above the number of a cake, a ticket or a baby: "Happy birthday, Mum", "Off
  /// to", "Aarav is".
  final String head;

  /// Beside the number, in short lines: "days\nto go".
  final String stack;

  /// On a ticket: "Goa", and "Anu and Ravi" if it is known who comes along.
  final String place;
  final String company;

  /// What is in the field for the place. Null if this is no ticket.
  final String? suggestedPlace;

  /// Above the date of a ticket: "Leaving", "On" or "Since".
  final String when;

  /// Null if there are no days to show, as on the day itself.
  final CardDots? dots;
}

/// More dots than this could not be told apart.
const int maxDots = 1000;

/// How many dots stand for [days], and what one of them is.
(int, String) dotsFor(int days) => switch (days) {
      <= maxDots => (days, 'day'),
      <= maxDots * 7 => (days ~/ 7, 'week'),
      // A month has 30.44 days on average.
      _ => (days * 100 ~/ 3044, 'month'),
    };

RegExp _any(String words) => RegExp(words, caseSensitive: false);

/// Emojis at the ends of a name would stand in the middle of a sentence.
final RegExp _emoji = RegExp(
    '[\u{1F000}-\u{1FAFF}\u{2190}-\u{21FF}\u{2300}-\u{27BF}\u{2B00}-\u{2BFF}'
    '\u{FE0F}\u{200D}\u{20E3}\u{E0020}-\u{E007F}]+',
    unicode: true);

/// A title that says what was done: "Moved to Berlin", not "First date".
final RegExp _done = _any(r'^(?:i |we |he |she |they )?(?:moved|started|quit|'
    r'stopped|met|joined|bought|sold|got|left|adopted|began|gave|became|'
    r'graduated|finished|passed|opened|launched|arrived|lost|won|ran|'
    r'retired|died|passed away|resigned|switched|signed|founded|planted|had|made|went|'
    r'came|broke|proposed|engaged|married|divorced)\b');

/// What can be done without: "Quit smoking". Not a job, which was only left.
final RegExp _quit = _any(r"^(?:i |we )?(?:quit|stopped|gave up|no more) "
    r'(?!(?:my |the |our |a )?(?:job|work|school|college|university|company|'
    r'position)\b|to |at |by )([^\d]{2,24})$');
final RegExp _smoking = _any(r'^(?:smoking|cigarettes?|smokes|tobacco)$');

/// The day on which a death is remembered every year.
final RegExp _dayOfDeath =
    _any('\\b(?:anniversary|memorial|remembrance)\\b|$yearlyLoss');

/// Two people: "Meera & Arjun".
const String _two = r"((?:(?!'s|’s)[^&+,\d]){2,40}(?: & | ?\+ ?| and )"
    r"(?:(?!'s|’s|\bwedding|\bmarr|\bshaa?di)[^&+,\d]){2,40}?)";

/// Also in the words of India.
const String _marriage = r'(?:wedding|marriage|shaadi|shadi|vivah|nikaa?h|'
    r'kalyanam|pelli)';
final RegExp _isMarriage = _any('\\b(?:$_marriage|married)\\b|शादी|विवाह|'
    'పెళ్లి|పెళ్ళి|వివాహం|திருமணம்');

/// Whether [title] speaks of a wedding or a marriage.
bool isAboutMarriage(String title) => _isMarriage.hasMatch(title);

/// What belongs to a wedding and is not the day itself, or not yet.
final RegExp _notMarriage = _any(r'\b(?:plan\w*|dress\w*|fitting|shop\w*|'
    r'party|reception|invit\w*|rsvp|photos?|shoot|gifts?|hall|venue|trip|'
    r'sangeet|mehndi|mehendi|haldi|rings?|cake|cards?|loan|buy|book\w*|suit|'
    r'saree|lehenga|not|before|season|expo|show|crashers|film|movie|royal|'
    r'golden|silver|diamond|\d+(?:st|nd|rd|th))\b');

/// Whose wedding it is, if the title names both.
final List<RegExp> _couples = <RegExp>[
  _any('^$_two'
      r"(?:'s?|’s?)? (?:(?:the )?"
      '$_marriage'
      r'(?: day| anniversary)?|(?:got |are |were |get |getting )?married)$'),
  _any(r'^(?:our |the )?'
      '$_marriage'
      r'(?: day| anniversary)?'
      r'(?: of|:| -)? '
      '$_two'
      r'$'),
];
final RegExp _twoOnly = _any('^$_two' r'$');

/// "Priya's wedding".
final RegExp _whose = _any(r"^\S.*(?:'s|’s|s'|s’) ");
final RegExp _engaged =
    _any(r'^(?:we |we are |we got |got )?engaged$|^(?:our )?engagement$');
final RegExp _together = _any(r'^(?:we are |we.re )?together(?: since.*)?$');

final RegExp _birthdayOf = _any(
    r"^(.+?)(?:'s|’s|s'|s’)? (?:\d+(?:st|nd|rd|th) )?(?:birthday|b-?day)$");
final RegExp _birthdayWith =
    _any(r'^(?:birthday|b-?day)(?: of|:| -) (?:my )?(.+)$');
final RegExp _turns = _any(r'^(.+?) (?:turns|is turning|will be) (\d{1,3})$');
final RegExp _nth = _any(r'\b(\d{1,3})(?:st|nd|rd|th) (?:birthday|b-?day)\b');
final RegExp _noName = _any(r'^(?:my|our|the|a|happy|own|\d.*)$|'
    r'\b(?:party|gift|present|cake|dinner|trip|plan|buy|for|first|next)\b');

final RegExp _baby = _any(r'\b(?:baby|newborn|born|birth)\b');
final RegExp _born = _any(r"^(.+?) (?:was |is |got )?born$|^birth of (.+)$|"
    r"^(.+?)(?:'s|’s) birth$|^(?:our )?baby ([^\s\d]{2,20})$");
final RegExp _notBorn = _any(r'^(?:shower|due|room|party|scan|arrives?|coming|'
    r'day|check\S*|care|clothes|stuff|trip|name\S*|girl|boy)$');

final RegExp _travel = _any(r'\b(?:trip|flight|fly(?:ing)?|travel\w*|vacation|'
    r'honeymoon|cruise|backpacking|tour|getaway)\b|\bholidays? (?:in|to)\b');
final RegExp _placeAfter = _any(r'\b(?:trip|flight|fly(?:ing)?|travel(?:ling)?|'
    r'vacation|holidays?|honeymoon|cruise|backpacking|tour|getaway|weekend) '
    r'(?:to|in|of|around|through) (.+)$');
final RegExp _placeBefore =
    _any(r'^(.+?) (?:trip|vacation|honeymoon|cruise|getaway|flight)$');

/// What a trip can be instead of a place.
final RegExp _notPlace = _any(
    r'\b(?:my|our|the|a|an|next|first|last|big|family|'
    r'business|work|office|school|college|class|summer|winter|spring|autumn|'
    r'monsoon|beach|island|sea|mountain|hiking|camping|ski|snow|road|bike|car|'
    r'train|boat|river|weekend|day|city|girls?|boys?|friends?|graduation|'
    r'birthday|anniversary|solo|surprise|dream|field|study|company|team|'
    r'shopping|fishing|long|short|return|morning|evening|night|christmas|easter|'
    r'diwali|new year|honeymoon|couple.?s?|bachelor\w*|international|domestic|'
    r'connecting|\w+[’\x27]s?)\b|\d');

/// Has to do with a journey, or only sounds like one: "Book flight to Goa",
/// "Trip to the dentist", "Summer sale".
final RegExp _notTrip = _any(
    r'\b(?:book|booking|buy|pay|payment|renew|cancel\w*|'
    r'refund|sale|sea ?food|dentist|doctors?|hospital|clinic|vet|pharmacy|bank|'
    r'market|mall|supermarket|stores?|shops?|gym|salon|barber|courthouse|'
    r'embassy|passport|visa|insurance|plan|planning|pack|packing|check[- ]?in|'
    r'emi|loan|budget|save|saving|savings|guilt|ego|simulator|fly tipping|'
    r'fishing licen[cs]e|agent|voucher|deadline|class|lesson|exam|documentary|'
    r'movie|book club|price|deal|offer)\b');
final RegExp _with = _any(r' with (?:my |the )?(.+)$');

final RegExp _dateAtEnd = _any(r'[\s,:-]*(?:\b(?:on|since) )?(?:'
    r'\b(\d{1,2})(?:st|nd|rd|th)? ([a-z]{3})[a-z]*|'
    r'\b([a-z]{3})[a-z]* (\d{1,2})(?:st|nd|rd|th)?),?(?: \d{4})?$');

/// [title] without the date of the event itself, which the card says anyway:
/// "Our wedding 4 April 2024".
String _withoutDate(String title, DateTime date) {
  final RegExpMatch? match = _dateAtEnd.firstMatch(title);
  if (match == null || match.start == 0) return title;
  final String month = DateFormat('MMM').format(date).substring(0, 3);
  return int.parse(match[1] ?? match[4]!) == date.day &&
          (match[2] ?? match[3]!).toLowerCase() == month.toLowerCase()
      ? title.substring(0, match.start).trim()
      : title;
}

/// The number and its unit: 2 and "years 8 months".
(int, String) _between(DateTime from, DateTime to, CountIn countIn,
    {bool isLeapDayInMarch = false}) {
  final int days = DateHelpers.daysBetween(from, to).abs();
  final DateBreakdown parts = DateHelpers.breakdownBetween(from, to,
      isLeapDayInMarch: isLeapDayInMarch);
  final List<(int, String)> all = switch (countIn) {
    CountIn.days => <(int, String)>[],
    CountIn.months => <(int, String)>[(parts.totalMonths, 'month')],
    CountIn.years || CountIn.exact => <(int, String)>[
        (parts.years, 'year'),
        (parts.months, 'month'),
        if (countIn == CountIn.exact || parts.totalMonths == 0)
          (parts.days, 'day'),
      ],
  }
    ..removeWhere(((int, String) part) => part.$1 == 0);
  if (all.isEmpty) return (days, days == 1 ? 'day' : 'days');
  final String text =
      all.map(((int, String) p) => DateHelpers.plural(p.$1, p.$2)).join(' ');
  return (all.first.$1, text.substring(text.indexOf(' ') + 1));
}

/// "years 8 months" in short lines, to stand beside the number.
String _inLines(String unit) => unit.replaceAll(RegExp(r' (?=\d)'), '\n');

class _Writer {
  _Writer(this.event, this.milestone, this.today, this.typed, this.typedPlace,
      this.countIn)
      : title = _withoutDate(event.title.trim(), event.date),
        plain = _withoutDate(event.title, event.date)
            .replaceAll(_emoji, ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
        count = EventCount.of(event);

  final EventModel event;
  final Milestone? milestone;
  final DateTime today;
  final String? typed;
  final String? typedPlace;
  final CountIn? countIn;
  final String title;

  /// Without emojis.
  final String plain;
  final EventCount count;

  late final Scene scene = Scene.of(event);
  late final DateTime start = DateHelpers.normalizeDay(event.date);

  /// The day the card is about.
  late final DateTime day = milestone?.day ??
      DateHelpers.normalizeDay(DateHelpers.effectiveDate(event));
  bool get isToday => DateHelpers.sameDay(day, today);
  bool get isAhead => day.isAfter(today);
  bool get isMilestone => milestone != null;

  /// Whether it goes on for several days and has begun.
  late final bool isUnderway = !isMilestone && event.isUnderway(today);
  String get toGo => isUnderway ? 'left' : 'to go';
  String get dayLine => '${isUnderway ? 'Until ' : ''}${longDate(day)}';

  /// Whether the number is what has passed since [start], or will have.
  bool get isSince => isMilestone || (count.isPast && !count.isToday);

  /// The number of a milestone is in its label, "1000 days" or "5 years".
  late final (String, String) _shown = switch (countIn) {
    null when milestone != null => (
        milestone!.label.split(' ').first,
        milestone!.label.split(' ').last
      ),
    null => ('${count.number}', count.unit),
    final CountIn countIn => switch (isMilestone || isSince
          ? _between(start, isMilestone ? day : today, countIn,
              isLeapDayInMarch: event.isLeapDayInMarch)
          : _between(today, day, countIn)) {
        (final int n, final String unit) => ('$n', unit),
      },
  };
  String get number =>
      !isMilestone && count.isToday ? 'Today' : _shown.$1;
  String get unit => _shown.$2;

  /// Whether the date is surely the first one. A birthday or an anniversary is
  /// often written down with the date of last year.
  late final bool isStartKnown =
      (isMilestone && scene != Scene.birthday) || knowsFirstDay(event);

  /// The years on [day], for what comes back every year. Null if they are not
  /// known.
  int? get years {
    final int n = day.year - start.year;
    return isStartKnown &&
            !isSince &&
            event.recurrence == EventRecurrence.yearly &&
            n > 0
        ? n
        : null;
  }

  String get since => 'Since ${longDateWithYear(start)}';

  /// For what has a beginning. A milestone that is not today says its day too.
  String get sinceLine => !isMilestone || isToday
      ? since
      : 'On ${longDateWithYear(day)}, since ${longDateWithYear(start)}';

  static String longDateWithYear(DateTime day) {
    final String text = longDate(day);
    // Without the day of the week, which nobody asks for after years.
    final String date = text.substring(text.indexOf(' ') + 1);
    return date.endsWith('${day.year}') ? date : '$date ${day.year}';
  }

  ShareWords write() {
    if (isCalm(event)) return _quiet();
    if (scene == Scene.birthday) return _birthday();
    if (scene == Scene.love ||
        scene == Scene.romance ||
        (scene == Scene.balloon && _isWedding)) {
      return _love();
    }
    if (_baby.hasMatch(plain) ||
        event.emoji.contains('👶') ||
        event.emoji.contains('🍼')) {
      return _child();
    }
    if (!_notTrip.hasMatch(plain) &&
        (_travel.hasMatch(plain) ||
            (event.category == 'Travel' &&
                (scene == Scene.flight || scene == Scene.beach)))) {
      return _trip();
    }
    return _other();
  }

  String _own(String suggested) => typed ?? suggested;

  /// One dot a day: to the day, or since it.
  CardDots? _dots(CardWords words) {
    final int days = isMilestone
        ? DateHelpers.daysBetween(start, day)
        : DateHelpers.daysBetween(today, day).abs();
    if (days == 0) return null;
    final (int count, String each) = dotsFor(days);
    final String when = isMilestone && !isToday
        ? 'from ${longDateWithYear(start)} to ${longDateWithYear(day)}'
        : isAhead
            ? 'until ${longDateWithYear(day)}'
            : 'since ${longDateWithYear(start)}';
    return (
      count: count,
      words: CardWords(
        number: words.number,
        line: words.line,
        name: words.name,
        date: 'One dot for every $each $when',
      ),
    );
  }

  /// The words that fit every title.
  CardWords _general({String? name}) {
    final String about = name ?? title;
    if (!isSince) {
      final int? n = years;
      if (isToday && n != null && _done.hasMatch(plain)) {
        return CardWords(
          number: '$n',
          line: '${n == 1 ? 'year' : 'years'} ago today',
          name: about,
          date: since,
        );
      }
      return CardWords(
        number: number,
        line: isToday ? '' : '$unit $toGo',
        name: about,
        date: dayLine,
      );
    }
    final bool isDone = _done.hasMatch(plain);
    return CardWords(
      number: number,
      line: !isDone
          ? '$unit since'
          : isMilestone && !isToday
              ? unit
              : '$unit ago',
      name: about,
      date: isMilestone ? sinceLine : longDateWithYear(start),
    );
  }

  ShareWords _other() {
    final RegExpMatch? quit = _quit.firstMatch(plain);
    CardWords words = _general();
    String own = _own('');
    if (isSince && quit != null) {
      final String what = quit[1]!.trim();
      words = CardWords(
        number: number,
        line: '$unit without '
            '${_smoking.hasMatch(what) ? 'a cigarette' : what}',
        name: own,
        date: sinceLine,
      );
    } else if (own.isEmpty) {
      own = title;
    } else {
      words = CardWords(
          number: words.number, line: words.line, name: own, date: words.date);
    }
    final bool isBegun = isMilestone ||
        (isSince &&
            (hasMilestones(event) || event.recurrence != EventRecurrence.once));
    return ShareWords._(
      kind: isBegun ? CardKind.dots : CardKind.scene,
      field: CardField.own,
      suggested: quit != null && isSince ? '' : title,
      typed: typed,
      words: words,
      dots: _dots(words),
    );
  }

  // Deaths and other hard times.

  /// Says how long ago or when, and nothing else. What the user wrote is the
  /// only thing that is felt here.
  ShareWords _quiet() {
    final bool isDeath = isLoss(event);
    final String name = _own(title).isEmpty ? title : _own(title);
    final bool isDone = _done.hasMatch(plain);
    // "12 years since Dad's death anniversary" would be another day.
    final bool isYearly = _dayOfDeath.hasMatch(plain);
    String after(String unit) => isYearly
        ? unit
        : isDone
            ? '$unit ago'
            : '$unit since';
    final CardWords words;
    if (isSince) {
      final CardWords general = _general(name: name);
      words = CardWords(
        number: number,
        line: isYearly ? unit : general.line,
        name: name,
        date: isYearly ? sinceLine : general.date,
      );
    } else if (years case final int n when isToday) {
      words = CardWords(
          number: '$n',
          line: after(n == 1 ? 'year' : 'years'),
          name: name,
          date: since);
    } else {
      words = CardWords(
          number: number,
          line: isToday ? '' : '$unit ${isDeath ? 'until' : 'to go'}',
          name: name,
          date: longDate(day));
    }
    return ShareWords._(
      kind: CardKind.calm,
      field: CardField.own,
      suggested: title,
      typed: typed,
      words: words,
      dots: _dots(words),
    );
  }

  // Two people.

  bool get _isWedding =>
      _isMarriage.hasMatch(plain) && !_notMarriage.hasMatch(plain);

  ShareWords _love() {
    RegExpMatch? couple;
    for (final RegExp r in _couples) {
      couple ??= r.firstMatch(plain);
    }
    final String? two = (couple ?? _twoOnly.firstMatch(plain))?[1]
        ?.trim()
        .replaceAll(RegExp(r'\s+(?:and|\+)\s+', caseSensitive: false), ' & ');
    final String suggested = two ?? title;
    final String name = _own(suggested);
    final bool isAnniversary = plain.toLowerCase().contains('anniversary');
    // An anniversary that was just celebrated is not the wedding.
    final bool isMarriage = _isWedding &&
        isStartKnown &&
        (isMilestone ||
            event.recurrence != EventRecurrence.once ||
            !isAnniversary ||
            DateHelpers.daysBetween(start, today) > 370);
    final String? state = isMarriage
        ? 'married'
        : _engaged.hasMatch(plain)
            ? 'engaged'
            : _together.hasMatch(plain)
                ? 'together'
                : null;
    // "engaged, Engaged" would say it twice.
    final String about =
        typed == null && two == null && state != null && !_whose.hasMatch(plain)
            ? ''
            : name;
    CardWords words = _general(name: name.isEmpty ? title : name);
    if (isSince && state != null) {
      words = CardWords(
          number: number, line: '$unit $state', name: about, date: sinceLine);
    } else if (years case final int n when isMarriage) {
      final String together = '${n == 1 ? 'year' : 'years'} married';
      words = isToday
          ? CardWords(number: '$n', line: together, name: about, date: since)
          : CardWords(
              number: number,
              line: '$unit until $n $together',
              name: about,
              date: longDate(day));
    } else if (!isSince && !isToday && _isWedding && two != null) {
      words = CardWords(
          number: number,
          line: '$unit until the ${isAnniversary ? 'anniversary' : 'wedding'}',
          name: name,
          date: longDate(day));
    }
    return ShareWords._(
      kind: CardKind.rings,
      field: CardField.names,
      suggested: about.isEmpty && typed == null ? '' : suggested,
      typed: typed,
      words: words,
      dots: _dots(words),
    );
  }

  // Birthdays.

  /// The name in a title about a birthday, or null.
  String? get _birthdayName {
    final String? name = (_turns.firstMatch(plain)?[1] ??
            _birthdayWith.firstMatch(plain)?[1] ??
            _birthdayOf.firstMatch(plain)?[1])
        ?.replaceFirst(_any('^(?:my|our) (?=.)'), '')
        .trim();
    return name == null || name.isEmpty || _noName.hasMatch(name) ? null : name;
  }

  ShareWords _birthday() {
    final bool isMine = typed == null &&
        _any(r'^my (?:\d+\w\w )?(?:birthday|b-?day)$').hasMatch(plain);
    final String found = _birthdayName ?? '';
    final String name = _own(found);
    // "mum" begins the sentence.
    final String who = name.isEmpty
        ? ''
        : name.replaceRange(0, 1, name.substring(0, 1).toUpperCase());
    final bool hasWho = isMine || who.isNotEmpty;
    // "Mum's 60th birthday", if it is not every year's.
    final int? written = event.recurrence != EventRecurrence.once
        ? null
        : int.tryParse(
            _turns.firstMatch(plain)?[2] ?? _nth.firstMatch(plain)?[1] ?? '');
    // 15,000 days can be counted in years as well, but are no birthday.
    final int? age = isMilestone &&
            milestone!.label.contains('year') &&
            isStartKnown
        ? int.parse(milestone!.label.split(' ').first)
        : isSince
            ? null
            : years ?? (isAhead || isToday ? written : null);

    late final CardWords words;
    late final String head;
    String stack = '';
    if (age != null) {
      final bool isPast = !isAhead && !isToday;
      head = isToday
          ? hasWho && !isMine
              ? 'Happy birthday, $name'
              : isMine
                  ? 'I turn $age today'
                  : 'Happy birthday'
          : isMine
              ? 'I ${isPast ? 'turned' : 'turn'} $age'
              : hasWho
                  ? '$who ${isPast ? 'turned' : 'turns'} $age'
                  : title;
      words =
          CardWords(number: '$age', line: '', name: head, date: longDate(day));
    } else if (isSince && isStartKnown && hasWho) {
      head = isMilestone && isAhead
          ? isMine
              ? 'I will be'
              : '$who will be'
          : isMilestone && !isToday
              ? isMine
                  ? 'I was'
                  : '$who was'
              : isMine
                  ? 'I am'
                  : '$who is';
      stack = '${_inLines(unit)}\nold';
      words = CardWords(
        number: number,
        line: isMine ? '' : '$unit old',
        name: isMine ? '$head $number $unit old' : who,
        date: isMilestone && !isToday
            ? 'On ${longDateWithYear(day)}'
            : 'Born on ${longDateWithYear(start)}',
      );
    } else if (isToday && !isSince) {
      head = isMine
          ? 'My birthday'
          : hasWho
              ? 'Happy birthday, $name'
              : title;
      words = CardWords(number: 'Today', name: head, date: longDate(day));
    } else {
      final CardWords general = _general(
          name: typed == null || typed!.isEmpty
              ? title
              : '$who${who.endsWith('s') ? '’' : '’s'} birthday');
      head = general.name;
      stack = isMilestone
          ? '${_inLines(unit)}\nsince'
          : isSince
              ? '${_inLines(unit)}\nago'
              : '${_inLines(unit)}\nto go';
      words = CardWords(
          number: number,
          line: stack.replaceAll('\n', ' '),
          name: head,
          date: general.date);
    }
    final CardWords counted = isSince || isToday
        ? words
        : CardWords(number: number, line: '$unit $toGo', name: head);
    return ShareWords._(
      kind: CardKind.cake,
      field: CardField.name,
      suggested: found,
      typed: typed,
      words: words,
      head: head,
      stack: stack,
      dots: _dots(counted),
    );
  }

  // Babies.

  ShareWords _child() {
    final RegExpMatch? match = _born.firstMatch(plain);
    String? found;
    for (int i = 1; match != null && i <= match.groupCount; i++) {
      found ??= match[i];
    }
    found = found?.trim();
    if (found != null && _notBorn.hasMatch(found)) found = null;
    // "Baby Aarav" that is still to come is not born.
    final bool isBorn = found != null && isStartKnown;
    final String name = _own(found ?? '');
    final String who = name.isEmpty ? 'The baby' : name;

    late final CardWords words;
    late final String head;
    if (isBorn && isSince) {
      final String verb = !isMilestone || isToday
          ? 'is'
          : isAhead
              ? 'will be'
              : 'was';
      head = '$who $verb\n$number $unit old';
      words = CardWords(
        number: number,
        line: '$unit old',
        name: who,
        date: isMilestone && !isToday
            ? 'On ${longDateWithYear(day)}, born on ${longDateWithYear(start)}'
            : 'Born on ${longDateWithYear(start)}',
      );
    } else if (years case final int n when isBorn) {
      final String old = '$n ${n == 1 ? 'year' : 'years'} old';
      head = isToday ? '$who is\n$old today' : '$who is\n$old in $number $unit';
      words = isToday
          ? CardWords(
              number: '$n',
              line: '${n == 1 ? 'year' : 'years'} old today',
              name: who,
              date: 'Born on ${longDateWithYear(start)}')
          : CardWords(
              number: number,
              line: '$unit until $who is $n',
              date: longDate(day));
    } else if (isBorn && isToday) {
      head = '$who is\nborn today';
      words =
          CardWords(number: 'Today', name: '$who is born', date: longDate(day));
    } else {
      final CardWords general =
          _general(name: typed == null || typed!.isEmpty ? title : typed);
      words = general;
      head = general.line.isEmpty
          ? general.name
          : isSince && !_done.hasMatch(plain)
              ? '$number $unit since\n${general.name}'
              : '${general.name}\n$number ${general.line}';
    }
    return ShareWords._(
      kind: CardKind.windows,
      field: found == null ? CardField.own : CardField.name,
      suggested: found ?? title,
      typed: typed,
      words: words,
      head: head,
      dots: _dots(words),
    );
  }

  // Trips.

  ShareWords _trip() {
    String rest = plain;
    final String company = _with.firstMatch(rest)?[1]?.trim() ?? '';
    rest = rest.replaceFirst(_with, '').trim();
    String? place =
        _placeAfter.firstMatch(rest)?[1] ?? _placeBefore.firstMatch(rest)?[1];
    place = place?.trim();
    if (place != null && (place.isEmpty || _notPlace.hasMatch(place))) {
      place = null;
    }
    final String found = place ?? (company.isEmpty ? title : rest);
    if (typedPlace case final String own when own.isNotEmpty) place = own;
    final String suggested = company;
    final String people = _own(suggested);
    final String about = place ?? found;

    final bool isOver = isSince;
    final String stack = isMilestone
        ? '${_inLines(unit)}\nsince'
        : isToday
            ? ''
            : isOver
                ? '${_inLines(unit)}\nago'
                : '${_inLines(unit)}\n$toGo';
    final CardWords words = CardWords(
      number: number,
      line: stack.replaceAll('\n', ' '),
      name: people.isEmpty ? about : '$about with $people',
      // The line above it says what the day is.
      date: !isMilestone
          ? dayLine
          : longDateWithYear(isToday ? start : day),
    );
    return ShareWords._(
      kind: CardKind.ticket,
      field: CardField.company,
      suggested: suggested,
      typed: typed,
      words: words,
      head: isUnderway
          ? place == null
              ? 'Trip'
              : 'In'
          : place == null
          ? isToday || isOver
              ? 'Trip'
              : 'Coming up'
          : isOver
              ? 'Trip to'
              : people.isEmpty
                  ? 'Off to'
                  : 'We are off to',
      stack: stack,
      place: about,
      company: people,
      suggestedPlace: found,
      when: isMilestone && isToday
          ? 'Since'
          : isOver
              ? 'On'
              : isUnderway
                  ? 'Until'
                  : 'Leaving',
      dots: _dots(words),
    );
  }
}

/// The milestone that [openedAs], the id of a [milestoneEvent], stands for. If
/// it is of the event itself, the one that is reached today, or null.
Milestone? milestoneToShare(
    EventModel event, String? openedAs, DateTime today) {
  final RegExpMatch? label =
      RegExp(r'#milestone:(\d+) (day|month|year)s?$').firstMatch(openedAs ?? '');
  if (label == null) {
    final Milestone? next = milestonesOf(event, today).firstOrNull;
    return next != null && DateHelpers.sameDay(next.day, today) ? next : null;
  }
  final int count = int.parse(label[1]!);
  final DateTime start = DateHelpers.normalizeDay(event.date);
  return label[2] == 'day'
      ? (
          label: DateHelpers.plural(count, 'day'),
          day: DateTime(start.year, start.month, start.day + count),
        )
      : label[2] == 'month'
          ? (
              label: DateHelpers.plural(count, 'month'),
              day: DateHelpers.monthsAfter(start, count),
            )
      : (
          label: DateHelpers.plural(count, 'year'),
          day: event
              .copyWith(date: start, recurrence: EventRecurrence.yearly)
              .occurrenceOnOrAfter(DateTime(start.year + count)),
        );
}
