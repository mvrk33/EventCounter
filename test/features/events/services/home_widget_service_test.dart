import 'dart:convert';

import 'package:daymark/features/events/models/event_model.dart';
import 'package:daymark/features/events/services/home_widget_service.dart';
import 'package:flutter_test/flutter_test.dart';

EventModel _event(
  String title,
  DateTime date, [
  EventRecurrence recurrence = EventRecurrence.once,
]) {
  return EventModel(
    id: title,
    title: title,
    date: date,
    category: 'Other',
    color: 0xFF2196F3,
    emoji: '🎉',
    notes: '',
    mode: EventMode.countdown,
    reminderDays: const <int>[],
    countUnit: EventCountUnit.days,
    recurrence: recurrence,
    createdAt: date,
    updatedAt: date,
  );
}

void main() {
  final DateTime today = DateTime(2026, 12, 27);

  List<String> schedule(List<EventModel> events) => <String>[
        for (final dynamic e in jsonDecode(
            EventHomeWidgetService.buildSchedule(events, today)) as List)
          '${e['d']} ${e['t']}',
      ];

  test('lists upcoming days soonest first, today included', () {
    expect(
      schedule(<EventModel>[
        _event('later', DateTime(2027, 3, 1)),
        _event('past', DateTime(2020)),
        _event('today', DateTime(2026, 12, 27, 18)),
      ]),
      <String>['2026-12-27 today', '2027-03-01 later'],
    );
  });

  test('repeats recurring events so the widget can move on by itself', () {
    final List<String> days = schedule(<EventModel>[
      _event('yearly', DateTime(2000, 12, 31), EventRecurrence.yearly),
      _event('once', DateTime(2027, 6, 1)),
    ]);
    expect(days.take(3), <String>[
      '2026-12-31 yearly',
      '2027-06-01 once',
      '2027-12-31 yearly',
    ]);
  });

  test('stays small and sorted with many recurring events', () {
    final List<String> days = schedule(<EventModel>[
      for (int i = 0; i < 300; i++)
        _event('e$i', DateTime(2020, 1, 1 + i), EventRecurrence.weekly),
    ]);
    expect(days, hasLength(60));
    final List<String> dates =
        days.map((String day) => day.substring(0, 10)).toList();
    expect(dates, <String>[...dates]..sort());
    expect(days.first, startsWith('2026-12-27'));
  });

  test('keeps the most recent event when everything has passed', () {
    expect(
      schedule(<EventModel>[
        _event('old', DateTime(2020)),
        _event('recent', DateTime(2026, 12, 1)),
      ]),
      <String>['2026-12-01 recent'],
    );
    expect(schedule(<EventModel>[]), isEmpty);
  });
}
