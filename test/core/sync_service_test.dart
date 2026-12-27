import 'dart:convert';
import 'dart:io';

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
