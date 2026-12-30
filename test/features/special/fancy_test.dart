import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/special/fancy.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fancy_events.dart';

void main() {
  List<Fancy> of(EventModel event, [DateTime? today]) =>
      fancyOf(event, today: today ?? fancyToday);
  // An appointment, so that no days since are counted.
  List<Fancy> on(int year, int month, int day) =>
      of(fancyEvent('Dentist', DateTime(year, month, day),
          createdAt: DateTime(1900)));
  List<FancyKind> kinds(List<Fancy> all) =>
      <FancyKind>[for (final Fancy f in all) f.kind];

  test('what the numbers of a date show', () {
    for (final (int y, int m, int d, FancyKind? kind, String title)
        in const <(int, int, int, FancyKind?, String)>[
      (2004, 2, 29, FancyKind.leapDay, '29 February'),
      (2012, 12, 12, FancyKind.sameNumbers, '12.12.12'),
      (2011, 11, 11, FancyKind.sameNumbers, '11.11.11'),
      (1912, 12, 12, FancyKind.sameNumbers, '12.12.12'),
      (2005, 5, 5, FancyKind.sameNumbers, '05.05.05'),
      (2024, 4, 4, FancyKind.dayIsMonth, '4.4.24'),
      (2025, 5, 5, FancyKind.dayIsMonth, '5.5.25'),
      (2022, 11, 11, FancyKind.dayIsMonth, '11.11.22'),
      (1977, 7, 7, FancyKind.dayIsMonth, '7.7.77'),
      (2024, 12, 12, FancyKind.dayIsMonth, '12.12.24'),
      (2022, 2, 22, FancyKind.mirror, '22.02.2022'),
      (2002, 2, 20, FancyKind.mirror, '20.02.2002'),
      (2021, 2, 12, FancyKind.mirror, '12.02.2021'),
      (2020, 2, 2, FancyKind.mirror, '02.02.2020'),
      (2012, 11, 10, FancyKind.countingUp, '10.11.12'),
      (2009, 8, 7, FancyKind.countingUp, '7.8.09'),
      (2008, 4, 2, FancyKind.countingUp, '2.4.08'),
      (2015, 10, 5, FancyKind.countingUp, '5.10.15'),
      (2015, 3, 14, FancyKind.piDay, 'Pi Day'),
      (2021, 6, 21, FancyKind.longestDay, '21 June'),
      (1995, 12, 14, FancyKind.shootingStars, 'A night of shooting stars'),
      (1995, 8, 12, FancyKind.shootingStars, 'A night of shooting stars'),
      // Nothing to smile about.
      (2024, 4, 5, null, ''),
      (2026, 6, 6, null, ''),
      (2023, 4, 4, null, ''),
      (2021, 1, 1, null, ''),
      (2023, 2, 28, null, ''),
      (2010, 11, 12, null, ''),
      (2026, 12, 30, null, ''),
      (2024, 6, 20, null, ''),
    ]) {
      final List<Fancy> found = on(y, m, d);
      expect(kinds(found), kind == null ? isEmpty : <FancyKind>[kind],
          reason: '$d.$m.$y');
      if (kind != null) {
        expect(found.single.title, title);
        expect(found.single.day, DateTime(y, m, d));
        expect(found.single.text, isNotEmpty);
      }
    }
    expect(on(2012, 11, 10).single.numbers, <String>['10', '11', '12']);
    expect(on(2022, 2, 22).single.numbers, <String>['2202', '2022']);
    expect(on(2015, 10, 5).single.text, 'Counting up in fives');
    expect(on(1995, 8, 13).single.text, contains('Perseids'));
  });

  test('only few dates are fancy', () {
    int found = 0;
    int all = 0;
    for (DateTime day = DateTime(1950);
        day.year < 2050;
        day = DateTime(day.year, day.month, day.day + 1)) {
      all++;
      if (on(day.year, day.month, day.day).isNotEmpty) found++;
    }
    // Six days of every year, and the numbers.
    expect(found / all, lessThan(0.022));
  });

  test('a loss, a hard time and what comes back every week have none', () {
    final DateTime day = DateTime(2012, 12, 12);
    expect(of(fancyEvent('Grandpa died', day)), isEmpty);
    expect(of(fancyEvent('Divorce', day)), isEmpty);
    expect(of(fancyEvent('Gym', day, recurrence: EventRecurrence.weekly)),
        isEmpty);
    expect(of(fancyEvent('Rent', day, recurrence: EventRecurrence.monthly)),
        isEmpty);
    expect(
        fancyFromFact(FancyKind.ugadi,
            event: fancyEvent('Grandpa died', day), day: day, title: 'Ugadi'),
        isNull);
    expect(
        fancyFromFact(FancyKind.piDay,
            event: fancyEvent('Party', day), day: day, title: 'Pi Day'),
        isNull);
  });

  test('a yearly event goes by its first day, if that is known', () {
    EventModel birthday(DateTime day) => fancyEvent("Mum's birthday", day,
        category: 'Birthday',
        recurrence: EventRecurrence.yearly,
        mode: EventMode.countdown);
    expect(kinds(of(birthday(DateTime(1977, 7, 7)))),
        <FancyKind>[FancyKind.dayIsMonth]);
    // The next one, as nobody is born then.
    expect(of(birthday(DateTime(2027, 9, 9))), isEmpty);
    expect(of(birthday(DateTime(2033, 3, 3))), isEmpty);
    // These need no year.
    expect(kinds(of(birthday(DateTime(2027, 3, 14)))),
        <FancyKind>[FancyKind.piDay]);
    expect(kinds(of(birthday(DateTime(2028, 2, 29)))),
        <FancyKind>[FancyKind.leapDay]);
    expect(isLeapDay(birthday(DateTime(2004, 2, 29))), isTrue);
    expect(isLeapDay(fancyEvent('Party', DateTime(2004, 2, 29))), isFalse);
  });

  test('fancy numbers of days, today and in the next days', () {
    final EventModel wedding = fancyEvent('Our wedding', DateTime(2020, 1, 2));
    List<Fancy> after(int days) => of(wedding, DateTime(2020, 1, 2 + days));
    for (final int days in <int>[
      111, 123, 777, 1111, 1234, 2222, 4321, 5678, 11111, 12345, //
    ]) {
      final Fancy found = after(days).single;
      expect(found.kind, FancyKind.fancyCount);
      expect(found.title, '$days days');
      expect(found.numbers.join(), '$days');
      expect(found.day, DateTime(2020, 1, 2 + days));
      expect(after(days - 7).single.day, found.day);
      expect(after(days - 8), isEmpty);
      expect(after(days + 1), isEmpty);
    }
    for (final int days in <int>[0, 11, 99, 321, 666, 1000, 1221, 6666]) {
      expect(isFancyCount(days), isFalse, reason: '$days');
    }
    // An appointment that is over.
    expect(on(2023, 8, 14), isEmpty);
  });

  test('days to go count only today, and only for what comes once', () {
    final EventModel trip = fancyEvent('Trip', DateTime(2029, 5, 16));
    final DateTime then = DateTime(2029, 5, 16 - 777);
    expect(of(trip, then).single.title, '777 days');
    expect(of(trip, then).single.day, then);
    expect(of(trip, DateTime(2029, 5, 16 - 780)), isEmpty);
    expect(
        of(
            fancyEvent('Our anniversary', DateTime(2027, 10, 20),
                recurrence: EventRecurrence.yearly),
            DateTime(2027, 10, 20 - 111)),
        isEmpty);
  });

  test('a milestone has its own day and number', () {
    final EventModel wedding = fancyEvent('Our wedding', DateTime(2021, 7, 9));
    final EventModel days =
        milestoneEvent(wedding, (label: '1234 days', day: DateTime(2024, 11, 24)));
    expect(of(days).single.title, '1234 days');
    expect(of(days).single.day, DateTime(2024, 11, 24));
    expect(
        kinds(of(milestoneEvent(
            wedding, (label: '1000 days', day: DateTime(2024, 4, 4))))),
        <FancyKind>[FancyKind.dayIsMonth]);
    expect(
        of(milestoneEvent(
            wedding, (label: '3 years', day: DateTime(2024, 7, 9)))),
        isEmpty);
  });
}
