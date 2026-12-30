import 'package:intl/intl.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../special/day_facts.dart';
import '../../special/fancy.dart';
import '../../special/great_day_words.dart';
import '../widget_kind.dart';

const WidgetKind specialWidget = WidgetKind(
  name: 'special',
  title: 'Special today',
  text: 'New every morning',
  picture: 'rocket',
  color: 0xFF26357A,
  isAlwaysSent: true,
  board: specialBoard,
);

const int _days = 120;

/// The same before there is a widget, as this is worked out for everybody.
const int _daysBefore = 14;

/// The most special fact of each day ahead. It is not about the events of the user
/// and has no names of theirs, so it is the same while the app is locked.
WidgetBoard? specialBoard(WidgetInput input) {
  final DayFacts facts = input.read(dayFactsProvider);
  if (facts is NoFacts) return null;
  final FactChoice choice = input.read(factChoiceProvider);
  final DateTime today = input.today;
  DateTime after(int days) =>
      DateTime(today.year, today.month, today.day + days);
  final List<EventModel> calm = <EventModel>[
    for (final EventModel event in input.events)
      if (isCalm(event)) event,
  ];
  final int days = input.placed.isEmpty ? _daysBefore : _days;
  return boardOfDays(<DateTime, Map<String, Object?>>{
    // From yesterday on, which it still can be further west.
    for (int i = -1; i < days; i++)
      after(i): specialOf(facts, choice, after(i),
          isCalm: calm.any((EventModel event) =>
              event.occurrenceOnOrAfter(after(i)) == after(i))),
  }, end: after(days - 1));
}

/// What to say about [day]: h heading, t title, d text, p picture, and g the great
/// day that a tap opens. Of [choice] only, and never twice in a row what goes on
/// for weeks. On the day of a death or a hard time, [isCalm], there is no feast and
/// no birthday, only the Moon.
Map<String, Object?> specialOf(DayFacts facts, FactChoice choice, DateTime day,
    {bool isCalm = false}) {
  final List<DayFact> all = facts.on(day, choice: choice);
  if (isCalm) {
    final DayFact? moon = all
        .where((DayFact fact) =>
            fact.id == 'moon' || fact.id == 'moon-full')
        .firstOrNull;
    return moon == null ? _date(day) : _entry(facts, moon);
  }
  bool goesOn(DayFact fact) => fact.id.startsWith('during-');
  bool isNear(DayFact fact) => fact.id.startsWith('near-');
  final List<DayFact> known = <DayFact>[
    ...all,
    if (choice.kinds.contains(FactKind.fancy)) ..._fancy(day),
  ];
  final List<DayFact> good = <DayFact>[
    for (final DayFact fact in known)
      if (fact.weight >= 2 && !goesOn(fact)) fact,
  ];
  if (good.isNotEmpty) {
    final int most = good
        .map((DayFact fact) => fact.weight)
        .reduce((int a, int b) => a > b ? a : b);
    final List<DayFact> best = <DayFact>[
      for (final DayFact fact in good)
        if (fact.weight == most) fact,
    ];
    // Of many that are as good, not always a person.
    return _entry(facts,
        most > 2 ? best.first : best[(day.day + day.month) % best.length]);
  }
  final DayFact? other = known.where(goesOn).firstOrNull ??
      known.where((DayFact fact) => !isNear(fact)).firstOrNull;
  if (other != null) return _entry(facts, other);
  // Whoever only wants festivals hears of the next one.
  final GreatDay? next = facts
      .greatDays(day, DateTime(day.year + 1, day.month, day.day),
          choice: choice)
      .where((GreatDay great) => great.isExact && great.start.isAfter(day))
      .firstOrNull;
  return next == null
      ? _date(day)
      : <String, Object?>{
          'h': 'Next',
          't': next.name,
          'd': whenOf(next),
          'p': next.picture,
          'g': next.id,
        };
}

Map<String, Object?> _date(DateTime day) => <String, Object?>{
      'h': 'Today',
      't': DateFormat('EEEE d MMMM', 'en_US').format(day),
      'p': 'calendar',
    };

final RegExp _falls = RegExp(r'^It (?:falls|fell) on ');

Map<String, Object?> _entry(DayFacts facts, DayFact fact) => <String, Object?>{
      'h': switch (fact.kind) {
        FactKind.person => 'Born on this day',
        FactKind.history => 'On this day',
        FactKind.sky => 'In the sky',
        FactKind.fancy => 'The date',
        FactKind.festival || FactKind.worldDay => 'Today',
      },
      // The widget is about the day, not about an event that falls on it.
      't': nameIn(fact).replaceFirst(_falls, ''),
      'd': fact.text,
      'p': fact.picture,
      if (facts.greatDay(fact.id.replaceFirst('during-', ''))
          case final GreatDay great)
        'g': great.id,
    };

/// What only the numbers of [day] say, such as 7.7.77.
List<DayFact> _fancy(DateTime day) => <DayFact>[
      for (final Fancy fancy in fancyOf(EventModel(
          id: '',
          title: '',
          date: day,
          category: '',
          color: 0,
          emoji: '',
          notes: '',
          mode: EventMode.countdown,
          reminderDays: const <int>[],
          countUnit: EventCountUnit.days,
          createdAt: day,
          updatedAt: day)))
        // The others are among the facts.
        if (const <FancyKind>{
          FancyKind.sameNumbers,
          FancyKind.dayIsMonth,
          FancyKind.mirror,
          FancyKind.countingUp,
          FancyKind.leapDay,
        }.contains(fancy.kind))
          DayFact(
              id: 'fancy-${fancy.kind.name}',
              kind: FactKind.fancy,
              title: fancy.title,
              text: '${fancy.text}.',
              picture: FactKind.fancy.picture,
              weight: 3),
    ];
