import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  group('end-to-end encryption', () {
    test('locks new devices until they have the passphrase', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      expect((await cloudEvent('e1'))['encVersion'], 2);

      expect(await a.sync.enableEncryption(passphrase), isTrue);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect((await cloudEvent('e1'))['encVersion'], 3);

      // Nothing that opens the data may be stored in the cloud.
      final String key =
          (a.meta.get('e2e_key_user-1')
              as Map)['key'] as String;
      final Map<String, dynamic> profile =
          (await cloud.doc('users/user-1/profile/user-1').get()).data()!;
      expect(jsonEncode(profile), isNot(contains(key)));
      expect(jsonEncode(profile), isNot(contains(passphrase)));

      expect(await b.sync.synchronize(), isFalse);
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.locked);
      await b.sync.syncEvent(event('e2'));
      await settle();
      expect((await cloud.doc('users/user-1/events/e2').get()).exists, isFalse);

      expect(await b.sync.unlockEncryption('wrong passphrase'),
          UnlockResult.wrongPassphrase);
      expect(await b.sync.unlockEncryption(passphrase), UnlockResult.success);
      expect(await b.sync.synchronize(), isTrue);
      expect(b.events.get('e1')?.title, 'Secret party');
      expect((await cloudEvent('e2'))['encVersion'], 3);
    });

    test('items encrypted with an earlier key are uploaded again', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.enableEncryption(passphrase);
      await b.sync.unlockEncryption(passphrase);
      await b.sync.disableEncryption();
      await b.sync.enableEncryption('another passphrase');

      // Does not know about the new key yet.
      await a.sync.syncEvent(event('e1'));
      await settle();
      expect(await a.sync.synchronize(), isFalse);
      await a.sync.unlockEncryption('another passphrase');
      expect(await a.sync.synchronize(), isTrue);

      await b.sync.synchronize();
      expect(b.events.get('e1')?.title, 'Secret party');
    });

    test('passphrase can be changed', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(passphrase);
      expect(await a.sync.changeEncryptionPassphrase('another passphrase'),
          isTrue);

      expect(await b.sync.unlockEncryption(passphrase),
          UnlockResult.wrongPassphrase);
      expect(await b.sync.unlockEncryption('another passphrase'),
          UnlockResult.success);
      await b.sync.synchronize();
      expect(b.events.length, 1);
    });

    test('can be turned off without losing data on any device', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(passphrase);
      await b.sync.unlockEncryption(passphrase);

      expect(await a.sync.disableEncryption(), isTrue);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect((await cloudEvent('e1'))['encVersion'], 2);

      expect(await b.sync.synchronize(), isTrue);
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect(b.events.length, 1);
    });

    /// What a mistake or an attack could do to the account's settings.
    Future<void> removeKeyFromCloud([Map<String, dynamic>? off]) =>
        cloud.doc('users/user-1/profile/user-1').set(<String, dynamic>{
          'encryption': FieldValue.delete(),
          if (off != null) 'encryptionOff': off,
        }, SetOptions(merge: true));

    Future<Device> encryptedDevice() async {
      final Device a = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(passphrase);
      return a;
    }

    test('nothing becomes readable when the key vanishes', () async {
      final Device a = await encryptedDevice();
      final Object? keyId = (a.meta.get('e2e_key_user-1') as Map)['keyId'];
      for (final Map<String, dynamic>? forged in <Map<String, dynamic>?>[
        null,
        <String, dynamic>{'keyId': keyId, 'proof': null},
        <String, dynamic>{
          'keyId': keyId,
          'proof': <String, String>{'nonce': '', 'mac': '', 'ciphertext': ''},
        },
      ]) {
        await removeKeyFromCloud(forged);
        await a.sync.syncEvent(event('new'));
        await settle();
        expect(await a.sync.synchronize(), isFalse);
        expect(a.sync.encryptionStatus, CloudEncryptionStatus.missing);
        expect((await cloudEvent('e1'))['encVersion'], 3);
        expect(
            (await cloud.doc('users/user-1/events/new').get()).exists, isFalse);
      }

      // Turning it on again needs no new key, so nothing has to be uploaded
      // again and the other devices stay unlocked.
      expect(await a.sync.enableEncryption('another passphrase'), isTrue);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect((a.meta.get('e2e_key_user-1') as Map)['keyId'], keyId);
      expect((await cloudEvent('new'))['encVersion'], 3);
      final Device b = await newDevice();
      expect(await b.sync.unlockEncryption('another passphrase'),
          UnlockResult.success);
      expect(await b.sync.synchronize(), isTrue);
      expect(b.events.length, 2);
    });

    test('a vanished key can be accepted without losing data', () async {
      final Device a = await encryptedDevice();
      final Device b = await newDevice();
      await b.sync.unlockEncryption(passphrase);
      final Device locked = await newDevice();
      expect(locked.sync.encryptionStatus, CloudEncryptionStatus.locked);
      await removeKeyFromCloud();
      expect(await a.sync.synchronize(), isFalse);
      expect(await locked.sync.synchronize(), isFalse);
      expect(locked.sync.encryptionStatus, CloudEncryptionStatus.missing);
      expect(locked.sync.canPutKeyBack, isFalse);

      expect(await a.sync.disableEncryption(), isTrue);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect((await cloudEvent('e1'))['encVersion'], 2);
      for (final Device other in <Device>[b, locked]) {
        expect(await other.sync.synchronize(), isTrue);
        expect(other.sync.encryptionStatus, CloudEncryptionStatus.off);
        expect(other.events.get('e1')?.title, 'Secret party');
      }
    });

    test('a phone without the key stays paused until the user decides',
        () async {
      await encryptedDevice();
      final Device locked = await newDevice();
      await locked.sync.syncEvent(event('local'));
      await removeKeyFromCloud();
      for (int i = 0; i < 2; i++) {
        expect(await locked.sync.synchronize(), isFalse);
        expect(locked.sync.encryptionStatus, CloudEncryptionStatus.missing);
        expect((await cloud.doc('users/user-1/events/local').get()).exists,
            isFalse);
      }
      expect(await locked.sync.disableEncryption(), isTrue);
      expect((await cloudEvent('local'))['encVersion'], 2);
      final Map<String, dynamic> profile =
          (await cloud.doc('users/user-1/profile/user-1').get()).data()!;
      expect(profile['encryptionOff'], isNotNull);
    });

    for (final bool knows in <bool>[false, true]) {
      test(
          'the last passphrase counts if two phones turn it on again'
          '${knows ? ', also after a sync' : ''}', () async {
        final Device a = await encryptedDevice();
        final Device b = await newDevice();
        await b.sync.unlockEncryption(passphrase);
        await removeKeyFromCloud();
        await a.sync.synchronize();
        await b.sync.synchronize();
        expect(b.sync.encryptionStatus, CloudEncryptionStatus.missing);

        expect(await a.sync.enableEncryption('passphrase of a'), isTrue);
        if (knows) await b.sync.synchronize();
        expect(await b.sync.enableEncryption('passphrase of b'), isTrue);

        expect(await a.sync.synchronize(), isTrue);
        final Device c = await newDevice();
        expect(await c.sync.unlockEncryption('passphrase of a'),
            UnlockResult.wrongPassphrase);
        expect(await c.sync.unlockEncryption('passphrase of b'),
            UnlockResult.success);
      });
    }

    test('trying again after a lost answer stores the new passphrase',
        () async {
      final Device a = await encryptedDevice();
      // The key arrived in the cloud, but the app was told that it did not.
      await a.meta.put('e2e_key_user-1', <String, dynamic>{
        ...(a.meta.get('e2e_key_user-1') as Map).cast<String, dynamic>(),
        'pending': true,
      });
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect(await a.sync.enableEncryption('another passphrase'), isTrue);
      final Device b = await newDevice();
      expect(await b.sync.unlockEncryption('another passphrase'),
          UnlockResult.success);
    });

    test('a passphrase that could not be stored is not taken for valid',
        () async {
      final Device a = await newDevice();
      await a.sync.enableEncryption(passphrase);
      a.pin.beforeEach = () async => throw StateError('failure');
      await expectLater(
          a.sync.enableEncryption('another passphrase'), throwsStateError);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.on);
    });

    test('items added from an encrypted account can be encrypted at once',
        () async {
      final Device d = await encryptedDevice();
      d.auth.uid = 'user-2';
      await d.sync.adoptOtherAccountData();
      // The next sync finds out that this has to be decided.
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect(await d.sync.enableEncryption('another passphrase'), isTrue);
      expect(d.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect(
          (await cloud.doc('users/user-2/events/e1').get())['encVersion'], 3);
    });

    test('closing the app while deleting the account keeps it encrypted',
        () async {
      final Device a = await encryptedDevice();
      a.sync
          .deleteAccount(
              removeLocalItems: false,
              deleteUser: () => Completer<void>().future)
          .ignore();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final SyncService reopened =
          serviceFor(a.auth, a.connectivity, a.events, a.habits, a.meta);
      expect(await reopened.synchronize(), isFalse);
      expect(reopened.encryptionStatus, CloudEncryptionStatus.missing);
      expect((await cloud.collection('users/user-1/events').get()).docs,
          isEmpty);
    });

    test('a device that has not heard of it uploads nothing readable',
        () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.enableEncryption(passphrase);
      await b.sync.syncEvent(event('late'));
      await settle();
      expect(
          (await cloud.doc('users/user-1/events/late').get()).exists, isFalse);
      expect(b.meta.get('pending_sync'), isTrue);
      expect(await b.sync.synchronize(), isFalse);
      await b.sync.unlockEncryption(passphrase);
      expect(await b.sync.synchronize(), isTrue);
      expect((await cloudEvent('late'))['encVersion'], 3);
    });

    test('contents moved to another item are ignored', () async {
      final Device a = await encryptedDevice();
      await a.sync.syncEvent(event('e2', title: 'Other'));
      await settle();
      final Map<String, dynamic> moved = await cloudEvent('e1');
      await cloud.doc('users/user-1/events/e2').set(<String, dynamic>{
        ...moved,
        'id': 'e2',
        'updatedAt': Timestamp.fromDate(
            DateTime.now().add(const Duration(minutes: 1))),
      });
      expect(await a.sync.synchronize(), isTrue);
      expect(a.events.get('e1')?.title, 'Secret party');
      expect(a.events.get('e2')?.title, 'Other');
    });

    test('settings that would keep the phone busy are refused', () async {
      await encryptedDevice();
      final profile = cloud.doc('users/user-1/profile/user-1');
      final Map<dynamic, dynamic> settings =
          (await profile.get()).data()!['encryption'] as Map<dynamic, dynamic>;
      await profile.set(<String, dynamic>{
        'encryption': <String, dynamic>{...settings, 'iterations': 1 << 40},
      });
      final Device b = await newDevice();
      expect(await b.sync.unlockEncryption(passphrase),
          UnlockResult.unavailable);
    });

    test('forgotten passphrase: reset keeps only local data', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(passphrase);
      await b.sync.synchronize();
      await b.sync.syncEvent(event('local'));

      expect(await b.sync.resetEncryption(), isTrue);
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect((await cloud.doc('users/user-1/events/e1').get()).exists, isFalse);
      expect((await cloudEvent('local'))['encVersion'], 2);
    });
  });
}
