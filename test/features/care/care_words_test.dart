import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/care_suggestions.dart';
import 'package:event_counter/features/care/care_words.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' show careTask, folder;

void main() {
  // A Thursday.
  final DateTime start = DateTime(2026, 1, 1);

  CareTask task(int every, CareUnit unit,
          {CareFrom from = CareFrom.plan,
          List<int> times = const <int>[],
          DateTime? on}) =>
      careTask('t', every: every, unit: unit, from: from)
          .copyWith(start: on ?? start, times: times);

  test('every rhythm in words', () {
    const List<int> two = <int>[480, 1200];
    const List<int> three = <int>[480, 840, 1200];
    for (final (CareTask task, String short, String full)
        in <(CareTask, String, String)>[
      (task(1, CareUnit.days), 'every day', 'Every day'),
      (
        task(1, CareUnit.days, times: <int>[485]),
        'every day',
        'Every day at 8:05'
      ),
      (
        task(1, CareUnit.days, times: two),
        'twice a day',
        'Every day at 8:00 and 20:00'
      ),
      (
        task(1, CareUnit.days, times: three),
        '3 times a day',
        'Every day at 8:00, 14:00 and 20:00'
      ),
      (
        task(2, CareUnit.days, times: two),
        'every 2 days',
        'Every 2 days at 8:00 and 20:00'
      ),
      (task(1, CareUnit.weeks), 'every week', 'Every week on Thursday'),
      (
        task(3, CareUnit.weeks, times: <int>[0]),
        'every 3 weeks',
        'Every 3 weeks on Thursday at 0:00'
      ),
      (task(1, CareUnit.months), 'every month', 'Every month on the 1st'),
      (
        task(3, CareUnit.months, on: DateTime(2026, 1, 31)),
        'every 3 months',
        'Every 3 months on the 31st or the last day'
      ),
      (task(1, CareUnit.years), 'every year', 'Every year on 1 January'),
      (task(2, CareUnit.years), 'every 2 years', 'Every 2 years on 1 January'),
      (
        task(1, CareUnit.hours),
        'every hour',
        'Every hour, counted from the last time'
      ),
      (
        task(8, CareUnit.hours),
        'every 8 hours',
        'Every 8 hours, counted from the last time'
      ),
      for (final CareUnit unit in CareUnit.values.skip(1)) ...<(
        CareTask,
        String,
        String
      )>[
        (
          task(3, unit, from: CareFrom.done),
          'every 3 ${unit.name}',
          'Every 3 ${unit.name}, counted from the last time'
        ),
        (
          task(3, unit, from: CareFrom.done, times: <int>[1080]),
          'every 3 ${unit.name}',
          'Every 3 ${unit.name} at 18:00, counted from the last time'
        ),
      ],
    ]) {
      expect((shortRhythm(task), fullRhythm(task, clock24)), (short, full));
    }
    expect(<String>[
      for (final int day in <int>[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 28, 30])
        fixedDay(task(1, CareUnit.months, on: DateTime(2026, 1, day))),
    ], <String>[
      ' on the 1st', ' on the 2nd', ' on the 3rd', ' on the 4th', //
      ' on the 11th', ' on the 12th', ' on the 13th', ' on the 21st', //
      ' on the 22nd', ' on the 23rd', ' on the 28th', //
      ' on the 30th or the last day',
    ]);
  });

  test('a rhythm of a newer version is not guessed', () {
    final CareTask newer = CareTask.fromMap(
        <String, dynamic>{...careTask('n').toJson(), 'unit': 'moons'});
    expect(newer.isUnderstood, isFalse);
    expect((shortRhythm(newer), fullRhythm(newer, clock24)), ('', ''));
    expect(careDue(careStatus(newer, start), start, clock24), 'Paused');
  });

  test('when something is due, in a row and in large', () {
    final CareTask weekly = task(1, CareUnit.weeks, from: CareFrom.done);
    final CareTask timed =
        task(1, CareUnit.weeks, from: CareFrom.done, times: <int>[1380]);
    final CareTask twice = task(1, CareUnit.days, times: <int>[480, 1200]);
    DateTime at(int day, [int hour = 0, int minute = 0]) =>
        DateTime(2026, 1, 1 + day, hour, minute);
    for (final (CareTask task, DateTime now, String row, String large)
        in <(CareTask, DateTime, String, String)>[
      (weekly, at(-12, 23), 'in 12 days', '12 days to go'),
      (weekly, at(-2, 23), 'in 2 days', '2 days to go'),
      (weekly, at(-1, 23), 'Tomorrow', 'Tomorrow '),
      (weekly, at(0, 23, 59), 'Today', 'Today '),
      (weekly, at(1), '1 day late', '1 day late'),
      (weekly, at(3, 5), '3 days late', '3 days late'),
      (timed, at(-5), 'in 5 days', '5 days to go'),
      (timed, at(-1, 23, 30), 'Tomorrow, 23:00', '23:00 tomorrow'),
      (timed, at(0, 7), 'Today, 23:00', '23:00 today'),
      (timed, at(0, 23, 10), 'Today, 23:00', '23:00 today'),
      (timed, at(0, 23, 30), 'Late since 23:00', '23:00 today, not done yet'),
      (
        timed,
        at(1, 0, 5),
        'Late since yesterday, 23:00',
        '23:00 yesterday, not done yet'
      ),
      (timed, at(2, 0, 5), '2 days late', '2 days late'),
      (twice, at(0, 8, 5), 'Today, 8:00', '8:00 today'),
      (twice, at(0, 20, 5), 'Today, 20:00', '20:00 today'),
      (twice.copyWith(paused: true), at(0), 'Paused', 'Paused '),
      (
        twice.copyWith(until: () => at(0)),
        at(2),
        'Finished',
        'Finished '
      ),
    ]) {
      final CareStatus status = careStatus(task, now);
      final ({String large, String small}) big =
          careDueLarge(status, now, clock24);
      expect(
          (careDue(status, now, clock24), '${big.large} ${big.small}'),
          (row, large),
          reason: '$now');
    }
    // Due since shortly before midnight, and not late yet.
    final CareTask late = twice.copyWith(times: <int>[1430]);
    expect(careDue(careStatus(late, at(1, 0, 5)), at(1, 0, 5), clock24),
        'Yesterday, 23:50');
  });

  test('when there is a notification', () {
    final CareTask daily = task(1, CareUnit.days);
    expect(<String>[
      careNotifies(daily.copyWith(remind: false), clock24),
      careNotifies(daily, clock24),
      careNotifies(daily.copyWith(again: CareAgain.daily), clock24),
      careNotifies(
          daily.copyWith(times: <int>[480], again: CareAgain.halfHour),
          clock24),
      careNotifies(task(8, CareUnit.hours), clock24),
    ], <String>[
      'None',
      'At 9:00',
      'At 9:00, and again every day until it is done',
      'At the time, and again after 30 minutes',
      'At the time',
    ]);
  });

  test('suggestions fit the folder, also one the user made for a dog', () {
    List<String> of(Folder? folder) => <String>[
          for (final CareSuggestion s in CareSuggestion.of(folder)) s.title,
        ];
    final Folder dog = folder('dog', categories: <String>['Pet']);
    expect(of(dog), contains('Cut nails'));
    expect(CareSuggestion.fits(dog), isTrue);
    expect(CareSuggestion.fits(folder('x')), isFalse);
    expect(of(folder('x', categories: <String>['Health'])).first, 'Medicine');
    expect(CareSuggestion.isForHealth(folder('x', categories: <String>['Health'])),
        isTrue);
    expect(of(null), <String>['Medicine', 'Cut nails', 'Water the plants']);
    // A medicine has a time and follows the clock, the others can wait.
    final CareSuggestion medicine = CareSuggestion.of(null).first;
    expect((medicine.from, medicine.times.single), (CareFrom.plan, 480));
    for (final FolderKind kind in FolderKind.values) {
      for (final CareSuggestion s in CareSuggestion.of(Folder(
          id: kind.name,
          name: '',
          emoji: '',
          color: 0,
          kindName: kind.name,
          createdAt: start,
          updatedAt: start))) {
        // More than one time a day cannot count from the last time.
        expect(s.from == CareFrom.done && s.times.length > 1, isFalse);
      }
    }
  });
}
