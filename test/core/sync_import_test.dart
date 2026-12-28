import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/export_service.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  const ExportService files = ExportService();

  String csvOf(Device d) => files.buildCsv(BackupData(
      events: d.events.values.toList(), habits: d.habits.values.toList()));

  /// Imports a file and returns how many events and habits were saved.
  Future<(int, int)> importFile(Device d, String raw) async {
    final BackupData data = await files.parseBackup(raw);
    return (
      await d.sync.importEvents(data.events),
      await d.sync.importHabits(data.habits)
    );
  }

  /// Saves an event and waits until it is in the cloud.
  Future<void> save(Device d, String title) async {
    await d.sync.syncEvent(event('e1', title: title));
    await settle();
  }

  /// A phone where nobody has signed in yet.
  Future<Device> guest() async {
    final Device d = await newDevice(synced: false);
    d.auth.uid = null;
    return d;
  }

  Future<void> signIn(Device d) async {
    d.auth.uid = 'user-1';
    expect(await d.sync.synchronize(), isTrue);
  }

  group('an old backup does not replace a newer edit', () {
    test('when imported before signing in', () async {
      final Device a = await newDevice();
      await save(a, 'Old');
      final String backup = csvOf(a);
      await save(a, 'Edited');

      final Device phone = await guest();
      expect(await importFile(phone, backup), (1, 0));
      await signIn(phone);
      await a.sync.synchronize();
      expect(phone.events.get('e1')!.title, 'Edited');
      expect(a.events.get('e1')!.title, 'Edited');
    });

    test('that this device has not downloaded yet', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await save(a, 'First');
      await b.sync.synchronize();
      await save(a, 'Second');
      final String backup = csvOf(a);
      await save(a, 'Third');

      expect(await importFile(b, backup), (1, 0));
      expect(b.events.get('e1')!.title, 'Second');
      await b.sync.synchronize();
      await a.sync.synchronize();
      expect(a.events.get('e1')!.title, 'Third');
      expect(b.events.get('e1')!.title, 'Third');
    });

    test('of a habit, but its check-ins are added', () async {
      final DateTime now = DateTime.now();
      DateTime daysAgo(int n) => DateTime(now.year, now.month, now.day - n);
      final Device a = await newDevice();
      final HabitModel old = habit('h1', checkIns: <DateTime>[daysAgo(90)]);
      await settle();
      await a.sync.syncHabit(habit('h1', checkIns: <DateTime>[daysAgo(1)])
          .copyWith(title: 'Renamed'));
      await settle();

      final Device phone = await guest();
      await phone.sync.importHabits(<HabitModel>[old]);
      await signIn(phone);
      await a.sync.synchronize();
      expect(a.habits.get('h1')!.title, 'Renamed');
      expect(
          a.habits.get('h1')!.checkIns, <DateTime>[daysAgo(90), daysAgo(1)]);
    });
  });

  group('a deleted event comes back', () {
    for (final bool isGuest in <bool>[false, true]) {
      test('from a backup imported ${isGuest ? 'before' : 'after'} signing in',
          () async {
        final Device a = await newDevice();
        final Device b = await newDevice();
        await save(a, 'Restore me');
        final String backup = csvOf(a);
        await b.sync.synchronize();
        await a.sync.deleteEvent('e1');
        await settle();
        await b.sync.synchronize();

        final Device d = isGuest ? await guest() : a;
        await importFile(d, backup);
        await signIn(d);
        await b.sync.synchronize();
        expect(d.events.get('e1')?.title, 'Restore me');
        expect(b.events.get('e1')?.title, 'Restore me');

        // Deleting it once more is final.
        await b.sync.deleteEvent('e1');
        await settle();
        await d.sync.synchronize();
        expect(d.events.isEmpty, isTrue);
      });
    }
  });

  group('importing a file twice adds nothing', () {
    test('when it holds the items of this device', () async {
      final Device a = await newDevice();
      // Local storage only keeps milliseconds, a file also what is below.
      final EventModel saved = event('e1').copyWith(
          updatedAt: DateTime.fromMillisecondsSinceEpoch(1700000000000));
      await a.events.put('e1', saved);
      final EventModel exported = saved.copyWith(
          updatedAt: saved.updatedAt.add(const Duration(microseconds: 500)));
      expect(await a.sync.importEvents(<EventModel>[exported]), 0);
    });

    test('when its items have no id', () async {
      final Device a = await newDevice();
      const String csv = 'type,id,title,date,createdAt,updatedAt\n'
          'event,,Same,2026-01-01,,\n'
          'event,,Same,2026-01-01,,\n'
          'habit,,Read,,,\n';
      expect(await importFile(a, csv), (2, 1));
      expect(await importFile(a, csv), (0, 0));
    });
  });

  test('ids that local storage could not read again are replaced', () async {
    final Device a = await newDevice();
    final List<EventModel> odd = <EventModel>[event('x' * 256), event('ü' * 128)];
    expect(await a.sync.importEvents(odd), 2);
    expect(a.events.keys.every((dynamic id) => '$id'.length == 36), isTrue);
    expect(await a.sync.importEvents(odd), 0);
  });

  test('of repeated ids the newest is taken', () async {
    final Device a = await newDevice();
    EventModel version(int day) => event('e1', title: 'Day $day')
        .copyWith(updatedAt: DateTime(2025, 1, day));
    await a.sync
        .importEvents(<EventModel>[version(2), version(3), version(1)]);
    expect(a.events.get('e1')!.title, 'Day 3');
  });

  test('a time in the future does not win over later edits', () async {
    final Device a = await newDevice();
    await a.sync.importEvents(
        <EventModel>[event('e1').copyWith(updatedAt: DateTime(2090))]);
    expect(a.events.get('e1')!.updatedAt.isAfter(DateTime.now()), isFalse);
  });

  test('the streaks of an imported habit are worked out again', () async {
    final Device a = await newDevice();
    final DateTime day = DateTime(2026);
    await a.sync.importHabits(<HabitModel>[
      habit('h1').copyWith(checkIns: <DateTime>[day, day], longestStreak: 999),
    ]);
    final HabitModel saved = a.habits.get('h1')!;
    expect((saved.checkIns.length, saved.longestStreak), (1, 1));
  });

  group('a file edited in a spreadsheet', () {
    test('changes the event it was made from', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await save(a, 'Before');
      final String edited = csvOf(a).replaceFirst('Before', 'After');
      expect(await importFile(a, edited), (1, 0));
      expect(await importFile(a, edited), (0, 0));
      await a.sync.synchronize();
      await b.sync.synchronize();
      expect(b.events.get('e1')!.title, 'After');
    });

    test('does not replace a newer edit on another device', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await save(a, 'Before');
      final String edited = csvOf(a).replaceFirst('Before', 'After');
      await b.sync.synchronize();
      await save(b, 'Newer');
      await importFile(a, edited);
      await a.sync.synchronize();
      expect(a.events.get('e1')!.title, 'Newer');
    });

    test('does not reset what the file lacks', () async {
      final Device a = await newDevice();
      final EventModel full = event('e1', title: 'Before').copyWith(
          recurrence: EventRecurrence.yearly, checklist: <String>['Cake']);
      await a.sync.syncEvent(full);
      final String time = full.updatedAt.toUtc().toIso8601String();
      final String date = full.toJson()['date'] as String;
      // As version 1.0.1 wrote it, and with an emoji that got lost.
      for (final String raw in <String>[
        'id,title,date,createdAt,updatedAt\ne1,Before,$date,$time,$time\n',
        csvOf(a).replaceFirst('🎉', '??'),
      ]) {
        expect(await importFile(a, raw), (0, 0));
      }
      expect(a.events.get('e1')!.recurrence, EventRecurrence.yearly);
      expect(a.events.get('e1')!.emoji, '🎉');
    });
  });
}
