import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/providers/folders_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  CareNotifier careOf(Device d, {DateTime Function() now = DateTime.now}) {
    final CareNotifier notifier = CareNotifier(
        box: d.care, syncService: d.sync, uuid: const Uuid(), now: now);
    addTearDown(notifier.dispose);
    return notifier;
  }

  Future<void> save(Device d, String id, {String title = 'Pills'}) async {
    await d.sync.syncCare(careTask(id, title: title));
    await settle();
  }

  Future<void> syncAll(List<Device> devices, {int rounds = 2}) async {
    for (int round = 0; round < rounds; round++) {
      for (final Device d in devices) {
        expect(await d.sync.synchronize(), isTrue);
      }
    }
  }

  Future<Map<String, dynamic>?> cloudCare(String id) async =>
      (await cloud.doc('users/user-1/events/care~$id').get()).data();

  Future<List<String>> cloudIds(String uid) async =>
      (await cloud.collection('users/$uid/events').get())
          .docs
          .map((d) => d.id)
          .toList();

  /// That nothing is written any more, however often the devices sync.
  Future<void> expectQuiet(List<Device> devices) async {
    await syncAll(devices);
    final int before = cloud.writes;
    await syncAll(devices);
    expect(cloud.writes, before);
  }

  /// The cloud keeps the time of a change in milliseconds.
  Map<String, dynamic> inCloud(CareTask task) => <String, dynamic>{
        ...task.toJson(),
        'updatedAt': task.updatedAt.millisecondsSinceEpoch,
        'editedAt': task.editedAt.millisecondsSinceEpoch,
      };

  test('care tasks are stored so that older versions skip them', () async {
    final Device a = await newDevice();
    await save(a, 't1');
    final Map<String, dynamic> doc = (await cloudCare('t1'))!;
    expect(doc.keys,
        unorderedEquals(<String>[
          'id', 'updatedAt', 'encrypted', 'encVersion', 'item', //
        ]));
    expect((doc['id'], doc['encrypted']), ('t1', true));
    expect('$doc', isNot(contains('Pills')));

    await a.sync.deleteCare('t1');
    await settle();
    final Map<String, dynamic> marker = (await cloudCare('t1'))!;
    expect((marker['id'], marker['deleted'], marker['encrypted']),
        ('t1', true, true));
  });

  test('care tasks reach other devices, and so do ticks and deletions',
      () async {
    final Device a = await newDevice();
    final Device b = await newDevice();
    await save(a, 't1');
    await b.sync.synchronize();
    expect(inCloud(b.care.get('t1')!), inCloud(a.care.get('t1')!));
    final String? slot = await careOf(b).done('t1');
    await settle();
    await a.sync.synchronize();
    expect(a.care.get('t1')!.handled.keys, <String?>[slot]);
    final CloudBackupSummary summary = await a.sync.getCloudBackupSummary();
    expect((summary.eventsCount, summary.foldersCount, summary.careCount),
        (0, 0, 1));
    expect(summary.hasBackup, isTrue);
    await expectQuiet(<Device>[a, b]);

    await careOf(a).deleteTask('t1');
    await settle();
    await b.sync.synchronize();
    expect(b.care.isEmpty, isTrue);
    expect((await b.sync.getCloudBackupSummary()).hasBackup, isFalse);
  });

  group('a tick from a notification', () {
    late Device a;
    late Device b;
    late DateTime pressed;

    setUp(() async {
      a = await newDevice();
      b = await newDevice();
      await save(a, 't1');
      await b.sync.synchronize();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      pressed = DateTime.now();
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });

    /// As when the app is opened, which can be days later.
    Future<void> saveTick() async {
      await careOf(b).done('t1',
          slot: '20260503',
          at: pressed,
          entryId: '${pressed.millisecondsSinceEpoch}-abcd');
      await settle();
      await syncAll(<Device>[b, a]);
    }

    test('from before a deletion does not bring the task back', () async {
      await careOf(a).deleteTask('t1');
      await settle();
      await saveTick();
      expect(a.care.isEmpty, isTrue);
      expect(b.care.isEmpty, isTrue);
    });

    test('from before an edit counts, and keeps the edit', () async {
      await careOf(a).editTask('t1', title: 'New');
      await settle();
      await saveTick();
      for (final Device d in <Device>[a, b]) {
        expect(d.care.get('t1')!.title, 'New');
        expect(d.care.get('t1')!.handled.keys, <String>['20260503']);
      }
      await expectQuiet(<Device>[a, b]);
    });
  });

  group('two phones without a connection', () {
    late Device a;
    late Device b;

    setUp(() async {
      a = await newDevice();
      b = await newDevice();
      await save(a, 't1');
      await syncAll(<Device>[a, b]);
      a.connectivity.online = false;
      b.connectivity.online = false;
    });

    Future<void> meet() async {
      await settle();
      a.connectivity.online = true;
      b.connectivity.online = true;
      await syncAll(<Device>[b, a]);
      expect(inCloud(a.care.get('t1')!), inCloud(b.care.get('t1')!));
      await expectQuiet(<Device>[a, b]);
    }

    test('that tick the same time show both ticks', () async {
      await careOf(a).done('t1', slot: '20260503');
      await careOf(b).done('t1', slot: '20260503');
      await careOf(b).done('t1', slot: '20260504');
      await meet();
      expect(a.care.get('t1')!.ticksOf('20260503').length, 2);
      expect(a.care.get('t1')!.handled.length, 2);
    });

    test('that do and undo go by the later one', () async {
      await careOf(a).done('t1', slot: '20260503');
      a.connectivity.online = true;
      await syncAll(<Device>[a]);
      b.connectivity.online = true;
      await syncAll(<Device>[b]);
      a.connectivity.online = false;
      b.connectivity.online = false;
      await careOf(b).undo('t1', slot: '20260503');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await careOf(a).skip('t1', slot: '20260503');
      await meet();
      expect(b.care.get('t1')!.handled['20260503']!.action, CareAction.skipped);
    });

    test('keep a new title and a later tick', () async {
      await careOf(a).editTask('t1', title: 'New', every: 2);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await careOf(b).done('t1', slot: '20260503');
      await meet();
      expect(b.care.get('t1')!.title, 'New');
      expect(b.care.get('t1')!.every, 2);
      expect(a.care.get('t1')!.handled.length, 1);
    });

    test('get the ticks of both, whatever their clocks say', () async {
      // The second phone is an hour behind.
      await careOf(a).done('t1', slot: '20260503');
      await careOf(b,
              now: () => DateTime.now().subtract(const Duration(hours: 1)))
          .done('t1', slot: '20260504');
      await meet();
      expect(a.care.get('t1')!.handled.length, 2);
    });
  });

  test('a phone with 1.4.3 neither shows nor changes a care task', () async {
    final Device a = await newDevice();
    final Device old = await oldDevice();
    await save(a, 't1');
    final Map<String, dynamic> before = (await cloudCare('t1'))!;
    await old.sync.syncEvent(event('t1'));
    await settle();
    await old.sync.deleteEvent('t1');
    await settle();
    await old.sync.synchronize();
    expect(old.events.isEmpty, isTrue);
    expect(await cloudCare('t1'), before);

    // It leaves the task as it is, which a new phone cannot read. That must not
    // look as if the backup was lost.
    await a.sync.enableEncryption(passphrase);
    await old.sync.synchronize();
    await old.sync.unlockEncryption(passphrase);
    expect(await old.sync.disableEncryption(), isTrue);
    expect((await cloudCare('t1'))!['encVersion'], 3);
    final Device c = await newDevice(synced: false);
    expect((await c.sync.restoreAll()).isDecryptionFailure, isFalse);
    await syncAll(<Device>[a, c, old]);
    expect(c.care.length, 1);
    await expectQuiet(<Device>[a, c, old]);

    // It also deletes them with the account.
    await old.sync.deleteAccount(
      removeLocalItems: false,
      deleteUser: () async => old.auth.uid = null,
    );
    expect(await cloudIds('user-1'), isEmpty);
  });

  test('encryption covers the care tasks, in both directions', () async {
    final Device a = await newDevice();
    final Device b = await newDevice();
    await save(a, 't1');
    await a.sync.enableEncryption(passphrase);
    expect((await cloudCare('t1'))!['encVersion'], 3);
    await b.sync.synchronize();
    expect(b.care.isEmpty, isTrue);
    await b.sync.unlockEncryption(passphrase);
    await b.sync.synchronize();
    expect(b.care.length, 1);
    expect(await b.sync.disableEncryption(), isTrue);
    expect((await cloudCare('t1'))!['encVersion'], 2);
    await expectQuiet(<Device>[a, b]);
  });

  test('one that is odd does not stop the events', () async {
    final Device a = await newDevice();
    await save(a, 't1');
    await a.sync.syncEvent(event('e1'));
    await settle();
    final Map<String, String>? item = await a.pin.encryptStringWithPassphrase(
        jsonEncode(<String, dynamic>{
          ...careTask('t2').toJson(), 'unit': 'moons', 'log': 'x', 'times': 1, //
        }),
        base64Encode(utf8.encode('user-1')),
        salt: 'daymark_cloud_v1');
    await cloud.doc('users/user-1/events/care~t2').set(<String, dynamic>{
      ...(await cloudCare('t1'))!, 'id': 't2', 'item': item, //
    });
    final Device b = await newDevice(synced: false);
    expect(await b.sync.synchronize(), isTrue);
    expect(b.events.length, 1);
    expect(b.care.get('t2')!.toJson(), containsPair('unit', 'moons'));
    expect(await careOf(b).done('t2'), isNull);
    await careOf(b).editTask('t2', title: 'New');
    expect(b.care.get('t2')!.title, 'Pills');
  });

  group('with another account, care tasks', () {
    Future<Device> switchedDevice() async {
      final Device d = await newDevice();
      await save(d, 't1');
      d.auth.uid = 'user-2';
      return d;
    }

    test('are asked about, and removed without deleting them there', () async {
      final Device d = await switchedDevice();
      expect(d.sync.hasOtherAccountData, isTrue);
      expect(await d.sync.synchronize(), isFalse);
      await save(d, 'mine');
      expect(d.sync.otherAccountItemCount, 1);
      await d.sync.removeOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(d.care.keys, <String>['mine']);
      expect(await cloudIds('user-2'), <String>['care~mine']);
      expect((await cloudCare('t1'))!.containsKey('item'), isTrue);
    });

    test('can be added to it', () async {
      final Device d = await switchedDevice();
      await d.sync.adoptOtherAccountData();
      expect(await d.sync.synchronize(), isTrue);
      expect(await cloudIds('user-2'), <String>['care~t1']);
    });

    test('that were deleted offline are still deleted in the first', () async {
      final Device d = await newDevice();
      await save(d, 't1');
      d.connectivity.online = false;
      await d.sync.deleteCare('t1');
      await settle();
      d.auth.uid = 'user-2';
      d.connectivity.online = true;
      expect(await d.sync.synchronize(), isTrue);
      expect((await cloudCare('t1'))!['deleted'], isNull);
      d.auth.uid = 'user-1';
      expect(await d.sync.synchronize(), isTrue);
      expect((await cloudCare('t1'))!['deleted'], isTrue);
    });

    test('are gone after the account was deleted with its items', () async {
      final Device d = await newDevice();
      await save(d, 't1');
      await save(d, 't2');
      await d.sync.deleteCare('t2');
      await settle();
      await d.sync.deleteAccount(
        removeLocalItems: true,
        deleteUser: () async => d.auth.uid = null,
      );
      expect(await cloudIds('user-1'), isEmpty);
      expect(d.care.isEmpty, isTrue);
      expect(d.meta.get('deleted_care'), isNull);
    });
  });

  group('an import', () {
    test('adds the ticks of the file and keeps a newer title', () async {
      final Device a = await newDevice();
      await save(a, 't1');
      await careOf(a).done('t1', slot: '20260503');
      final CareTask file = a.care.get('t1')!;
      await careOf(a).undo('t1', slot: '20260503');
      await careOf(a).editTask('t1', title: 'New');
      expect(await a.sync.importCare(<CareTask>[file]), 0);
      expect(a.care.get('t1')!.title, 'New');

      final CareTask other = file
          .copyWith(log: <String, String>{})
          .withEntry(CareAction.done, '20260504',
              now: DateTime.now().subtract(const Duration(minutes: 1)));
      expect(await a.sync.importCare(<CareTask>[other]), 1);
      expect(a.care.get('t1')!.title, 'New');
      expect(a.care.get('t1')!.handled.keys, <String>['20260504']);
    });

    test('of a file that was edited keeps that despite a later tick',
        () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await save(a, 't1');
      await b.sync.synchronize();
      expect(
          await a.sync.importCare(
              <CareTask>[a.care.get('t1')!.copyWith(title: 'From the file')]),
          1);
      await a.sync.synchronize();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      b.connectivity.online = false;
      await careOf(b).done('t1', slot: '20260503');
      await settle();
      b.connectivity.online = true;
      await syncAll(<Device>[b, a]);
      for (final Device d in <Device>[a, b]) {
        expect(d.care.get('t1')!.title, 'From the file');
        expect(d.care.get('t1')!.handled.length, 1);
      }
      await expectQuiet(<Device>[a, b]);
    });

    test('brings back what was deleted', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await save(a, 't1');
      final CareTask file = a.care.get('t1')!;
      await a.sync.deleteCare('t1');
      await settle();
      await careOf(a).importTasks(<CareTask>[file]);
      await syncAll(<Device>[a, b]);
      expect(a.care.length, 1);
      expect(b.care.length, 1);
    });
  });

  group('a folder that is deleted', () {
    late Device d;
    late FoldersNotifier folders;

    setUp(() async {
      d = await newDevice();
      folders = FoldersNotifier(
        box: d.folders,
        eventsBox: d.events,
        careBox: d.care,
        syncService: d.sync,
        uuid: const Uuid(),
      );
      addTearDown(folders.dispose);
      await d.sync.syncFolder(folder('f1'));
      await d.sync
          .syncEvent(event('e1').copyWith(folderId: () => 'f1'));
      for (final String id in <String>['t1', 't2']) {
        await d.sync.syncCare(careTask(id, folderId: 'f1'));
      }
      await d.sync.syncCare(careTask('t3', folderId: 'f2'));
    });

    test('leaves its tasks, with its id', () async {
      await folders.deleteFolder('f1');
      expect(d.care.length, 3);
      expect(d.care.get('t1')!.folderId, 'f1');
    });

    test('takes only what was shown and is still in it', () async {
      expect(
          await folders.deleteFolderWithContents('f1',
              events: <String>['e1'], tasks: <String>['t1', 't1', 't3', 'x']),
          (events: 1, tasks: 1));
      expect(d.care.keys, <String>['t2', 't3']);
      expect(d.events.isEmpty, isTrue);
      expect(d.folders.isEmpty, isTrue);
    });
  });

  test('what is not a care task is ignored', () async {
    final Device a = await newDevice();
    await save(a, 't1');
    await cloud.doc('users/user-1/events/care~t2').set(<String, dynamic>{
      ...(await cloudCare('t1'))!,
      'id': 't2',
      'updatedAt': Timestamp.now(),
    });
    await a.sync.importEvents(<EventModel>[event('care~t1')]);
    expect(await a.sync.synchronize(), isTrue);
    expect(a.care.keys, <String>['t1']);
    expect((await cloudCare('t1'))!['id'], 't1');
  });
}
