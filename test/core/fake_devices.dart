import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid);

  @override
  final String uid;

  @override
  String? get displayName => 'Alexandria Papadopoulou';

  @override
  String? get email => 'alexandria.papadopoulou@example.com';

  @override
  String? get photoURL => null;
}

class FakeAuth extends AuthService {
  /// Null while signed out.
  String? uid = 'user-1';

  @override
  User? get currentUser => uid == null ? null : _FakeUser(uid!);
}

class FakeConnectivity extends Fake implements Connectivity {
  bool online = true;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      <ConnectivityResult>[
        online ? ConnectivityResult.wifi : ConnectivityResult.none,
      ];
}

/// One installation of the app, with its own local storage.
class Device {
  Device(this.auth, this.connectivity, this.events, this.habits, this.meta,
      this.sync);

  final FakeAuth auth;
  final FakeConnectivity connectivity;
  final Box<EventModel> events;
  final Box<HabitModel> habits;
  final Box<dynamic> meta;
  final SyncService sync;
}

const String passphrase = 'correct horse battery';

/// The cloud shared by all devices of a test.
late FakeFirebaseFirestore cloud;

int _boxCount = 0;

/// Starts with an empty cloud.
void useCloud() => cloud = FakeFirebaseFirestore();

/// Call at the start of main().
void useFakeDevices() {
  setUpAll(() {
    Hive.registerAdapter(EventModelAdapter());
    Hive.registerAdapter(HabitModelAdapter());
  });

  tearDownAll(Hive.close);

  setUp(useCloud);
}

/// In memory: files cannot be written inside a widget test.
Future<Box<T>> _openBox<T>(String name) =>
    Hive.openBox<T>(name, bytes: Uint8List(0));

/// A device that is signed in as 'user-1' and has synced once, or one that has
/// just been installed if [synced] is false.
Future<Device> newDevice({bool synced = true}) async {
  final int n = _boxCount++;
  final FakeAuth auth = FakeAuth();
  final FakeConnectivity connectivity = FakeConnectivity();
  final Box<EventModel> events = await _openBox<EventModel>('events$n');
  final Box<HabitModel> habits = await _openBox<HabitModel>('habits$n');
  final Box<dynamic> meta = await _openBox<dynamic>('meta$n');
  final Device device = Device(auth, connectivity, events, habits, meta,
      serviceFor(auth, connectivity, events, habits, meta));
  if (synced) await device.sync.synchronize();
  return device;
}

SyncService serviceFor(
  FakeAuth auth,
  FakeConnectivity connectivity,
  Box<EventModel> events,
  Box<HabitModel> habits,
  Box<dynamic> meta,
) =>
    SyncService(
      authService: auth,
      pinSecurityService: PinSecurityService(settingsBox: null),
      firestore: cloud,
      eventsBox: events,
      habitsBox: habits,
      syncMetaBox: meta,
      connectivity: connectivity,
    );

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

HabitModel habit(String id, {List<DateTime> checkIns = const <DateTime>[]}) {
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
  ).withCheckIns(checkIns);
}

Future<Map<String, dynamic>> cloudEvent(String id) async =>
    (await cloud.doc('users/user-1/events/$id').get()).data()!;

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));
