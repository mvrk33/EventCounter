import 'dart:ui' show Brightness;

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../folders/folder_index.dart';
import '../folders/models/folder.dart';
import '../looks/colour_scheme.dart';
import '../looks/views/scene_art.dart';
import '../widgets/widget_card.dart' show widgetCardOf;

/// What a notification looks like, as the card of the event in the app. With the
/// app lock on there is none, as already the picture tells what it is about.
class LiveLook {
  const LiveLook({
    required this.name,
    required this.color,
    required this.picture,
    required this.beside,
    required this.scene,
    this.isQuiet = false,
  });

  factory LiveLook.of(EventModel event, ColourScheme? scheme) {
    final ({int color, String picture}) card = widgetCardOf(event, scheme);
    final SceneArt art = SceneArt.of(event, Brightness.light, scheme);
    return LiveLook(
      name: event.title,
      color: card.color,
      picture: card.picture,
      // A candle stands alone.
      beside: isCalm(event) ? '' : art.pictures.small1,
      scene: art.scene.name,
      isQuiet: isCalm(event),
    );
  }

  final String name;

  /// White words can be read on it.
  final int color;

  /// Both of assets/fluent, the second a small one or empty.
  final String picture;
  final String beside;

  /// The name of a [Scene].
  final String scene;

  /// Whether it is nothing to celebrate, see [isCalm].
  final bool isQuiet;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'color': color,
        'picture': picture,
        'beside': beside,
        'scene': scene,
        'calm': isQuiet,
      };
}

typedef LiveItem = ({String text, bool done});

String _key(DateTime day) => day.toIso8601String().substring(0, 10);

List<Map<String, dynamic>> _itemsToJson(List<LiveItem> items) =>
    <Map<String, dynamic>>[
      for (final LiveItem item in items)
        <String, dynamic>{'text': item.text, 'done': item.done},
    ];

/// What the live notification of an event says on certain [days]. Android shows
/// it and works out the rest from it, see LivePlan.kt.
class LiveCard {
  const LiveCard({
    required this.id,
    required this.days,
    this.title = '',
    this.detail = '',
    this.items = const <LiveItem>[],
    this.isHidden = false,
    this.startsItself = false,
    required this.oldNotification,
    this.look,
    this.heads = const <DateTime, String>{},
    this.isMilestone = false,
  });

  /// Of the event, also on the day of a milestone.
  final String id;
  final List<DateTime> days;
  final String title;

  /// Shown after the date if there is nothing to tick.
  final String detail;
  final List<LiveItem> items;

  /// Whether names stay in the app, as it is locked.
  final bool isHidden;

  /// Whether it comes without being asked for on its day.
  final bool startsItself;

  /// The number of the ordinary notification, whose place it takes.
  final int oldNotification;

  /// Null if it [isHidden].
  final LiveLook? look;

  /// What is large on it, see [liveHead]. "Today" on the [days] that are missing.
  final Map<DateTime, String> heads;

  /// Whether the day is that of a milestone and gets a medal.
  final bool isMilestone;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'days': <String>[for (final DateTime day in days) _key(day)],
        'title': title,
        'detail': detail,
        'items': _itemsToJson(items),
        'hidden': isHidden,
        'auto': startsItself,
        'old': oldNotification,
        if (look != null) 'look': look!.toJson(),
        'heads': <String, String>{
          for (final MapEntry<DateTime, String> head in heads.entries)
            _key(head.key): head.value,
        },
        'milestone': isMilestone,
      };
}

/// The ordinary notification of an event, which stays on all days but its own.
/// Android counts the days, as the app may not be opened for a long time.
class LiveKeep {
  const LiveKeep({
    required this.id,
    required this.notification,
    this.isHidden = false,
    this.look,
    this.items = const <LiveItem>[],
    this.dates = const <DateTime>[],
    this.from,
    this.since,
  });

  final String id;
  final int notification;
  final bool isHidden;
  final LiveLook? look;
  final List<LiveItem> items;

  /// The next ones, soonest first.
  final List<DateTime> dates;

  /// When the time before the first of the [dates] began.
  final DateTime? from;

  /// What the days are counted from if none of the [dates] is left.
  final DateTime? since;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'old': notification,
        'hidden': isHidden,
        if (look != null) 'look': look!.toJson(),
        'items': _itemsToJson(items),
        'dates': <String>[for (final DateTime day in dates) _key(day)],
        if (from != null) 'from': _key(from!),
        if (since != null) 'since': _key(since!),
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

/// What is large in the live notification of [event] on [day]: "1000 days", "Turns
/// 60", "3 years". Null if it is only today.
String? liveHead(EventModel event, DateTime day) {
  if (!_comesOn(event, day)) {
    final Milestone? next = milestonesOf(event, day).firstOrNull;
    return next != null && DateHelpers.sameDay(next.day, day)
        ? next.label
        : null;
  }
  final int years = day.year - event.date.year;
  if (event.recurrence != EventRecurrence.yearly ||
      years < 1 ||
      !knowsFirstDay(event)) {
    return null;
  }
  if (isBirthday(event)) {
    // Nobody turns 90 after a death.
    return isLoss(event) || years > 129 ? null : 'Turns $years';
  }
  return isLoss(event) ||
          event.category == 'Anniversary' ||
          Scene.of(event) == Scene.love
      ? DateHelpers.plural(years, 'year')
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
/// [isAppLocked], nothing about an event leaves the app but its days. Unless
/// [areOn], none starts by itself, but all are there for when they are again.
List<LiveCard> liveCards({
  required Iterable<EventModel> events,
  required Iterable<Folder> folders,
  required DateTime today,
  required bool isAppLocked,
  required int Function(String eventId) oldNotification,
  bool areOn = true,
  ColourScheme? scheme,
}) {
  final FolderIndex index = FolderIndex(folders);
  final List<LiveCard> cards = <LiveCard>[];
  for (final EventModel event in events) {
    LiveCard card(String title, List<DateTime> days,
            {required bool startsItself}) =>
        isAppLocked
            ? LiveCard(
                id: event.id,
                days: days,
                isHidden: true,
                startsItself: startsItself,
                oldNotification: oldNotification(event.id),
              )
            : LiveCard(
                id: event.id,
                days: days,
                title: title,
                detail: _detail(event, index.folderOf(event)),
                items: _itemsOf(event),
                startsItself: startsItself,
                oldNotification: oldNotification(event.id),
                look: LiveLook.of(event, scheme),
                heads: <DateTime, String>{
                  for (final DateTime day in days)
                    if (liveHead(event, day) case final String head) day: head,
                },
                isMilestone: !_comesOn(event, days.first) && !isCalm(event),
              );

    final String? title = liveTitle(event, today);
    if (title != null) {
      cards.add(card(title, <DateTime>[today],
          startsItself:
              areOn && event.liveNotification && _comesOn(event, today)));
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
      cards.add(card('Today: ${event.title}', later, startsItself: areOn));
    }
  }
  return cards;
}

/// The ordinary notifications of the [events] that are to have one.
List<LiveKeep> liveKeeps({
  required Iterable<EventModel> events,
  required DateTime today,
  required bool isAppLocked,
  required int Function(String eventId) notification,
  ColourScheme? scheme,
}) =>
    <LiveKeep>[
      for (final EventModel event in events)
        if (event.liveNotification)
          _keepOf(event, today, isAppLocked, notification(event.id), scheme),
    ];

LiveKeep _keepOf(EventModel event, DateTime today, bool isAppLocked, int number,
    ColourScheme? scheme) {
  final DateTime first = DateHelpers.normalizeDay(event.date);
  final bool isOnce = event.recurrence == EventRecurrence.once;
  final List<DateTime> dates = <DateTime>[];
  // One that counts up does so from its first day, as in the app.
  if (event.mode == EventMode.countdown ||
      !first.isBefore(today) ||
      event.isUnderway(today)) {
    DateTime from = today;
    // Enough for a long time without the app.
    final int most = switch (event.recurrence) {
      EventRecurrence.once => 1,
      EventRecurrence.weekly => 27,
      EventRecurrence.monthly => 13,
      EventRecurrence.yearly => 3,
    };
    while (dates.length < most) {
      final DateTime day = event.occurrenceOnOrAfter(from);
      if (day.isBefore(from) || day.year > 9999) break;
      dates.add(day);
      from = DateTime(day.year, day.month, day.day + 1);
    }
  }
  final DateTime? next = dates.firstOrNull;
  return LiveKeep(
    id: event.id,
    notification: number,
    isHidden: isAppLocked,
    look: isAppLocked ? null : LiveLook.of(event, scheme),
    items: isAppLocked ? const <LiveItem>[] : _itemsOf(event),
    dates: dates,
    from: next == null
        ? null
        : switch (event.recurrence) {
            // Since it was written down, or through what goes on for days.
            EventRecurrence.once => event.isUnderway(today)
                ? first
                : DateHelpers.normalizeDay(event.createdAt),
            EventRecurrence.weekly =>
              DateTime(next.year, next.month, next.day - 7),
            EventRecurrence.monthly =>
              DateTime(next.year, next.month, next.day - 30),
            EventRecurrence.yearly =>
              DateTime(next.year, next.month, next.day - 365),
          },
    since: isOnce || event.mode == EventMode.countup ? first : null,
  );
}

List<LiveItem> _itemsOf(EventModel event) => <LiveItem>[
      for (final String item in event.checklist)
        (text: item, done: event.checklistDone.contains(item)),
    ];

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
