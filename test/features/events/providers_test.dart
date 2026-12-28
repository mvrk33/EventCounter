import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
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

  List<String> order(EventSort sort) =>
      sortEvents(all, sort).map((DatedEvent e) => e.event.id).toList();

  test('the usual order is that of the next dates', () {
    expect(order(EventSort.nearest),
        <String>['old', 'recent', 'today', 'week', 'later', 'pinned']);
  });

  test('other orders are not broken up', () {
    expect(order(EventSort.farthest),
        <String>['pinned', 'later', 'week', 'today', 'recent', 'old']);
    expect(order(EventSort.titleAz),
        <String>['later', 'old', 'pinned', 'recent', 'today', 'week']);
  });
}
