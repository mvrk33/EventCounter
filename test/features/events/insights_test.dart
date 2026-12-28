import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' as fake;

void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  EventModel event(String title, int days,
          {String category = 'Other',
          EventRecurrence recurrence = EventRecurrence.once,
          EventMode? mode,
          EventCountUnit unit = EventCountUnit.days}) =>
      fake.event(title, title: title).copyWith(
            date: inDays(days),
            category: category,
            recurrence: recurrence,
            countUnit: unit,
            mode: mode ?? (days > 0 ? EventMode.countdown : EventMode.countup),
          );

  List<DatedEvent> dated(List<EventModel> events) => <DatedEvent>[
        for (final EventModel e in events)
          (event: e, next: e.occurrenceOnOrAfter(today)),
      ]..sort((DatedEvent a, DatedEvent b) => a.next.compareTo(b.next));

  Insight? find(InsightKind kind, List<EventModel> events,
          [List<HabitModel> habits = const <HabitModel>[]]) =>
      insightsOf(dated(events), habits, today)
          .where((Insight i) => i.kind == kind)
          .firstOrNull;

  test('the next event is named with the days that are left', () {
    expect(find(InsightKind.comingUp, <EventModel>[event('Past', -3)]), isNull);
    expect(
        find(InsightKind.comingUp, <EventModel>[event('B', 9), event('A', 1)])
            ?.subtitle,
        'In 1 day');
  });

  test('a busy day is one of the next two weeks', () {
    // More on a day far away does not hide it.
    final Insight? busy = find(InsightKind.busyDay, <EventModel>[
      for (int i = 0; i < 3; i++) event('far $i', 90),
      event('a', 2),
      event('b', 2),
      event('c', 5),
    ]);
    expect(busy?.title, startsWith('2 events on '));
    expect(find(InsightKind.busyDay, <EventModel>[event('a', 2)]), isNull);
    expect(
        find(InsightKind.busyDay, <EventModel>[event('a', 15), event('b', 15)]),
        isNull);
  });

  test('a streak counts from three days on', () {
    HabitModel habit(int days) => fake.habit('h$days', checkIns: <DateTime>[
          for (int i = 0; i < days; i++) inDays(-i),
        ]);
    expect(find(InsightKind.momentum, <EventModel>[], <HabitModel>[habit(2)]),
        isNull);
    final Insight? best = find(InsightKind.momentum, <EventModel>[],
        <HabitModel>[habit(3), habit(5), habit(4)]);
    expect(best?.title, '5-day streak');
    expect(best?.habit?.id, 'h5');
  });

  test('a milestone is told on its day only', () {
    expect(
        find(InsightKind.milestone, <EventModel>[event('Run', -99)]), isNull);
    expect(find(InsightKind.milestone, <EventModel>[event('Run', -200)])?.title,
        '200 days since');
    expect(
        find(InsightKind.milestone, <EventModel>[event('Run', 100)]), isNull);
  });

  test('the main category is not "Other"', () {
    List<EventModel> six(String category) => <EventModel>[
          for (int i = 0; i < 6; i++)
            event('$i', i + 20, category: i < 4 ? category : 'Work'),
        ];
    expect(
        find(InsightKind.balance, six('Travel'))?.title, 'Focusing on Travel');
    expect(find(InsightKind.balance, six('Other')), isNull);
  });

  test('a repeating event that counts up is announced in its last week', () {
    EventModel anniversary(int days) => event('Wedding', days - 3650,
        recurrence: EventRecurrence.weekly, mode: EventMode.countup);
    final Insight? soon = returningSoon(
        dated(<EventModel>[event('Trip', 1), anniversary(0)]), today);
    expect(soon?.title, 'Wedding');
    expect(returningSoon(dated(<EventModel>[event('Trip', 1)]), today), isNull);
    // On its first day it is listed with what is ahead.
    final EventModel gym = event('Gym', 0, recurrence: EventRecurrence.weekly);
    expect(returningSoon(dated(<EventModel>[gym]), today), isNull);
    expect(
        returningSoon(dated(<EventModel>[gym, anniversary(3)]), today)?.title,
        'Wedding');
  });

  test('the exact count is only given if it says more', () {
    expect(EventCount.exactly(event('a', 5)), isNull);
    expect(EventCount.exactly(event('a', 0)), isNull);
    expect(EventCount.exactly(event('a', -800)), contains('2 years'));
    expect(EventCount.exactly(event('a', 800, unit: EventCountUnit.years)),
        contains('2 years'));
  });
}
