import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/care/care_reminder_plan.dart';
import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/services/care_reminders.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz;

import '../../core/fake_devices.dart' show folder;
import 'care_zone.dart';

CareTask _task(
  String id, {
  int every = 1,
  CareUnit unit = CareUnit.days,
  CareFrom from = CareFrom.plan,
  required DateTime start,
  List<int> times = const <int>[],
  DateTime? until,
  bool remind = true,
  bool paused = false,
  CareAgain again = CareAgain.off,
  String folderId = '',
}) =>
    CareTask(
      id: id,
      folderId: folderId,
      title: 'Name of $id',
      emoji: '💊',
      color: 1,
      every: every,
      unitName: unit.name,
      fromName: from.name,
      start: start,
      times: times,
      until: until,
      remind: remind,
      paused: paused,
      againName: again.name,
      createdAt: DateTime(2026),
      editedAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  tz.initializeTimeZones();
  final Map<String, dynamic> examples = jsonDecode(
      File('test/features/care/care_reminders.json')
          .readAsStringSync()) as Map<String, dynamic>;
  final DateTime now = DateTime(2026, 12, 28, 12);

  CareReminderPlan plan(List<CareTask> tasks,
          {DateTime? at,
          List<Folder> folders = const <Folder>[],
          bool isAppLocked = false}) =>
      careReminderPlan(
          tasks: tasks,
          folders: folders,
          now: at ?? now,
          isAppLocked: isAppLocked);

  List<String> slots(CareReminderPlan plan) => <String>[
        for (final CareReminder reminder in plan.reminders) reminder.slot,
      ];

  /// A clock time, or a moment if it ends with Z.
  DateTime read(String text, CareZone zone) {
    final bool isMoment = text.endsWith('Z');
    // Not by the clock of this computer, which may skip that very hour.
    final DateTime time = DateTime.parse(isMoment ? text : '${text}Z');
    return isMoment
        ? zone.momentOf(time.millisecondsSinceEpoch)
        : zone.at(DateTime.utc(time.year, time.month, time.day),
            time.hour * 60 + time.minute);
  }

  test('what follows done is the same as on Android', () {
    for (final String place in <String>[
      'Europe/Berlin',
      'America/New_York',
      'Asia/Kolkata',
      'Pacific/Kiritimati',
    ]) {
      final CareZone zone = ZoneOf(place);
      for (final dynamic item in examples['next'] as List<dynamic>) {
        final Map<String, dynamic> example = item as Map<String, dynamic>;
        final String reason = '$place $example';
        final CareUnit unit =
            CareUnit.values.byName(example['unit'] as String);
        final DateTime done = read(example['done'] as String, zone);
        final int minute = example['minute'] as int;
        final bool hasTime = example['hasTime'] as bool;
        final CareTask before = _task(
          'a',
          every: example['every'] as int,
          unit: unit,
          from: CareFrom.done,
          start: DateTime(2026),
          times: hasTime && unit != CareUnit.hours
              ? <int>[minute]
              : const <int>[],
          until: DateTime.tryParse(example['until'] as String? ?? ''),
        );
        final CareReminderPlan open = careReminderPlan(
            tasks: <CareTask>[before],
            folders: const <Folder>[],
            now: done,
            isAppLocked: false,
            zone: zone);
        // Android has to be told the same rule, if the course is not over.
        if (before.until == null) {
          final Map<String, dynamic> repeat = ((open.toJson()['tasks']
              as Map<String, dynamic>)['a']
              as Map<String, dynamic>)['repeat'] as Map<String, dynamic>;
          for (final String field in repeat.keys) {
            expect(repeat[field], example[field], reason: '$field $reason');
          }
        }

        final CareTask after = before.withEntry(
            CareAction.done, careStatus(before, done, zone: zone).slot!.name,
            now: done);
        final CareReminderPlan plan = careReminderPlan(
            tasks: <CareTask>[after],
            folders: const <Folder>[],
            now: done,
            isAppLocked: false,
            zone: zone);
        if (example['slot'] == null) {
          expect(plan.reminders, isEmpty, reason: reason);
          continue;
        }
        final CareReminder next = plan.reminders.single;
        expect(next.slot, example['slot'], reason: reason);
        expect(next.at.isUtc, unit == CareUnit.hours, reason: reason);
        expect(next.at.millisecondsSinceEpoch,
            read(example['at'] as String, zone).millisecondsSinceEpoch,
            reason: reason);
      }
    }
  });

  test('the wait for the last time ends when the app calls it finished', () {
    bool isOpen(CareTask task, DateTime now) => careStatus(task, now).isOpen;
    CareState at(CareTask task, DateTime now) => careStatus(task, now).state;
    const Duration minute = Duration(minutes: 1);
    // By the calendar, the app tells Android.
    for (final (CareTask task, DateTime? over) in <(CareTask, DateTime?)>[
      (
        _task('a', start: DateTime(2027), until: DateTime(2027, 1, 10)),
        DateTime(2027, 1, 11)
      ),
      (
        _task('a',
            start: DateTime(2027),
            times: <int>[480, 1200],
            until: DateTime(2027, 1, 10)),
        DateTime(2027, 1, 11, 8)
      ),
      (
        _task('a',
            start: DateTime(2027),
            unit: CareUnit.weeks,
            until: DateTime(2027, 1, 10)),
        DateTime(2027, 1, 15)
      ),
      (_task('a', start: DateTime(2027)), null),
    ]) {
      final CareReminderPlan open =
          plan(<CareTask>[task], at: DateTime(2027, 1, 8, 10));
      expect(open.tasks.single.over, over);
      if (over == null) continue;
      expect(isOpen(task, over.subtract(minute)), isTrue);
      expect(at(task, over), CareState.finished);
    }
    // Counted from the last time, Android works it out by the same rule.
    for (final dynamic item in examples['over'] as List<dynamic>) {
      final Map<String, dynamic> example = item as Map<String, dynamic>;
      final DateTime due = DateTime.parse(example['due'] as String);
      final CareTask task = _task('a',
          every: example['every'] as int,
          unit: CareUnit.values.byName(example['unit'] as String),
          from: CareFrom.done,
          start: DateTime(due.year, due.month, due.day),
          times: example['hasTime'] as bool
              ? <int>[example['minute'] as int]
              : const <int>[],
          until: DateTime.tryParse(example['until'] as String? ?? ''));
      expect(plan(<CareTask>[task]).tasks.single.over, isNull);
      final DateTime? over = DateTime.tryParse(example['over'] as String? ?? '');
      if (over == null) {
        expect(at(task, DateTime(2028)), CareState.overdue, reason: '$example');
        continue;
      }
      expect(isOpen(task, over.subtract(minute)), isTrue,
          reason: '$example');
      expect(at(task, over), CareState.finished, reason: '$example');
    }
  });

  test('a clock time is the same moment as on Android', () {
    for (final dynamic item in examples['clock'] as List<dynamic>) {
      final Map<String, dynamic> example = item as Map<String, dynamic>;
      expect(
          read(example['at'] as String, ZoneOf(example['zone'] as String))
              .toUtc()
              .toIso8601String()
              .substring(0, 16),
          (example['moment'] as String).substring(0, 16),
          reason: '$example');
    }
  });

  test('has the coming 60 days and then asks to open the app', () {
    final CareReminderPlan pills = plan(<CareTask>[
      _task('a', start: DateTime(2026, 12, 28), times: <int>[480, 1200]),
    ], at: DateTime(2026, 12, 28, 7));
    expect(slots(pills).first, '202612280800');
    expect(slots(pills).last, '202702260800');
    expect(pills.reminders, hasLength(121));
    expect(pills.end, DateTime(2027, 2, 26, 9));

    // Nothing would follow.
    final CareReminderPlan course = plan(<CareTask>[
      _task('a', start: DateTime(2026, 12, 28), until: DateTime(2026, 12, 30)),
    ], at: DateTime(2026, 12, 28, 7));
    expect(slots(course), <String>['20261228', '20261229', '20261230']);
    expect(course.reminders.first.at, DateTime(2026, 12, 28, 9));
    expect(course.end, isNull);

    // Something rare does not ask to open the app before its time.
    final CareReminderPlan yearly = plan(<CareTask>[
      _task('a', start: DateTime(2027, 9), unit: CareUnit.years),
    ]);
    expect(slots(yearly), <String>['20270901', '20280901', '20290901', '20300901']);
    expect(yearly.end, DateTime(2030, 9, 3, 9));

    // The one that runs out first decides, also with others that begin later.
    final CareReminderPlan both = plan(<CareTask>[
      _task('a', start: DateTime(2027, 9), unit: CareUnit.years),
      _task('b', start: DateTime(2026, 12, 28)),
    ], at: DateTime(2026, 12, 28, 7));
    expect(both.end, DateTime(2027, 2, 26, 9));
    expect(slots(both), contains('20270901'));
  });

  test('keeps what is open, once, and leaves out what is ticked or missed', () {
    final CareTask task =
        _task('a', start: DateTime(2026, 12, 1), times: <int>[480, 1200]);
    expect(slots(plan(<CareTask>[task])).take(2),
        <String>['202612280800', '202612282000']);
    expect(plan(<CareTask>[task]).reminders.first.at,
        DateTime(2026, 12, 28, 8));
    final CareTask done =
        task.withEntry(CareAction.done, '202612280800', now: now);
    expect(slots(plan(<CareTask>[done])).first, '202612282000');
    final CareTask early =
        done.withEntry(CareAction.done, '202612282000', now: now);
    expect(slots(plan(<CareTask>[early])).first, '202612290800');

    // Due since midnight, and reminded of at 9:00.
    final CareReminderPlan day = plan(
        <CareTask>[_task('a', start: DateTime(2026, 12, 1))],
        at: DateTime(2026, 12, 28, 0, 30));
    expect(slots(day).take(2), <String>['20261228', '20261229']);
  });

  test('a task counted from the day done has one reminder, however far', () {
    final CareReminderPlan far = plan(<CareTask>[
      _task('a',
          start: DateTime(2028, 5),
          unit: CareUnit.years,
          from: CareFrom.done,
          times: <int>[600]),
      // Overdue for long.
      _task('b',
          start: DateTime(2026, 3), unit: CareUnit.weeks, from: CareFrom.done),
      _task('c', start: DateTime.utc(2026, 12, 28, 11, 30), unit: CareUnit.hours),
    ]);
    expect(slots(far), <String>[
      '202805011000',
      '20260301',
      'h${DateTime.utc(2026, 12, 28, 11, 30).millisecondsSinceEpoch ~/ 60000}',
    ]);
    expect(far.reminders.last.at, DateTime.utc(2026, 12, 28, 11, 30));
    expect(far.end, isNull);
    expect(far.tasks.map((CareReminderTask t) => t.repeat!.minute),
        <int>[600, 540, 0]);
    expect(
        plan(<CareTask>[_task('a', start: DateTime(2026, 12))])
            .tasks
            .single
            .repeat,
        isNull);
  });

  test('nothing for tasks that are switched off, paused, over or from a newer '
      'version', () {
    final DateTime start = DateTime(2026, 12, 28);
    final CareReminderPlan empty = plan(<CareTask>[
      _task('a', start: start, remind: false),
      _task('b', start: start, paused: true),
      _task('c', start: DateTime(2026, 11), until: DateTime(2026, 12)),
      CareTask.fromMap(<String, dynamic>{
        ..._task('d', start: start).toJson(),
        'unit': 'moons',
      }),
    ]);
    expect(empty.toJson(), const CareReminderPlan().toJson());
  });

  test('names are hidden with the app lock and in some folders', () {
    final List<CareTask> tasks = <CareTask>[
      _task('a', start: now, folderId: 'open', again: CareAgain.daily),
      _task('b', start: now, folderId: 'secret'),
      _task('c', start: now, folderId: 'gone'),
    ];
    final List<Folder> folders = <Folder>[
      folder('open').copyWith(name: 'Home'),
      folder('secret').copyWith(name: 'Health', hideNames: true),
    ];
    Map<String, dynamic> shown({required bool isAppLocked}) =>
        plan(tasks, folders: folders, isAppLocked: isAppLocked)
            .toJson()['tasks'] as Map<String, dynamic>;
    expect(shown(isAppLocked: false), <String, dynamic>{
      'a': <String, dynamic>{
        'title': 'Name of a', 'emoji': '💊', 'hidden': false, //
        'again': 'daily',
      },
      'b': <String, dynamic>{
        'title': '', 'emoji': '', 'hidden': true, //
        'folder': 'Health', 'again': 'off',
      },
      'c': <String, dynamic>{
        'title': 'Name of c', 'emoji': '💊', 'hidden': false, //
        'again': 'off',
      },
    });
    final Map<String, dynamic> locked = shown(isAppLocked: true);
    expect(jsonEncode(locked), isNot(contains('Name of')));
    // Nor the name of a folder, which can say as much.
    expect((locked['a'] as Map<String, dynamic>)['folder'], isNull);
    expect((locked['c'] as Map<String, dynamic>)['folder'], isNull);
  });
}
