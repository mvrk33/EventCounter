import 'dart:io';
import 'dart:math';

import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart';

void main() {
  final Map<String, dynamic> newer = <String, dynamic>{
    ...careTask('t').toJson(),
    'unit': 'mondays',
    'start': 'the first one',
    'every': <int>[1, 3],
    'doses': <String, int>{'mg': 5},
    'needs': 2,
    'folderId': <String>['a', 'b'],
  };

  group('a task from a newer version', () {
    test('keeps what this one cannot read, and counts as paused', () {
      final CareTask read = CareTask.fromMap(newer);
      expect((read.isUnderstood, read.canEdit), (false, false));
      expect(read.title, 'Pills');
      expect(careStatus(read, DateTime.now()).state, CareState.paused);
      expect(read.changedAt(read.updatedAt).toJson(), newer);
      // Also if both phones have changed something else.
      final CareTask later =
          read.changedAt(read.updatedAt.add(const Duration(days: 1)));
      expect(later.mergedWith(read), same(later));
    });

    test('that is due as before can be ticked, but not edited', () {
      final CareTask read = CareTask.fromMap(<String, dynamic>{
        ...careTask('t').toJson(), 'needs': 2, 'doses': 1, //
      });
      expect((read.isUnderstood, read.canEdit), (true, false));
      final CareTask ticked =
          read.withEntry(CareAction.done, '20260101', now: DateTime.now());
      expect(ticked.toJson(), containsPair('doses', 1));
      expect(ticked.toJson(), containsPair('needs', 2));
    });
  });

  test('what 1.6.0 does not know is left out if there is none', () {
    final CareTask task = careTask('t');
    // Or older copies and files would count as incomplete.
    expect(task.toJson().keys,
        isNot(anyOf(contains('chosenAt'), contains('without'))));
    final CareTask full = CareTask.fromMap(
            <String, dynamic>{...task.toJson(), 'later': 1})
        .copyWith(chosenAt: () => 5, without: <String>{'202612281200'});
    final CareTask read = CareTask.fromMap(full.toJson());
    expect((read.canEdit, read.chosenAt), (true, 5));
    expect(read.without, <String>{'202612281200'});
    expect(read.copyWith(title: 'New').toJson(), 
        containsPair('chosenAt', startsWith('5|')));
    // Version 1.6.0 changes the start and keeps the rest.
    expect(read.copyWith(start: DateTime(2020)).chosenAt, isNull);
    expect(
        read
            .copyWith(chosenAt: () => null, without: <String>{})
            .toJson()
            .keys,
        isNot(anyOf(contains('chosenAt'), contains('without'))));
    expect(read.copyWith(chosenAt: () => null).other, containsPair('later', 1));
    for (final Object odd in <Object>['x', -1, 1.5, <int>[1], <String, int>{}]) {
      final CareTask damaged = CareTask.fromMap(<String, dynamic>{
        ...task.toJson(), 'chosenAt': odd, 'without': odd, //
      });
      expect(careStatus(damaged, DateTime.now()).slot, isNotNull);
    }
  });

  test('odd values never stop the others from being read', () {
    for (final CareUnit unit in CareUnit.values) {
      final Map<String, dynamic> full = careTask('t', unit: unit)
          .copyWith(
              since: () => DateTime(2026),
              until: () => DateTime(2027),
              times: <int>[480])
          .withEntry(CareAction.done, '20260101', now: DateTime.now())
          .toJson();
      expect(CareTask.fromMap(full).isUnderstood, isTrue);
      for (final String field in full.keys) {
        for (final Object? odd in <Object?>[
          null, 'text', '', -1, 1 << 62, 1.5, true, <int>[1 << 40], //
          <String, int>{'a': 1}, <String, String>{'x-y': 'z', '-': '||', '9' * 30: 'a|d|${'9' * 30}'},
        ]) {
          final CareTask read =
              CareTask.fromMap(<String, dynamic>{...full, field: odd});
          final CareTask again = CareTask.fromMap(read.toJson());
          expect(again.toJson(), read.toJson(), reason: '$field: $odd');
          expect(again.isUnderstood, read.isUnderstood);
          careStatus(read, DateTime.now());
          careReminders(read, DateTime(2026), DateTime(2026, 3));
          read.withEntry(CareAction.done, 'x', now: DateTime.now());
        }
      }
    }
    final CareTask empty = CareTask.fromMap(const <String, dynamic>{});
    expect(empty.isUnderstood, isFalse);
    // An unknown age must not win over the copy on this device.
    expect(empty.updatedAt, DateTime(1970));
  });

  test('a damaged rhythm is not guessed, other damage is repaired', () {
    CareTask read(String field, Object? value) => CareTask.fromMap(
        <String, dynamic>{...careTask('t').toJson(), field: value});
    for (final (String, Object?) bad in <(String, Object?)>[
      ('every', 0), ('every', null), ('unit', null), ('from', 'moon'), //
      ('start', '5/1/2026'), ('start', null), ('until', 'June'),
      ('times', <int>[1440]), ('times', '480'), ('log', 'x'),
    ]) {
      expect(read(bad.$1, bad.$2).isUnderstood, isFalse, reason: '$bad');
    }
    final CareTask task = read('title', 5);
    expect(task.canEdit, isTrue);
    expect(task.copyWith(title: 'New').toJson()['title'], 'New');
  });

  group('the log', () {
    final DateTime now = DateTime(2026, 5, 3, 8, 2);
    const String slot = '202605030800';
    final CareTask task = careTask('t');

    test('holds the ticks of both phones', () {
      final CareTask a = task.withEntry(CareAction.done, slot, now: now);
      final CareTask b = task.withEntry(CareAction.done, slot,
          now: now.add(const Duration(minutes: 18)));
      final CareTask merged = b.mergedWith(a);
      expect(merged.log.length, 2);
      expect(merged.ticksOf(slot),
          <DateTime>[now, now.add(const Duration(minutes: 18))]);
      expect(merged.mergedWith(a), same(merged));
      expect(merged.mergedWith(b), same(merged));
    });

    test('the later of done and undone counts', () {
      final CareTask ticked = task.withEntry(CareAction.done, slot, now: now);
      final CareTask undone = ticked.withEntry(CareAction.undone, slot,
          now: now.add(const Duration(minutes: 1)));
      final CareTask again = ticked.withEntry(CareAction.done, slot,
          now: now.add(const Duration(minutes: 2)));
      expect(undone.handled, isEmpty);
      expect(ticked.mergedWith(undone).handled, isEmpty);
      expect(undone.mergedWith(again).handled.keys, <String>[slot]);
      expect(undone.mergedWith(again).ticksOf(slot),
          <DateTime>[now.add(const Duration(minutes: 2))]);
    });

    test('takes a tick with the same id once', () {
      final CareTask once = task.withEntry(CareAction.done, slot,
          now: now, entryId: '1777777777777-ab12');
      expect(
          once.withEntry(CareAction.done, slot,
              now: DateTime(2027), entryId: '1777777777777-ab12'),
          same(once));
    });

    test('keeps the newest entries, the same on every phone', () {
      final Random random = Random(1);
      Map<String, String> some(int count) => <String, String>{
            for (int i = 0; i < count; i++)
              '${1000 + random.nextInt(900)}-${random.nextInt(9)}':
                  '$slot|d|${random.nextInt(9)}',
          };
      for (int run = 0; run < 20; run++) {
        final List<CareTask> tasks = <CareTask>[
          for (int i = 0; i < 3; i++) task.copyWith(log: some(500)),
        ];
        final CareTask a =
            tasks[0].mergedWith(tasks[1]).mergedWith(tasks[2]);
        final CareTask b =
            tasks[2].mergedWith(tasks[0].mergedWith(tasks[1]));
        final CareTask c =
            tasks[1].mergedWith(tasks[2]).mergedWith(tasks[0]);
        expect(a.log.length, CareTask.maxLog);
        expect(b.log, a.log);
        expect(c.log, a.log);
        for (final CareTask t in tasks) {
          expect(a.mergedWith(t), same(a));
        }
      }
    });
  });

  test('a tick does not undo an edit of another phone', () {
    final DateTime now = DateTime(2026, 5, 3, 8);
    final CareTask task = CareTask.fromMap(<String, dynamic>{
      ...careTask('t').toJson(),
      'editedAt': '2026-01-01T00:00:00Z',
    });
    final CareTask renamed = task.copyWith(
        title: 'New', editedAt: now, updatedAt: now);
    final CareTask ticked = task.withEntry(CareAction.done, '20260503',
        now: now.add(const Duration(minutes: 5)));
    for (final CareTask merged in <CareTask>[
      renamed.mergedWith(ticked),
      ticked.mergedWith(renamed),
    ]) {
      expect(merged.title, 'New');
      expect(merged.log.length, 1);
    }
  });

  test('the file on the phone keeps every field', () async {
    final Directory dir = Directory.systemTemp.createTempSync('care_test');
    Hive
      ..init(dir.path)
      ..registerAdapter<CareTask>(CareTaskAdapter(), override: true);
    try {
      final CareTask full = careTask('t', folderId: 'f')
          .copyWith(
              since: () => DateTime(2026, 5, 3, 14, 5),
              times: <int>[480, 1200],
              until: () => DateTime(2026, 6, 1),
              notes: 'Größe',
              again: CareAgain.halfHour)
          .withEntry(CareAction.done, '20260503', now: DateTime.now());
      final CareTask hours = careTask('h', unit: CareUnit.hours)
          .copyWith(start: DateTime(2026, 5, 3, 8, 30));
      Box<CareTask> box = await Hive.openBox<CareTask>('care');
      await box.putAll(<String, CareTask>{
        't': full, 'h': hours, 'n': CareTask.fromMap(newer), //
      });
      await box.close();
      box = await Hive.openBox<CareTask>('care');
      expect(box.get('t')!.toJson(), full.toJson());
      expect(box.get('t')!.since, DateTime(2026, 5, 3, 14, 5));
      expect(box.get('h')!.start, DateTime(2026, 5, 3, 8, 30));
      expect(box.get('n')!.toJson(), newer);
    } finally {
      await Hive.close();
      dir.deleteSync(recursive: true);
    }
  });
}
