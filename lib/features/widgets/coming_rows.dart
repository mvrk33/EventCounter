import '../../shared/utils/date_helpers.dart' show CountIn;
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart' show byTitle;
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../looks/colour_scheme.dart';
import '../looks/row_words.dart';
import 'widget_card.dart';

/// More than the largest widget has room for, so that it also has enough to show
/// if the app is not opened for a long time.
const int _maxRows = 200;

/// The milestones of an event that are planned ahead. The widget lists the first
/// that has not passed, as the app does.
const int _milestones = 3;

/// [countIn] for the widgets, which take a smaller unit while the count is still
/// zero. "2 years 8 months 23 days" has no room there.
String widgetUnitOf(CountIn countIn) => switch (countIn) {
      CountIn.days => 'days',
      CountIn.months => 'months',
      CountIn.years || CountIn.exact => 'years',
    };

/// What the widget lists as coming up, as Android gets it: [events], their
/// milestones and [reminders], which are events that are never saved. It works
/// out the next dates by itself, see ComingUp.kt. On one day, they are in the
/// order given by `n`, which is that of the app. With [hideNames], only the days
/// are left. [countInOf] are those with a unit of their own. Dates from Spendlight are missing, as they must not be stored.
List<Map<String, Object>> comingRows({
  required Iterable<EventModel> events,
  required Iterable<EventModel> reminders,
  required DateTime today,
  required ColourScheme? scheme,
  required bool hideNames,
  Map<String, CountIn> countInOf = const <String, CountIn>{},
}) {
  final List<EventModel> named = <EventModel>[
    for (final EventModel event in events) ...<EventModel>[
      if (!event.isUnderway(today) &&
          !event.occurrenceOnOrAfter(today).isBefore(today))
        event,
      // Already before it begins, for when the app is not opened until then. The
      // widget lists only the first of the two that has not passed.
      if (event.atLastDay case final EventModel last
          when !last.date.isBefore(today))
        last,
      for (final Milestone milestone
          in milestonesOf(event, today, count: _milestones))
        milestoneEvent(event, milestone),
    ],
  ]..sort(byTitle);
  final List<(int, EventModel, DateTime)> all = <(int, EventModel, DateTime)>[
    for (final (int i, EventModel event)
        in <EventModel>[...named, ...reminders].indexed)
      (i, event, event.occurrenceOnOrAfter(today)),
  ];
  if (all.length > _maxRows) {
    all.sort(((int, EventModel, DateTime) a, (int, EventModel, DateTime) b) =>
        a.$3.compareTo(b.$3));
  }

  Map<String, Object> look(EventModel event, DateTime next) {
    final (:String title, :String? about) =
        // As it is ahead, also if it counts up in the app.
        rowWords(event.copyWith(mode: EventMode.countdown));
    final ({int color, String picture}) row = widgetRowOf(event, scheme);
    return <String, Object>{
      't': title,
      if (about != null) ...<String, Object>{
        'a': about,
        // Next year, "turns 60" is no longer true.
        'u': next.toIso8601String().substring(0, 10),
      },
      'e': shownEmoji(event),
      'p': row.picture,
      'c': row.color,
    };
  }

  return <Map<String, Object>>[
    for (final (int order, EventModel event, DateTime next) in all.take(_maxRows))
      <String, Object>{
        'i': event.id,
        'd': event.date.toIso8601String().substring(0, 10),
        'r': event.repeatName,
        'n': order,
        if (isMilestone(event) && !isCalm(event)) 'm': true,
        if (countInOf[event.id] ?? countInOf[savedEventId(event.id)]
            case final CountIn countIn)
          'k': widgetUnitOf(countIn),
        if (!hideNames) ...look(event, next),
      },
  ];
}
