import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import 'fake_devices.dart';

/// Changes on several devices, or at the same time as a sync.
void main() {
  useFakeDevices();

  final DateTime now = DateTime.now();
  final DateTime yesterday = DateTime(now.year, now.month, now.day - 1);

  Future<Device> device() async {
    final Device d = await newDevice(isQuick: true);
    await d.sync.markRestoreScreenCompleted();
    return d;
  }

  /// Also makes sure that the next change has a later time.
  Future<void> edit(Device d, String id, String title) async {
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await d.sync.syncEvent(
        d.events.get(id)!.copyWith(title: title, updatedAt: DateTime.now()));
  }

  HabitsNotifier habitsOf(Device d) =>
      HabitsNotifier(box: d.habits, syncService: d.sync, uuid: const Uuid());

  /// Like opening the app again after a while.
  Future<void> reopen(Device d) async {
    d.restart();
    await d.sync.refreshIfStale();
    await settle();
  }

  Future<Object?> cloudTitle(String id) async {
    final Device reader = await device();
    return reader.events.get(id)?.title;
  }

  group('changes while a sync is uploading', () {
    /// A phone with changes from when it was offline. The last of them is
    /// uploaded after 'e1'.
    Future<Device> withPending() async {
      final Device a = await device();
      a.connectivity.online = false;
      await a.sync.syncEvent(event('e1', title: 'First'));
      await a.sync.syncHabit(habit('h1'));
      await a.sync.syncHabit(habit('h2').copyWith(title: 'last'));
      await settle();
      a.connectivity.online = true;
      return a;
    }

    test('are not replaced by the version from before', () async {
      final Device a = await withPending();
      a.pin.whileEncrypting('last', () async {
        await edit(a, 'e1', 'Second');
        await habitsOf(a)
            .toggleDay(a.habits.get('h1')!, DateTime.now());
      });
      expect(await a.sync.synchronize(), isTrue);
      await settle();
      expect(a.meta.get('pending_sync'), isFalse);
      final Device b = await device();
      expect(b.events.get('e1')!.title, 'Second');
      expect(b.habits.get('h1')!.checkIns.length, 1);
    });

    test('do not bring back what was deleted', () async {
      final Device a = await withPending();
      a.pin.whileEncrypting('last', () => a.sync.deleteEvent('e1'));
      await a.sync.synchronize();
      await settle();
      await reopen(a);
      expect(a.events.isEmpty, isTrue);
      expect((await cloudEvent('e1'))['deleted'], isTrue);
    });

    test('on another device are kept', () async {
      final Device a = await withPending();
      await a.sync.synchronize();
      final Device b = await device();
      for (final bool deletes in <bool>[false, true]) {
        a.connectivity.online = false;
        await edit(a, 'e1', 'Older');
        await habitsOf(a).toggleDay(a.habits.get('h2')!, yesterday);
        await settle();
        a.connectivity.online = true;
        a.pin.whileEncrypting('last', () async {
          await edit(b, 'e1', 'Newer');
          if (deletes) await b.sync.deleteEvent('e1');
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        expect(await a.sync.synchronize(), isTrue);
        await b.sync.synchronize();
        for (final Device d in <Device>[a, b]) {
          expect(d.events.get('e1')?.title, deletes ? null : 'Newer');
        }
      }
    });
  });

  test('an event deleted right after a change stays deleted', () async {
    // With the real key derivation, which makes the first upload slow.
    final Device a = await newDevice();
    await a.sync.markRestoreScreenCompleted();
    a.sync.syncEvent(event('e1')).ignore();
    a.sync.deleteEvent('e1').ignore();
    await settle();
    await reopen(a);
    expect(a.events.isEmpty, isTrue);
    expect((await cloudEvent('e1'))['deleted'], isTrue);
  });

  test('several changes at once are all kept', () async {
    final Device a = await device();
    await a.sync.syncEvent(
        event('e1').copyWith(checklist: <String>['Passport', 'Tickets']));
    await settle();
    final int reads = cloud.reads;
    final int writes = cloud.writes;

    Future<void> tick(String item) {
      final EventModel latest = a.events.get('e1')!;
      return a.sync.syncEvent(latest.copyWith(
          checklistDone: <String>[...latest.checklistDone, item],
          updatedAt: DateTime.now()));
    }

    await Future.wait(<Future<void>>[
      tick('Passport'),
      tick('Tickets'),
      a.sync.syncEvent(a.events.get('e1')!.copyWith(isPinned: true)),
    ]);
    await settle();
    final Device b = await device();
    for (final Device d in <Device>[a, b]) {
      expect(d.events.get('e1')!.checklistDone, <String>['Passport', 'Tickets']);
      expect(d.events.get('e1')!.isPinned, isTrue);
    }
    // The profile and the event itself.
    expect(cloud.reads - reads, 2);
    expect(cloud.writes - writes, 1);
  });

  test('a change counts although the clock was set back', () async {
    final Device a = await device();
    await a.sync.syncEvent(event('e1').copyWith(
        updatedAt: DateTime.now().add(const Duration(days: 1))));
    await edit(a, 'e1', 'Edited');
    await settle();
    await a.sync.synchronize();
    expect(a.events.get('e1')!.title, 'Edited');
    expect(await cloudTitle('e1'), 'Edited');
    await a.sync.deleteEvent('e1');
    await settle();
    await a.sync.synchronize();
    expect(a.events.isEmpty, isTrue);
  });

  group('habits', () {
    /// Both phones have the habit. B has checked in for yesterday, which A does
    /// not know yet.
    Future<(Device, Device)> checkedInOnB({bool uploaded = true}) async {
      final Device a = await device();
      await a.sync.syncHabit(habit('h1'));
      await settle();
      final Device b = await device();
      b.connectivity.online = uploaded;
      await habitsOf(b).toggleDay(b.habits.get('h1')!, yesterday);
      await settle();
      return (a, b);
    }

    test('a check-in does not remove one of another device', () async {
      final (Device a, _) = await checkedInOnB();
      await habitsOf(a)
          .toggleDay(a.habits.get('h1')!, DateTime.now());
      await settle();
      final Device c = await device();
      for (final Device d in <Device>[a, c]) {
        expect(d.habits.get('h1')!.checkIns.length, 2);
      }
    });

    for (final bool deletes in <bool>[false, true]) {
      test('combining check-ins does not undo a ${deletes ? 'deletion' : 'new name'}',
          () async {
        final (Device a, Device b) = await checkedInOnB(uploaded: false);
        await habitsOf(a)
            .toggleDay(a.habits.get('h1')!, DateTime.now());
        await settle();
        a.connectivity.online = false;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        deletes
            ? await a.sync.deleteHabit('h1')
            : await habitsOf(a).editHabit(a.habits.get('h1')!,
                title: 'New name', color: 1, emoji: '📚');
        await settle();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        // Combines the check-ins, although nobody edits anything.
        b.connectivity.online = true;
        await b.sync.synchronize();
        a.connectivity.online = true;
        await a.sync.synchronize();
        await b.sync.synchronize();
        for (final Device d in <Device>[a, b]) {
          expect(d.habits.get('h1')?.title, deletes ? null : 'New name');
          expect(d.habits.get('h1')?.checkIns.length, deletes ? null : 2);
        }
      });
    }

    test('are combined while encryption is turned off', () async {
      final (Device a, Device b) = await checkedInOnB(uploaded: false);
      await a.sync.enableEncryption(passphrase);
      await habitsOf(a)
          .toggleDay(a.habits.get('h1')!, DateTime.now());
      await settle();
      b.connectivity.online = true;
      await b.sync.unlockEncryption(passphrase);
      expect(await b.sync.disableEncryption(), isTrue);
      final Device c = await device();
      expect(c.habits.get('h1')!.checkIns.length, 2);
    });
  });

  test('an older version does not replace a newer one it cannot read',
      () async {
    final Device a = await device();
    await a.sync.syncEvent(event('e1', title: 'Older'));
    await settle();
    // From an older app version, which did not know that encryption is off.
    final Map<String, dynamic> newer = <String, dynamic>{
      ...await cloudEvent('e1'),
      'updatedAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(minutes: 1))),
      'encVersion': 3,
      'keyId': 'unknown',
    };
    await cloud.doc('users/user-1/events/e1').set(newer);
    await cloud.doc('users/user-1/profile/user-1').set(<String, dynamic>{
      'encryptionOff': <String, dynamic>{'keyId': 'unknown', 'proof': null},
    });
    expect(await a.sync.synchronize(), isTrue);
    expect((await cloudEvent('e1'))['keyId'], 'unknown');
    expect(a.events.get('e1')!.title, 'Older');
  });

  group('a cleared backup', () {
    Future<int> itemsInCloud() async =>
        (await cloud.collection('users/user-1/events').get()).docs.length;

    test('waits for a change on the same device', () async {
      final Device a = await device();
      a.connectivity.online = false;
      for (final String id in <String>['e1', 'e2', 'e3']) {
        await a.sync.syncEvent(event(id));
      }
      await settle();
      a.connectivity.online = true;
      expect(await a.sync.clearCloudBackup(), isTrue);
      await reopen(a);
      expect(await itemsInCloud(), 0);
      // Then everything is uploaded, not only what changed.
      await edit(a, 'e1', 'Changed');
      await settle();
      expect(await itemsInCloud(), 3);
      expect(a.meta.get('pending_sync'), isFalse);
    });

    test('is filled again by another device', () async {
      final Device a = await device();
      await a.sync.syncEvent(event('e1'));
      await settle();
      final Device b = await device();
      await a.sync.clearCloudBackup();
      await reopen(b);
      expect(await itemsInCloud(), 1);
    });
  });

  test('starting fresh still uploads earlier deletions', () async {
    final Device a = await device();
    await a.sync.syncEvent(event('e1'));
    await settle();
    final Device b = await device();
    a.connectivity.online = false;
    await a.sync.deleteEvent('e1');
    await settle();
    await a.sync.startFresh();
    a.connectivity.online = true;
    await reopen(a);
    await b.sync.synchronize();
    expect(b.events.isEmpty, isTrue);
  });

  test('documents that local storage could not read again are skipped',
      () async {
    final Device a = await device();
    await a.sync.syncEvent(event('e1'));
    await settle();
    final Map<String, dynamic> data = await cloudEvent('e1');
    final String long = 'x' * 256;
    await cloud
        .doc('users/user-1/events/$long')
        .set(<String, dynamic>{...data, 'id': long});
    await cloud.doc('users/user-1/events/other').set(data);
    final Device b = await device();
    expect(b.events.keys, <String>['e1']);
    expect(await b.sync.synchronize(), isTrue);
  });

  group('another account', () {
    test('keeps its deletions for when it is used again', () async {
      final Device d = await device();
      await d.sync.syncEvent(event('e1'));
      await settle();
      d.connectivity.online = false;
      await d.sync.deleteEvent('e1');
      await settle();
      d.connectivity.online = true;
      d.auth.uid = 'user-2';
      expect(await d.sync.synchronize(), isTrue);
      expect((await cloud.collection('users/user-2/events').get()).docs, isEmpty);
      d.auth.uid = 'user-1';
      expect(await d.sync.synchronize(), isTrue);
      expect(d.events.isEmpty, isTrue);
      expect((await cloudEvent('e1'))['deleted'], isTrue);
    });

    test('loses only its own items, and none from its backup', () async {
      final Device d = await device();
      for (final String id in <String>['e1', 'e2']) {
        await d.sync.syncEvent(event(id));
      }
      await settle();
      d.auth.uid = 'user-2';
      await d.sync.syncEvent(event('mine'));
      await d.sync.deleteEvent('e1');
      await settle();
      expect(d.sync.otherAccountItemCount, 1);
      await d.sync.removeOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(d.events.keys, <String>['mine']);
      expect((await cloudEvent('e1')).containsKey('payload'), isTrue);
    });

    test('is still recognised after Android restored a backup', () async {
      final Device d = await device();
      await d.sync.syncEvent(event('private'));
      await settle();
      // The backup does not include what sync remembers.
      await d.meta.clear();
      d.auth.uid = 'user-2';
      d.restart();
      expect(d.sync.hasOtherAccountData, isTrue);
      expect(d.sync.otherAccountMayHaveUnsyncedChanges, isTrue);
      expect(await d.sync.synchronize(), isFalse);
      d.auth.uid = 'user-1';
      expect(await d.sync.synchronize(), isTrue);
    });
  });

  group('encrypted items that move to another account', () {
    Future<Device> encryptedDevice() async {
      final Device d = await device();
      await d.sync.syncEvent(event('secret'));
      await settle();
      expect(await d.sync.enableEncryption(passphrase), isTrue);
      return d;
    }

    Future<Map<String, dynamic>?> uploaded() async =>
        (await cloud.doc('users/user-2/events/secret').get()).data();

    /// Each way to get there: adding them, also on a phone whose backup Android
    /// restored, and keeping them when the account is deleted.
    Future<Device> moved(int way) async {
      final Device d = await encryptedDevice();
      if (way == 2) {
        await d.sync.deleteAccount(
            removeLocalItems: false, deleteUser: () async => d.auth.uid = null);
        d.auth.uid = 'user-2';
        return d;
      }
      if (way == 1) {
        await d.meta.clear();
        d.restart();
      }
      d.auth.uid = 'user-2';
      await d.sync.adoptOtherAccountData();
      return d;
    }

    for (int way = 0; way < 3; way++) {
      test('wait for the user, who goes on without ($way)', () async {
        final Device d = await moved(way);
        for (int i = 0; i < 2; i++) {
          expect(await d.sync.synchronize(), isFalse);
          await edit(d, 'secret', 'Secret $i');
          await settle();
          expect(d.sync.encryptionStatus, CloudEncryptionStatus.missing);
          expect(d.sync.itemsWereMoved, isTrue);
          expect(await uploaded(), isNull);
          d.restart();
        }
        expect(await d.sync.disableEncryption(), isTrue);
        expect(d.sync.encryptionStatus, CloudEncryptionStatus.off);
        expect((await uploaded())!['encVersion'], 2);
        expect(await d.sync.synchronize(), isTrue);
      });
    }

    test('wait for the user, who turns encryption on', () async {
      final Device d = await moved(0);
      expect(await d.sync.synchronize(), isFalse);
      expect(await d.sync.enableEncryption('another passphrase'), isTrue);
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect(d.sync.itemsWereMoved, isFalse);
      expect((await uploaded())!['encVersion'], 3);
    });

    test('need no decision if that account is encrypted too', () async {
      final Device other = await newDevice(synced: false, isQuick: true);
      other.auth.uid = 'user-2';
      await other.sync.synchronize();
      expect(await other.sync.enableEncryption(passphrase), isTrue);
      final Device d = await moved(0);
      expect(await d.sync.synchronize(), isFalse);
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.locked);
      expect(await d.sync.unlockEncryption(passphrase), UnlockResult.success);
      expect(await d.sync.synchronize(), isTrue);
      expect(d.sync.itemsWereMoved, isFalse);
      expect((await uploaded())!['encVersion'], 3);
    });
  });

  test('a vanished key also pauses a phone without it for good', () async {
    final Device a = await device();
    await a.sync.enableEncryption(passphrase);
    final Device locked = await device();
    await cloud.doc('users/user-1/profile/user-1').delete();
    for (int i = 0; i < 3; i++) {
      expect(await locked.sync.synchronize(), isFalse);
      expect(locked.sync.encryptionStatus, CloudEncryptionStatus.missing);
      locked.restart();
    }
  });
}
