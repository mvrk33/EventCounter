import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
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
    expect(DateHelpers.eventCountDescription(event), '1 day to go');
  });

  test('all events are shown in one unit, whatever their own is', () {
    addTearDown(() => DateHelpers.countIn = CountIn.days);
    for (final EventCountUnit own in EventCountUnit.values) {
      final EventModel soon = _event(date: daysFromNow(20), unit: own);
      final EventModel far = _event(date: daysFromNow(70), unit: own);
      final EventModel past = _event(date: daysFromNow(-800), unit: own);
      DateHelpers.countIn = CountIn.days;
      for (final EventModel event in <EventModel>[soon, far, past]) {
        expect(DateHelpers.shownUnit(event), EventCountUnit.days);
      }
      expect(DateHelpers.eventCountDescription(past), '800 days since');
      DateHelpers.countIn = CountIn.years;
      expect(DateHelpers.shownUnit(soon), EventCountUnit.days);
      expect(DateHelpers.shownUnit(far), EventCountUnit.months);
      expect(DateHelpers.shownUnit(past), EventCountUnit.years);
      expect(DateHelpers.eventCountDescription(past), startsWith('2 years '));
    }
  });

  test('days ahead are said in the same unit', () {
    addTearDown(() => DateHelpers.countIn = CountIn.days);
    String say(int days) =>
        DateHelpers.daysAhead(days, from: DateTime(2026, 1, 10));
    expect(<String>[say(1), say(31), say(400)],
        <String>['1 day', '31 days', '400 days']);
    DateHelpers.countIn = CountIn.years;
    expect(<String>[say(1), say(30), say(31), say(70), say(400), say(800)],
        <String>['1 day', '30 days', '1 month', '2 months', '1 year', '2 years']);
  });

  test('event today reads as 0 days', () {
    final EventModel event =
        _event(date: daysFromNow(0), unit: EventCountUnit.years);
    expect(DateHelpers.eventCountDescription(event), '0 days to go');
  });

  test('recurring countdown uses the next occurrence', () {
    final EventModel event =
        _event(date: daysFromNow(-10), recurrence: EventRecurrence.weekly);
    expect(DateHelpers.eventCountValue(event), 4);
    expect(DateHelpers.eventCountDescription(event), '4 days to go');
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

  test('occurrences match stepping through them one by one', () {
    for (final EventRecurrence recurrence in EventRecurrence.values.skip(1)) {
      for (final DateTime start in <DateTime>[
        DateTime(2020, 1, 31, 15),
        DateTime(2020, 2, 29),
        DateTime(2021, 12, 30),
      ]) {
        final EventModel event = _event(date: start, recurrence: recurrence);
        DateTime expected = DateTime(start.year, start.month, start.day);
        for (int i = 0; i < 1500; i++) {
          final DateTime day =
              DateTime(start.year, start.month, start.day - 5 + i);
          final DateTime actual = event.occurrenceOnOrAfter(day);
          if (actual != expected) {
            // Moves on only once the previous occurrence has passed.
            expect(expected.isBefore(day), isTrue);
            expect(actual.isBefore(day), isFalse);
            final int gap = DateHelpers.daysBetween(expected, actual);
            expect(
              gap,
              switch (recurrence) {
                EventRecurrence.weekly => 7,
                EventRecurrence.monthly => inInclusiveRange(28, 31),
                _ => inInclusiveRange(365, 366),
              },
            );
            expected = actual;
          }
        }
      }
    }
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

  test('an event that is still ahead never counts up', () {
    final EventModel event =
        _event(date: daysFromNow(20), mode: EventMode.countup);
    expect(DateHelpers.eventCountDescription(event), '20 days to go');
  });

  test('months from the end of a month do not drift', () {
    void check(DateTime from, DateTime to, int years, int months, int days) {
      final DateBreakdown up = DateHelpers.breakdownBetween(from, to);
      expect((up.sign, up.years, up.months, up.days), (1, years, months, days),
          reason: '$from to $to');
      final DateBreakdown down = DateHelpers.breakdownBetween(to, from);
      expect((down.sign, down.years, down.months, down.days),
          (-1, years, months, days));
    }

    check(DateTime(2026, 1, 31), DateTime(2026, 3, 31), 0, 2, 0);
    check(DateTime(2025, 12, 31), DateTime(2026, 5, 31), 0, 5, 0);
    check(DateTime(2026, 1, 30), DateTime(2026, 4, 30), 0, 3, 0);
    check(DateTime(2026, 1, 31), DateTime(2026, 2, 28), 0, 1, 0);
    check(DateTime(2026, 1, 31), DateTime(2026, 3, 30), 0, 1, 30);
    check(DateTime(2024, 2, 29), DateTime(2028, 2, 29), 4, 0, 0);
    check(DateTime(2024, 2, 29), DateTime(2025, 2, 28), 1, 0, 0);
    check(DateTime(2026, 1, 15), DateTime(2026, 1, 16), 0, 0, 1);
  });

  test('a year from 29 February is full on 1 March if that was chosen', () {
    void check(DateTime to, int years, int months, int days) {
      final DateBreakdown parts = DateHelpers.breakdownBetween(
          DateTime(2004, 2, 29), to,
          isLeapDayInMarch: true);
      expect((parts.years, parts.months, parts.days), (years, months, days));
    }

    check(DateTime(2027, 2, 28), 22, 11, 30);
    check(DateTime(2027, 3, 1), 23, 0, 0);
    check(DateTime(2027, 3, 28), 23, 0, 27);
    check(DateTime(2027, 3, 29), 23, 1, 0);
    check(DateTime(2028, 2, 28), 23, 11, 30);
    check(DateTime(2028, 2, 29), 24, 0, 0);
    check(DateTime(2027, 4, 30), 23, 2, 1);
  });

  test('plural', () {
    expect(DateHelpers.plural(1, 'item'), '1 item');
    expect(DateHelpers.plural(2, 'item'), '2 items');
    expect(DateHelpers.plural(0, 'item'), '0 items');
  });
}
