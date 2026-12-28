import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  Future<void> saveFolder(Device d, String id, {String name = 'Family'}) async {
    await d.sync.syncFolder(folder(id, name: name));
    await settle();
  }

  /// Saves an event, or puts the one that is there into another folder.
  Future<void> putInto(Device d, String id, String? folderId) async {
    await d.sync.syncEvent((d.events.get(id) ?? event(id)).copyWith(
        folderId: () => folderId, updatedAt: DateTime.now()));
    await settle();
  }

  Future<void> rename(Device d, String id, String title) async {
    await d.sync.syncEvent(d.events
        .get(id)!
        .copyWith(title: title, updatedAt: DateTime.now()));
    await settle();
  }

  Future<void> syncAll(List<Device> devices, {int rounds = 2}) async {
    for (int round = 0; round < rounds; round++) {
      for (final Device d in devices) {
        expect(await d.sync.synchronize(), isTrue);
      }
    }
  }

  Future<Map<String, dynamic>?> cloudFolder(String id) async =>
      (await cloud.doc('users/user-1/events/folder~$id').get()).data();

  Future<List<String>> cloudIds(String uid) async =>
      (await cloud.collection('users/$uid/events').get())
          .docs
          .map((d) => d.id)
          .toList();

  /// The cloud keeps the time of a change in milliseconds.
  Map<String, dynamic> inCloud(Map<String, dynamic> json) => <String, dynamic>{
        ...json,
        'updatedAt': DateTime.parse(json['updatedAt'] as String)
            .millisecondsSinceEpoch,
      };

  /// That nothing is written any more, however often the devices sync.
  Future<void> expectQuiet(List<Device> devices) async {
    final int before = cloud.writes;
    await syncAll(devices);
    expect(cloud.writes, before);
  }

  group('folders in the cloud', () {
    test('are stored so that older versions skip them', () async {
      final Device a = await newDevice();
      await saveFolder(a, 'f1');
      final Map<String, dynamic> doc = (await cloudFolder('f1'))!;
      expect(doc.keys,
          unorderedEquals(<String>[
            'id', 'updatedAt', 'encrypted', 'encVersion', 'item', //
          ]));
      expect((doc['id'], doc['encrypted']), ('f1', true));
      expect('$doc', isNot(contains('Family')));

      // The marker of a deleted one must not delete an event there either.
      await a.sync.deleteFolder('f1');
      await settle();
      final Map<String, dynamic> marker = (await cloudFolder('f1'))!;
      expect((marker['id'], marker['deleted'], marker['encrypted']),
          ('f1', true, true));
    });

    test('reach other devices, and so do changes and deletions', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await saveFolder(a, 'f1');
      await putInto(a, 'e1', 'f1');
      await b.sync.synchronize();
      expect(inCloud(b.folders.get('f1')!.toJson()),
          inCloud(a.folders.get('f1')!.toJson()));
      expect(b.events.get('e1')!.folderId, 'f1');

      await saveFolder(b, 'f1', name: 'Friends');
      await a.sync.synchronize();
      expect(a.folders.get('f1')!.name, 'Friends');

      await a.sync.deleteFolder('f1');
      await settle();
      await b.sync.synchronize();
      expect(b.folders.isEmpty, isTrue);
      // What was in it stays, with its id.
      expect(b.events.get('e1')!.folderId, 'f1');
      await expectQuiet(<Device>[a, b]);
    });

    test('of a kind that two phones make offline are one', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      for (final Device d in <Device>[a, b]) {
        d.connectivity.online = false;
        await saveFolder(d, FolderKind.health.firstId);
        d.connectivity.online = true;
      }
      await syncAll(<Device>[a, b]);
      expect(await cloudIds('user-1'), <String>['folder~kind-health']);
      expect(inCloud(a.folders.get('kind-health')!.toJson()),
          inCloud(b.folders.get('kind-health')!.toJson()));
    });

    test('of a kind that two phones make keep the names hidden', () async {
      final Device a = await newDevice();
      final Device b = await newDevice(synced: false);
      final String id = FolderKind.health.firstId;
      await a.sync.syncFolder(folder(id).copyWith(hideNames: true));
      await settle();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await saveFolder(b, id, name: 'Later');
      await syncAll(<Device>[b, a]);
      for (final Device d in <Device>[a, b]) {
        expect(d.folders.get(id)!.name, 'Later');
        expect(d.folders.get(id)!.hideNames, isTrue);
      }
      await expectQuiet(<Device>[a, b]);

      // But they can be shown again.
      await b.sync.syncFolder(b.folders
          .get(id)!
          .copyWith(hideNames: false, updatedAt: DateTime.now()));
      await settle();
      await syncAll(<Device>[a, b]);
      expect(a.folders.get(id)!.hideNames, isFalse);
      await expectQuiet(<Device>[a, b]);
    });

    test('are not counted as events, but are a backup', () async {
      final Device a = await newDevice();
      await saveFolder(a, 'f1');
      await saveFolder(a, 'f2');
      await a.sync.deleteFolder('f2');
      await settle();
      final CloudBackupSummary summary = await a.sync.getCloudBackupSummary();
      expect((summary.eventsCount, summary.habitsCount, summary.foldersCount),
          (0, 0, 1));
      expect(summary.hasBackup, isTrue);
    });

    test('do not stop the events if something in them is odd', () async {
      final Device a = await newDevice();
      await saveFolder(a, 'f1');
      await a.sync.syncEvent(event('e1'));
      await settle();
      final Map<String, dynamic> odd = <String, dynamic>{
        ...folder('f2').toJson(),
        'categories': 'Birthday',
        'order': 'first',
      };
      final Map<String, String>? item = await a.pin.encryptStringWithPassphrase(
          jsonEncode(odd), base64Encode(utf8.encode('user-1')),
          salt: 'daymark_cloud_v1');
      await cloud.doc('users/user-1/events/folder~f2').set(<String, dynamic>{
        ...(await cloudFolder('f1'))!,
        'id': 'f2',
        'item': item,
      });
      // No version of the app writes one that is readable.
      await cloud.doc('users/user-1/events/folder~f4').set(<String, dynamic>{
        ...folder('f4').toJson(),
        'updatedAt': Timestamp.now(),
      });
      // This one cannot be decrypted at all.
      await cloud.doc('users/user-1/events/folder~f3').set(<String, dynamic>{
        ...(await cloudFolder('f1'))!,
        'id': 'f3',
        'item': <String, String>{'nonce': '', 'ciphertext': '', 'mac': ''},
      });
      final Device b = await newDevice(synced: false);
      final RestoreResult result = await b.sync.restoreAll();
      expect((result.failed, result.decryptionFailures), (false, 0));
      expect(b.events.length, 1);
      expect(b.folders.keys, unorderedEquals(<String>['f1', 'f2', 'f4']));
      expect(await b.sync.synchronize(), isTrue);
    });

    test('an imported event cannot take the place of a folder', () async {
      final Device a = await newDevice();
      await saveFolder(a, 'f1');
      expect(
          await a.sync.importEvents(<EventModel>[
            event('folder~f1'),
            event('care~x'),
          ]),
          2);
      expect(a.events.keys.every((dynamic id) => '$id'.length == 36), isTrue);
      expect(await a.sync.synchronize(), isTrue);
      expect((await cloudFolder('f1'))!['id'], 'f1');
    });
  });

  group('a first folder of a kind that was deleted', () {
    final String id = FolderKind.health.firstId;
    final DateTime ahead = DateTime.now().add(const Duration(hours: 1));

    /// Made and deleted by a phone whose clock is an hour ahead.
    Future<Device> deleted() async {
      final Device d = await newDevice();
      await d.sync.syncFolder(folder(id).copyWith(updatedAt: ahead));
      await settle();
      await d.sync.deleteFolder(id);
      await settle();
      return d;
    }

    test('can be made again, whatever the clocks say', () async {
      final Device a = await deleted();
      final Device b = await newDevice();
      for (final Device d in <Device>[a, b]) {
        await saveFolder(d, id, name: 'New');
        await syncAll(<Device>[a, b]);
        expect(a.folders.get(id)?.name, 'New');
        expect(b.folders.get(id)?.name, 'New');
        await d.sync.deleteFolder(id);
        await settle();
        await syncAll(<Device>[a, b]);
        expect(a.folders.isEmpty && b.folders.isEmpty, isTrue);
      }
    });

    test('can be made again before the deletion is uploaded', () async {
      final Device a = await newDevice();
      await a.sync.syncFolder(folder(id).copyWith(updatedAt: ahead));
      await settle();
      a.connectivity.online = false;
      await a.sync.deleteFolder(id);
      await saveFolder(a, id, name: 'New');
      a.connectivity.online = true;
      expect(await a.sync.synchronize(), isTrue);
      expect(a.folders.get(id)!.name, 'New');
    });

    /// A phone has such a folder from before the deletion in the account.
    Future<void> check(Device d, Future<void> Function() signIn) async {
      await saveFolder(d, id, name: 'Mine');
      final Device a = await newDevice();
      await saveFolder(a, id);
      await a.sync.deleteFolder(id);
      await settle();
      await signIn();
      await syncAll(<Device>[d, a]);
      expect(d.folders.get(id)?.name, 'Mine');
      expect(a.folders.get(id)?.name, 'Mine');
      // From then on, deletions count.
      await a.sync.deleteFolder(id);
      await settle();
      await d.sync.synchronize();
      expect(d.folders.isEmpty, isTrue);
    }

    test('does not take away the one of a guest who signs in', () async {
      final Device guest = await newDevice(synced: false);
      guest.auth.uid = null;
      await check(guest, () async => guest.auth.uid = 'user-1');
    });

    test('does not take away the one from another account', () async {
      final Device other = await newDevice(synced: false);
      other.auth.uid = 'user-2';
      await other.sync.synchronize();
      await check(other, () async {
        other.auth.uid = 'user-1';
        await other.sync.adoptOtherAccountData();
      });
    });
  });

  group('a folder that was chosen', () {
    test('survives an edit on a device that has not heard of it', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await b.sync.synchronize();
      b.connectivity.online = false;
      await putInto(a, 'e1', 'f1');
      await rename(b, 'e1', 'Renamed');
      b.connectivity.online = true;
      await syncAll(<Device>[b, a]);
      for (final Device d in <Device>[a, b]) {
        expect(d.events.get('e1')!.title, 'Renamed');
        expect(d.events.get('e1')!.folderId, 'f1');
      }
      await expectQuiet(<Device>[a, b]);
    });

    test('is replaced by a later choice, also of none', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await putInto(a, 'e1', 'f1');
      await b.sync.synchronize();
      for (final String? choice in <String?>[
        'f2', EventModel.noFolder, 'f1', null, //
      ]) {
        await putInto(b, 'e1', choice);
        await a.sync.synchronize();
        expect(a.events.get('e1')!.folderId, choice);
      }
    });
  });

  group('a phone that still has 1.4.3', () {
    late Device a;
    late Device b;
    late Device old;

    /// Two phones with folders and an old one, all with the event e1 in f1.
    setUp(() async {
      a = await newDevice();
      b = await newDevice();
      old = await oldDevice();
      await saveFolder(a, 'f1');
      await putInto(a, 'e1', 'f1');
      await syncAll(<Device>[b, old]);
    });

    void expectInFolder({String title = 'Secret party'}) {
      for (final Device d in <Device>[a, b]) {
        expect(d.events.get('e1')!.title, title);
        expect(d.events.get('e1')!.folderId, 'f1');
        expect(d.folders.keys, <String>['f1']);
      }
      expect(old.events.get('e1')!.title, title);
      expect(old.events.keys, <String>['e1']);
    }

    test('neither shows nor changes a folder', () async {
      final Map<String, dynamic> before = (await cloudFolder('f1'))!;
      await rename(old, 'e1', 'Renamed');
      await syncAll(<Device>[old]);
      expect(old.events.keys, <String>['e1']);
      expect(await cloudFolder('f1'), before);

      // Not even if it deletes an event that has the number of the folder.
      await old.sync.syncEvent(event('f1'));
      await settle();
      await old.sync.deleteEvent('f1');
      await settle();
      await syncAll(<Device>[a, b, old]);
      expect(await cloudFolder('f1'), before);
      expect(b.folders.length, 1);
    });

    test('keeps events in their folder when it edits or pins them', () async {
      await rename(old, 'e1', 'Renamed');
      expect((await cloudEvent('e1')).containsKey('fields'), isFalse);
      await syncAll(<Device>[a, b, old]);
      expectInFolder(title: 'Renamed');

      await old.sync.syncEvent(old.events
          .get('e1')!
          .copyWith(isPinned: true, updatedAt: DateTime.now()));
      await settle();
      await syncAll(<Device>[b, a, old]);
      expectInFolder(title: 'Renamed');
      expect(a.events.get('e1')!.isPinned, isTrue);
      await expectQuiet(<Device>[a, old, b]);
    });

    test('that edits while two phones repair at once ends in one version',
        () async {
      await rename(old, 'e1', 'Renamed');
      await Future.wait(<Future<bool>>[
        a.sync.synchronize(),
        b.sync.synchronize(),
      ]);
      await syncAll(<Device>[a, b, old]);
      expectInFolder(title: 'Renamed');
      expect(inCloud(a.events.get('e1')!.toJson()),
          inCloud(b.events.get('e1')!.toJson()));
      await expectQuiet(<Device>[a, b, old]);
    });

    test('keeps "no folder" as well', () async {
      await putInto(a, 'e1', EventModel.noFolder);
      await old.sync.synchronize();
      await rename(old, 'e1', 'Renamed');
      await syncAll(<Device>[a, b]);
      expect(b.events.get('e1')!.folderId, EventModel.noFolder);
    });

    test('does not take events out of folders by changing the encryption',
        () async {
      expect(await old.sync.enableEncryption(passphrase), isTrue);
      // The same version of the event, but without the folder.
      expect((await cloudEvent('e1')).containsKey('fields'), isFalse);
      expect((await cloudFolder('f1'))!['encVersion'], 2);

      // Set up in this very moment, so it knows only that version.
      final Device c = await newDevice();
      for (final Device d in <Device>[a, b, c]) {
        await d.sync.synchronize();
        expect(await d.sync.unlockEncryption(passphrase), UnlockResult.success);
      }
      await c.sync.synchronize();
      expect(c.events.get('e1')!.hasFolderField, isFalse);
      await syncAll(<Device>[a, b, old, c]);
      expectInFolder();
      expect(c.events.get('e1')!.folderId, 'f1');
      expect((await cloudEvent('e1'))['encVersion'], 3);
      expect((await cloudFolder('f1'))!['encVersion'], 3);
      await expectQuiet(<Device>[a, b, old, c]);

      expect(await old.sync.disableEncryption(), isTrue);
      // It leaves the folder as it is, which a new phone cannot read.
      expect((await cloudFolder('f1'))!['encVersion'], 3);
      final Device d = await newDevice(synced: false);
      final RestoreResult restored = await d.sync.restoreAll();
      expect((restored.failed, restored.locked), (false, false));
      expect(d.events.length, 1);
      // Everything is there, so this must not say that the backup is lost.
      expect((await d.sync.restoreAll()).isDecryptionFailure, isFalse);

      await syncAll(<Device>[a, b, old, c, d]);
      expectInFolder();
      expect((await cloudFolder('f1'))!['encVersion'], 2);
      expect(d.folders.length, 1);
      expect(d.events.get('e1')!.folderId, 'f1');
      await expectQuiet(<Device>[a, b, old, c, d]);
    });

    test('that turns encryption off does not keep a folder from new phones',
        () async {
      await a.sync.enableEncryption(passphrase);
      for (final Device d in <Device>[b, old]) {
        await d.sync.synchronize();
        await d.sync.unlockEncryption(passphrase);
        await d.sync.synchronize();
      }
      await saveFolder(a, 'f1', name: 'Friends');
      expect(await old.sync.disableEncryption(), isTrue);
      // [b] has not seen the last version, but still has the key for it.
      await syncAll(<Device>[b]);
      expect(b.folders.get('f1')!.name, 'Friends');
      expect(b.meta.keys.where((dynamic k) => '$k'.startsWith('e2e_old_key')),
          isEmpty);
      final Device c = await newDevice();
      expect(c.folders.get('f1')?.name, 'Friends');
      await expectQuiet(<Device>[b, c, old]);

      await syncAll(<Device>[a, b, c]);
      for (final Device d in <Device>[a, b, c]) {
        expect(d.folders.get('f1')!.name, 'Friends');
      }
      await expectQuiet(<Device>[a, b, c, old]);
    });

    test('that clears the backup and uploads its own takes nothing away',
        () async {
      expect(await old.sync.clearCloudBackup(), isTrue);
      expect(await cloudIds('user-1'), isEmpty);
      expect(await old.sync.synchronize(), isTrue);
      expect(await cloudIds('user-1'), <String>['e1']);
      await syncAll(<Device>[a, b, old]);
      expectInFolder();
      expect(await cloudFolder('f1'), isNotNull);
      await expectQuiet(<Device>[a, b, old]);
    });

    test('also deletes the folders with the account', () async {
      await old.sync.deleteAccount(
        removeLocalItems: false,
        deleteUser: () async {
          FakeAuth.deleted.add('user-1');
          old.auth.uid = null;
        },
      );
      expect(await cloudIds('user-1'), isEmpty);
      expect(await a.sync.synchronize(), isFalse);
      expect(await cloudIds('user-1'), isEmpty);
      expect(a.folders.length, 1);
    });

    /// What the old phone holds, after the app on it has been updated.
    Future<Device> update() async {
      final Device d = await newDevice(synced: false);
      for (final EventModel e in old.events.values) {
        await d.events.put(e.id, e);
      }
      await d.meta.putAll(old.meta.toMap());
      return d;
    }

    test('gets the folders once it is updated', () async {
      final Device updated = await update();
      expect(updated.events.get('e1')!.hasFolderField, isFalse);
      final int writes = cloud.writes;
      await updated.sync.synchronize();
      expect(updated.events.get('e1')!.folderId, 'f1');
      expect(updated.folders.length, 1);
      expect(cloud.writes, writes);
      expect(inCloud(updated.events.get('e1')!.toJson()),
          inCloud(a.events.get('e1')!.toJson()));
    });

    test('does not lose what it has not uploaded before its update', () async {
      old.connectivity.online = false;
      await rename(old, 'e1', 'Renamed');
      final Device updated = await update();
      await syncAll(<Device>[updated, a, b]);
      for (final Device d in <Device>[updated, a, b]) {
        expect(d.events.get('e1')!.title, 'Renamed');
        expect(d.events.get('e1')!.folderId, 'f1');
      }
    });
  });

  test('an upload does not replace a version that has got its folder back',
      () async {
    final Device a = await newDevice();
    await putInto(a, 'e1', 'f1');
    final Device old = await oldDevice();
    await old.sync.clearCloudBackup();
    await old.sync.synchronize();
    final Map<String, dynamic> short = await cloudEvent('e1');
    expect(short.containsKey('fields'), isFalse);

    final Device b = await newDevice();
    expect(await b.sync.enableEncryption(passphrase), isTrue);
    expect(b.events.get('e1')!.hasFolderField, isFalse);
    await a.sync.unlockEncryption(passphrase);
    await a.sync.synchronize();
    final Map<String, dynamic> complete = await cloudEvent('e1');
    expect((complete['encVersion'], complete['fields']), (3, 2));
    // Has to be uploaded again, as it is not encrypted. Meanwhile, another
    // phone brings the folder back.
    await cloud.doc('users/user-1/events/e1').set(short);
    cloud.onTransaction = () {
      cloud.onTransaction = null;
      cloud.doc('users/user-1/events/e1').set(complete);
    };
    await b.sync.synchronize();
    expect(b.events.get('e1')!.folderId, 'f1');
    await b.sync.synchronize();
    expect((await cloudEvent('e1'))['encVersion'], 3);
    expect((await cloudEvent('e1'))['fields'], 2);
  });

  test('an imported event is not mixed up with a folder of the same id',
      () async {
    final Device a = await newDevice();
    await saveFolder(a, 'x');
    await a.sync.deleteFolder('x');
    await settle();
    final EventModel old = event('x').copyWith(updatedAt: DateTime(2020));
    await a.sync.importEvents(<EventModel>[old]);
    await a.sync.synchronize();
    expect(a.events.get('x')!.updatedAt, DateTime(2020));
    expect(a.folders.isEmpty, isTrue);
  });

  group('encryption', () {
    test('covers the folders, in both directions', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await saveFolder(a, 'f1');
      await putInto(a, 'e1', 'f1');
      await a.sync.enableEncryption(passphrase);
      expect((await cloudFolder('f1'))!['encVersion'], 3);
      expect(await b.sync.synchronize(), isFalse);
      expect(b.folders.isEmpty, isTrue);
      await b.sync.unlockEncryption(passphrase);
      await b.sync.synchronize();
      expect(b.folders.length, 1);
      expect(b.events.get('e1')!.folderId, 'f1');

      expect(await b.sync.disableEncryption(), isTrue);
      expect((await cloudFolder('f1'))!['encVersion'], 2);
      expect((await cloudEvent('e1'))['fields'], 2);
      await a.sync.synchronize();
      expect(a.folders.length, 1);
      await expectQuiet(<Device>[a, b]);
    });

    test('notices a vanished key also if there are only folders', () async {
      final Device a = await newDevice();
      await saveFolder(a, 'f1');
      await a.sync.enableEncryption(passphrase);
      await cloud.doc('users/user-1/profile/user-1').set(<String, dynamic>{});
      final Device b = await newDevice();
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.missing);
      await saveFolder(b, 'f2');
      expect(await cloudFolder('f2'), isNull);
    });

    test('ignored folders are encrypted as well', () async {
      final Device a = await newDevice();
      await saveFolder(a, 'f1');
      await putInto(a, 'e1', 'f1');
      await a.sync.startFresh();
      expect(a.folders.isEmpty, isTrue);
      await a.sync.synchronize();
      expect(a.folders.isEmpty, isTrue);
      await a.sync.enableEncryption(passphrase);
      expect((await cloudFolder('f1'))!['encVersion'], 3);
      expect((await cloudEvent('e1'))['fields'], 2);
      await a.sync.stopIgnoringOlderCloudData();
      await a.sync.synchronize();
      expect(a.folders.length, 1);
      expect(a.events.get('e1')!.folderId, 'f1');
    });

    test('a reset uploads the folders of this device', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await saveFolder(a, 'f1');
      await a.sync.enableEncryption(passphrase);
      await b.sync.synchronize();
      await saveFolder(b, 'f2');
      expect(await b.sync.resetEncryption(), isTrue);
      expect(await cloudFolder('f1'), isNull);
      expect((await cloudFolder('f2'))!['encVersion'], 2);
    });
  });

  group('with another account, folders', () {
    Future<Device> switchedDevice() async {
      final Device d = await newDevice();
      await saveFolder(d, 'f1');
      d.auth.uid = 'user-2';
      return d;
    }

    test('are asked about, and removed without deleting them there', () async {
      final Device d = await switchedDevice();
      expect(d.sync.hasOtherAccountData, isTrue);
      expect(await d.sync.synchronize(), isFalse);
      await saveFolder(d, 'mine');
      expect(d.sync.otherAccountItemCount, 1);
      expect(await cloudIds('user-2'), isEmpty);

      await d.sync.removeOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(d.folders.keys, <String>['mine']);
      expect(await cloudIds('user-2'), <String>['folder~mine']);
      expect((await cloudFolder('f1'))!.containsKey('item'), isTrue);
    });

    test('can be added to it', () async {
      final Device d = await switchedDevice();
      await d.sync.adoptOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(await cloudIds('user-2'), <String>['folder~f1']);
    });

    test('that were deleted offline are still deleted in the first', () async {
      final Device d = await newDevice();
      await saveFolder(d, 'f1');
      d.connectivity.online = false;
      await d.sync.deleteFolder('f1');
      await settle();
      d.auth.uid = 'user-2';
      d.connectivity.online = true;
      expect(await d.sync.synchronize(), isTrue);
      expect(await cloudIds('user-2'), isEmpty);
      expect((await cloudFolder('f1'))!['deleted'], isNull);
      d.auth.uid = 'user-1';
      expect(await d.sync.synchronize(), isTrue);
      expect((await cloudFolder('f1'))!['deleted'], isTrue);
    });

    test('are gone after the account was deleted with its items', () async {
      final Device d = await newDevice();
      await saveFolder(d, 'f1');
      await saveFolder(d, 'f2');
      await d.sync.deleteFolder('f2');
      await settle();
      await d.sync.deleteAccount(
        removeLocalItems: true,
        deleteUser: () async => d.auth.uid = null,
      );
      expect(await cloudIds('user-1'), isEmpty);
      expect(d.folders.isEmpty, isTrue);
      expect(d.meta.get('deleted_folders'), isNull);
    });
  });

  test('a cleared backup gets the folders again with the next change',
      () async {
    final Device a = await newDevice();
    await saveFolder(a, 'f1');
    expect(await a.sync.clearCloudBackup(), isTrue);
    expect(await cloudIds('user-1'), isEmpty);
    await a.sync.syncEvent(event('e1'));
    await settle();
    expect(await cloudIds('user-1'),
        unorderedEquals(<String>['folder~f1', 'e1']));
  });

  test('a deletion that is newer than an edit wins, and the other way round',
      () async {
    final Device a = await newDevice();
    final Device b = await newDevice();
    await saveFolder(a, 'f1');
    await saveFolder(a, 'f2');
    await b.sync.synchronize();
    a.connectivity.online = false;
    b.connectivity.online = false;
    await saveFolder(a, 'f1', name: 'Edited');
    await a.sync.deleteFolder('f2');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.sync.deleteFolder('f1');
    await saveFolder(b, 'f2', name: 'Edited');
    a.connectivity.online = true;
    b.connectivity.online = true;
    await syncAll(<Device>[a, b]);
    for (final Device d in <Device>[a, b]) {
      expect(d.folders.keys, <String>['f2']);
      expect(d.folders.get('f2')!.name, 'Edited');
    }
  });

  test('what is not a folder is ignored', () async {
    final Device a = await newDevice();
    await saveFolder(a, 'f1');
    final Map<String, dynamic> doc = (await cloudFolder('f1'))!;
    final Timestamp later =
        Timestamp.fromDate(DateTime.now().add(const Duration(minutes: 1)));
    // Moved to another place, and a marker that is about something else.
    await cloud.doc('users/user-1/events/folder~f2').set(
        <String, dynamic>{...doc, 'id': 'f2', 'updatedAt': later});
    await cloud.doc('users/user-1/events/f1').set(<String, dynamic>{
      'id': 'f1', 'deleted': true, 'updatedAt': later, //
    });
    expect(await a.sync.synchronize(), isTrue);
    expect(a.folders.keys, <String>['f1']);
  });
}
