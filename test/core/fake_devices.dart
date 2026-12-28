import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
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

  /// The accounts that were deleted, also for devices still signed in.
  static final Set<String> deleted = <String>{};

  @override
  User? get currentUser => uid == null ? null : _FakeUser(uid!);

  @override
  Future<void> checkAccountExists() async {
    if (deleted.contains(uid)) throw StateError('user-not-found');
  }
}

class FakeConnectivity extends Fake implements Connectivity {
  bool online = true;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      <ConnectivityResult>[
        online ? ConnectivityResult.wifi : ConnectivityResult.none,
      ];
}

/// The fake of the package writes at once and never notices a conflict. This one
/// does what the server does: if something that a transaction has read was
/// changed before it finishes, nothing is written and it runs again.
class FakeCloud extends FakeFirebaseFirestore {
  int reads = 0;
  int writes = 0;

  /// Makes transactions fail. Plain writes still arrive, as Firestore keeps
  /// those and sends them once there is a connection again.
  bool isDown = false;

  /// Runs before each transaction.
  void Function()? onTransaction;

  @override
  Future<T> runTransaction<T>(TransactionHandler<T> transactionHandler,
      {Duration timeout = const Duration(seconds: 30),
      int maxAttempts = 5}) async {
    onTransaction?.call();
    if (isDown) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      final _FakeTransaction transaction = _FakeTransaction();
      final T result = await transactionHandler(transaction);
      reads += transaction.seen.length;
      if (await transaction.commit()) {
        writes += transaction.writes.length;
        return result;
      }
    }
    throw FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
  }
}

class _FakeTransaction extends Fake implements Transaction {
  final Map<DocumentReference<Object?>, String> seen =
      <DocumentReference<Object?>, String>{};
  final Map<DocumentReference<Object?>, Object?> writes =
      <DocumentReference<Object?>, Object?>{};

  final Map<DocumentReference<Object?>, SetOptions?> _options =
      <DocumentReference<Object?>, SetOptions?>{};

  static String _state(DocumentSnapshot<Object?> doc) => '${doc.data()}';

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
      DocumentReference<T> documentReference) async {
    if (writes.isNotEmpty) throw StateError('Reads must come before writes.');
    final DocumentSnapshot<T> doc = await documentReference.get();
    seen[documentReference] = _state(doc);
    return doc;
  }

  @override
  Transaction set<T>(DocumentReference<T> documentReference, T data,
      [SetOptions? options]) {
    writes[documentReference] = data;
    _options[documentReference] = options;
    return this;
  }

  @override
  Transaction delete(DocumentReference<Object?> documentReference) {
    writes[documentReference] = null;
    return this;
  }

  static Completer<void>? _committing;

  /// One at a time, as nothing may change between checking and writing.
  Future<bool> commit() async {
    while (_committing != null) {
      await _committing!.future;
    }
    final Completer<void> current = _committing = Completer<void>();
    try {
      return await _commit();
    } finally {
      _committing = null;
      current.complete();
    }
  }

  Future<bool> _commit() async {
    final List<DocumentSnapshot<Object?>> now =
        await Future.wait(seen.keys.map((d) => d.get()));
    if (now.any((doc) => _state(doc) != seen[doc.reference])) return false;
    await Future.wait(<Future<void>>[
      for (final MapEntry<DocumentReference<Object?>, Object?> w
          in writes.entries)
        w.value == null ? w.key.delete() : w.key.set(w.value, _options[w.key]),
    ]);
    return true;
  }
}

/// The real encryption. With [isQuick], keys are derived in no time, which
/// otherwise takes most of a test.
class TestPin extends PinSecurityService {
  TestPin({required super.settingsBox, this.isQuick = false});

  final bool isQuick;

  /// Runs once, while an item containing [text] is being encrypted: something
  /// that happens in the middle of an upload.
  void whileEncrypting(String text, Future<void> Function() action) {
    _text = text;
    _action = action;
  }

  String? _text;
  Future<void> Function()? _action;

  /// Runs before each item is encrypted or decrypted, to take time or to fail.
  Future<void> Function()? beforeEach;

  List<int> _quickKey(String passphrase) => List<int>.generate(
      32, (int i) => passphrase.codeUnitAt(i % passphrase.length));

  @override
  Future<Map<String, String>> encryptWithKey(
      String clearText, List<int> key) async {
    final Future<void> Function()? action = _action;
    if (action != null && clearText.contains(_text!)) {
      _action = null;
      await action();
    }
    await beforeEach?.call();
    return super.encryptWithKey(clearText, key);
  }

  @override
  Future<String?> decryptWithKey(
      Map<String, dynamic> payload, List<int> key) async {
    await beforeEach?.call();
    return super.decryptWithKey(payload, key);
  }

  @override
  Future<Map<String, String>?> encryptStringWithPassphrase(
          String clearText, String passphrase, {required String salt}) =>
      isQuick
          ? encryptWithKey(clearText, _quickKey(passphrase))
          : super.encryptStringWithPassphrase(clearText, passphrase, salt: salt);

  @override
  Future<String?> decryptStringWithPassphrase(
          Map<String, dynamic> payload, String passphrase,
          {required String salt}) =>
      isQuick
          ? decryptWithKey(payload, _quickKey(passphrase))
          : super.decryptStringWithPassphrase(payload, passphrase, salt: salt);

  @override
  Future<Map<String, dynamic>> wrapKey(
          List<int> dataKey, String passphrase) async =>
      isQuick
          ? <String, dynamic>{
              'wrappedKey': await super
                  .encryptWithKey(base64Encode(dataKey), _quickKey(passphrase)),
            }
          : await super.wrapKey(dataKey, passphrase);

  @override
  Future<List<int>?> unwrapKey(
      Map<String, dynamic> wrapped, String passphrase) async {
    if (!isQuick) return super.unwrapKey(wrapped, passphrase);
    final String? clear = await decryptWithKey(
        (wrapped['wrappedKey'] as Map<dynamic, dynamic>).cast<String, dynamic>(),
        _quickKey(passphrase));
    return clear == null ? null : base64Decode(clear);
  }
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
  SyncService sync;

  /// Like closing the app and opening it again.
  void restart() =>
      sync = serviceFor(auth, connectivity, events, habits, meta);

  /// The encryption that [sync] uses.
  TestPin get pin => _pins[meta.name]!;

  Box<dynamic> get settings => Hive.box<dynamic>('${meta.name}_settings');
}

const String passphrase = 'correct horse battery';

/// The cloud shared by all devices of a test.
late FakeCloud cloud;

int _boxCount = 0;

final List<SyncService> _services = <SyncService>[];

/// By the name of the device's box.
final Map<String, TestPin> _pins = <String, TestPin>{};

/// Starts with an empty cloud.
void useCloud() {
  cloud = FakeCloud();
  FakeAuth.deleted.clear();
  _services.clear();
}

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
Future<Device> newDevice({bool synced = true, bool isQuick = false}) async {
  final int n = _boxCount++;
  final FakeAuth auth = FakeAuth();
  final FakeConnectivity connectivity = FakeConnectivity();
  final Box<EventModel> events = await _openBox<EventModel>('events$n');
  final Box<HabitModel> habits = await _openBox<HabitModel>('habits$n');
  final Box<dynamic> meta = await _openBox<dynamic>('meta$n');
  await _openBox<dynamic>('meta${n}_settings');
  final Device device = Device(auth, connectivity, events, habits, meta,
      serviceFor(auth, connectivity, events, habits, meta, isQuick: isQuick));
  if (synced) await device.sync.synchronize();
  return device;
}

SyncService serviceFor(
  FakeAuth auth,
  FakeConnectivity connectivity,
  Box<EventModel> events,
  Box<HabitModel> habits,
  Box<dynamic> meta, {
  bool? isQuick,
}) {
  final String settings = '${meta.name}_settings';
  final TestPin pin = _pins[meta.name] = TestPin(
    settingsBox:
        Hive.isBoxOpen(settings) ? Hive.box<dynamic>(settings) : null,
    isQuick: isQuick ?? _pins[meta.name]?.isQuick ?? false,
  );
  final SyncService service = SyncService(
    authService: auth,
    pinSecurityService: pin,
    firestore: cloud,
    eventsBox: events,
    habitsBox: habits,
    syncMetaBox: meta,
    connectivity: connectivity,
  );
  _services.add(service);
  return service;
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

/// Waits for the uploads that go on in the background.
Future<void> settle() async {
  final Stopwatch watch = Stopwatch()..start();
  do {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  } while (_services.any((SyncService s) => s.isUploadingItems) &&
      watch.elapsed < const Duration(seconds: 20));
}
