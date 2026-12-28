import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

/// Something else happens in the middle: another device changes the account,
/// another account signs in, or the connection drops.
void main() {
  useFakeDevices();

  Future<Device> device() async {
    final Device d = await newDevice(isQuick: true);
    await d.sync.markRestoreScreenCompleted();
    return d;
  }

  Future<List<Map<String, dynamic>>> uploaded([String uid = 'user-1']) async =>
      <Map<String, dynamic>>[
        for (final doc in (await cloud.collection('users/$uid/events').get()).docs)
          doc.data(),
      ];

  /// As every sign-in does.
  Future<void> saveProfile() => cloud
      .doc('users/user-1/profile/user-1')
      .set(<String, dynamic>{'displayName': 'Someone'});

  Future<void> goOffline(Device d, Future<void> Function() action) async {
    d.connectivity.online = false;
    await action();
    await settle();
    d.connectivity.online = true;
  }

  group('a full sync does not go on uploading', () {
    /// More than fit in one transaction. 'late' is in the second.
    Future<Device> withManyChanges() async {
      final Device a = await device();
      await goOffline(a, () async {
        for (int i = 0; i < 110; i++) {
          a.sync.syncEvent(event('e$i')).ignore();
        }
        await a.sync.syncEvent(event('late', title: 'late'));
      });
      return a;
    }

    test('readable items once another device turned encryption on', () async {
      final Device a = await withManyChanges();
      final Device b = await device();
      a.pin.whileEncrypting('late', () => b.sync.enableEncryption(passphrase));
      expect(await a.sync.synchronize(), isFalse);
      expect((await cloud.doc('users/user-1/events/late').get()).exists, isFalse);
      expect(a.meta.get('pending_sync'), isTrue);

      expect(await a.sync.synchronize(), isFalse);
      await a.sync.unlockEncryption(passphrase);
      expect(await a.sync.synchronize(), isTrue);
      final List<Map<String, dynamic>> all = await uploaded();
      expect(all.length, 111);
      expect(all.every((Map<String, dynamic> d) => d['encVersion'] == 3), isTrue);
    });

    test('to an account that another device deleted', () async {
      await saveProfile();
      final Device a = await withManyChanges();
      final Device b = await device();
      a.pin.whileEncrypting(
          'late',
          () => b.sync.deleteAccount(
              removeLocalItems: false,
              deleteUser: () async => FakeAuth.deleted.add('user-1')));
      expect(await a.sync.synchronize(), isFalse);
      expect(await uploaded(), isEmpty);
    });
  });

  group('changing the encryption', () {
    Future<Device> encryptedDevice() async {
      final Device d = await device();
      await d.sync.syncEvent(event('e1', title: 'secret'));
      await settle();
      expect(await d.sync.enableEncryption(passphrase), isTrue);
      return d;
    }

    test('does not happen later after it was said to have failed', () async {
      final Device a = await encryptedDevice();
      cloud.isDown = true;
      expect(await a.sync.changeEncryptionPassphrase('another'), isFalse);
      expect(await a.sync.resetEncryption(), isFalse);
      cloud.isDown = false;
      final Device b = await device();
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.locked);
      expect(await b.sync.unlockEncryption(passphrase), UnlockResult.success);
    });

    // Each step of turning it off: uploading, and removing the key.
    for (final int step in <int>[1, 2]) {
      test('leaves an account alone that signs in meanwhile ($step)', () async {
        final Device d = await encryptedDevice();
        Object? key() =>
            (d.meta.get('e2e_key_user-1') as Map<dynamic, dynamic>)['key'];
        final Object? before = key();
        int transactions = 0;
        cloud.onTransaction = () {
          if (++transactions == step) d.auth.uid = 'user-2';
        };
        expect(await d.sync.disableEncryption(), isFalse);
        cloud.onTransaction = null;

        expect(d.meta.get('e2e_key_user-2'), isNull);
        expect(key(), before);
        expect((await cloud.doc('users/user-2/profile/user-2').get()).exists,
            isFalse);
        expect(d.sync.hasOtherAccountData, isTrue);
        d.auth.uid = 'user-1';
        expect(await d.sync.synchronize(), isTrue);
        expect(d.sync.encryptionStatus, CloudEncryptionStatus.on);
        expect((await cloudEvent('e1'))['encVersion'], 3);
      });
    }

    test('leaves an account alone that signs in before a reset', () async {
      final Device other = await newDevice(synced: false, isQuick: true);
      other.auth.uid = 'user-2';
      await other.sync.synchronize();
      await other.sync.enableEncryption(passphrase);
      final Device d = await encryptedDevice();
      // The items are deleted first, then the settings.
      cloud.onTransaction = () => d.auth.uid = 'user-2';
      expect(await d.sync.resetEncryption(), isFalse);
      cloud.onTransaction = null;
      other.restart();
      await other.sync.synchronize();
      expect(other.sync.encryptionStatus, CloudEncryptionStatus.on);
    });

    /// What a mistake or an older app version could do.
    Future<void> removeKeyFromCloud() =>
        cloud.doc('users/user-1/profile/user-1').set(
            <String, dynamic>{'encryption': FieldValue.delete()},
            SetOptions(merge: true));

    test('elsewhere is remembered when the items are removed', () async {
      final Device d = await encryptedDevice();
      await removeKeyFromCloud();
      expect(await d.sync.synchronize(), isFalse);
      d.auth.uid = 'user-2';
      expect(d.sync.otherAccountMayHaveUnsyncedChanges, isTrue);
      await d.sync.removeOtherAccountData();
      d.auth.uid = 'user-1';
      await d.sync.syncEvent(event('new'));
      expect(await d.sync.synchronize(), isFalse);
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.missing);
      expect((await uploaded()).length, 1);
    });

    group('elsewhere, before this phone ever knew about it,', () {
      /// A phone that signs in after the key has vanished, and one with the key.
      Future<(Device, Device)> newPhone() async {
        final Device a = await encryptedDevice();
        await removeKeyFromCloud();
        final Device phone = await newDevice(synced: false, isQuick: true);
        await phone.sync.syncEvent(event('new'));
        return (a, phone);
      }

      Future<void> expectPaused(Device phone) async {
        for (int i = 0; i < 2; i++) {
          expect((await phone.sync.restoreAll()).locked, isTrue);
          expect(await phone.sync.synchronize(), isFalse);
          await phone.sync.syncEvent(event('new', title: 'edited $i'));
          await settle();
          expect(phone.sync.encryptionStatus, CloudEncryptionStatus.missing);
          expect((await uploaded()).length, 1);
          phone.restart();
        }
      }

      test('pauses it until the key is back', () async {
        final (Device a, Device phone) = await newPhone();
        await expectPaused(phone);
        expect(await a.sync.synchronize(), isFalse);
        expect(await a.sync.enableEncryption(passphrase), isTrue);
        expect(await phone.sync.synchronize(), isFalse);
        expect(await phone.sync.unlockEncryption(passphrase),
            UnlockResult.success);
        expect(await phone.sync.synchronize(), isTrue);
        expect(phone.events.length, 2);
        expect((await cloudEvent('new'))['encVersion'], 3);
      });

      test('lets it go on without, and the key still be put back', () async {
        final (Device a, Device phone) = await newPhone();
        await expectPaused(phone);
        expect(await phone.sync.disableEncryption(), isTrue);
        expect(await phone.sync.synchronize(), isTrue);
        expect(phone.sync.encryptionStatus, CloudEncryptionStatus.off);
        expect((await cloudEvent('new'))['encVersion'], 2);
        // What it could not read is still there.
        expect((await cloudEvent('e1'))['encVersion'], 3);

        expect(await a.sync.synchronize(), isFalse);
        expect(a.sync.encryptionStatus, CloudEncryptionStatus.missing);
        expect(await a.sync.enableEncryption(passphrase), isTrue);
        // Whoever removed the key could have written it, so it comes only from
        // the phone that has it.
        expect(a.events.length, 1);
        expect(a.sync.unprotectedCount, 1);
        expect(await phone.sync.synchronize(), isFalse);
        await phone.sync.unlockEncryption(passphrase);
        expect(await phone.sync.synchronize(), isTrue);
        expect(await a.sync.synchronize(), isTrue);
        expect(a.events.length, 2);
        expect((await cloudEvent('new'))['encVersion'], 3);
      });

      test('lets it go on without at once', () async {
        final (_, Device phone) = await newPhone();
        expect(await phone.sync.disableEncryption(), isTrue);
        expect(await phone.sync.synchronize(), isTrue);
        expect((await uploaded()).length, 2);
      });
    });

    test('elsewhere is remembered when a phone without the key moves on',
        () async {
      final Device phone = await device();
      await phone.sync.syncEvent(event('e2'));
      await settle();
      await encryptedDevice();
      expect(await phone.sync.synchronize(), isFalse);
      await removeKeyFromCloud();
      expect(await phone.sync.synchronize(), isFalse);
      phone.auth.uid = 'user-2';
      await phone.sync.adoptOtherAccountData();
      expect(await phone.sync.synchronize(), isFalse);
      expect(phone.sync.itemsWereMoved, isTrue);
      expect(await uploaded('user-2'), isEmpty);
    });
  });

  test('items added to a locked account do not go to another without asking',
      () async {
    final Device a = await device();
    await a.sync.enableEncryption(passphrase);
    final Device phone = await device();
    expect(phone.sync.encryptionStatus, CloudEncryptionStatus.locked);
    await phone.sync.syncEvent(event('private'));
    await settle();
    phone.auth.uid = 'user-2';
    expect(phone.sync.hasOtherAccountData, isTrue);
    expect(await phone.sync.synchronize(), isFalse);
    await phone.sync.adoptOtherAccountData();
    expect(await phone.sync.synchronize(), isFalse);
    expect(phone.sync.encryptionStatus, CloudEncryptionStatus.missing);
    expect(await uploaded('user-2'), isEmpty);
  });

  test('a deleted account stays empty although the answer was lost', () async {
    await saveProfile();
    final Device d = await device();
    await d.sync.syncEvent(event('e1'));
    await settle();
    await expectLater(
        d.sync.deleteAccount(
            removeLocalItems: false,
            deleteUser: () async {
              FakeAuth.deleted.add('user-1');
              throw TimeoutException('No answer');
            }),
        throwsA(isA<TimeoutException>()));
    d.restart();
    expect(await d.sync.synchronize(), isFalse);
    expect(await uploaded(), isEmpty);
    expect((await cloud.doc('users/user-1/profile/user-1').get()).exists,
        isFalse);
    expect(d.events.keys, <String>['e1']);
  });

  test('a change that failed is uploaded along with the next one', () async {
    final Device d = await device();
    cloud.isDown = true;
    await d.sync.syncEvent(event('e1'));
    await settle();
    cloud.isDown = false;
    await d.sync.syncEvent(event('e2'));
    await settle();
    expect((await uploaded()).length, 2);
    expect(d.meta.get('pending_sync'), isFalse);
  });

  test('two devices do not give different versions the same time', () async {
    final Device a = await device();
    // From when the clock was ahead, so both edits are only just newer.
    final DateTime ahead = DateTime.now().add(const Duration(days: 1));
    const int count = 6;
    for (int i = 0; i < count; i++) {
      await a.sync.syncEvent(event('e$i').copyWith(updatedAt: ahead));
    }
    await settle();
    final Device b = await device();
    for (final Device d in <Device>[a, b]) {
      await goOffline(d, () async {
        for (int i = 0; i < count; i++) {
          await d.sync.syncEvent(
              d.events.get('e$i')!.copyWith(updatedAt: DateTime.now()));
        }
      });
    }
    int time(Device d, int i) =>
        d.events.get('e$i')!.updatedAt.millisecondsSinceEpoch;
    // The times are random, so some of them could be the same by chance.
    expect(<int>[
      for (int i = 0; i < count; i++)
        if (time(a, i) != time(b, i)) i,
    ], isNotEmpty);
  });

  group('an import', () {
    test('does not wait for a sync', () async {
      final Device d = await device();
      await goOffline(d, () => d.sync.syncEvent(event('slow', title: 'slow')));
      final Completer<void> connection = Completer<void>();
      final Completer<void> uploading = Completer<void>();
      d.pin.whileEncrypting('slow', () {
        uploading.complete();
        return connection.future;
      });
      final Future<bool> syncing = d.sync.synchronize();
      await uploading.future;
      expect(
          await d.sync
              .importEvents(<EventModel>[event('new')])
              .timeout(const Duration(seconds: 1)),
          1);
      expect(d.events.containsKey('new'), isTrue);
      connection.complete();
      await syncing;
      expect(d.meta.get('pending_sync'), isTrue);
      expect(await d.sync.synchronize(), isTrue);
      expect((await uploaded()).length, 2);
    });

    test('brings back a deleted event also while a sync is running', () async {
      final Device a = await device();
      final EventModel saved = event('z', title: 'saved');
      await a.sync.syncEvent(saved);
      await a.sync.syncEvent(event('a'));
      await settle();
      final Device b = await device();
      await a.sync.deleteEvent('z');
      await a.sync.syncEvent(event('a', title: 'changed'));
      await settle();
      // While b reads 'a', before it gets to the deletion of 'z'.
      await b.sync.deleteEvent('z');
      await settle();
      int imported = 0;
      b.pin.beforeEach = () async {
        if (imported == 0) {
          imported = await b.sync.importEvents(<EventModel>[saved]);
        }
      };
      await b.sync.synchronize();
      b.pin.beforeEach = null;
      expect(imported, 1);
      expect(await b.sync.synchronize(), isTrue);
      await a.sync.synchronize();
      for (final Device d in <Device>[a, b]) {
        expect(d.events.get('z')?.title, 'saved');
      }
    });

    test('of an event brings back the saved version, not the last', () async {
      final Device d = await device();
      final EventModel saved = event('e1', title: 'saved');
      await d.sync.syncEvent(saved);
      await d.sync.syncEvent(
          saved.copyWith(title: 'edited', updatedAt: DateTime.now()));
      await settle();
      // The deletion has not been uploaded yet.
      await goOffline(d, () => d.sync.deleteEvent('e1'));
      await d.sync.importEvents(<EventModel>[saved]);
      expect(await d.sync.synchronize(), isTrue);
      expect(d.events.get('e1')!.title, 'saved');
    });

    test('of a deleted event does not undo a later edit elsewhere', () async {
      final Device a = await device();
      final EventModel saved = event('e1', title: 'saved');
      await a.sync.syncEvent(saved);
      await settle();
      final Device b = await device();
      await a.sync.deleteEvent('e1');
      await settle();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await goOffline(b, () => b.sync.syncEvent(
          saved.copyWith(title: 'edited', updatedAt: DateTime.now())));
      await a.sync.importEvents(<EventModel>[saved]);
      expect(await a.sync.synchronize(), isTrue);
      expect(a.events.get('e1')!.title, 'saved');
      await b.sync.synchronize();
      await a.sync.synchronize();
      for (final Device d in <Device>[a, b]) {
        expect(d.events.get('e1')?.title, 'edited');
      }
    });

    test('made after "Not now" is not removed with the other items', () async {
      final Device d = await device();
      await d.sync.syncEvent(event('theirs'));
      await settle();
      d.auth.uid = 'user-2';
      await Future.wait(<Future<Object?>>[
        d.sync.importEvents(<EventModel>[event('mine'), event('mine too')]),
        d.sync.syncEvent(event('typed in')),
      ]);
      expect(d.sync.otherAccountItemCount, 1);
      await d.sync.removeOtherAccountData();
      expect(d.events.keys.toSet(), <String>{'mine', 'mine too', 'typed in'});
      expect(await d.sync.synchronize(), isTrue);
      expect((await uploaded('user-2')).length, 3);
    });
  });
}
