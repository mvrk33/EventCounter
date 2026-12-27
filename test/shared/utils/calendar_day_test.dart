import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/shared/utils/calendar_day.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() {
  test('reads the written date, whatever the time and zone', () {
    final DateTime day = DateTime(2026, 3, 5);
    for (final String text in <String>[
      '2026-03-05',
      '2026-03-05T00:00:00.000',
      '2026-03-05T23:59:00.000Z',
      '2026-03-05T00:00:00+13:00',
    ]) {
      expect(CalendarDay.tryParse(text), day, reason: text);
    }
    for (final String text in <String>[
      '',
      '05/03/2026',
      '5.3.26',
      '2026-02-31',
      '2026-13-01',
    ]) {
      expect(CalendarDay.tryParse(text), isNull, reason: text);
    }
  });

  test('is stored as midnight in UTC, which is the same day everywhere', () {
    final DateTime stored = CalendarDay.toStorage(DateTime(2026, 3, 5, 14));
    expect(stored, DateTime.utc(2026, 3, 5));
    expect(CalendarDay.fromStorage(stored), DateTime(2026, 3, 5));
    // As stored by earlier versions.
    expect(CalendarDay.fromStorage(DateTime(2026, 3, 5)), DateTime(2026, 3, 5));
    // The same midnight seen from further west and further east.
    expect(CalendarDay.fromStorage(DateTime(2026, 3, 4, 18)),
        DateTime(2026, 3, 5));
    expect(CalendarDay.fromStorage(DateTime(2026, 3, 5, 9, 30)),
        DateTime(2026, 3, 5));
    // Not a midnight: 1.1.0 kept the time of day for some events.
    expect(CalendarDay.fromStorage(DateTime(2026, 3, 5, 18, 7, 31)),
        DateTime(2026, 3, 5));
  });

  test('survives local storage', () async {
    final Directory dir =
        await Directory.systemTemp.createTemp('event_counter_day');
    Hive.init(dir.path);
    Hive.registerAdapter(EventModelAdapter());
    Hive.registerAdapter(HabitModelAdapter());
    final DateTime day = DateTime(2026, 3, 5);
    final EventModel event = EventModel.fromMap(<String, dynamic>{
      'id': 'e',
      'date': '2026-03-05T18:30:00.000',
    });
    final HabitModel habit = HabitModel.fromMap(<String, dynamic>{
      'id': 'h',
    }).withCheckIns(<DateTime>[day]);
    var events = await Hive.openBox<EventModel>('e');
    var habits = await Hive.openBox<HabitModel>('h');
    await events.put('e', event);
    await habits.put('h', habit);
    await Hive.close();
    events = await Hive.openBox<EventModel>('e');
    habits = await Hive.openBox<HabitModel>('h');
    expect(events.get('e')!.date, day);
    expect(habits.get('h')!.checkIns, <DateTime>[day]);
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
