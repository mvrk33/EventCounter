import 'package:daymark/features/events/models/event_model.dart';
import 'package:daymark/shared/utils/date_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

EventModel _event({
  required DateTime date,
  EventMode mode = EventMode.countdown,
  EventCountUnit unit = EventCountUnit.days,
  EventRecurrence recurrence = EventRecurrence.once,
}) {
  return EventModel(
    id: 'id',
    title: 'Event',
    date: date,
    category: 'Other',
    color: 0xFF2196F3,
    emoji: '🎉',
    notes: '',
    mode: mode,
    reminderDays: const <int>[],
    countUnit: unit,
    recurrence: recurrence,
    createdAt: date,
    updatedAt: date,
  );
}

void main() {
  final DateTime now = DateTime.now();
  DateTime daysFromNow(int days) =>
      DateTime(now.year, now.month, now.day + days);

  test('years event one day away falls back to days', () {
    final EventModel event =
        _event(date: daysFromNow(1), unit: EventCountUnit.years);
    final EventCountUnit unit = DateHelpers.eventDisplayUnit(event);

    expect(unit, EventCountUnit.days);
    expect(DateHelpers.eventCountValue(event, unit: unit), 1);
    expect(DateHelpers.eventCountDescription(event), '1 day left');
  });

  test('event today reads as 0 days', () {
    final EventModel event =
        _event(date: daysFromNow(0), unit: EventCountUnit.years);
    expect(DateHelpers.eventCountDescription(event), '0 days left');
  });

  test('recurring countdown uses the next occurrence', () {
    final EventModel event =
        _event(date: daysFromNow(-10), recurrence: EventRecurrence.weekly);
    expect(DateHelpers.eventCountValue(event), 4);
    expect(DateHelpers.eventCountDescription(event), '4 days left');
  });

  test('passed one-time countdown counts up instead of going negative', () {
    final EventModel event = _event(date: daysFromNow(-5));
    expect(DateHelpers.eventCountValue(event), 5);
    expect(DateHelpers.eventCountDescription(event), '5 days since');
  });

  test('monthly recurrence on the 31st never drifts to another day', () {
    final DateTime next = _event(
      date: DateTime(2020, 1, 31),
      recurrence: EventRecurrence.monthly,
    ).nextOccurrenceDate;
    expect(next.day, DateTime(next.year, next.month + 1, 0).day);
    expect(next.isBefore(daysFromNow(0)), isFalse);
  });

  test('consecutive days are always one day apart, across a whole year', () {
    for (int i = 0; i < 366; i++) {
      expect(
        DateHelpers.daysBetween(
            DateTime(2026, 1, 1 + i), DateTime(2026, 1, 2 + i)),
        1,
      );
    }
  });

  test('plural', () {
    expect(DateHelpers.plural(1, 'item'), '1 item');
    expect(DateHelpers.plural(2, 'item'), '2 items');
    expect(DateHelpers.plural(0, 'item'), '0 items');
  });
}
