import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart' show byTitle;
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../../looks/look_board.dart' show remindersAheadProvider;
import '../widget_events.dart';
import '../widget_kind.dart';

const WidgetKind monthWidget = WidgetKind(
  name: 'month',
  title: 'The month',
  text: 'With your days',
  picture: 'calendar',
  color: 0xFF2F68CE,
  board: monthBoard,
);

const int _days = 400;

/// More are not handed over: the widget then asks for the app sooner.
const int _most = 220;

/// The user's days for the months ahead: events, their milestones and what the
/// reminders ask for. MonthWidget.kt puts them into the month, also those that come
/// back. While the app is locked, they have no names.
WidgetBoard monthBoard(WidgetInput input) {
  final DateTime today = input.today;
  // The first week of the month can begin in the one before.
  final DateTime from = DateTime(today.year, today.month, -5);
  DateTime end = DateTime(today.year, today.month, today.day + _days);
  final List<(DateTime, EventModel)> marks = <(DateTime, EventModel)>[
    for (final EventModel event in <EventModel>[
      ...input.events.toList()..sort(byTitle),
      for (final EventModel event in input.events)
        // Nobody counts the days since a death or a hard time to a round number.
        if (!isCalm(event))
          for (final Milestone milestone
              in milestonesOf(event, from, count: 4))
            milestoneEvent(event, milestone),
      ...input.read(remindersAheadProvider),
    ])
      if (event.occurrenceOnOrAfter(from) case final DateTime day
          when !day.isBefore(from) && !day.isAfter(end))
        (day, event),
  ];
  if (marks.length > _most) {
    final List<(int, (DateTime, EventModel))> byDay = marks.indexed.toList()
      ..sort(((int, (DateTime, EventModel)) a,
          (int, (DateTime, EventModel)) b) {
        final int more = a.$2.$1.compareTo(b.$2.$1);
        return more != 0 ? more : a.$1 - b.$1;
      });
    final DateTime last = DateHelpers.normalizeDay(byDay[_most].$2.$1);
    marks
      ..clear()
      ..addAll(<(DateTime, EventModel)>[
        for (final (int _, (DateTime, EventModel) mark) in byDay.take(_most))
          mark,
      ]);
    // Up to the day before the first that is missing.
    final DateTime known = DateTime(last.year, last.month, last.day - 1);
    end = known.isBefore(today) ? today : known;
  }
  return <String, Object?>{
    // From yesterday on, which it still can be further west.
    ...boardOfDays(<DateTime, Map<String, Object?>>{
      DateTime(today.year, today.month, today.day - 1):
          const <String, Object?>{},
    }, end: end),
    'marks': <Object?>[
      for (final (DateTime _, EventModel event) in marks)
        widgetEvent(event, input, asRow: true),
    ],
  };
}
