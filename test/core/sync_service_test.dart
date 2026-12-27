import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:daymark/core/auth_service.dart';
import 'package:daymark/core/pin_security_service.dart';
import 'package:daymark/core/sync_service.dart';
import 'package:daymark/features/events/models/event_model.dart';
import 'package:daymark/features/habits/models/habit_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'user-1';
}

class _FakeAuth extends AuthService {
  bool signedIn = true;

  @override
  User? get currentUser => signedIn ? _FakeUser() : null;
}

/// One installation of the app, with its own local storage.
class _Device {
  _Device(this.auth, this.events, this.habits, this.sync);

  final _FakeAuth auth;
  final Box<EventModel> events;
  final Box<HabitModel> habits;
  final SyncService sync;
}

const String _passphrase = 'correct horse battery';

void main() {
  late Directory dir;
  late FakeFirebaseFirestore cloud;
  int boxCount = 0;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('daymark_sync_test');
    Hive.init(dir.path);
    Hive.registerAdapter(EventModelAdapter());
    Hive.registerAdapter(HabitModelAdapter());
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() => cloud = FakeFirebaseFirestore());

  Future<_Device> newDevice() async {
    final int n = boxCount++;
    final _FakeAuth auth = _FakeAuth();
    final Box<EventModel> events = await Hive.openBox<EventModel>('events$n');
    final Box<HabitModel> habits = await Hive.openBox<HabitModel>('habits$n');
    return _Device(
      auth,
      events,
      habits,
      SyncService(
        authService: auth,
        pinSecurityService: PinSecurityService(settingsBox: null),
        firestore: cloud,
        eventsBox: events,
        habitsBox: habits,
        syncMetaBox: await Hive.openBox<dynamic>('meta$n'),
        connectivity: Connectivity(),
      ),
    );
  }

  EventModel event(String id, {String title = 'Secret party'}) {
    final DateTime now = DateTime.now();
    return EventModel(
      id: id,
      title: title,
      date: now,
      category: 'Other',
      color: 0xFF2196F3,
      emoji: '🎉',
      notes: '',
      mode: EventMode.countdown,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      createdAt: now,
      updatedAt: now,
    );
  }

  HabitModel habit(String id) {
    final DateTime now = DateTime.now();
    return HabitModel(
      id: id,
      title: 'Read',
      color: 0xFF2196F3,
      emoji: '📚',
      checkIns: const <DateTime>[],
      currentStreak: 0,
      longestStreak: 0,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<Map<String, dynamic>> cloudEvent(String id) async =>
      (await cloud.doc('users/user-1/events/$id').get()).data()!;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  group('deletions', () {
    test('reach other devices instead of being uploaded again', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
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
      final _Device a = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();

      a.auth.signedIn = false;
      await a.sync.deleteEvent('e1');
      a.auth.signedIn = true;
      expect(await a.sync.synchronize(), isTrue);

      expect(a.events.isEmpty, isTrue);
      expect((await cloudEvent('e1'))['deleted'], isTrue);
    });

    test('lose to a later edit on another device', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await b.sync.synchronize();

      a.auth.signedIn = false;
      await a.sync.deleteEvent('e1');
      await settle();
      await b.sync.syncEvent(event('e1', title: 'Edited later'));
      await settle();
      a.auth.signedIn = true;
      await a.sync.synchronize();

      expect(a.events.get('e1')?.title, 'Edited later');
      expect((await cloudEvent('e1'))['deleted'], isNot(true));
    });
  });

  test('compares cloud items by their document time', () async {
    final _Device a = await newDevice();
    final _Device b = await newDevice();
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
    final _Device a = await newDevice();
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
    final _Device a = await newDevice();
    expect(
        await a.sync.importEvents(<EventModel>[event(''), event('')]), 2);
    expect(await a.sync.importHabits(<HabitModel>[habit('')]), 1);
    expect(a.events.length, 2);
    expect(a.events.containsKey(''), isFalse);
    expect(await a.sync.synchronize(), isTrue);
  });

  group('start fresh', () {
    test('keeps old cloud data away until it is asked for', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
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
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await b.sync.synchronize();
      b.auth.signedIn = false;
      await b.sync.deleteEvent('e1');
      await settle();
      await a.sync.syncEvent(event('e1', title: 'Edited later'));
      await settle();

      b.auth.signedIn = true;
      await b.sync.startFresh();
      expect(await b.sync.synchronize(), isTrue);
      expect((await cloudEvent('e1'))['deleted'], isNot(true));
      await a.sync.synchronize();
      expect(a.events.get('e1')?.title, 'Edited later');
    });

    test('importing an old backup keeps newer cloud versions', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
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
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('old'));
      await settle();
      await b.sync.startFresh();
      await b.sync.enableEncryption(_passphrase);

      final Future<bool> disabling = b.sync.disableEncryption();
      final Future<bool> syncing = b.sync.synchronize();
      final Future<RestoreResult> restoring = b.sync.restoreAll(force: true);
      expect(await disabling, isTrue);
      expect(await syncing, isTrue);
      expect((await restoring).failed, isFalse);
      expect((await cloudEvent('old'))['encVersion'], 2);
    });

    test('encryption changes also cover ignored cloud data', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('old'));
      await a.sync.syncHabit(habit('old'));
      await settle();
      await b.sync.startFresh();

      expect(await b.sync.enableEncryption(_passphrase), isTrue);
      expect((await cloudEvent('old'))['encVersion'], 3);
      expect(
          (await cloud.doc('users/user-1/habits/old').get())
              .data()!['encVersion'],
          3);

      expect(await b.sync.disableEncryption(), isTrue);
      expect((await cloudEvent('old'))['encVersion'], 2);
      expect(b.events.isEmpty, isTrue);
      final _Device c = await newDevice();
      await c.sync.synchronize();
      expect(c.events.get('old')?.title, 'Secret party');
      expect(c.habits.length, 1);
    });
  });

  group('end-to-end encryption', () {
    test('locks new devices until they have the passphrase', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      expect((await cloudEvent('e1'))['encVersion'], 2);

      expect(await a.sync.enableEncryption(_passphrase), isTrue);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect((await cloudEvent('e1'))['encVersion'], 3);

      // Nothing that opens the data may be stored in the cloud.
      final String key =
          (Hive.box<dynamic>('meta${boxCount - 2}').get('e2e_key_user-1')
              as Map)['key'] as String;
      final Map<String, dynamic> profile =
          (await cloud.doc('users/user-1/profile/user-1').get()).data()!;
      expect(jsonEncode(profile), isNot(contains(key)));
      expect(jsonEncode(profile), isNot(contains(_passphrase)));

      expect(await b.sync.synchronize(), isFalse);
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.locked);
      await b.sync.syncEvent(event('e2'));
      await settle();
      expect((await cloud.doc('users/user-1/events/e2').get()).exists, isFalse);

      expect(await b.sync.unlockEncryption('wrong passphrase'),
          UnlockResult.wrongPassphrase);
      expect(await b.sync.unlockEncryption(_passphrase), UnlockResult.success);
      expect(await b.sync.synchronize(), isTrue);
      expect(b.events.get('e1')?.title, 'Secret party');
      expect((await cloudEvent('e2'))['encVersion'], 3);
    });

    test('items encrypted with an earlier key are uploaded again', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.enableEncryption(_passphrase);
      await b.sync.unlockEncryption(_passphrase);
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
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(_passphrase);
      expect(await a.sync.changeEncryptionPassphrase('another passphrase'),
          isTrue);

      expect(await b.sync.unlockEncryption(_passphrase),
          UnlockResult.wrongPassphrase);
      expect(await b.sync.unlockEncryption('another passphrase'),
          UnlockResult.success);
      await b.sync.synchronize();
      expect(b.events.length, 1);
    });

    test('can be turned off without losing data on any device', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(_passphrase);
      await b.sync.unlockEncryption(_passphrase);

      expect(await a.sync.disableEncryption(), isTrue);
      expect(a.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect((await cloudEvent('e1'))['encVersion'], 2);

      expect(await b.sync.synchronize(), isTrue);
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect(b.events.length, 1);
    });

    test('forgotten passphrase: reset keeps only local data', () async {
      final _Device a = await newDevice();
      final _Device b = await newDevice();
      await a.sync.syncEvent(event('e1'));
      await settle();
      await a.sync.enableEncryption(_passphrase);
      await b.sync.synchronize();
      await b.sync.syncEvent(event('local'));

      expect(await b.sync.resetEncryption(), isTrue);
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.off);
      expect((await cloud.doc('users/user-1/events/e1').get()).exists, isFalse);
      expect((await cloudEvent('local'))['encVersion'], 2);
    });
  });
}
