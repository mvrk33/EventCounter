import 'package:flutter/foundation.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';

/// The cards for special dates, each with its scene and movement. The names must
/// never change, as they are saved.
enum FancyKind {
  leapDay,

  /// 12.12.12 and 11.11.11.
  sameNumbers,

  /// 4.4.24.
  dayIsMonth,

  /// 22.02.2022: the same from both ends.
  mirror,

  /// 10.11.12.
  countingUp,

  /// 1234 or 777 days.
  fancyCount,
  eclipse,
  fullMoon,
  shootingStars,
  longestDay,
  moonLanding,
  piDay,
  pushkaralu,
  ugadi,
  bornWith,
  firstSteps,
}

/// Why a date is fancy.
@immutable
class Fancy {
  const Fancy(this.kind, this.day, this.title, this.text,
      {this.numbers = const <String>[]});

  final FancyKind kind;
  final DateTime day;

  /// "12.12.12".
  final String title;

  /// "A date you see once in a hundred years".
  final String text;

  /// For its tiles: 12, 12, 12.
  final List<String> numbers;
}

/// What is fancy about the date of [event], the rarest first. Empty for a loss
/// or a hard time, and for what comes back every week or month. Only from the
/// calendar: what comes from the facts is made with [fancyFromFact].
List<Fancy> fancyOf(EventModel event, {DateTime? today}) {
  if (isCalm(event) ||
      event.recurrence == EventRecurrence.weekly ||
      event.recurrence == EventRecurrence.monthly) {
    return const <Fancy>[];
  }
  // Of a yearly event the first day, of a milestone its own.
  final DateTime day = DateHelpers.normalizeDay(event.date);
  final Fancy? count = _countOf(event, day, today ?? DateTime.now());
  return <Fancy>[
    if (day.month == 2 && day.day == 29)
      Fancy(FancyKind.leapDay, day, '29 February',
          'It exists only every four years'),
    if (_hasYear(event)) ..._numbersOf(day),
    if (count != null) count,
    if (day.month == 3 && day.day == 14)
      Fancy(FancyKind.piDay, day, 'Pi Day', '14 March, or 3.14'),
    if (day.month == 6 && day.day == 21)
      Fancy(
          FancyKind.longestDay, day, '21 June', 'The longest day of the year'),
    if (day.month == 12 && (day.day == 13 || day.day == 14))
      Fancy(FancyKind.shootingStars, day, 'A night of shooting stars',
          'The Geminids, around 14 December'),
    if (day.month == 8 && (day.day == 12 || day.day == 13))
      Fancy(FancyKind.shootingStars, day, 'A night of shooting stars',
          'The Perseids, around 12 August'),
  ];
}

/// The card for something from the facts, or null if [kind] is not one of those
/// below, [title] is empty, or [event] is a loss or a hard time. [day] is that
/// of the fact, only for [FancyKind.bornWith] that of the event. What the card
/// shows, apart from the name of the event:
///
/// - eclipse: "The Moon covers the Sun", "Total eclipse on 2 August 2027"
/// - fullMoon: "A full Moon that night"; the text is the day if it is empty
/// - moonLanding: "India landed on the Moon", "Chandrayaan-3, 23 August 2023"
/// - pushkaralu: "Godavari Pushkaralu", "After 12 years, the river calls"
/// - ugadi: "Ugadi", "and your 3rd anniversary"
/// - bornWith: the name, "Scientist, President, teacher", and in [numbers] the
///   day this person was born: "15 October 1931"
/// - firstSteps: "The first steps on the Moon", "July 1969"
Fancy? fancyFromFact(FancyKind kind,
    {required EventModel event,
    required DateTime day,
    required String title,
    String text = '',
    List<String> numbers = const <String>[]}) {
  final bool isFact = switch (kind) {
    FancyKind.eclipse ||
    FancyKind.fullMoon ||
    FancyKind.moonLanding ||
    FancyKind.pushkaralu ||
    FancyKind.ugadi ||
    FancyKind.bornWith ||
    FancyKind.firstSteps =>
      true,
    _ => false,
  };
  if (!isFact || title.trim().isEmpty || isCalm(event)) return null;
  return Fancy(kind, DateHelpers.normalizeDay(day), title.trim(), text.trim(),
      numbers: numbers);
}

/// Whether [event] began on 29 February and comes back every year.
bool isLeapDay(EventModel event) =>
    event.recurrence == EventRecurrence.yearly &&
    event.date.month == DateTime.february &&
    event.date.day == 29;

/// Whether the year of its date means something. A birthday or an anniversary is
/// often written down with the year of its next day.
bool _hasYear(EventModel event) =>
    event.recurrence != EventRecurrence.yearly || knowsFirstDay(event);

/// What the numbers of [day] show, at most one of each kind.
List<Fancy> _numbersOf(DateTime day) {
  final int d = day.day;
  final int m = day.month;
  final int y = day.year % 100;
  String two(int number) => '$number'.padLeft(2, '0');
  final String full = '${two(d)}${two(m)}${day.year}';
  // 4.4.24, but 05.05.05.
  final List<String> parts = d == y
      ? <String>[two(d), two(m), two(y)]
      : <String>['$d', '$m', two(y)];
  final String title = parts.join('.');
  final String? steps = _stepsOf(d, m, y);
  return <Fancy>[
    if (d == m && m == y)
      Fancy(FancyKind.sameNumbers, day, title,
          'A date you see once in a hundred years',
          numbers: parts)
    else if (d == m && _isLike(d, y))
      Fancy(FancyKind.dayIsMonth, day, title,
          'Day $d, month $m, year ${two(y)}',
          numbers: parts),
    if (full == full.split('').reversed.join())
      Fancy(FancyKind.mirror, day, '${two(d)}.${two(m)}.${day.year}',
          'The same from both ends',
          numbers: <String>[full.substring(0, 4), full.substring(4)]),
    if (steps != null)
      Fancy(FancyKind.countingUp, day, title, steps, numbers: parts),
  ];
}

/// Whether the year [y] goes with a day and month of [d]: it is a multiple that
/// also ends like it, as in 4.4.24 and 5.5.25, or one such as 11.11.22.
bool _isLike(int d, int y) =>
    d == 1 ? y == 11 : y > d && y % d == 0 && (d >= 10 || y % 10 == d);

/// What to say about three numbers that go up, or null if they are only three
/// numbers.
String? _stepsOf(int d, int m, int y) {
  if (m == d + 1 && y == m + 1) return 'Counting up';
  if (d < 2) return null;
  if (m == 2 * d && y == 2 * m) return 'Each twice the one before';
  if (m == 2 * d && y == 3 * d) {
    return 'Counting up in ${const <String>[
      'twos', 'threes', 'fours', 'fives', 'sixes', //
    ][d - 2]}';
  }
  return null;
}

/// Not round, but nice to look at: 777, 1111, 1234, 12345 and 4321.
bool isFancyCount(int days) {
  final String text = '$days';
  if (days < 100 || text.contains('666')) return false;
  return text.split('').toSet().length == 1 ||
      text == '123' ||
      text.length > 3 &&
          ('123456789'.contains(text) || '54321'.endsWith(text));
}

/// How many days before it a fancy number is shown. Later ones would be there
/// for every event.
const int _soon = 7;

/// The fancy number of days that [event] has today or in the next days.
Fancy? _countOf(EventModel event, DateTime day, DateTime today) {
  Fancy? fancy(int days, DateTime on) => isFancyCount(days)
      ? Fancy(FancyKind.fancyCount, on, '$days days', 'Not round, but perfect',
          numbers: '$days'.split(''))
      : null;
  if (milestoneLabel(event) case final String label) {
    final RegExpMatch? days = RegExp(r'^(\d+) days$').firstMatch(label);
    return days == null ? null : fancy(int.parse(days[1]!), day);
  }
  final DateTime now = DateHelpers.normalizeDay(today);
  final int passed = DateHelpers.daysBetween(day, now);
  if (passed < 0) {
    // Every yearly event has 111 days to go once a year.
    return event.recurrence == EventRecurrence.once
        ? fancy(-passed, now)
        : null;
  }
  if (!hasMilestones(event) || !_hasYear(event)) return null;
  for (int i = 0; i <= _soon; i++) {
    final Fancy? found =
        fancy(passed + i, DateTime(now.year, now.month, now.day + i));
    if (found != null) return found;
  }
  return null;
}
