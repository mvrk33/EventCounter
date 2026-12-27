import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

void main() {
  useFakeDevices();

  group('deletions', () {
    test('reach other devices instead of being uploaded again', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await a.sync.syncHabit(habit('h1'));
      await settle();
      expect(await b.sync.synchronize(), isTrue);
      expect(b.events.keys, <String>['e1']);
      expect(b.habits.keys, <String>['h1']);

      await a.sync.deleteEvent('e1');
      await a.sync.deleteHabit('h1');
      await settle();
      expect(await b.sync.synchronize(), isTrue);
      expect(await a.sync.synchronize(), isTrue);

      expect(b.events.isEmpty && b.habits.isEmpty, isTrue);
      expect(a.events.isEmpty && a.habits.isEmpty, isTrue);
      expect((await a.sync.getCloudBackupSummary()).hasBackup, isFalse);
      expect((await cloudEvent('e1')).containsKey('payload'), isFalse);
    });

    test('made while signed out are kept at the next sync', () async {
      final Device a = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();

      a.auth.uid = null;
      await a.sync.deleteEvent('e1');
      a.auth.uid = 'user-1';
      expect(await a.sync.synchronize(), isTrue);

      expect(a.events.isEmpty, isTrue);
      expect((await cloudEvent('e1'))['deleted'], isTrue);
    });

    test('lose to a later edit on another device', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await b.sync.synchronize();

      a.auth.uid = null;
      await a.sync.deleteEvent('e1');
      await settle();
      await b.sync.syncEvent(event('e1', title: 'Edited later'));
      await settle();
      a.auth.uid = 'user-1';
      await a.sync.synchronize();

      expect(a.events.get('e1')?.title, 'Edited later');
      expect((await cloudEvent('e1'))['deleted'], isNot(true));
    });
  });

  test('compares cloud items by their document time', () async {
    final Device a = await newDevice();
    final Device b = await newDevice();
    await a.sync.syncEvent(event('e1'));
    await settle();
    // As if written by a phone whose clock shows an earlier local time.
    final DateTime later = DateTime.now().add(const Duration(hours: 1));
    await cloud
        .doc('users/user-1/events/e1')
        .update(<String, dynamic>{'updatedAt': Timestamp.fromDate(later)});
    await b.sync.synchronize();
    expect(b.events.get('e1')?.updatedAt.millisecondsSinceEpoch,
        later.millisecondsSinceEpoch);
  });

  test('unchanged items are not uploaded again', () async {
    final Device a = await newDevice();
    await a.sync.syncEvent(event('e1'));
    await a.sync.syncEvent(event('e2'));
    await settle();
    // Each upload is encrypted anew, so an equal payload means no upload.
    final String before = jsonEncode((await cloudEvent('e1'))['payload']);
    await a.events.put('e2', event('e2', title: 'Changed'));
    final String changed = jsonEncode((await cloudEvent('e2'))['payload']);

    expect(await a.sync.synchronize(), isTrue);
    expect(jsonEncode((await cloudEvent('e1'))['payload']), before);
    expect(jsonEncode((await cloudEvent('e2'))['payload']), isNot(changed));
  });

  test('imported items without an id get their own', () async {
    final Device a = await newDevice();
    expect(
        await a.sync.importEvents(<EventModel>[event(''), event('')]), 2);
    expect(await a.sync.importHabits(<HabitModel>[habit('')]), 1);
    expect(a.events.length, 2);
    expect(a.events.containsKey(''), isFalse);
    expect(await a.sync.synchronize(), isTrue);
  });

  group('start fresh', () {
    test('keeps old cloud data away until it is asked for', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('old'));
      await a.sync.syncHabit(habit('old'));
      await settle();
      await b.sync.synchronize();

      await b.sync.startFresh();
      await b.sync.syncEvent(event('new'));
      await settle();
      expect(await b.sync.synchronize(), isTrue);
      expect(b.events.keys, <String>['new']);
      expect(b.habits.isEmpty, isTrue);

      // Other devices keep everything, and later changes still arrive.
      expect(await a.sync.synchronize(), isTrue);
      expect(a.events.keys, containsAll(<String>['old', 'new']));
      await a.sync.syncEvent(event('later'));
      await settle();
      await b.sync.synchronize();
      expect(b.events.keys, containsAll(<String>['new', 'later']));
      expect(b.events.containsKey('old'), isFalse);

      expect(b.sync.ignoresOlderCloudData, isTrue);
      await b.sync.stopIgnoringOlderCloudData();
      expect(await b.sync.synchronize(), isTrue);
      expect(b.events.containsKey('old'), isTrue);
      expect(b.habits.containsKey('old'), isTrue);
    });

    test('does not turn a pending deletion into one of a newer edit', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await b.sync.synchronize();
      b.auth.uid = null;
      await b.sync.deleteEvent('e1');
      await settle();
      await a.sync.syncEvent(event('e1', title: 'Edited later'));
      await settle();

      b.auth.uid = 'user-1';
      await b.sync.startFresh();
      expect(await b.sync.synchronize(), isTrue);
      expect((await cloudEvent('e1'))['deleted'], isNot(true));
      await a.sync.synchronize();
      expect(a.events.get('e1')?.title, 'Edited later');
    });

    test('importing an old backup keeps newer cloud versions', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      final EventModel old = event('e1', title: 'Old');
      await settle();
      await a.sync.syncEvent(event('e1', title: 'New'));
      await settle();
      await b.sync.startFresh();

      expect(await b.sync.importEvents(<EventModel>[old, event('e2')]), 2);
      expect(b.events.get('e1')?.title, 'New');
      await b.sync.synchronize();
      await a.sync.synchronize();
      expect(a.events.get('e1')?.title, 'New');
      expect(a.events.containsKey('e2'), isTrue);
    });

    test('syncing while encryption is turned off loses nothing', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('old'));
      await settle();
      await b.sync.startFresh();
      await b.sync.enableEncryption(passphrase);

      final Future<bool> disabling = b.sync.disableEncryption();
      final Future<bool> syncing = b.sync.synchronize();
      final Future<RestoreResult> restoring = b.sync.restoreAll();
      expect(await disabling, isTrue);
      expect(await syncing, isTrue);
      expect((await restoring).failed, isFalse);
      expect((await cloudEvent('old'))['encVersion'], 2);
    });

    test('encryption changes also cover ignored cloud data', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('old'));
      await a.sync.syncHabit(habit('old'));
      await settle();
      await b.sync.startFresh();

      expect(await b.sync.enableEncryption(passphrase), isTrue);
      expect((await cloudEvent('old'))['encVersion'], 3);
      expect(
          (await cloud.doc('users/user-1/habits/old').get())
              .data()!['encVersion'],
          3);

      expect(await b.sync.disableEncryption(), isTrue);
      expect((await cloudEvent('old'))['encVersion'], 2);
      expect(b.events.isEmpty, isTrue);
      final Device c = await newDevice();
      await c.sync.synchronize();
      expect(c.events.get('old')?.title, 'Secret party');
      expect(c.habits.length, 1);
    });
  });
}
