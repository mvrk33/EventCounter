import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart' show byTitle;
import '../events/utils/calm.dart';
import 'widget_card.dart';
import 'widget_kind.dart';

/// So many are handed over at most, for when the app is not opened for long.
const int _most = 120;

/// An event as WidgetEvent.kt reads it. Android counts its days by itself. While
/// the app is locked, only the days are left. With [asRow] it looks as in a list,
/// or else as its card.
Map<String, Object?> widgetEvent(EventModel event, WidgetInput input,
    {bool asRow = false}) {
  Map<String, Object?> look() {
    final ({int color, String picture}) look = asRow
        ? widgetRowOf(event, input.scheme)
        : widgetCardOf(event, input.scheme);
    return <String, Object?>{
      't': event.title,
      'c': look.color,
      'p': look.picture,
      if (look.picture.isEmpty) 'e': shownEmoji(event),
      if (isCalm(event)) 'q': true,
    };
  }

  return <String, Object?>{
    'i': event.id,
    'd': widgetDay(event.date),
    'r': event.repeatName,
    // It repeats, but the user wants to know how long ago it began.
    if (event.mode == EventMode.countup &&
        event.recurrence != EventRecurrence.once)
      'up': true,
    'n': switch (DateHelpers.countInFor(event)) {
      CountIn.days => 'days',
      CountIn.months => 'months',
      // There is no room for the months and days of an exact count.
      CountIn.years || CountIn.exact => 'years',
    },
    if (!input.isLocked) ...look(),
  };
}

/// Those of [events] that are still ahead, as in the app: by day, and then by
/// their names. What repeats is always ahead.
List<EventModel> comingEvents(Iterable<EventModel> events, DateTime today) {
  final List<(DateTime, EventModel)> all = <(DateTime, EventModel)>[
    for (final EventModel event in events)
      if (event.occurrenceOnOrAfter(today) case final DateTime day
          when !day.isBefore(today))
        (day, event),
  ]..sort(((DateTime, EventModel) a, (DateTime, EventModel) b) {
      final int byDay = a.$1.compareTo(b.$1);
      return byDay != 0 ? byDay : byTitle(a.$2, b.$2);
    });
  return <EventModel>[
    for (final (DateTime _, EventModel event) in all.take(_most)) event,
  ];
}

/// For the widgets that show single events: those that were chosen, and what comes
/// next if one of them moves on by itself.
WidgetBoard eventsBoard(WidgetInput input) => <String, Object?>{
      'of': <String, Object?>{
        for (final EventModel event in input.events)
          if (input.chosen.contains(event.id))
            event.id: widgetEvent(event, input),
      },
      if (input.hasAutomatic)
        'next': <Object?>[
          for (final EventModel event
              in comingEvents(input.events, input.today))
            widgetEvent(event, input),
        ],
    };
