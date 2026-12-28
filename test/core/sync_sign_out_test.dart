import 'package:event_counter/core/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  Future<bool> signOut(Device device, {required bool remove}) =>
      device.sync.signOut(
        removeLocalItems: remove,
        signOut: () async => device.auth.uid = null,
      );

  Future<Device> encryptedDevice() async {
    final Device a = await newDevice();
    expect(await a.sync.enableEncryption(passphrase), isTrue);
    await a.sync.syncEvent(event('e1'));
    await a.sync.syncCare(careTask('m1'));
    await settle();
    expect(a.sync.mayHaveUnsyncedItems, isFalse);
    return a;
  }

  test('removing leaves nothing here, and all of it in the cloud', () async {
    final Device a = await encryptedDevice();
    expect(await signOut(a, remove: true), isFalse);
    expect(a.sync.localItemCount, 0);
    expect(a.meta.get('e2e_key_user-1'), isNull);

    // Signing in again brings it back, but only with the passphrase.
    a.auth.uid = 'user-1';
    expect(await a.sync.synchronize(), isFalse);
    expect(a.sync.encryptionStatus, CloudEncryptionStatus.locked);
    expect(a.sync.localItemCount, 0);
    expect(await a.sync.unlockEncryption(passphrase), UnlockResult.success);
    expect(await a.sync.synchronize(), isTrue);
    expect(a.events.get('e1')?.title, 'Secret party');
    expect(a.care.get('m1')?.title, 'Pills');
  });

  test('without encryption, the items come back by signing in', () async {
    final Device a = await newDevice();
    await a.sync.syncEvent(event('e1'));
    await settle();
    expect(await signOut(a, remove: true), isFalse);
    expect(a.sync.localItemCount, 0);
    a.auth.uid = 'user-1';
    expect(await a.sync.synchronize(), isTrue);
    expect(a.events.get('e1')?.title, 'Secret party');
  });

  test('a sync while signing out does not bring the items back', () async {
    final Device a = await encryptedDevice();
    await a.sync.signOut(
      removeLocalItems: true,
      signOut: () async {
        expect(await a.sync.synchronize(), isFalse);
        a.auth.uid = null;
      },
    );
    expect(a.sync.localItemCount, 0);
  });

  test('sync goes on if signing out fails', () async {
    final Device a = await encryptedDevice();
    await expectLater(
        a.sync.signOut(
            removeLocalItems: false,
            signOut: () => Future<void>.error(StateError('failed'))),
        throwsStateError);
    expect(await a.sync.unlockEncryption(passphrase), UnlockResult.success);
    expect(await a.sync.synchronize(), isTrue);
  });

  test('keeping the items removes only the key', () async {
    final Device a = await encryptedDevice();
    expect(await signOut(a, remove: false), isFalse);
    expect(a.meta.get('e2e_key_user-1'), isNull);
    expect(a.events.get('e1')?.title, 'Secret party');

    // Changed while signed out: nothing may be uploaded in a readable form.
    await a.sync.syncEvent(event('e2'));
    a.auth.uid = 'user-1';
    expect(await a.sync.synchronize(), isFalse);
    expect((await cloud.doc('users/user-1/events/e2').get()).exists, isFalse);
    expect(await a.sync.unlockEncryption(passphrase), UnlockResult.success);
    expect(await a.sync.synchronize(), isTrue);
    expect((await cloudEvent('e2'))['encVersion'], 3);
  });

  test('the key stays while something could be lost with it', () async {
    final Device offline = await encryptedDevice();
    offline.connectivity.online = false;
    await offline.sync.syncEvent(event('e2'));
    await settle();
    expect(offline.sync.mayHaveUnsyncedItems, isTrue);
    expect(await signOut(offline, remove: false), isTrue);
    expect(offline.meta.get('e2e_key_user-1'), isNotNull);
  });

  test('the key stays if the cloud has lost its copy', () async {
    final Device a = await encryptedDevice();
    await cloud
        .doc('users/user-1/profile/user-1')
        .set(<String, dynamic>{'email': 'a@example.com'});
    expect(await signOut(a, remove: false), isTrue);
    expect(a.meta.get('e2e_key_user-1'), isNotNull);
  });
}
