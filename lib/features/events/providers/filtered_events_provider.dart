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

class EventFilters {
  const EventFilters({
    this.searchQuery = '',
    this.category = 'All',
    this.sort = EventSort.nearest,
  });

  final String searchQuery;
  final String category;
  final EventSort sort;

  EventFilters copyWith({
    String? searchQuery,
    String? category,
    EventSort? sort,
  }) {
    return EventFilters(
      searchQuery: searchQuery ?? this.searchQuery,
      category: category ?? this.category,
      sort: sort ?? this.sort,
    );
  }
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

/// The parts of the board while it is sorted by date.
enum BoardSection {
  pinned('📌 PINNED'),
  soon('⏰ COMING SOON'),
  later('📅 UPCOMING EVENTS'),
  past('🕰️ PAST EVENTS');

  const BoardSection(this.title);
  final String title;
}

BoardSection boardSectionOf(DatedEvent item, DateTime today) {
  if (item.event.isPinned) return BoardSection.pinned;
  if (item.next.isBefore(today)) return BoardSection.past;
  final DateTime weekEnd = DateTime(today.year, today.month, today.day + 7);
  return item.next.isAfter(weekEnd) ? BoardSection.later : BoardSection.soon;
}

final Provider<List<DatedEvent>> filteredEventsProvider =
    Provider<List<DatedEvent>>((Ref ref) {
  final List<DatedEvent> events = ref.watch(datedEventsProvider);
  final EventFilters filters = ref.watch(eventFiltersProvider);

  final String query = filters.searchQuery.toLowerCase();
  final String category = filters.category;
  final EventSort sort = filters.sort;

  final List<DatedEvent> filtered = events.where((DatedEvent item) {
    final EventModel event = item.event;
    final bool categoryOk = category == 'All' || event.category == category;
    if (!categoryOk) return false;
    if (query.isEmpty) return true;
    final String haystack =
        '${event.title} ${event.notes} ${event.category}'.toLowerCase();
    return haystack.contains(query);
  }).toList();

  return sortEvents(filtered, sort, ref.watch(todayProvider));
});

/// [events] must be sorted by next occurrence. Pinned ones come first only with
/// [EventSort.nearest].
List<DatedEvent> sortEvents(
    List<DatedEvent> events, EventSort sort, DateTime today) {
  switch (sort) {
    case EventSort.nearest:
      // Already sorted by next occurrence.
      final Map<BoardSection, List<DatedEvent>> sections =
          <BoardSection, List<DatedEvent>>{};
      for (final DatedEvent e in events) {
        (sections[boardSectionOf(e, today)] ??= <DatedEvent>[]).add(e);
      }
      return <DatedEvent>[
        ...?sections[BoardSection.pinned],
        ...?sections[BoardSection.soon],
        ...?sections[BoardSection.later],
        // The most recent first.
        ...?sections[BoardSection.past]?.reversed,
      ];
    case EventSort.farthest:
      return events.reversed.toList();
    case EventSort.recentlyUpdated:
      return events.toList()
        ..sort((DatedEvent a, DatedEvent b) =>
            b.event.updatedAt.compareTo(a.event.updatedAt));
    case EventSort.titleAz:
      return events.toList()
        ..sort((DatedEvent a, DatedEvent b) =>
            a.event.title.toLowerCase().compareTo(b.event.title.toLowerCase()));
  }
}
