import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/event_model.dart';
import 'events_provider.dart';

enum EventSort {
  nearest('Nearest'),
  farthest('Farthest'),
  recentlyUpdated('Recently Updated'),
  titleAz('Title A–Z');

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

/// All events by next occurrence, soonest first.
final Provider<List<DatedEvent>> datedEventsProvider =
    Provider<List<DatedEvent>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  return <DatedEvent>[
    for (final EventModel event in ref.watch(eventsProvider))
      (event: event, next: event.occurrenceOnOrAfter(today)),
  ]..sort((DatedEvent a, DatedEvent b) => a.next.compareTo(b.next));
});

/// [events] must be sorted by next occurrence, which is [EventSort.nearest].
List<DatedEvent> sortEvents(List<DatedEvent> events, EventSort sort) =>
    switch (sort) {
      EventSort.nearest => events,
      EventSort.farthest => events.reversed.toList(),
      EventSort.recentlyUpdated => events.toList()
        ..sort((DatedEvent a, DatedEvent b) =>
            b.event.updatedAt.compareTo(a.event.updatedAt)),
      EventSort.titleAz => events.toList()
        ..sort((DatedEvent a, DatedEvent b) => a.event.title
            .toLowerCase()
            .compareTo(b.event.title.toLowerCase())),
    };
