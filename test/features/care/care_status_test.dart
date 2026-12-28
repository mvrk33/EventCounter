import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz;

import 'care_zone.dart';

CareTask _task({
  int every = 1,
  CareUnit unit = CareUnit.days,
  CareFrom from = CareFrom.plan,
  required DateTime start,
  DateTime? since,
  List<int> times = const <int>[],
  DateTime? until,
  bool paused = false,
  bool remind = true,
}) =>
    CareTask(
      id: 't',
      title: 'Task',
      emoji: '💊',
      color: 1,
      every: every,
      unitName: unit.name,
      fromName: from.name,
      start: start,
      since: since,
      times: times,
      until: until,
      paused: paused,
      remind: remind,
      createdAt: DateTime(2026),
      editedAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

int _at(int hour, [int minute = 0]) => hour * 60 + minute;

void main() {
  tz.initializeTimeZones();

  /// The state and slot, for example "due 20260131".
  String show(CareTask task, DateTime now, [CareZone zone = const CareZone()]) {
    final CareStatus status = careStatus(task, now, zone: zone);
    return '${status.state.name} ${status.slot ?? ''}'.trim();
  }

  CareTask done(CareTask task, DateTime now,
          {String? slot, CareZone zone = const CareZone()}) =>
      task.withEntry(CareAction.done,
          slot ?? careStatus(task, now, zone: zone).slot!.name,
          now: now);

  List<String> reminders(CareTask task, DateTime from, DateTime to,
          [CareZone zone = const CareZone()]) =>
      careReminders(task, from, to, zone: zone)
          .map((CareSlot slot) => slot.name)
          .toList();

  group('a plan', () {
    final List<(String, CareTask, DateTime, String)> cases =
        <(String, CareTask, DateTime, String)>[
      (
        'has not begun',
        _task(start: DateTime(2026, 5, 10)),
        DateTime(2026, 5, 9, 23, 59),
        'upcoming 20260510'
      ),
      (
        'without a time is due all day',
        _task(start: DateTime(2026, 5, 10), every: 2),
        DateTime(2026, 5, 12, 23, 59),
        'due 20260512'
      ),
      (
        'without a time is overdue the day after',
        _task(start: DateTime(2026, 5, 10), every: 2),
        DateTime(2026, 5, 13),
        'overdue 20260512'
      ),
      (
        'has missed what is before the latest one',
        _task(start: DateTime(2026, 5, 1), every: 2, unit: CareUnit.weeks),
        DateTime(2026, 6, 13),
        'overdue 20260612'
      ),
      (
        'with times goes by the latest that has come',
        _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]),
        DateTime(2026, 5, 3, 20, 5),
        'due 202605032000'
      ),
      (
        'with times is overdue after half an hour',
        _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]),
        DateTime(2026, 5, 3, 8, 30),
        'overdue 202605030800'
      ),
      (
        'still waits for the evening before',
        _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]),
        DateTime(2026, 5, 3, 7, 59),
        'overdue 202605022000'
      ),
      (
        'does not begin before it was made',
        _task(
            start: DateTime(2026, 5, 3),
            since: DateTime(2026, 5, 3, 14),
            times: <int>[_at(8), _at(20)]),
        DateTime(2026, 5, 3, 14),
        'upcoming 202605032000'
      ),
      (
        'that began long before is not overdue at once',
        _task(
            start: DateTime(2024, 3, 1),
            since: DateTime(2026, 12, 28),
            unit: CareUnit.years),
        DateTime(2026, 12, 28),
        'upcoming 20270301'
      ),
      (
        'ends with its last day',
        _task(start: DateTime(2026, 5, 1), until: DateTime(2026, 5, 5)),
        DateTime(2026, 5, 6),
        'finished'
      ),
      (
        'still waits for its last time until the next would come',
        _task(
            start: DateTime(2026, 5, 1),
            times: <int>[_at(8), _at(20)],
            until: DateTime(2026, 5, 5)),
        DateTime(2026, 5, 6, 7, 59),
        'overdue 202605052000'
      ),
      (
        'never comes if it ends before it begins',
        _task(start: DateTime(2026, 5, 1), until: DateTime(2026, 4, 1)),
        DateTime(2026, 3, 1),
        'finished'
      ),
      (
        'is not due while paused',
        _task(start: DateTime(2026, 5, 1), paused: true),
        DateTime(2026, 5, 5),
        'paused'
      ),
    ];
    for (final (String name, CareTask task, DateTime now, String expected)
        in cases) {
      test(name, () => expect(show(task, now), expected));
    }

    test('on the 31st uses the last day of shorter months, and comes back', () {
      final CareTask monthly =
          _task(start: DateTime(2027, 1, 31), unit: CareUnit.months);
      expect(reminders(monthly, DateTime(2027), DateTime(2028, 4)), <String>[
        '20270131', '20270228', '20270331', '20270430', '20270531', //
        '20270630', '20270731', '20270831', '20270930', '20271031',
        '20271130', '20271231', '20280131', '20280229', '20280331',
      ]);
      expect(show(monthly, DateTime(2027, 2, 27)), 'overdue 20270131');
      expect(show(monthly, DateTime(2027, 2, 28)), 'due 20270228');
      expect(show(monthly, DateTime(2027, 3, 30)), 'overdue 20270228');
      final CareTask quarterly =
          _task(start: DateTime(2026, 11, 30), every: 3, unit: CareUnit.months);
      expect(reminders(quarterly, DateTime(2026), DateTime(2027, 9)),
          <String>['20261130', '20270228', '20270530', '20270830']);
    });

    test('on February 29 comes back in the next leap year', () {
      expect(
          reminders(_task(start: DateTime(2024, 2, 29), unit: CareUnit.years),
              DateTime(2024), DateTime(2029)),
          <String>['20240229', '20250228', '20260228', '20270228', '20280229']);
    });

    test('a tick is for the open time, or else for the next', () {
      CareTask task =
          _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]);
      task = done(task, DateTime(2026, 5, 3, 8, 10));
      expect(show(task, DateTime(2026, 5, 3, 8, 11)), 'upcoming 202605032000');
      // Before its time.
      task = done(task, DateTime(2026, 5, 3, 19, 40));
      expect(show(task, DateTime(2026, 5, 3, 19, 41)), 'upcoming 202605040800');
      expect(show(task, DateTime(2026, 5, 3, 20, 30)), 'upcoming 202605040800');
      expect(show(task, DateTime(2026, 5, 4, 8)), 'due 202605040800');
    });

    test('what comes before a time that was ticked early is missed', () {
      final CareTask task = done(
          _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]),
          DateTime(2026, 5, 3, 19, 40),
          slot: '202605032000');
      expect(show(task, DateTime(2026, 5, 3, 19, 41)), 'upcoming 202605040800');
    });

    test('tells when its status changes', () {
      final CareTask task =
          _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]);
      DateTime? next(DateTime now) => careStatus(task, now).changesAt;
      expect(next(DateTime(2026, 4, 1)), DateTime(2026, 5, 1, 8));
      expect(next(DateTime(2026, 5, 1, 8)), DateTime(2026, 5, 1, 8, 30));
      expect(next(DateTime(2026, 5, 1, 8, 30)), DateTime(2026, 5, 1, 20));
    });
  });

  group('from the day it was done', () {
    final CareTask nails = _task(
        start: DateTime(2026, 5, 1),
        every: 3,
        unit: CareUnit.weeks,
        from: CareFrom.done);

    test('waits until it is done', () {
      expect(show(nails, DateTime(2026, 4, 30)), 'upcoming 20260501');
      expect(show(nails, DateTime(2026, 5, 1, 12)), 'due 20260501');
      expect(show(nails, DateTime(2027)), 'overdue 20260501');
      expect(careStatus(nails, DateTime(2027)).changesAt, isNull);
      final CareTask late = done(nails, DateTime(2026, 5, 6, 23, 59));
      expect(show(late, DateTime(2026, 5, 7)), 'upcoming 20260527');
      expect(show(late, DateTime(2026, 5, 27)), 'due 20260527');
    });

    test('goes on from the day it was done before its time, or skipped', () {
      final CareTask early = done(nails, DateTime(2026, 4, 20));
      expect(show(early, DateTime(2026, 4, 21)), 'upcoming 20260511');
      final CareTask skipped = nails.withEntry(CareAction.skipped, '20260501',
          now: DateTime(2026, 5, 3));
      expect(show(skipped, DateTime(2026, 5, 3)), 'upcoming 20260524');
    });

    test('takes an undone tick back', () {
      final CareTask task = done(nails, DateTime(2026, 5, 3)).withEntry(
          CareAction.undone, '20260501',
          now: DateTime(2026, 5, 3));
      expect(show(task, DateTime(2026, 5, 3)), 'overdue 20260501');
    });

    test('a later start moves the next time', () {
      final CareTask task = done(nails, DateTime(2026, 5, 3))
          .copyWith(start: DateTime(2026, 6, 10));
      expect(show(task, DateTime(2026, 5, 4)), 'upcoming 20260610');
    });

    test('months end where the month does, counted from that day', () {
      final CareTask monthly = _task(
          start: DateTime(2027, 1, 31),
          unit: CareUnit.months,
          from: CareFrom.done,
          times: <int>[_at(9)]);
      final CareTask task = done(monthly, DateTime(2027, 1, 31, 9));
      expect(show(task, DateTime(2027, 2, 1)), 'upcoming 202702280900');
    });

    test('a course ends when the time after its last one would come', () {
      final CareTask course = _task(
          start: DateTime(2026, 5, 1),
          from: CareFrom.done,
          until: DateTime(2026, 5, 2));
      final CareTask first = done(course, DateTime(2026, 5, 1));
      expect(show(first, DateTime(2026, 5, 2)), 'due 20260502');
      expect(careStatus(first, DateTime(2026, 5, 2)).changesAt,
          DateTime(2026, 5, 3));
      expect(show(first, DateTime(2026, 5, 3)), 'finished');
      expect(show(done(first, DateTime(2026, 5, 2)), DateTime(2026, 5, 2)),
          'finished');
    });

    test('reminds at most once', () {
      expect(reminders(nails, DateTime(2026), DateTime(2030)),
          <String>['20260501']);
      expect(reminders(nails, DateTime(2027), DateTime(2030)), isEmpty);
      final CareSlot next = careSlotAfterDone(nails, DateTime(2026, 5, 6, 22));
      expect((next.name, next.remindAt), ('20260527', DateTime(2026, 5, 27, 9)));
    });
  });

  group('hours', () {
    final DateTime start = DateTime.utc(2026, 5, 1, 8);
    final CareTask hours = _task(start: start, every: 8, unit: CareUnit.hours);
    String slotOf(DateTime moment) =>
        'h${moment.millisecondsSinceEpoch ~/ 60000}';

    test('count from the last time', () {
      expect(show(hours, start.subtract(const Duration(minutes: 1))),
          'upcoming ${slotOf(start)}');
      expect(show(hours, start), 'due ${slotOf(start)}');
      final DateTime tick = start.add(const Duration(minutes: 42, seconds: 7));
      final CareTask task = done(hours, tick);
      expect(show(task, tick),
          'upcoming ${slotOf(start.add(const Duration(hours: 8, minutes: 42)))}');
    });

    test('are real ones, also when the clock changes and when travelling', () {
      final CareZone berlin = ZoneOf('Europe/Berlin');
      // 23:00, in the night in which 2:00 becomes 3:00.
      final DateTime tick = DateTime.utc(2026, 3, 28, 22);
      final CareTask task = done(hours, tick, zone: berlin);
      final CareSlot next = careStatus(task, tick, zone: berlin).slot!;
      expect(next.at.toUtc(), DateTime.utc(2026, 3, 29, 6));
      expect((next.at.hour, next.at.minute), (8, 0));
      expect(careStatus(task, tick, zone: ZoneOf('Asia/Tokyo')).slot!.name,
          next.name);
    });
  });

  group('when the clock changes', () {
    final CareZone berlin = ZoneOf('Europe/Berlin');
    final CareTask task = _task(
        start: DateTime(2026, 1, 1), times: <int>[_at(2, 30), _at(8), _at(20)]);

    test('to summer time, 8:00 stays 8:00 and 2:30 comes an hour later', () {
      final List<CareSlot> slots = careReminders(
          task, DateTime.utc(2026, 3, 28, 12), DateTime.utc(2026, 3, 30),
          zone: berlin);
      expect(<(String, DateTime)>[
        for (final CareSlot s in slots) (s.name, s.at.toUtc()),
      ], <(String, DateTime)>[
        ('202603282000', DateTime.utc(2026, 3, 28, 19)),
        ('202603290230', DateTime.utc(2026, 3, 29, 1, 30)),
        ('202603290800', DateTime.utc(2026, 3, 29, 6)),
        ('202603292000', DateTime.utc(2026, 3, 29, 18)),
      ]);
      expect(show(task, DateTime.utc(2026, 3, 29, 1, 30), berlin),
          'due 202603290230');
    });

    test('back, 8:00 stays 8:00 and 2:30 counts once, the first time', () {
      final List<CareSlot> slots = careReminders(
          task, DateTime.utc(2026, 10, 24, 12), DateTime.utc(2026, 10, 25, 20),
          zone: berlin);
      expect(<(String, DateTime)>[
        for (final CareSlot s in slots) (s.name, s.at.toUtc()),
      ], <(String, DateTime)>[
        ('202610242000', DateTime.utc(2026, 10, 24, 18)),
        ('202610250230', DateTime.utc(2026, 10, 25, 0, 30)),
        ('202610250800', DateTime.utc(2026, 10, 25, 7)),
        ('202610252000', DateTime.utc(2026, 10, 25, 19)),
      ]);
      // Ticked at the first 2:35, it is not due again at the second 2:30.
      final CareTask ticked =
          done(task, DateTime.utc(2026, 10, 25, 0, 35), zone: berlin);
      expect(show(ticked, DateTime.utc(2026, 10, 25, 1, 30), berlin),
          'upcoming 202610250800');
    });

    test('days stay days, although they have 23 or 25 hours', () {
      for (final (int, int) day in <(int, int)>[(3, 29), (10, 25)]) {
        final CareTask daily = _task(start: DateTime(2026, day.$1, day.$2));
        final DateTime midnight = berlin.at(daily.start, 0);
        final CareStatus status = careStatus(daily, midnight, zone: berlin);
        expect(status.state, CareState.due);
        expect(status.changesAt,
            berlin.at(DateTime(2026, day.$1, day.$2 + 1), 0));
        expect(status.changesAt!.difference(midnight).inHours,
            day.$1 == 3 ? 23 : 25);
        final CareTask ticked = done(daily, midnight, zone: berlin);
        expect(show(ticked, midnight, berlin),
            'upcoming 2026${day.$1 == 3 ? '0330' : '1026'}');
      }
    });

    test('works the same in the zone of this computer', () {
      // Whichever that is: a day never has two or no slots.
      final CareTask daily = _task(start: DateTime(2026), times: <int>[_at(2, 30)]);
      final List<String> names =
          reminders(daily, DateTime(2026), DateTime(2027));
      expect(names.length, 365);
      expect(names.toSet().length, 365);
    });
  });

  test('a time by the clock is the same after travelling', () {
    final CareTask task = _task(start: DateTime(2026, 5, 1), times: <int>[_at(8)]);
    final DateTime now = DateTime.utc(2026, 5, 3, 7);
    final CareStatus here =
        careStatus(task, now, zone: ZoneOf('Europe/Berlin'));
    final CareStatus there = careStatus(task, now, zone: ZoneOf('Asia/Tokyo'));
    expect(here.slot!.name, '202605030800');
    expect(there.slot!.name, here.slot!.name);
    expect(there.slot!.at.toUtc(), DateTime.utc(2026, 5, 2, 23));
  });

  group('a clock that was set back', () {
    final CareTask weekly = _task(
        start: DateTime(2026, 5, 1), unit: CareUnit.weeks, from: CareFrom.done);

    test('does not make a later action count less', () {
      CareTask task = _task(start: DateTime(2026, 5, 1));
      task = done(task, DateTime(2026, 5, 3, 12));
      task = task.withEntry(CareAction.undone, '20260503',
          now: DateTime(2026, 5, 3, 9));
      expect(show(task, DateTime(2026, 5, 3, 9)), 'due 20260503');
      task = done(task, DateTime(2026, 5, 3, 9, 1));
      expect(show(task, DateTime(2026, 5, 3, 9, 1)), 'upcoming 20260504');
    });

    test('does not hide a task until the wrong time has come', () {
      final CareTask task = done(weekly, DateTime(2036, 5, 1));
      expect(show(task, DateTime(2026, 5, 2)), 'overdue 20260501');
      expect(show(done(task, DateTime(2026, 5, 2)), DateTime(2026, 5, 2)),
          'upcoming 20260509');
      // Another phone may be a little ahead.
      final CareTask ahead = done(weekly, DateTime(2026, 5, 2, 12, 10));
      expect(show(ahead, DateTime(2026, 5, 2, 12)), 'upcoming 20260509');
    });
  });

  group('reminders', () {
    test('leave out what is handled, and things without a time come at 9:00',
        () {
      final CareTask task = done(
          _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]),
          DateTime(2026, 5, 3, 19, 40),
          slot: '202605032000');
      expect(reminders(task, DateTime(2026, 5, 3, 19, 41), DateTime(2026, 5, 5)),
          <String>['202605040800', '202605042000']);
      final CareSlot day = careReminders(_task(start: DateTime(2026, 5, 1)),
              DateTime(2026, 5, 1), DateTime(2026, 5, 2))
          .single;
      expect((day.at, day.remindAt),
          (DateTime(2026, 5, 1), DateTime(2026, 5, 1, 9)));
    });

    test('are in a range that has its start but not its end', () {
      final CareTask task = _task(start: DateTime(2026), times: <int>[_at(8)]);
      expect(reminders(task, DateTime(2026, 5, 1, 8), DateTime(2026, 5, 2, 8)),
          <String>['202605010800']);
    });

    test('there are none for paused, silent and finished tasks', () {
      for (final CareTask task in <CareTask>[
        _task(start: DateTime(2026), paused: true),
        _task(start: DateTime(2026), remind: false),
        _task(start: DateTime(2026), until: DateTime(2026, 2)),
      ]) {
        expect(reminders(task, DateTime(2026, 5), DateTime(2026, 7)), isEmpty);
      }
    });

    test('for 60 days of many tasks are quick', () {
      CareTask task =
          _task(start: DateTime(2016), times: <int>[_at(8), _at(14), _at(20)]);
      for (int i = 0; i < 500; i++) {
        task = done(task, DateTime(2025, 1, 1, 8 * i));
      }
      final Stopwatch watch = Stopwatch()..start();
      for (int i = 0; i < 50; i++) {
        expect(
            careReminders(task, DateTime(2026), DateTime(2026, 3, 2)).length, 180);
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });

  test('a slot can be read from its name', () {
    for (final String name in <String>[
      '202612280800', '20261228', 'h29448000', //
    ]) {
      expect(CareSlot.tryParse(name)!.name, name);
    }
    expect(CareSlot.tryParse('202612280800')!.at, DateTime(2026, 12, 28, 8));
    for (final String odd in <String>[
      '', 'h', '20260231', '202612282500', '2026122808', 'h999999999999', //
    ]) {
      expect(CareSlot.tryParse(odd), isNull, reason: odd);
    }
  });

  group('another rhythm', () {
    final CareTask task =
        _task(start: DateTime(2026, 5, 1), times: <int>[_at(8), _at(20)]);
    final DateTime now = DateTime(2026, 5, 3, 14);

    test('begins today, without anything that was missed', () {
      final CareTask changed = withRhythm(task, now, every: 2);
      expect(changed.start, DateTime(2026, 5, 3));
      expect(show(changed, now), 'upcoming 202605032000');
      expect(reminders(changed, now, DateTime(2026, 5, 6)),
          <String>['202605032000', '202605050800', '202605052000']);
    });

    test('with other times only, keeps its days and what is overdue', () {
      final CareTask yearly = _task(
          start: DateTime(2024, 5, 1),
          unit: CareUnit.years,
          times: <int>[_at(8)]);
      final CareTask later = withRhythm(yearly, now, times: <int>[_at(10)]);
      expect(show(later, now), 'overdue 202605011000');
      final CareTask upcoming = withRhythm(
          done(yearly, DateTime(2026, 5, 1, 9)), now,
          times: <int>[_at(10)]);
      expect(show(upcoming, now), 'upcoming 202705011000');
      // Yesterday's does not become open again.
      final CareTask daily =
          _task(start: DateTime(2026, 5, 1), times: <int>[_at(8)]);
      expect(show(withRhythm(daily, now, times: <int>[_at(16)]), now),
          'upcoming 202605031600');
    });

    test('is the same task if nothing is different', () {
      expect(
          withRhythm(task, now,
              every: 1,
              unit: CareUnit.days,
              from: CareFrom.plan,
              start: DateTime(2026, 5, 1),
              times: <int>[_at(20), _at(8), _at(8)]),
          same(task));
    });

    test('from the day it was done goes on from there', () {
      final CareTask weekly = done(
          _task(start: DateTime(2026, 4, 1), unit: CareUnit.weeks),
          DateTime(2026, 5, 2));
      final CareTask changed =
          withRhythm(weekly, now, every: 3, from: CareFrom.done);
      expect(show(changed, now), 'upcoming 20260523');
      final CareTask never = withRhythm(
          _task(start: DateTime(2026, 5, 9), unit: CareUnit.weeks), now,
          from: CareFrom.done);
      expect(show(never, now), 'upcoming 20260509');
      expect(
          withRhythm(task, now, from: CareFrom.done).times, <int>[_at(8)]);
    });

    test('of hours has no times and always counts from the last time', () {
      final CareTask changed =
          withRhythm(task, now, every: 8, unit: CareUnit.hours);
      expect(changed.times, isEmpty);
      expect(changed.from, CareFrom.done);
      // What was open stays open.
      expect(careStatus(changed, now).slot!.at, DateTime(2026, 5, 3, 8));
    });
  });

  group('a time that is moved after it was ticked', () {
    final DateTime now = DateTime(2026, 12, 28, 8, 30);
    CareTask ticked(List<int> times, String slot, {CareUnit? unit}) => _task(
            start: DateTime(2026, 12, 21),
            unit: unit ?? CareUnit.days,
            times: times)
        .withEntry(CareAction.done, slot, now: DateTime(2026, 12, 28, 8, 1));
    String? next(CareTask task, List<int> times) =>
        careStatus(withRhythm(task, now, times: times), now).slot?.name;

    test('is not due again that day', () {
      expect(next(ticked(<int>[480], '202612280800'), <int>[540]),
          '202612290900');
      expect(next(ticked(<int>[480, 1200], '202612280800'), <int>[525, 1200]),
          '202612282000');
      // Some time that day, and then at a time.
      expect(
          next(ticked(<int>[], '20261228', unit: CareUnit.weeks), <int>[1200]),
          '202701042000');
      // The one of tomorrow, ticked before its time.
      expect(
          next(
              ticked(<int>[480], '202612280800')
                  .withEntry(CareAction.done, '202612290800', now: now),
              <int>[540]),
          '202612300900');
    });

    test('does not take another one with it', () {
      // One more, and one that was not ticked.
      expect(next(ticked(<int>[480], '202612280800'), <int>[480, 540]),
          '202612280900');
      expect(next(ticked(<int>[480, 600], '202612280800'), <int>[540, 660]),
          isNot('202612290900'));
      final CareTask open = _task(
          start: DateTime(2026, 12, 21),
          since: DateTime(2026, 12, 28, 8, 10),
          times: <int>[600]);
      expect(next(open, <int>[660]), '202612281100');
    });
  });

  test('a rhythm in hours that was never done starts now', () {
    final DateTime now = DateTime(2026, 12, 28, 15);
    final CareTask task = withRhythm(
        _task(every: 3, from: CareFrom.done, start: DateTime(2026, 12, 28)),
        now,
        every: 8,
        unit: CareUnit.hours);
    expect(careStatus(task, now).slot!.at, now);
  });

  test('a tick counts although it was undone while a clock was ahead', () {
    final DateTime now = DateTime(2026, 12, 28, 8);
    final CareTask undone = _task(
            start: DateTime(2026, 12, 21), times: <int>[480])
        .withEntry(CareAction.done, '202612280800',
            now: now.add(const Duration(days: 2)))
        .withEntry(CareAction.undone, '202612280800', now: now);
    expect(undone.handled, isEmpty);
    final String id = '${now.millisecondsSinceEpoch}-abcd';
    CareTask tick(CareTask task) => task.withEntry(
        CareAction.done, '202612280800',
        now: now.add(const Duration(minutes: 1)), doneAt: now, entryId: id);
    final CareTask done = tick(undone);
    expect(done.handled, hasLength(1));
    // The same tick can come twice.
    expect(tick(done), same(done));
  });
}
