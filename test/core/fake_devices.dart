import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../legacy/v143/event_model.dart' as v143;
import '../legacy/v143/habit_model.dart' as v143;
import '../legacy/v143/sync_service.dart' as v143;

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

  /// Whether the answer to the next transaction gets lost after it has worked.
  bool Function()? losesAnswer;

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
        if (losesAnswer?.call() ?? false) {
          throw FirebaseException(
              plugin: 'cloud_firestore', code: 'deadline-exceeded');
        }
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
    // What the server refuses.
    final List<int> sizes = <int>[
      for (final Object? data in writes.values)
        data == null ? 0 : utf8.encode('$data').length,
    ];
    if (sizes.any((int size) => size > 1024 * 1024) ||
        sizes.fold(0, (int a, int b) => a + b) > 10 * 1024 * 1024) {
      throw FirebaseException(
          plugin: 'cloud_firestore', code: 'invalid-argument');
    }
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

  /// False on a device that still has 1.4.3.
  bool get knowsFolders => _foldersBoxOf(meta) != null;
  Box<Folder> get folders => _foldersBoxOf(meta)!;
  Box<CareTask> get care => _careBoxOf(meta)!;

  /// Like closing the app and opening it again.
  void restart() =>
      sync = serviceFor(auth, connectivity, events, habits, meta);

  /// The encryption that [sync] uses.
  TestPin get pin => _pins[meta.name]!;

  Box<dynamic> get settings => Hive.box<dynamic>('${meta.name}_settings');
}

/// An installation that was never updated and still runs the code of 1.4.3.
/// Shows what it holds as the present types, so tests use it like any other.
class _OldDevice extends Device {
  _OldDevice(FakeAuth auth, FakeConnectivity connectivity, this._oldEvents,
      this._oldHabits, Box<dynamic> meta, {required bool isQuick})
      : super(
          auth,
          connectivity,
          _OldBox<EventModel, v143.EventModel>(_oldEvents,
              (v143.EventModel e) => EventModel.fromJson(e.toJson())),
          _OldBox<HabitModel, v143.HabitModel>(_oldHabits,
              (v143.HabitModel h) => HabitModel.fromJson(h.toJson())),
          meta,
          _oldServiceFor(auth, connectivity, _oldEvents, _oldHabits, meta,
              isQuick: isQuick),
        );

  final Box<v143.EventModel> _oldEvents;
  final Box<v143.HabitModel> _oldHabits;

  @override
  void restart() => sync = _oldServiceFor(
      auth, connectivity, _oldEvents, _oldHabits, meta,
      isQuick: pin.isQuick);
}

/// A box of an old device, to look into. Only its sync service changes it.
class _OldBox<T extends Object, Old extends Object> extends Fake
    implements Box<T> {
  _OldBox(this._box, this._convert);

  final Box<Old> _box;
  final T Function(Old) _convert;

  /// The same object as long as nothing has changed, as in a real box.
  final Expando<T> _converted = Expando<T>();

  T _show(Old item) => _converted[item] ??= _convert(item);

  @override
  Iterable<dynamic> get keys => _box.keys;

  @override
  Iterable<T> get values => _box.values.map(_show);

  @override
  bool get isEmpty => _box.isEmpty;

  @override
  bool containsKey(dynamic key) => _box.containsKey(key);

  @override
  T? get(dynamic key, {T? defaultValue}) {
    final Old? item = _box.get(key);
    return item == null ? defaultValue : _show(item);
  }

  @override
  Stream<BoxEvent> watch({dynamic key}) => _box.watch(key: key);
}

/// The sync service of 1.4.3. An item that is given to it loses what that
/// version does not know, as on a real phone.
class _OldSync extends Fake implements SyncService {
  _OldSync(this._sync);

  final v143.SyncService _sync;

  static v143.EventModel _oldEvent(EventModel e) =>
      v143.EventModel.fromJson(e.toJson());

  @override
  bool get isUploadingItems => _sync.isUploadingItems;

  @override
  CloudEncryptionStatus get encryptionStatus =>
      CloudEncryptionStatus.values.byName(_sync.encryptionStatus.name);

  @override
  Future<void> syncEvent(EventModel event) => _sync.syncEvent(_oldEvent(event));

  @override
  Future<void> syncHabit(HabitModel habit) =>
      _sync.syncHabit(v143.HabitModel.fromJson(habit.toJson()));

  @override
  Future<void> deleteEvent(String id) => _sync.deleteEvent(id);

  @override
  Future<void> deleteHabit(String id) => _sync.deleteHabit(id);

  @override
  Future<int> importEvents(List<EventModel> events) =>
      _sync.importEvents(events.map(_oldEvent).toList());

  @override
  Future<bool> synchronize() => _sync.synchronize();

  @override
  Future<void> refreshIfStale() => _sync.refreshIfStale();

  @override
  Future<bool> enableEncryption(String passphrase) =>
      _sync.enableEncryption(passphrase);

  @override
  Future<bool> disableEncryption() => _sync.disableEncryption();

  @override
  Future<UnlockResult> unlockEncryption(String passphrase) async =>
      UnlockResult.values
          .byName((await _sync.unlockEncryption(passphrase)).name);

  @override
  Future<bool> clearCloudBackup() => _sync.clearCloudBackup();

  @override
  Future<void> startFresh() => _sync.startFresh();

  @override
  Future<void> deleteAccount({
    required bool removeLocalItems,
    required Future<void> Function() deleteUser,
  }) =>
      _sync.deleteAccount(
          removeLocalItems: removeLocalItems, deleteUser: deleteUser);

  @override
  Future<void> stopIgnoringOlderCloudData() =>
      _sync.stopIgnoringOlderCloudData();

  @override
  Future<void> markRestoreScreenCompleted() =>
      _sync.markRestoreScreenCompleted();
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
    Hive.registerAdapter(FolderAdapter());
    Hive.registerAdapter(CareTaskAdapter());
  });

  tearDownAll(Hive.close);

  setUp(useCloud);
}

/// In memory: files cannot be written inside a widget test.
Future<Box<T>> _openBox<T>(String name) =>
    Hive.openBox<T>(name, bytes: Uint8List(0));

Box<Folder>? _foldersBoxOf(Box<dynamic> meta) {
  final String name = '${meta.name}_folders';
  return Hive.isBoxOpen(name) ? Hive.box<Folder>(name) : null;
}

Box<CareTask>? _careBoxOf(Box<dynamic> meta) {
  final String name = '${meta.name}_care';
  return Hive.isBoxOpen(name) ? Hive.box<CareTask>(name) : null;
}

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
  await _openBox<Folder>('meta${n}_folders');
  await _openBox<CareTask>('meta${n}_care');
  final Device device = Device(auth, connectivity, events, habits, meta,
      serviceFor(auth, connectivity, events, habits, meta, isQuick: isQuick));
  if (synced) await device.sync.synchronize();
  return device;
}

/// Like [newDevice], but one that still has version 1.4.3.
Future<Device> oldDevice({bool synced = true, bool isQuick = false}) async {
  final int n = _boxCount++;
  final Box<v143.EventModel> events =
      await _openBox<v143.EventModel>('events$n');
  final Box<v143.HabitModel> habits =
      await _openBox<v143.HabitModel>('habits$n');
  final Box<dynamic> meta = await _openBox<dynamic>('meta$n');
  await _openBox<dynamic>('meta${n}_settings');
  final Device device = _OldDevice(
      FakeAuth(), FakeConnectivity(), events, habits, meta,
      isQuick: isQuick);
  if (synced) await device.sync.synchronize();
  return device;
}

SyncService _oldServiceFor(
  FakeAuth auth,
  FakeConnectivity connectivity,
  Box<v143.EventModel> events,
  Box<v143.HabitModel> habits,
  Box<dynamic> meta, {
  required bool isQuick,
}) {
  final SyncService service = _OldSync(v143.SyncService(
    authService: auth,
    pinSecurityService: _newPin(meta, isQuick: isQuick),
    firestore: cloud,
    eventsBox: events,
    habitsBox: habits,
    syncMetaBox: meta,
    connectivity: connectivity,
  ));
  _services.add(service);
  return service;
}

TestPin _newPin(Box<dynamic> meta, {bool? isQuick}) {
  final String settings = '${meta.name}_settings';
  return _pins[meta.name] = TestPin(
    settingsBox:
        Hive.isBoxOpen(settings) ? Hive.box<dynamic>(settings) : null,
    isQuick: isQuick ?? _pins[meta.name]?.isQuick ?? false,
  );
}

SyncService serviceFor(
  FakeAuth auth,
  FakeConnectivity connectivity,
  Box<EventModel> events,
  Box<HabitModel> habits,
  Box<dynamic> meta, {
  bool? isQuick,
}) {
  final SyncService service = SyncService(
    authService: auth,
    pinSecurityService: _newPin(meta, isQuick: isQuick),
    firestore: cloud,
    eventsBox: events,
    habitsBox: habits,
    foldersBox: _foldersBoxOf(meta),
    careBox: _careBoxOf(meta),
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

Folder folder(String id,
    {String name = 'Family', List<String> categories = const <String>[]}) {
  final DateTime now = DateTime.now();
  return Folder(
    id: id,
    name: name,
    emoji: '📁',
    color: 0xFF607D8B,
    kindName: FolderKind.own.name,
    categories: categories,
    createdAt: now,
    updatedAt: now,
  );
}

CareTask careTask(String id,
    {String title = 'Pills',
    String folderId = '',
    int every = 1,
    CareUnit unit = CareUnit.days,
    CareFrom from = CareFrom.plan}) {
  final DateTime now = DateTime.now();
  return CareTask(
    id: id,
    folderId: folderId,
    title: title,
    emoji: '💊',
    color: 0xFF43A047,
    every: every,
    unitName: unit.name,
    fromName: from.name,
    start: DateTime(now.year, now.month, now.day),
    createdAt: now,
    editedAt: now,
    updatedAt: now,
  );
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
