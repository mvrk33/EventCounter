import 'dart:convert';
import 'dart:ui' show Brightness;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/events/services/home_widget_service.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' as fake;

void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  /// Began [ago] days ago, and was written down [madeAgo] days ago.
  EventModel event(String title, int ago,
          {int madeAgo = 0,
          EventRecurrence recurrence = EventRecurrence.once,
          List<int> reminderDays = const <int>[]}) =>
      fake.event(title, title: title).copyWith(
            date: inDays(-ago),
            createdAt: inDays(-madeAgo),
            recurrence: recurrence,
            reminderDays: reminderDays,
            mode: ago > 0 ? EventMode.countup : EventMode.countdown,
          );

  List<String> labels(EventModel e, {int count = 3}) => <String>[
        for (final Milestone m in milestonesOf(e, today, count: count)) m.label,
      ];

  LookData board(List<EventModel> events, {bool withMilestones = true}) =>
      lookDataOf(
        <DatedEvent>[
          for (final EventModel e in events)
            (event: e, next: e.occurrenceOnOrAfter(today)),
        ]..sort(byNextDate),
        today,
        habits: const <HabitModel>[],
        insights: const <Insight>[],
        withMilestones: withMilestones,
      );

  test('counts round days, and years of what does not repeat', () {
    const EventRecurrence yearly = EventRecurrence.yearly;
    expect(labels(event('Us', 10, recurrence: yearly)),
        <String>['100 days', '500 days', '1000 days']);
    expect(labels(event('Us', 100, recurrence: yearly)).first, '100 days');
    expect(labels(event('Us', 101, recurrence: yearly)),
        <String>['500 days', '1000 days', '2000 days']);
    expect(labels(event('Us', 9999, recurrence: yearly), count: 2),
        <String>['10000 days', '11000 days']);
    expect(labels(event('No sugar', 10)),
        <String>['100 days', '1 year', '500 days']);
    final Milestone first = milestonesOf(event('Us', 90), today).single;
    expect(first.day, inDays(10));
  });

  test('only what began on its day has milestones', () {
    // Written down in advance, and over now.
    expect(hasMilestones(event('Dentist', 90, madeAgo: 120)), isFalse);
    // The year of the wedding is not known.
    expect(
        hasMilestones(event('Wedding anniversary 28 Feb', 90,
            madeAgo: 120, recurrence: EventRecurrence.yearly)),
        isFalse);
    expect(hasMilestones(event("Anna's wedding", 90, madeAgo: 120)), isFalse);
    expect(hasMilestones(event('Our wedding', 90, madeAgo: 120)), isTrue);
    expect(hasMilestones(event('Quit smoking', 90, madeAgo: 90)), isTrue);
    expect(hasMilestones(event('Rent', 90, recurrence: EventRecurrence.monthly)),
        isFalse);
    expect(milestonesOf(event('Our wedding', -5), today), isEmpty);
  });

  test('a near one is listed by date, large too, and leads to its event', () {
    final EventModel us =
        event('Us', 990, recurrence: EventRecurrence.yearly).copyWith(
            isPinned: true);
    final LookData data =
        board(<EventModel>[us, event('Exam', -5), event('Trip', -20)]);
    expect(data.next?.title, 'Exam');
    expect(<String>[for (final EventModel e in data.ahead) e.title].take(3),
        <String>['Exam', '1000 days: Us', 'Trip']);
    final EventModel shown = data.ahead[1];
    expect(EventCount.of(shown).sentence, '10 days to go');
    expect(shown.id, isNot(us.id));
    expect(savedEventId(shown.id), us.id);
    expect(savedEventId(us.id), us.id);
    // The same people in its picture.
    expect(SceneArt.of(shown, Brightness.light).seed,
        SceneArt.of(us, Brightness.light).seed);
    expect(data.eventCount, 3);

    expect(board(<EventModel>[event('Us', 1000)]).next?.title, '1000 days: Us');
    // Too far away, and not for the search.
    expect(
        board(<EventModel>[event('Us', 60)]).ahead, isEmpty);
    expect(board(<EventModel>[us], withMilestones: false).coming, isEmpty);
  });

  test('those that want reminders are reminded on the day', () {
    final List<EventModel> found = milestonesToRemind(<EventModel>[
      event('Us', 90, reminderDays: const <int>[1, 7]),
      event('Quiet', 90),
    ], now);
    expect(found.first.title, '100 days: Us');
    expect(found.any((EventModel e) => e.title.contains('Quiet')), isFalse);
    final EventReminder reminder =
        eventReminders(found.first, found.first.reminderDays.single, now)
            .single;
    expect(reminder.day, inDays(10));
    expect(reminder.at, DateTime(now.year, now.month, now.day + 10, 9));
  });

  test('a widget with the next event shows it and opens the event', () {
    final List<EventModel> events = <EventModel>[event('Us', 95)];
    final List<dynamic> entries = jsonDecode(EventHomeWidgetService.buildSchedule(
        <EventModel>[...events, ...nearMilestones(events, today)],
        today)) as List<dynamic>;
    expect((entries.first as Map<String, dynamic>)['t'], '100 days: Us');
    expect((entries.first as Map<String, dynamic>)['i'], events.single.id);
  });
}
