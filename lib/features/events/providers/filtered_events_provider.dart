import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/event_model.dart';
import 'events_provider.dart';

enum EventSort {
  nearest('Nearest'),
  farthest('Farthest'),
  recentlyUpdated('Recently updated'),
  titleAz('Name A–Z');

  const EventSort(this.label);
  final String label;
}

/// What the main screen shows of the events. Not saved: the app starts with all.
class EventFilters {
  const EventFilters({this.category = 'All', this.sort = EventSort.nearest});

  final String category;
  final EventSort sort;

  EventFilters copyWith({String? category, EventSort? sort}) => EventFilters(
        category: category ?? this.category,
        sort: sort ?? this.sort,
      );
}

final StateProvider<EventFilters> eventFiltersProvider =
    StateProvider<EventFilters>((Ref ref) => const EventFilters());

/// Today's date. Updates at midnight and when the app returns to the front.
final Provider<DateTime> todayProvider = Provider<DateTime>((Ref ref) {
  final DateTime now = DateTime.now();
  final Timer timer = Timer(
    DateTime(now.year, now.month, now.day + 1).difference(now),
    ref.invalidateSelf,
  );
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    timer.cancel();
    listener.dispose();
  });
  return DateTime(now.year, now.month, now.day);
});

/// An event with the day of its next occurrence, which is too slow to work out
/// again for every comparison and every rebuild.
typedef DatedEvent = ({EventModel event, DateTime next});

/// By name. The id makes it the same order everywhere.
int byTitle(EventModel a, EventModel b) {
  final int byName = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

/// By next occurrence, soonest first, and by name on the same day. Without that,
/// a long list would mix up the events of a day with every change.
int byNextDate(DatedEvent a, DatedEvent b) {
  final int byDate = a.next.compareTo(b.next);
  return byDate != 0 ? byDate : byTitle(a.event, b.event);
}

/// All events by next occurrence, soonest first.
final Provider<List<DatedEvent>> datedEventsProvider =
    Provider<List<DatedEvent>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  return <DatedEvent>[
    for (final EventModel event in ref.watch(eventsProvider))
      (event: event, next: event.occurrenceOnOrAfter(today)),
  ]..sort(byNextDate);
});

/// [events] must be sorted by next occurrence, which is [EventSort.nearest].
/// What is equal is in the order of the names, whichever comes first.
List<DatedEvent> sortEvents(List<DatedEvent> events, EventSort sort) =>
    switch (sort) {
      EventSort.nearest => events,
      EventSort.farthest => events.toList()
        ..sort((DatedEvent a, DatedEvent b) {
          final int byDate = b.next.compareTo(a.next);
          return byDate != 0 ? byDate : byTitle(a.event, b.event);
        }),
      EventSort.recentlyUpdated => events.toList()
        ..sort((DatedEvent a, DatedEvent b) {
          final int byAge = b.event.updatedAt.compareTo(a.event.updatedAt);
          return byAge != 0 ? byAge : byTitle(a.event, b.event);
        }),
      EventSort.titleAz => events.toList()
        ..sort((DatedEvent a, DatedEvent b) => byTitle(a.event, b.event)),
    };
