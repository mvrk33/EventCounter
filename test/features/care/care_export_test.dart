import 'dart:convert';

import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/export_service.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart';
import '../../legacy/v143/event_model.dart' as v143;
import '../../legacy/v143/export_service.dart' as v143;

void main() {
  useFakeDevices();

  const ExportService files = ExportService();

  final CareTask full = careTask('t1', title: '=1+1', folderId: 'f1')
      .copyWith(
        notes: 'one, "two"\nthree',
        times: <int>[480, 1200],
        since: () => DateTime(2026, 5, 3, 14, 5),
        until: () => DateTime(2026, 6, 1),
        again: CareAgain.halfHour,
        remind: false,
        paused: true,
      )
      .withEntry(CareAction.done, '202605032000', now: DateTime.now());
  final CareTask newer = CareTask.fromMap(<String, dynamic>{
    ...careTask('t3').toJson(),
    'unit': 'mondays',
    'start': 'the first one',
    'every': <int>[1, 3],
    'needs': 2,
  });
  final BackupData backup = BackupData(
    events: <EventModel>[event('e1')],
    habits: <HabitModel>[habit('h1')],
    folders: <Folder>[folder('f1')],
    care: <CareTask>[full, careTask('t2', unit: CareUnit.hours), newer],
  );

  for (final (String name, String Function(BackupData) build)
      in <(String, String Function(BackupData))>[
    ('JSON', files.buildJson),
    ('CSV', files.buildCsv),
  ]) {
    test('$name keeps every field of care tasks', () async {
      final BackupData read = await files.parseBackup(build(backup));
      expect(read.unreadable, 0);
      expect(read.care.map((CareTask t) => t.toJson()),
          backup.care.map((CareTask t) => t.toJson()));
      expect((read.events.length, read.habits.length, read.folders.length),
          (1, 1, 1));
    });

    test('$name works with care tasks only', () async {
      final BackupData read = await files.parseBackup(
          build(BackupData(care: <CareTask>[careTask('t1')])));
      expect(read.isEmpty, isFalse);
      expect(read.care.single.id, 't1');
    });

    test('$name can be read by 1.4.3, which leaves them out', () async {
      final v143.BackupData read =
          await const v143.ExportService().parseBackup(build(backup));
      expect(read.events.map((v143.EventModel e) => e.id), <String>['e1']);
      expect(read.habits.length, 1);
    });
  }

  test('a file of 1.4.3 has none', () async {
    const v143.ExportService old = v143.ExportService();
    final v143.BackupData data = v143.BackupData(events: <v143.EventModel>[
      v143.EventModel.fromJson(event('e1').toJson()),
    ]);
    for (final String raw in <String>[old.buildJson(data), old.buildCsv(data)]) {
      final BackupData read = await files.parseBackup(raw);
      expect((read.events.length, read.care.length, read.unreadable), (1, 0, 0));
    }
  });

  test('a rhythm that a spreadsheet has spoiled is reported, not guessed',
      () async {
    final CareTask task = careTask('t1');
    final String csv = files.buildCsv(BackupData(care: <CareTask>[task]));
    final String day = task.toJson()['start'] as String;
    for (final (String, String) change in <(String, String)>[
      (',$day,', ',5/1/2026,'), ('days', 'day'), ('plan', ''), ('[]', '480;1200'), //
    ]) {
      final BackupData read = await files
          .parseBackup(csv.replaceFirst(change.$1, change.$2));
      expect((read.care.length, read.unreadable), (0, 1), reason: '$change');
    }
  });

  test('yes and no are understood in other languages, or left as they were',
      () async {
    final DateTime now = DateTime.now();
    final String csv = files.buildCsv(BackupData(
      events: <EventModel>[event('e1').copyWith(isPinned: true)],
      folders: <Folder>[
        folder('f1').copyWith(hideNames: true, updatedAt: now),
      ],
      care: <CareTask>[careTask('t1')],
    ));
    for (final (String yes, String no) in <(String, String)>[
      ('TRUE', 'FALSE'), ('WAHR', 'FALSCH'), ('vrai', 'faux'), //
      ('PRAWDA', 'FAŁSZ'), ('DOĞRU', 'YANLIŞ'), ('ИСТИНА', 'ЛОЖЬ'), ('1', '0'),
    ]) {
      final BackupData read = await files.parseBackup(
          csv.replaceAll('true', yes).replaceAll('false', no));
      final EventModel e = read.events.single;
      final CareTask t = read.care.single;
      expect(
          (e.isPinned, e.liveNotification, read.folders.single.hideNames,
              t.remind, t.paused),
          (true, false, true, true, false),
          reason: yes);
      expect(read.folders.single.updatedAt.isAtSameMomentAs(now), isTrue);
    }

    for (final String odd in <String>['OUI?', '']) {
      final Device d = await newDevice();
      await d.sync.syncFolder(folder('f1').copyWith(hideNames: true));
      await d.sync.syncCare(careTask('t1'));
      final BackupData read = await files.parseBackup(files
          .buildCsv(BackupData(
              folders: d.folders.values.toList(), care: d.care.values.toList()))
          .replaceAll('true', odd));
      expect(read.care.single.remind, isTrue);
      await d.sync.importFolders(read.folders);
      await d.sync.importCare(read.care);
      expect(d.folders.get('f1')!.hideNames, isTrue);
      expect(d.care.get('t1')!.remind, isTrue);
    }
  });

  test('an incomplete task counts as slightly older', () async {
    final CareTask task = careTask('t1');
    final Map<String, dynamic> json = task.toJson()..remove('notes');
    final BackupData read = await files.parseBackup(jsonEncode(
        <String, dynamic>{'care': <Map<String, dynamic>>[json]}));
    expect(read.care.single.updatedAt.isBefore(task.updatedAt), isTrue);
    expect(read.care.single.mergedWith(task).toJson()['notes'], '');
    expect(read.care.single.editedAt.isBefore(task.editedAt), isTrue);
  });
}
