import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../folders/folder_index.dart';
import '../folders/models/folder.dart';
import '../notifications/notification_service.dart' show progressOf;

/// What the live notification of an event says on certain [days]. Android shows
/// it and works out the rest from it, see LivePlan.kt.
class LiveCard {
  const LiveCard({
    required this.id,
    required this.days,
    this.title = '',
    this.detail = '',
    this.items = const <({String text, bool done})>[],
    this.isHidden = false,
    this.startsItself = false,
    required this.oldNotification,
    this.rests = const <DateTime, ({String title, String text, int progress})>{},
  });

  /// Of the event, also on the day of a milestone.
  final String id;
  final List<DateTime> days;
  final String title;

  /// Shown after the date if there is nothing to tick.
  final String detail;
  final List<({String text, bool done})> items;

  /// Whether names stay in the app, as it is locked.
  final bool isHidden;

  /// Whether it comes without being asked for on its day.
  final bool startsItself;

  /// The number of the ordinary notification, whose place it takes.
  final int oldNotification;

  /// What the ordinary one says after each of the [days], as it is back then.
  /// Empty if the event has none.
  final Map<DateTime, ({String title, String text, int progress})> rests;

  static String _key(DateTime day) => day.toIso8601String().substring(0, 10);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'days': <String>[for (final DateTime day in days) _key(day)],
        'title': title,
        'detail': detail,
        'items': <Map<String, dynamic>>[
          for (final ({String text, bool done}) item in items)
            <String, dynamic>{'text': item.text, 'done': item.done},
        ],
        'hidden': isHidden,
        'auto': startsItself,
        'old': oldNotification,
        'rests': <String, dynamic>{
          for (final MapEntry<DateTime,
                  ({String title, String text, int progress})> rest
              in rests.entries)
            _key(rest.key): <String, dynamic>{
              'title': rest.value.title,
              'text': rest.value.text,
              'progress': rest.value.progress,
            },
        },
      };
}

bool _comesOn(EventModel event, DateTime day) =>
    DateHelpers.sameDay(event.occurrenceOnOrAfter(day), day);

/// "Today: Mum's birthday", or "Wedding: 1000 days today" for a milestone.
/// Null if [event] has nothing on [today], a date without a time.
String? liveTitle(EventModel event, DateTime today) {
  if (_comesOn(event, today)) return 'Today: ${event.title}';
  final Milestone? next = milestonesOf(event, today).firstOrNull;
  return next != null && DateHelpers.sameDay(next.day, today)
      ? '${event.title}: ${next.label} today'
      : null;
}

/// How many days of an event are planned ahead, in case the app is not opened.
int _daysAhead(EventRecurrence recurrence) => switch (recurrence) {
      EventRecurrence.once => 1,
      EventRecurrence.weekly => 8,
      EventRecurrence.monthly => 3,
      EventRecurrence.yearly => 2,
    };

/// The cards of all events that have something on [today], and of the coming days
/// of those with [EventModel.liveNotification], which start by themselves. With
/// [isAppLocked], nothing about an event leaves the app but its days.
List<LiveCard> liveCards({
  required Iterable<EventModel> events,
  required Iterable<Folder> folders,
  required DateTime today,
  required bool isAppLocked,
  required int Function(String eventId) oldNotification,
}) {
  final FolderIndex index = FolderIndex(folders);
  final List<LiveCard> cards = <LiveCard>[];
  for (final EventModel event in events) {
    Map<DateTime, ({String title, String text, int progress})> rests(
            List<DateTime> days) =>
        <DateTime, ({String title, String text, int progress})>{
          if (event.liveNotification)
            for (final DateTime day in days)
              day: _restAfter(event, day, isAppLocked: isAppLocked),
        };
    LiveCard card(String title, List<DateTime> days,
            {required bool startsItself}) =>
        isAppLocked
            ? LiveCard(
                id: event.id,
                days: days,
                isHidden: true,
                startsItself: startsItself,
                oldNotification: oldNotification(event.id),
                rests: rests(days),
              )
            : LiveCard(
                id: event.id,
                days: days,
                title: title,
                detail: _detail(event, index.folderOf(event)),
                items: <({String text, bool done})>[
                  for (final String item in event.checklist)
                    (text: item, done: event.checklistDone.contains(item)),
                ],
                startsItself: startsItself,
                oldNotification: oldNotification(event.id),
                rests: rests(days),
              );

    final String? title = liveTitle(event, today);
    if (title != null) {
      cards.add(card(title, <DateTime>[today],
          startsItself: event.liveNotification && _comesOn(event, today)));
    }
    if (!event.liveNotification) continue;
    final List<DateTime> later = <DateTime>[];
    DateTime from = DateTime(today.year, today.month, today.day + 1);
    for (int i = 0; i < _daysAhead(event.recurrence); i++) {
      final DateTime day = event.occurrenceOnOrAfter(from);
      if (day.isBefore(from) || day.year > 9999) break;
      later.add(day);
      from = DateTime(day.year, day.month, day.day + 1);
    }
    if (later.isNotEmpty) {
      cards.add(card('Today: ${event.title}', later, startsItself: true));
    }
  }
  return cards;
}

({String title, String text, int progress}) _restAfter(
    EventModel event, DateTime day,
    {required bool isAppLocked}) {
  final (:String text, :int progress) =
      progressOf(event, DateTime(day.year, day.month, day.day + 1));
  return (
    title: isAppLocked ? '' : '${shownEmoji(event)} ${event.title}',
    text: text,
    progress: progress,
  );
}

/// The first line of the notes, or else the folder.
String _detail(EventModel event, Folder? folder) {
  final String line = event.notes
      .split('\n')
      .map((String line) => line.trim())
      .firstWhere((String line) => line.isNotEmpty,
          orElse: () => folder?.name ?? '');
  final Iterable<int> letters = line.runes;
  return letters.length <= 100
      ? line
      : '${String.fromCharCodes(letters.take(99))}…';
}
