import '../../../shared/utils/date_helpers.dart';
import '../../special/day_facts.dart';
import '../../special/great_day_words.dart';
import '../widget_card.dart' show rgbOf;
import '../widget_kind.dart';

const WidgetKind waitWidget = WidgetKind(
  name: 'wait',
  title: 'What you wait for',
  text: 'Festival, river, eclipse',
  picture: 'water_wave',
  color: 0xFF0B7A86,
  choices: WidgetChoiceList.great,
  isAlwaysSent: true,
  board: waitBoard,
);

/// For how long the one that moves on knows what comes next.
const int _days = 400;

/// The same before there is a widget, as this is worked out for everybody.
const int _daysBefore = 60;

/// So many times of one series are enough: a Pushkaralu comes after 12 years.
const int _times = 3;

/// A great day as WaitWidget.kt reads it. Android counts the days by itself. While
/// the app is locked, only the days are left.
Map<String, Object?> waitEntry(GreatDay day, {required bool isLocked}) =>
    <String, Object?>{
      'd': widgetDay(day.start),
      'e': widgetDay(lastDayOf(day)),
      // Only this much is known: "August 2029".
      if (!day.isExact) ...<String, Object?>{
        'y': '${day.start.year}',
        if (whenOf(day) != '${day.start.year}') 'w': whenOf(day),
      },
      if (!isLocked) ...<String, Object?>{
        'i': day.id,
        't': day.name,
        'p': day.picture,
        'c': rgbOf(cardColour(colourOf(day))),
        if (day.isExact && !day.isOfficial) 'x': true,
      },
    };

/// The next times of what was chosen, and under "auto" what is worth waiting for,
/// one after the other.
WidgetBoard? waitBoard(WidgetInput input) {
  final DayFacts facts = input.read(dayFactsProvider);
  if (facts is NoFacts) return null;
  return boardOfChoices(<String, WidgetBoard>{
    for (final String series in input.chosen)
      if (facts.series(series) case final List<GreatDay> all
          when all.isNotEmpty)
        series: _boardOf(all, input),
    if (input.hasAutomatic || input.placed.isEmpty)
      'auto': _automatic(facts, input),
  });
}

/// In a time zone further west, it can still be yesterday.
DateTime _yesterday(DateTime today) =>
    DateTime(today.year, today.month, today.day - 1);

DateTime _after(DateTime day) => DateTime(day.year, day.month, day.day + 1);

WidgetBoard _boardOf(List<GreatDay> all, WidgetInput input) {
  final Map<DateTime, Map<String, Object?>> days =
      <DateTime, Map<String, Object?>>{};
  DateTime from = _yesterday(input.today);
  final List<GreatDay> ahead = <GreatDay>[
    for (final GreatDay day in all)
      if (!lastDayOf(day).isBefore(input.today)) day,
  ];
  for (final GreatDay day in ahead.take(_times)) {
    if (lastDayOf(day).isBefore(from)) continue;
    days[from] = waitEntry(day, isLocked: input.isLocked);
    from = _after(lastDayOf(day));
  }
  if (ahead.length > _times) {
    return boardOfDays(days, end: DateTime(from.year, from.month, from.day - 1));
  }
  // Nobody knows of another one.
  days[from] = const <String, Object?>{'over': true};
  return boardOfDays(days, end: DateTime(from.year + 10));
}

WidgetBoard _automatic(DayFacts facts, WidgetInput input) {
  final DateTime today = input.today;
  final DateTime end = DateTime(today.year, today.month,
      today.day + (input.placed.isEmpty ? _daysBefore : _days));
  final Map<DateTime, Map<String, Object?>> days =
      <DateTime, Map<String, Object?>>{};
  DateTime from = _yesterday(today);
  for (final GreatDay day
      in worthWaiting(facts, input.read(factChoiceProvider), today, end)) {
    days[from] = waitEntry(day, isLocked: input.isLocked);
    // It goes on for months sometimes, and then other days come.
    from = _after(day.start);
  }
  return days.isEmpty
      ? boardOfDays(
          <DateTime, Map<String, Object?>>{from: const <String, Object?>{}},
          end: end)
      : boardOfDays(days, end: DateTime(from.year, from.month, from.day - 1));
}

/// The great ones of [choice] that begin from [today] to [end], one for a day. If
/// there are none, any that begin then.
List<GreatDay> worthWaiting(
    DayFacts facts, FactChoice choice, DateTime today, DateTime end) {
  final List<GreatDay> all = <GreatDay>[
    for (final GreatDay day in facts.greatDays(today, end, choice: choice))
      if (day.isExact && !day.start.isBefore(today)) day,
  ];
  final List<GreatDay> great = <GreatDay>[
    for (final GreatDay day in all)
      if (isRare(day) || _isGreat(facts, choice, day)) day,
  ];
  final Map<DateTime, GreatDay> found = <DateTime, GreatDay>{};
  for (final GreatDay day in great.isEmpty ? all : great) {
    final DateTime start = DateHelpers.normalizeDay(day.start);
    final GreatDay? other = found[start];
    if (other == null || (day.everyYears ?? 1) > (other.everyYears ?? 1)) {
      found[start] = day;
    }
  }
  return found.values.toList();
}

/// Whether [day] is one that brings the star to a card. Those with a fixed date
/// have another id among the facts.
bool _isGreat(DayFacts facts, FactChoice choice, GreatDay day) =>
    facts.on(day.start, choice: choice).any((DayFact fact) =>
        fact.weight >= 3 &&
        (fact.id == day.id || fact.title.endsWith(day.name)));
