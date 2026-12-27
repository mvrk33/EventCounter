import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime today = DateTime(2026, 6, 15);

  DatedEvent event(String id, DateTime date, {bool pinned = false}) => (
        event: EventModel.fromMap(<String, dynamic>{
          'id': id,
          'title': id,
          'date': date.toIso8601String(),
          'isPinned': pinned,
        }),
        next: date,
      );

  final List<DatedEvent> all = <DatedEvent>[
    event('old', DateTime(2020)),
    event('recent', DateTime(2026, 6, 1)),
    event('today', today),
    event('week', DateTime(2026, 6, 22)),
    event('later', DateTime(2026, 6, 23)),
    event('pinned', DateTime(2027), pinned: true),
  ];

  List<String> order(EventSort sort) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      todayProvider.overrideWithValue(today),
      datedEventsProvider.overrideWithValue(all),
    ]);
    addTearDown(container.dispose);
    container.read(eventFiltersProvider.notifier).state =
        EventFilters(sort: sort);
    return container
        .read(filteredEventsProvider)
        .map((DatedEvent e) => e.event.id)
        .toList();
  }

  test('pinned events come first and past ones last', () {
    expect(order(EventSort.nearest),
        <String>['pinned', 'today', 'week', 'later', 'recent', 'old']);
  });

  test('other orders are not broken up', () {
    expect(order(EventSort.farthest),
        <String>['pinned', 'later', 'week', 'today', 'recent', 'old']);
    expect(order(EventSort.titleAz),
        <String>['later', 'old', 'pinned', 'recent', 'today', 'week']);
  });

  test('sections', () {
    expect(all.map((DatedEvent e) => boardSectionOf(e, today).name), <String>[
      'past',
      'past',
      'soon',
      'soon',
      'later',
      'pinned',
    ]);
  });
}
