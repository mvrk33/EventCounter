import 'dart:convert';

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
