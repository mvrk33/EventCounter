import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart' show byTitle;
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../widget_events.dart';
import '../widget_kind.dart';

const WidgetKind lineWidget = WidgetKind(
  name: 'line',
  title: 'Line of milestones',
  text: 'Reached, next and later',
  picture: 'sports_medal',
  color: 0xFFA92440,
  choices: WidgetChoiceList.event,
  board: lineBoard,
);

const int _days = 400;

/// More changes than this are not handed over: with many events, the widget asks
/// for the app sooner.
const int _most = 120;

/// The widest widget shows two that were reached, the next one and three more.
const int _before = 2;
const int _after = 4;

/// The lines of the chosen events, and under "auto" always that of the event whose
/// milestone comes next. The events themselves are only there once.
WidgetBoard lineBoard(WidgetInput input) {
  final DateTime today = input.today;
  final DateTime end =
      DateTime(today.year, today.month, today.day + _days - 1);
  final Map<String, EventModel> used = <String, EventModel>{};
  Map<String, Object?> entry(EventModel event, List<Milestone> line) {
    used[event.id] = event;
    return <String, Object?>{
      'e': event.id,
      'm': <Object?>[
        for (final Milestone milestone in line)
          <String, Object?>{'l': milestone.label, 'd': widgetDay(milestone.day)},
      ],
    };
  }

  final Map<String, WidgetBoard> boards = <String, WidgetBoard>{
    for (final EventModel event in input.events)
      if (input.chosen.contains(event.id))
        event.id: boardOfDays(
            _alsoYesterday(<DateTime, Map<String, Object?>>{
              for (final (DateTime day, List<Milestone> line)
                  in linesOf(event, today, end))
                day: entry(event, line),
            }, today),
            end: end),
  };
  if (input.hasAutomatic) {
    final Map<DateTime, Map<String, Object?>> days =
        <DateTime, Map<String, Object?>>{};
    DateTime from = today;
    for (final (DateTime day, EventModel event)
        in _milestonesAhead(input.events, today)) {
      // Another one is on the same day.
      if (day.isBefore(from)) continue;
      if (from.isAfter(end) || days.length >= _most) break;
      for (final (DateTime change, List<Milestone> line)
          in linesOf(event, from, day)) {
        days[change] = entry(event, line);
      }
      from = DateTime(day.year, day.month, day.day + 1);
    }
    boards['auto'] = days.isEmpty
        ? boardOfDays(
            _alsoYesterday(<DateTime, Map<String, Object?>>{
              today: const <String, Object?>{},
            }, today),
            end: end)
        : boardOfDays(_alsoYesterday(days, today),
            end: from.isAfter(end)
                ? end
                : DateTime(from.year, from.month, from.day - 1));
  }
  return <String, Object?>{
    ...boardOfChoices(boards),
    'events': <String, Object?>{
      for (final EventModel event in used.values)
        event.id: widgetEvent(event, input),
    },
  };
}

/// [days] with the line of [today] for the day before, which it still can be in a
/// time zone further west.
Map<DateTime, Map<String, Object?>> _alsoYesterday(
        Map<DateTime, Map<String, Object?>> days, DateTime today) =>
    <DateTime, Map<String, Object?>>{
      if (days[today] case final Map<String, Object?> line)
        DateTime(today.year, today.month, today.day - 1): line,
      ...days,
    };

/// What [timelineOf] says of [event] from [from] to [end], only for the days on
/// which it changes. Worked out for every day, it would take too long.
List<(DateTime, List<Milestone>)> linesOf(
    EventModel event, DateTime from, DateTime end) {
  final DateTime start = DateHelpers.normalizeDay(event.date);
  DateTime after(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);
  final List<(DateTime, List<Milestone>)> lines =
      <(DateTime, List<Milestone>)>[];
  DateTime? day = from;
  while (day != null && !day.isAfter(end)) {
    final DateTime now = day;
    final List<Milestone> line =
        timelineOf(event, now, before: _before, after: _after);
    lines.add((now, line));
    day = <DateTime>[
      start,
      // It then only lists what is rounder.
      after(start, 3650),
      after(start, 10950),
      for (final Milestone milestone in line) ...<DateTime>[
        after(milestone.day, 1),
        // Until then, it is listed because it was just reached.
        after(milestone.day, 31),
      ],
    ].where((DateTime other) => other.isAfter(now)).fold<DateTime?>(
        null,
        (DateTime? first, DateTime other) =>
            first == null || other.isBefore(first) ? other : first);
  }
  return lines;
}

/// The next milestones of all [events] that began already, soonest first. Nobody
/// waits for those of a death or a hard time: they have to be chosen.
List<(DateTime, EventModel)> _milestonesAhead(
        List<EventModel> events, DateTime today) =>
    <(DateTime, EventModel)>[
      for (final EventModel event in events)
        if (!isCalm(event))
          for (final Milestone milestone
              in timelineOf(event, today, before: 0, after: 8))
            (milestone.day, event),
    ]..sort(((DateTime, EventModel) a, (DateTime, EventModel) b) {
        final int byDay = a.$1.compareTo(b.$1);
        return byDay != 0 ? byDay : byTitle(a.$2, b.$2);
      });
