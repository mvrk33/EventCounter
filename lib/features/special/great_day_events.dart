import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/hive_boxes.dart';
import '../../shared/utils/calendar_day.dart';
import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/events_provider.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/services/event_choices.dart';
import '../looks/colour_scheme.dart';
import '../looks/look_views.dart';
import '../looks/pages/look_parts.dart';
import '../notifications/notification_service.dart';
import 'day_facts.dart';
import 'great_day_words.dart';
import 'waiting_days.dart';

/// Which great day an event was made from, and what was known of it then: from
/// [day] to [last]. The user does not want to move it to [declined], see
/// [_spanOf].
typedef GreatDayLink = ({
  String id,
  DateTime day,
  DateTime last,
  String note,
  String? declined,
});

const String _key = EventChoices.greatDaysKey;

/// By the id of the event. Only on this phone.
final StateProvider<Map<String, GreatDayLink>> greatDayLinksProvider =
    StateProvider<Map<String, GreatDayLink>>((Ref ref) {
  final dynamic saved = Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings).get(_key)
      : null;
  return <String, GreatDayLink>{
    if (saved is Map)
      for (final MapEntry<dynamic, dynamic> e in saved.entries)
        if (e.value case final Map<dynamic, dynamic> link)
          if (CalendarDay.tryParse('${link['day']}') case final DateTime day)
            '${e.key}': (
              id: '${link['id']}',
              day: DateHelpers.normalizeDay(day),
              last: DateHelpers.normalizeDay(
                  CalendarDay.tryParse('${link['last']}') ?? day),
              note: '${link['note'] ?? ''}',
              declined: link['declined'] as String?,
            ),
  };
});

/// Null takes the link away. Those of deleted events go too.
Future<void> _setLink(
    ProviderContainer app, String eventId, GreatDayLink? link) async {
  final Set<String> there = <String>{
    for (final EventModel event in app.read(eventsProvider)) event.id,
  };
  final Map<String, GreatDayLink> links = <String, GreatDayLink>{
    for (final MapEntry<String, GreatDayLink> e
        in app.read(greatDayLinksProvider).entries)
      if (there.contains(e.key) && e.key != eventId) e.key: e.value,
    if (link != null) eventId: link,
  };
  app.read(greatDayLinksProvider.notifier).state = links;
  await Hive.box<dynamic>(HiveBoxes.settings).put(_key, <String, dynamic>{
    for (final MapEntry<String, GreatDayLink> e in links.entries)
      e.key: <String, String>{
        'id': e.value.id,
        'day': CalendarDay.of(e.value.day).toIso8601String(),
        'last': CalendarDay.of(e.value.last).toIso8601String(),
        'note': e.value.note,
        if (e.value.declined case final String declined) 'declined': declined,
      },
  });
}

/// The event that was made from a great day, or that the user had already.
class AddedDays {
  AddedDays(List<EventModel> events, Map<String, GreatDayLink> links) {
    final Map<String, EventModel> byId = <String, EventModel>{
      for (final EventModel event in events) event.id: event,
    };
    for (final EventModel event in events) {
      _byName[_name(event.title, event.date)] = event;
    }
    for (final MapEntry<String, GreatDayLink> e in links.entries) {
      if (byId[e.key] case final EventModel event) {
        _byId[e.value.id] = event;
        _linked.add(e.key);
      }
    }
  }

  final Map<String, EventModel> _byId = <String, EventModel>{};
  final Map<Object, EventModel> _byName = <Object, EventModel>{};
  final Set<String> _linked = <String>{};

  static Object _name(String title, DateTime day) =>
      (title.trim().toLowerCase(), day.year, day.month, day.day);

  EventModel? of(GreatDay day) =>
      _byId[day.id] ??
      // Nothing is on a day that is not known.
      (day.isExact ? _byName[_name(day.name, day.start)] : null);

  /// Whether [event] is a great day itself, and so no day of the user's own that
  /// a great day could fall on.
  bool isGreatDay(EventModel event, DayFacts facts) =>
      _linked.contains(event.id) ||
      facts.greatDays(event.date, event.date).any((GreatDay day) =>
          day.isExact &&
          _name(day.name, day.start) == _name(event.title, event.date));
}

final Provider<AddedDays> addedDaysProvider = Provider<AddedDays>((Ref ref) =>
    AddedDays(ref.watch(eventsProvider), ref.watch(greatDayLinksProvider)));

/// What is written in the notes of its event.
String noteOf(GreatDay day) => <String>[
      if (day.end != null)
        '${whenOf(day)}${day.isOfficial ? '' : ', expected'}.'
      else if (!day.isOfficial)
        'Expected on ${whenOf(day)}.',
      if (day.place case final String place) '$place.',
    ].join(' ');

/// Rivers and Kumbh Melas are journeys.
String _categoryOf(GreatDay day) => isVisit(day)
    ? 'Travel'
    : day.kind == FactKind.festival
        ? 'Personal'
        : 'Other';

/// Makes an event of [day], from its first to its last day or on the day of the
/// user's [visit], and asks for notifications if they are off. If there is one
/// already, it is changed to that. The day must be known.
Future<EventModel> saveGreatDay(
  BuildContext context,
  GreatDay day, {
  List<int> reminderDays = const <int>[0, 1],
  List<String> checklist = const <String>[],
  DateTime? visit,
}) async {
  assert(day.isExact, 'An event needs a day');
  final ProviderContainer app =
      ProviderScope.containerOf(context, listen: false);
  final EventsNotifier events = app.read(eventsProvider.notifier);
  final EventModel? old = app.read(addedDaysProvider).of(day);
  final DateTime now = DateTime.now();
  final DateTime start = DateHelpers.normalizeDay(day.start);
  final DateTime date =
      visit == null ? start : DateHelpers.normalizeDay(visit);
  final GreatDayLink? link =
      old == null ? null : app.read(greatDayLinksProvider)[old.id];
  // New Year and the like are on the same day every year.
  final EventRecurrence recurrence = day.kind == FactKind.worldDay
      ? EventRecurrence.yearly
      : EventRecurrence.once;
  final EventModel event = old == null
      ? EventModel(
          id: app.read(uuidProvider).v4(),
          title: day.name,
          date: date,
          category: _categoryOf(day),
          color: nearestLookColor(cardColour(colourOf(day)).toARGB32()),
          emoji: emojiOf(day),
          notes: noteOf(day),
          mode: EventModel.modeFor(date, recurrence),
          recurrence: recurrence,
          reminderDays: reminderDays,
          countUnit: EventCountUnit.days,
          checklist: checklist,
          requiresTravel: isVisit(day),
          createdAt: now,
          updatedAt: now,
        ).withLastDay(visit == null ? day.end : null)
      // What the user has made to come every year keeps its own begin.
      : (visit == null && old.recurrence != EventRecurrence.once
              ? old
              : _onDay(old, day, link, visit: visit))
          .copyWith(
          reminderDays: reminderDays,
          checklist: checklist,
          checklistDone: old.checklistDone.where(checklist.contains).toList(),
        );
  if (old == null) {
    await events.takeOver(event);
    // Where the new event is, if only another kind was shown.
    app.read(eventFiltersProvider.notifier).update((EventFilters filters) =>
        filters.category == event.category
            ? filters
            : filters.copyWith(category: 'All'));
  } else {
    await events.updateEvent(event);
  }
  // With its own days, also if the visit is on another one. The notes of an event
  // that the user had already are not ours.
  await _setLink(
      app,
      event.id,
      _linkTo(day,
          note: old == null || (link?.note ?? '').isNotEmpty
              ? noteOf(day)
              : ''));
  await setWaitedFor(app, day.id, false);
  if (reminderDays.isNotEmpty) {
    try {
      final NotificationService phone = app.read(notificationServiceProvider);
      if (!await phone.hasNotificationPermission()) {
        await phone.requestPermissions(openSettings: false);
      }
    } on Exception catch (e) {
      debugPrint('Asking for notifications failed: $e');
    }
  }
  return event;
}

/// The same with a word about it, and a way back. No longer waits for the one
/// with the id [waitedFor].
Future<void> addGreatDay(BuildContext context, GreatDay day,
    {String? waitedFor}) async {
  final ProviderContainer app =
      ProviderScope.containerOf(context, listen: false);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  try {
    final EventModel event = await saveGreatDay(context, day);
    if (waitedFor != null) await setWaitedFor(app, waitedFor, false);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text('${day.name} is among your events.'),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await app.read(eventsProvider.notifier).deleteEvent(event.id);
            await _setLink(app, event.id, null);
            if (waitedFor != null) await setWaitedFor(app, waitedFor, true);
          },
        ),
      ));
  } catch (e) {
    debugPrint('Adding a great day failed: $e');
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not save the event. Please try again.')));
  }
}

GreatDayLink _linkTo(GreatDay day, {required String note}) => (
      id: day.id,
      day: DateHelpers.normalizeDay(day.start),
      last: DateHelpers.normalizeDay(lastDayOf(day)),
      note: note,
      declined: null,
    );

/// [event] on all days of [day], or on that of a [visit]. What the app has
/// written in its notes, see [link], follows.
EventModel _onDay(EventModel event, GreatDay day, GreatDayLink? link,
    {DateTime? visit}) {
  final DateTime date = DateHelpers.normalizeDay(visit ?? day.start);
  final String note = link?.note ?? '';
  return event.withLastDay(visit == null ? day.end : null).copyWith(
      date: date,
      mode: EventModel.modeFor(date, event.recurrence),
      notes: note.isEmpty
          ? event.notes
          : event.notes.replaceFirst(note, noteOf(day)));
}

/// An event whose great day is on another day now.
typedef MovedDay = ({EventModel event, GreatDay day});

/// From when to when [day] is, to compare.
String _spanOf(GreatDay day) =>
    '${CalendarDay.of(day.start).toIso8601String()} '
    '${CalendarDay.of(lastDayOf(day)).toIso8601String()}';

/// Whether [event] is on a day that the user has chosen among several.
bool _isVisit(EventModel event, GreatDayLink link) =>
    event.recurrence == EventRecurrence.once &&
    event.lastDay == null &&
    link.last.isAfter(link.day);

/// Whether [event] is no longer where [day] is now, after it was on [link]. A
/// visit only has to be on one of its days. What the user has moved to another
/// day by hand is not told of.
bool _hasMoved(EventModel event, GreatDayLink link, GreatDay day) {
  final DateTime date = DateHelpers.normalizeDay(event.date);
  bool isWithin(DateTime first, DateTime last) =>
      !date.isBefore(DateHelpers.normalizeDay(first)) &&
      !date.isAfter(DateHelpers.normalizeDay(last));
  if (_isVisit(event, link)) {
    return isWithin(link.day, link.last) &&
        !isWithin(day.start, lastDayOf(day));
  }
  return DateHelpers.sameDay(date, link.day) &&
      (!DateHelpers.sameDay(date, day.start) ||
          event.lastDay != null &&
              !DateHelpers.sameDay(event.lastDay!, lastDayOf(day)));
}

/// Not those that the user has moved, nor those that are over.
final Provider<List<MovedDay>> movedDaysProvider =
    Provider<List<MovedDay>>((Ref ref) {
  final Map<String, GreatDayLink> links = ref.watch(greatDayLinksProvider);
  if (links.isEmpty) return const <MovedDay>[];
  final DayFacts facts = ref.watch(dayFactsProvider);
  final DateTime today = ref.watch(todayProvider);
  return <MovedDay>[
    for (final EventModel event in ref.watch(eventsProvider))
      if (links[event.id] case final GreatDayLink link)
        if (facts.greatDay(link.id) case final GreatDay day
            when day.isExact &&
                _hasMoved(event, link, day) &&
                link.declined != _spanOf(day) &&
                !lastDayOf(day).isBefore(today))
          (event: event, day: day),
  ];
});

/// Asks whether the event may follow its great day. For a visit, only the user
/// can know the new day.
Future<void> askToMove(BuildContext context, MovedDay moved) async {
  final ProviderContainer app =
      ProviderScope.containerOf(context, listen: false);
  final (:EventModel event, :GreatDay day) = moved;
  final GreatDayLink? link = app.read(greatDayLinksProvider)[event.id];
  if (link == null) return;
  final bool isVisit =
      _isVisit(event, link) && lastDayOf(day).isAfter(day.start);
  final bool? moves = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text('Move ${event.title}?'),
      content: Text('Your ${isVisit ? 'visit' : 'event'} is on '
          '${longDate(event.date)}. '
          'The date is known better now: ${whenOf(day)}, '
          '${statusOf(day).toLowerCase()}.'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(isVisit ? 'Choose a day' : 'Move'),
        ),
      ],
    ),
  );
  if (moves == null) return;
  if (!moves) return declineMove(app, moved);
  DateTime? visit;
  if (isVisit) {
    if (!context.mounted) return;
    visit = await pickVisit(context, day, today: app.read(todayProvider));
    if (visit == null) return;
  }
  final EventModel? latest = app
      .read(eventsProvider)
      .where((EventModel e) => e.id == event.id)
      .firstOrNull;
  if (latest == null) return;
  // Before the event is saved, or the user would be asked once more.
  await _setLink(app, event.id,
      _linkTo(day, note: link.note.isEmpty ? '' : noteOf(day)));
  await app
      .read(eventsProvider.notifier)
      .updateEvent(_onDay(latest, day, link, visit: visit));
}

/// Asks for one of the days of [day], from [today] on.
Future<DateTime?> pickVisit(BuildContext context, GreatDay day,
    {required DateTime today, DateTime? chosen}) {
  final DateTime last = lastDayOf(day);
  final DateTime first = day.start.isBefore(today) ? today : day.start;
  return showDatePicker(
    context: context,
    helpText: 'When do you go?',
    initialDate:
        chosen == null || chosen.isBefore(first) || chosen.isAfter(last)
            ? first
            : chosen,
    firstDate: first,
    lastDate: last,
  );
}

/// Never asks about this date again, only about another one.
Future<void> declineMove(ProviderContainer app, MovedDay moved) async {
  final GreatDayLink? link = app.read(greatDayLinksProvider)[moved.event.id];
  if (link == null) return;
  await _setLink(app, moved.event.id, (
    id: link.id,
    // Where the event stays: that is how it is known not to be moved by hand.
    day: link.day,
    last: link.last,
    note: link.note,
    declined: _spanOf(moved.day),
  ));
}

/// Says that the day of an event is another one now.
class MovedDayNotice extends StatelessWidget {
  const MovedDayNotice(this.moved, {super.key});

  final MovedDay moved;

  @override
  Widget build(BuildContext context) => LookNotice(
        icon: Icons.event_repeat_rounded,
        title: '${moved.event.title} has another date now.',
        text: 'Move your event?',
        closeLabel: 'Keep the old date',
        onTap: () => askToMove(context, moved),
        onClose: () => declineMove(
            ProviderScope.containerOf(context, listen: false), moved),
      );
}
