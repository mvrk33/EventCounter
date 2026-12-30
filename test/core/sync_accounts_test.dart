import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/share/share_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  Future<List<String>> cloudIds(String uid, String kind) async =>
      (await cloud.collection('users/$uid/$kind').get())
          .docs
          .map((d) => d.id)
          .toList();

  group('items of another account', () {
    /// A phone that synced one event as user-1 and is now used by user-2.
    Future<Device> switchedDevice() async {
      final Device d = await newDevice();
      await d.sync.syncEvent(event('private'));
      await settle();
      d.auth.uid = 'user-2';
      return d;
    }

    test('are never uploaded without asking', () async {
      final Device d = await switchedDevice();
      expect(d.sync.hasOtherAccountData, isTrue);
      expect(await d.sync.synchronize(), isFalse);
      await d.sync.syncEvent(event('new'));
      await d.sync.deleteEvent('private');
      await settle();

      expect(await cloudIds('user-2', 'events'), isEmpty);
      expect((await cloudEvent('private')).containsKey('payload'), isTrue);
    });

    test('can be removed, and stay in the other account', () async {
      final Device d = await switchedDevice();
      await d.sync.removeOtherAccountData();
      expect(d.sync.hasOtherAccountData, isFalse);
      expect(await d.sync.synchronize(), isTrue);
      expect(d.events.isEmpty, isTrue);
      expect(await cloudIds('user-2', 'events'), isEmpty);

      d.auth.uid = 'user-1';
      expect(await d.sync.synchronize(), isTrue);
      expect(d.events.keys, <String>['private']);
    });

    test('go without what was chosen for the own events', () async {
      final Box<dynamic> meta = await Hive.openBox<dynamic>(HiveBoxes.syncMeta,
          bytes: Uint8List(0));
      final Box<dynamic> settings = await Hive.openBox<dynamic>(
          HiveBoxes.settings,
          bytes: Uint8List(0));
      addTearDown(meta.close);
      addTearDown(settings.close);
      const ShareStore store = ShareStore();
      final Device d = await switchedDevice();
      await d.sync.syncEvent(event('mine'));
      for (final String id in <String>['private', 'mine']) {
        await store.setWords(id, 'Anu & Ravi');
        await store.photos.set(id, <String>['$id.png']);
      }
      Future<void> choose() => settings.put('count_in_of',
          <String, String>{'private': 'years', 'mine': 'months'});
      await choose();
      await d.sync.removeOtherAccountData();
      expect(d.events.keys, <String>['mine']);
      expect(store.wordsOf('mine'), 'Anu & Ravi');
      expect(store.photos.of('mine'), <String>['mine.png']);
      expect(store.wordsOf('private'), isNull);
      expect(store.photos.of('private'), isEmpty);
      expect(settings.get('count_in_of'), <String, String>{'mine': 'months'});

      await choose();
      await d.sync.startFresh();
      expect(store.wordsOf('mine'), isNull);
      expect(settings.toMap(), isEmpty);
    });

    test('are not said to be backed up after the backup was cleared',
        () async {
      final Device d = await newDevice();
      await d.sync.syncEvent(event('e1'));
      await settle();
      expect(d.sync.otherAccountMayHaveUnsyncedChanges, isFalse);
      await d.sync.clearCloudBackup();
      expect(d.sync.otherAccountMayHaveUnsyncedChanges, isTrue);
      await d.sync.synchronize();
      expect(d.sync.otherAccountMayHaveUnsyncedChanges, isFalse);
    });

    test('take their encryption key along when removed', () async {
      final Device d = await newDevice();
      await d.sync.syncEvent(event('private'));
      await d.sync.enableEncryption(passphrase);
      d.auth.uid = 'user-2';
      await d.sync.removeOtherAccountData();
      d.auth.uid = 'user-1';
      expect(await d.sync.synchronize(), isFalse);
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.locked);
    });

    test('can be added to the new account', () async {
      final Device d = await switchedDevice();
      await d.sync.adoptOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(await cloudIds('user-2', 'events'), <String>['private']);
    });

    test('can be added again after they were deleted there', () async {
      final Device d = await switchedDevice();
      await d.sync.syncCare(careTask('t1'));
      await d.sync.adoptOtherAccountData();
      await d.sync.synchronize();
      await d.sync.deleteEvent('private');
      await settle();
      d.auth.uid = 'user-1';
      await d.sync.adoptOtherAccountData();
      await d.sync.synchronize();
      expect(d.events.keys, <String>['private']);

      d.auth.uid = 'user-2';
      await d.sync.adoptOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(d.events.keys, <String>['private']);
    });

    test('are recognised in data from before 1.1.1', () async {
      final Device d = await switchedDevice();
      await d.meta.delete('local_owner_uid');
      await d.settings.clear();
      expect(d.sync.hasOtherAccountData, isFalse);
      await d.meta.put('restore_screen_completed_user-1', true);
      expect(d.sync.hasOtherAccountData, isTrue);
    });

    test('do not include what the new account adds to an empty phone',
        () async {
      final Device d = await newDevice();
      d.auth.uid = 'user-2';
      await d.sync.syncEvent(event('mine'));
      expect(d.sync.hasOtherAccountData, isFalse);
    });

    test('do not include guest data', () async {
      final Device d = await newDevice(synced: false);
      d.auth.uid = null;
      await d.sync.syncEvent(event('guest'));
      d.auth.uid = 'user-2';
      expect(d.sync.hasOtherAccountData, isFalse);
      expect(await d.sync.synchronize(), isTrue);
      expect(await cloudIds('user-2', 'events'), <String>['guest']);
    });
  });

  group('deleting the account', () {
    Future<Device> usedDevice() async {
      final Device d = await newDevice();
      await d.sync.syncEvent(event('e1'));
      await d.sync.syncHabit(habit('h1'));
      await d.sync.deleteEvent('gone');
      await settle();
      return d;
    }

    test('erases the cloud and keeps the phone as guest', () async {
      final Device d = await usedDevice();
      await d.sync.enableEncryption(passphrase);
      await d.sync.deleteAccount(
        removeLocalItems: false,
        deleteUser: () async => d.auth.uid = null,
      );
      expect(await cloudIds('user-1', 'events'), isEmpty);
      expect(await cloudIds('user-1', 'habits'), isEmpty);
      expect(await cloudIds('user-1', 'profile'), isEmpty);
      expect(d.events.keys, <String>['e1']);
      expect(d.meta.keys.where((dynamic k) => '$k'.contains('user-1')), isEmpty);

      d.auth.uid = 'user-2';
      expect(d.sync.hasOtherAccountData, isFalse);
    });

    test('can also empty the phone', () async {
      final Device d = await usedDevice();
      await d.sync.deleteAccount(
        removeLocalItems: true,
        deleteUser: () async => d.auth.uid = null,
      );
      expect(d.sync.localItemCount, 0);
    });

    test('keeps encryption on if the account could not be deleted', () async {
      final Device d = await usedDevice();
      await d.sync.enableEncryption(passphrase);
      await expectLater(
        d.sync.deleteAccount(
          removeLocalItems: true,
          deleteUser: () async => throw StateError('refused'),
        ),
        throwsStateError,
      );
      expect(d.events.keys, <String>['e1']);
      expect(await d.sync.synchronize(), isTrue);
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect((await cloudEvent('e1'))['encVersion'], 3);
    });
  });

  test('a deleted account gets nothing from devices still signed in', () async {
    for (final bool encrypted in <bool>[false, true]) {
      useCloud();
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      if (encrypted) {
        await a.sync.enableEncryption(passphrase);
        await b.sync.unlockEncryption(passphrase);
      }
      await b.sync.synchronize();
      await a.sync.deleteAccount(
        removeLocalItems: false,
        deleteUser: () async {
          FakeAuth.deleted.add('user-1');
          a.auth.uid = null;
        },
      );

      await b.sync.syncEvent(event('new'));
      await b.sync.deleteEvent('e1');
      await settle();
      expect(await b.sync.synchronize(), isFalse);
      expect(await cloudIds('user-1', 'events'), isEmpty);
      expect(b.events.keys, <String>['new']);
    }
  });

  test('clearing the backup keeps deletion markers', () async {
    final Device a = await newDevice();
    final Device b = await newDevice();
    await a.sync.syncEvent(event('e1'));
    await settle();
    await b.sync.synchronize();
    await a.sync.deleteEvent('e1');
    await a.sync.syncEvent(event('e2'));
    await settle();

    expect(await a.sync.clearCloudBackup(), isTrue);
    expect(await cloudIds('user-1', 'events'), <String>['e1']);
    await b.sync.synchronize();
    expect(b.events.isEmpty, isTrue);
    expect(a.events.keys, <String>['e2']);
  });

  group('habit check-ins', () {
    final DateTime now = DateTime.now();
    DateTime daysAgo(int n) => DateTime(now.year, now.month, now.day - n);

    test('of two devices are combined', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync
          .syncHabit(habit('h1', checkIns: <DateTime>[daysAgo(2)]));
      await settle();
      await b.sync.synchronize();

      Future<void> checkIn(Device d, int ago) async {
        final h = d.habits.get('h1')!;
        await d.sync.syncHabit(h
            .withCheckIns(<DateTime>[...h.checkIns, daysAgo(ago)]).copyWith(
                updatedAt: DateTime.now()));
        await settle();
      }

      // Neither device has seen the other's check-in.
      a.connectivity.online = false;
      await checkIn(a, 1);
      await checkIn(b, 0);
      a.connectivity.online = true;
      expect(await a.sync.synchronize(), isTrue);
      expect(await b.sync.synchronize(), isTrue);
      expect(await a.sync.synchronize(), isTrue);

      for (final Device d in <Device>[a, b]) {
        final h = d.habits.get('h1')!;
        expect(h.checkIns, <DateTime>[daysAgo(2), daysAgo(1), daysAgo(0)]);
        expect(h.currentStreak, 3);
      }
      expect(a.habits.get('h1')!.updatedAt.millisecondsSinceEpoch,
          b.habits.get('h1')!.updatedAt.millisecondsSinceEpoch);
    });

    test('of an imported backup are added', () async {
      final Device d = await newDevice();
      final h = habit('h1', checkIns: <DateTime>[daysAgo(3), daysAgo(0)]);
      await d.sync.syncHabit(h);
      final old = h.withCheckIns(<DateTime>[daysAgo(3), daysAgo(2)]).copyWith(
          updatedAt: DateTime(2020));
      expect(await d.sync.importHabits(<HabitModel>[old]), 1);
      expect(d.habits.get('h1')!.checkIns,
          <DateTime>[daysAgo(3), daysAgo(2), daysAgo(0)]);
      expect(await d.sync.importHabits(<HabitModel>[old]), 0);
    });

    test('that were undone do not come back from another device', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncHabit(
          habit('h1', checkIns: <DateTime>[daysAgo(1), daysAgo(0)]));
      await settle();
      await b.sync.synchronize();

      // One device undoes today, while the other changes something else later.
      a.connectivity.online = false;
      await a.sync.syncHabit(a.habits
          .get('h1')!
          .toggled(now)
          .copyWith(updatedAt: DateTime.now()));
      await b.sync.syncHabit(b.habits.get('h1')!.copyWith(
          title: 'Renamed',
          updatedAt: DateTime.now().add(const Duration(seconds: 1))));
      await settle();
      a.connectivity.online = true;
      expect(await a.sync.synchronize(), isTrue);
      expect(await b.sync.synchronize(), isTrue);
      for (final Device d in <Device>[a, b]) {
        expect(d.habits.get('h1')!.checkIns, <DateTime>[daysAgo(1)]);
        expect(d.habits.get('h1')!.title, 'Renamed');
      }

      // Checking in again wins over the earlier undo.
      await b.sync.syncHabit(b.habits
          .get('h1')!
          .toggled(now)
          .copyWith(updatedAt: DateTime.now().add(const Duration(seconds: 5))));
      await settle();
      await a.sync.synchronize();
      expect(a.habits.get('h1')!.checkIns.length, 2);
    });

    test('are not merged when one device has them all', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      final h = habit('h1', checkIns: <DateTime>[daysAgo(1)]);
      await a.sync.syncHabit(h);
      await settle();
      await b.sync.synchronize();
      expect(b.habits.get('h1')!.updatedAt.millisecondsSinceEpoch,
          h.updatedAt.millisecondsSinceEpoch);
      expect(b.meta.get('pending_sync'), isFalse);
    });
  });

  test('an older app version does not erase ticked items', () async {
    final Device a = await newDevice();
    final EventModel list = event('e1').copyWith(
        checklist: <String>['Passport', 'Tickets'],
        checklistDone: <String>['Passport']);
    await a.sync.syncEvent(list);
    await settle();
    final Map<String, dynamic> json = list
        .copyWith(
            title: 'Renamed',
            updatedAt: DateTime.now().add(const Duration(seconds: 1)))
        .toJson()
      ..remove('checklistDone');
    await cloud.doc('users/user-1/events/e1').set(<String, dynamic>{
      ...json,
      'updatedAt':
          Timestamp.fromDate(DateTime.parse(json['updatedAt'] as String)),
    });
    await a.sync.synchronize();
    expect(a.events.get('e1')!.title, 'Renamed');
    expect(a.events.get('e1')!.checklistDone, <String>['Passport']);
  });

  test('an offline edit does not replace a newer version', () async {
    final Device a = await newDevice();
    final Device b = await newDevice();
    final EventModel original = event('e1');
    await a.sync.syncEvent(original);
    await settle();
    await b.sync.synchronize();

    a.connectivity.online = false;
    await a.sync.syncEvent(original.copyWith(
        title: 'Older', updatedAt: DateTime.now()));
    await settle();
    await b.sync.syncEvent(original.copyWith(
        title: 'Newer',
        updatedAt: DateTime.now().add(const Duration(seconds: 1))));
    await settle();

    a.connectivity.online = true;
    await a.sync.markRestoreScreenCompleted();
    await a.sync.refreshIfStale();
    await b.sync.synchronize();
    expect(a.events.get('e1')!.title, 'Newer');
    expect(b.events.get('e1')!.title, 'Newer');
  });

  test('an item another device uploaded readable is encrypted', () async {
    final Device a = await newDevice();
    await a.sync.markRestoreScreenCompleted();
    await a.sync.syncEvent(event('e1'));
    await settle();
    final Map<String, dynamic> readable = await cloudEvent('e1');
    await a.sync.enableEncryption(passphrase);
    // An older app version does not check whether encryption was turned on.
    await cloud.doc('users/user-1/events/e1').set(readable);

    await a.sync.restoreAll();
    expect(a.meta.get('pending_sync'), isTrue);
    await a.sync.refreshIfStale();
    expect((await cloudEvent('e1'))['encVersion'], 3);
  });

  test('nothing is uploaded before the encryption settings are known',
      () async {
    final Device a = await newDevice();
    await a.sync.enableEncryption(passphrase);
    final Device b = await newDevice(synced: false);
    await b.sync.syncEvent(event('e1'));
    await settle();
    expect(await cloudIds('user-1', 'events'), isEmpty);
    expect(b.meta.get('pending_sync'), isTrue);
  });

  test('refreshing waits for the choice on the restore screen', () async {
    final Device a = await newDevice();
    await a.sync.syncEvent(event('e1'));
    await settle();
    final Device b = await newDevice(synced: false);
    await b.sync.refreshIfStale();
    expect(b.events.isEmpty, isTrue);
    await b.sync.markRestoreScreenCompleted();
    await b.sync.refreshIfStale();
    expect(b.events.keys, <String>['e1']);
    // Not again right away.
    await cloud
        .doc('users/user-1/events/e1')
        .set(<String, dynamic>{'id': 'e1', 'deleted': true, 'updatedAt': Timestamp.now()});
    await b.sync.refreshIfStale();
    expect(b.events.keys, <String>['e1']);
  });
}
