import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../features/events/models/event_model.dart';
import '../features/habits/models/habit_model.dart';
import 'auth_service.dart';
import 'hive_boxes.dart';
import 'pin_security_service.dart';

final Provider<SyncService> syncServiceProvider =
    Provider<SyncService>((Ref ref) {
  return SyncService(
    authService: ref.read(authServiceProvider),
    pinSecurityService: ref.read(pinSecurityServiceProvider),
    firestore: Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null,
    eventsBox: Hive.isBoxOpen(HiveBoxes.events)
        ? Hive.box<EventModel>(HiveBoxes.events)
        : null,
    habitsBox: Hive.isBoxOpen(HiveBoxes.habits)
        ? Hive.box<HabitModel>(HiveBoxes.habits)
        : null,
    syncMetaBox: Hive.isBoxOpen(HiveBoxes.syncMeta)
        ? Hive.box<dynamic>(HiveBoxes.syncMeta)
        : null,
    connectivity: Connectivity(),
  );
});

class SyncService {
  SyncService({
    required AuthService authService,
    required PinSecurityService pinSecurityService,
    required FirebaseFirestore? firestore,
    required Box<EventModel>? eventsBox,
    required Box<HabitModel>? habitsBox,
    required Box<dynamic>? syncMetaBox,
    required Connectivity connectivity,
  })  : _authService = authService,
        _pinSecurityService = pinSecurityService,
        _firestore = firestore,
        _eventsBox = eventsBox,
        _habitsBox = habitsBox,
        _syncMetaBox = syncMetaBox,
        _connectivity = connectivity;

  final AuthService _authService;
  final PinSecurityService _pinSecurityService;
  final FirebaseFirestore? _firestore;
  final Box<EventModel>? _eventsBox;
  final Box<HabitModel>? _habitsBox;
  final Box<dynamic>? _syncMetaBox;
  final Connectivity _connectivity;
  bool _cloudSyncBlocked = false;

  // Firestore rejects batches of more than 500 writes.
  static const int _maxWritesPerBatch = 450;
  static const Duration _cloudTimeout = Duration(seconds: 30);

  // ── Passphrase-based cloud encryption ─────────────────────────────────────
  // Derived from the user's UID so it's stable across reinstalls and devices.
  // Salt is a constant app-specific string — no per-device secret needed.
  // NOTE: the UID is part of the document path, so this only obscures payloads.
  // Access control comes from firestore.rules. Users who want real secrecy turn
  // on end-to-end encryption, below.
  static const String _cloudSalt = 'daymark_cloud_v1';

  /// Returns the passphrase used to encrypt/decrypt cloud payloads for the
  /// current user. This is deterministic: same uid → same passphrase every time.
  String _cloudPassphrase() {
    final String uid = _authService.currentUser!.uid;
    // Simple derivation: base64(uid bytes) to ensure valid characters.
    return base64Encode(utf8.encode(uid));
  }

  // ── End-to-end encryption (opt-in) ─────────────────────────────────────────
  // Payloads are encrypted with a random data key. The cloud only stores that
  // key wrapped by the user's passphrase; the passphrase never leaves the
  // device. Document ids and timestamps stay readable.

  static const String _encryptionField = 'encryption';

  String get _keyRecordName => 'e2e_key_${_authService.currentUser?.uid}';
  String get _lockedFlagName => 'e2e_locked_${_authService.currentUser?.uid}';

  DocumentReference<Map<String, dynamic>> _profileDoc() {
    final String uid = _authService.currentUser!.uid;
    return _firestore!
        .collection('users').doc(uid).collection('profile').doc(uid);
  }

  /// The unlocked key on this device: {keyId, key, pending}. It is `pending`
  /// until the cloud is known to hold the matching wrapped key.
  Map<String, dynamic>? get _keyRecord =>
      (_syncMetaBox?.get(_keyRecordName) as Map?)?.cast<String, dynamic>();

  Future<void> _saveKeyRecord(String keyId, List<int> key,
      {required bool pending}) async {
    await _syncMetaBox!.put(_keyRecordName, <String, dynamic>{
      'keyId': keyId,
      'key': base64Encode(key),
      'pending': pending,
    });
  }

  List<int>? get _dataKey {
    final Map<String, dynamic>? record = _keyRecord;
    if (record == null || record['pending'] == true) return null;
    return base64Decode(record['key'] as String);
  }

  CloudEncryptionStatus get encryptionStatus {
    if (_authService.currentUser == null) return CloudEncryptionStatus.off;
    if ((_syncMetaBox?.get(_lockedFlagName) as bool?) ?? false) {
      return CloudEncryptionStatus.locked;
    }
    return _dataKey == null
        ? CloudEncryptionStatus.off
        : CloudEncryptionStatus.on;
  }

  /// Reads the encryption settings from the cloud and updates local state.
  /// Throws when the server cannot be reached: guessing could upload readable
  /// data to an encrypted account.
  Future<Map<String, dynamic>?> _refreshEncryption() async {
    final snapshot = await _profileDoc()
        .get(const GetOptions(source: Source.server))
        .timeout(_cloudTimeout);
    final Map<String, dynamic>? config =
        (snapshot.data()?[_encryptionField] as Map?)?.cast<String, dynamic>();
    final Map<String, dynamic>? record = _keyRecord;

    if (config == null) {
      // Turned off on another device, unless we are just turning it on.
      if (record != null && record['pending'] != true) {
        await _syncMetaBox!.delete(_keyRecordName);
      }
      await _syncMetaBox?.put(_lockedFlagName, false);
      return null;
    }

    final bool matches = record != null && record['keyId'] == config['keyId'];
    if (matches && record['pending'] == true) {
      await _syncMetaBox!
          .put(_keyRecordName, <String, dynamic>{...record, 'pending': false});
    }
    await _syncMetaBox?.put(_lockedFlagName, !matches);
    return config;
  }

  Future<void> _uploadWrappedKey(
      String keyId, List<int> key, String passphrase) async {
    final Map<String, dynamic> wrapped =
        await _pinSecurityService.wrapKey(key, passphrase);
    await _profileDoc().set(<String, dynamic>{
      _encryptionField: <String, dynamic>{'keyId': keyId, ...wrapped},
    }, SetOptions(merge: true)).timeout(_cloudTimeout);
  }

  Future<void> _removeEncryptionConfig() async {
    await _profileDoc().set(<String, dynamic>{
      _encryptionField: FieldValue.delete(),
    }, SetOptions(merge: true)).timeout(_cloudTimeout);
  }

  /// Turns encryption on and re-uploads everything encrypted. Returns false if
  /// that did not finish; if [encryptionStatus] is then `on`, the remaining
  /// uploads are retried by the next sync.
  Future<bool> enableEncryption(String passphrase) async {
    if (_syncMetaBox == null || !await synchronize()) return false;
    if (encryptionStatus != CloudEncryptionStatus.off) return false;
    try {
      final String keyId = _pinSecurityService.newRandomId();
      final List<int> key = _pinSecurityService.newRandomKey();
      // Saved first, so a write that lands after a timeout cannot lock us out.
      await _saveKeyRecord(keyId, key, pending: true);
      await _uploadWrappedKey(keyId, key, passphrase);
      await _saveKeyRecord(keyId, key, pending: false);
      return _pushAll();
    } catch (error) {
      debugPrint('Enabling encryption failed: $error');
      return false;
    }
  }

  /// Unlocks an encrypted account on a new device.
  Future<UnlockResult> unlockEncryption(String passphrase) async {
    if (!_canCloudSync() || _syncMetaBox == null) {
      return UnlockResult.unavailable;
    }
    try {
      final Map<String, dynamic>? config = await _refreshEncryption();
      if (config == null) return UnlockResult.success;
      final List<int>? key =
          await _pinSecurityService.unwrapKey(config, passphrase);
      if (key == null) return UnlockResult.wrongPassphrase;
      await _saveKeyRecord(config['keyId'] as String, key, pending: false);
      await _syncMetaBox.put(_lockedFlagName, false);
      return UnlockResult.success;
    } catch (error) {
      debugPrint('Unlocking encryption failed: $error');
      return UnlockResult.unavailable;
    }
  }

  /// Protects the existing key with a new passphrase.
  Future<bool> changeEncryptionPassphrase(String passphrase) async {
    if (!_canCloudSync()) return false;
    try {
      await _refreshEncryption();
      final List<int>? key = _dataKey;
      if (key == null || encryptionStatus != CloudEncryptionStatus.on) {
        return false;
      }
      await _uploadWrappedKey(_keyRecord!['keyId'] as String, key, passphrase);
      return true;
    } catch (error) {
      debugPrint('Changing the passphrase failed: $error');
      return false;
    }
  }

  /// Re-uploads everything without end-to-end encryption, then removes the key.
  Future<bool> disableEncryption() async {
    if (!await synchronize()) return false;
    final List<int>? key = _dataKey;
    if (key == null) return true;
    final String keyId = _keyRecord!['keyId'] as String;
    try {
      // A pending key is not used for encrypting.
      await _saveKeyRecord(keyId, key, pending: true);
      if (await _pushAll()) {
        await _removeEncryptionConfig();
        await _syncMetaBox!.delete(_keyRecordName);
        return true;
      }
    } catch (error) {
      debugPrint('Disabling encryption failed: $error');
    }
    await _saveKeyRecord(keyId, key, pending: false);
    await _enqueuePendingSync();
    return false;
  }

  /// For a forgotten passphrase: erases the unreadable cloud copy, turns
  /// encryption off and uploads what is on this device.
  Future<bool> resetEncryption() async {
    if (!_canCloudSync() || !await clearCloudBackup()) return false;
    try {
      await _removeEncryptionConfig();
      await _syncMetaBox?.delete(_keyRecordName);
      await _syncMetaBox?.put(_lockedFlagName, false);
      return _pushAll();
    } catch (error) {
      debugPrint('Resetting encryption failed: $error');
      return false;
    }
  }

  // ── Deletion markers ──────────────────────────────────────────────────────
  // A deleted item is replaced in the cloud by a marker, so other devices drop
  // their copy instead of uploading it again. Markers that have not reached
  // the cloud yet are kept locally as {id: deletion time}.

  static const String _deletedEvents = 'deleted_events';
  static const String _deletedHabits = 'deleted_habits';

  Map<String, DateTime> _localDeletions(String kind) {
    final Map<dynamic, dynamic> raw =
        (_syncMetaBox?.get(kind) as Map?) ?? <dynamic, dynamic>{};
    return raw.map((dynamic id, dynamic at) =>
        MapEntry<String, DateTime>(id as String, DateTime.parse(at as String)));
  }

  Future<void> _saveLocalDeletions(
      String kind, Map<String, DateTime> deletions) async {
    await _syncMetaBox?.put(
      kind,
      deletions.map((String id, DateTime at) =>
          MapEntry<String, String>(id, at.toIso8601String())),
    );
  }

  Future<void> _forgetDeletions(String kind, Iterable<String> ids) async {
    final Map<String, DateTime> deletions = _localDeletions(kind);
    final int before = deletions.length;
    ids.forEach(deletions.remove);
    if (deletions.length != before) await _saveLocalDeletions(kind, deletions);
  }

  Map<String, dynamic> _deletionMarker(String id, DateTime at) {
    return <String, dynamic>{
      'id': id,
      'deleted': true,
      'updatedAt': Timestamp.fromDate(at),
      // Makes app versions without marker support skip the document.
      'encrypted': true,
    };
  }

  /// Applies a pulled document's deletion state. Returns true if the document
  /// has been dealt with and must not be restored.
  Future<bool> _applyDeletion<T>(
    Map<String, dynamic> remote,
    Box<T> box,
    DateTime Function(T) updatedAtOf,
    Map<String, DateTime> localDeletions,
  ) async {
    final String id = remote['id'].toString();
    final DateTime remoteTime =
        (remote['updatedAt'] as Timestamp?)?.toDate() ?? DateTime(1970);

    if (remote['deleted'] == true) {
      final T? local = box.get(id);
      if (local != null && !updatedAtOf(local).isAfter(remoteTime)) {
        await box.delete(id);
      }
      return true;
    }

    final DateTime? deletedHere = localDeletions[id];
    if (deletedHere == null) return false;
    if (!remoteTime.isAfter(deletedHere)) return true;
    // Edited elsewhere after it was deleted here: the edit wins.
    return false;
  }

  // ── Auto-restore flag ──────────────────────────────────────────────────────

  String _autoRestoreDisabledKeyForCurrentUser() {
    final String uid = _authService.currentUser?.uid ?? 'guest';
    return 'disable_auto_restore_$uid';
  }

  Future<bool> shouldAutoRestoreOnLaunch() async {
    final bool disabled =
        (_syncMetaBox?.get(_autoRestoreDisabledKeyForCurrentUser()) as bool?) ??
            false;
    return !disabled;
  }

  Future<void> setAutoRestoreEnabled(bool enabled) async {
    if (_syncMetaBox == null) return;
    await _syncMetaBox.put(_autoRestoreDisabledKeyForCurrentUser(), !enabled);
  }

  // ── First restore screen completion flag ────────────────────────────────────
  // Industry standard: show restore backup prompt only once on first login.

  String _restoreScreenCompletedKeyForCurrentUser() {
    final String uid = _authService.currentUser?.uid ?? 'guest';
    return 'restore_screen_completed_$uid';
  }

  /// Check if the user has already seen and completed the restore screen.
  /// Returns true if already shown, false if it should be shown.
  Future<bool> hasCompletedRestoreScreen() async {
    final bool completed =
        (_syncMetaBox?.get(_restoreScreenCompletedKeyForCurrentUser()) as bool?) ??
            false;
    return completed;
  }

  /// Mark the restore screen as completed for this user.
  /// Call this after the user makes a choice (restore/start fresh).
  Future<void> markRestoreScreenCompleted() async {
    if (_syncMetaBox == null) return;
    await _syncMetaBox.put(_restoreScreenCompletedKeyForCurrentUser(), true);
  }

  // ── Local data management ─────────────────────────────────────────────────

  Future<void> startFreshLocalData({ScaffoldMessengerState? messenger}) async {
    if (_eventsBox == null || _habitsBox == null) {
      return;
    }
    await _eventsBox.clear();
    await _habitsBox.clear();
    if (_syncMetaBox != null) {
      await _syncMetaBox.delete('last_synced_at');
      await _syncMetaBox.put('pending_sync', false);
    }
  }

  Future<bool> clearCloudBackup({ScaffoldMessengerState? messenger}) async {
    if (!_canCloudSync()) {
      return false;
    }
    try {
      final String uid = _authService.currentUser!.uid;
      final eventsSnapshot = await _firestore!
          .collection('users').doc(uid).collection('events').get();
      final habitsSnapshot = await _firestore
          .collection('users').doc(uid).collection('habits').get();
      await _deleteDocsInBatches(eventsSnapshot.docs.map((d) => d.reference));
      await _deleteDocsInBatches(habitsSnapshot.docs.map((d) => d.reference));
      await _setLastSyncedNow();
      return true;
    } catch (error) {
      debugPrint('Failed to clear cloud backup: $error');
      return false;
    }
  }

  Future<CloudBackupSummary> getCloudBackupSummary() async {
    if (!_canCloudSync() || _firestore == null) {
      return const CloudBackupSummary(eventsCount: 0, habitsCount: 0);
    }
    try {
      final String uid = _authService.currentUser!.uid;
      final results = await Future.wait([
        _firestore.collection('users').doc(uid).collection('events').get(),
        _firestore.collection('users').doc(uid).collection('habits').get(),
      ]);
      return CloudBackupSummary(
        eventsCount: results[0].docs.where(_isNotDeleted).length,
        habitsCount: results[1].docs.where(_isNotDeleted).length,
      );
    } catch (error) {
      _disableCloudSyncIfDatabaseMissing(error);
      return const CloudBackupSummary(eventsCount: 0, habitsCount: 0);
    }
  }

  static bool _isNotDeleted(
          QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      doc.data()['deleted'] != true;

  DateTime? get lastSyncedAt {
    final String? iso = _syncMetaBox?.get('last_synced_at') as String?;
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  // ── Sync / Restore ────────────────────────────────────────────────────────

  /// Pulls then pushes. Returns false if either half failed.
  Future<bool> synchronize({ScaffoldMessengerState? messenger}) async {
    if (!_canCloudSync()) {
      return false;
    }
    final RestoreResult pulled = await restoreAll(force: true);
    // Pushing without a successful pull could overwrite newer cloud data.
    if (pulled.failed || pulled.locked) {
      await _enqueuePendingSync();
      return false;
    }
    return _pushAll();
  }

  /// Pushes all local data. Returns true only if everything was uploaded;
  /// otherwise a retry is queued. Must follow a successful [restoreAll], which
  /// refreshes the encryption state and pulls newer cloud data.
  Future<bool> _pushAll() async {
    if (!_canCloudSync()) {
      return false;
    }
    if (_eventsBox == null || _habitsBox == null) {
      return false;
    }
    try {
      final String uid = _authService.currentUser!.uid;
      final List<(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>
          writes = [];
      bool skippedAny = false;

      for (final EventModel event in _eventsBox.values.toList()) {
        final Map<String, dynamic>? payload = await _eventCloudPayload(event);
        if (payload == null) {
          skippedAny = true;
          continue;
        }
        writes.add((_eventDoc(uid, event.id), payload));
      }

      for (final HabitModel habit in _habitsBox.values.toList()) {
        final Map<String, dynamic>? payload = await _habitCloudPayload(habit);
        if (payload == null) {
          skippedAny = true;
          continue;
        }
        writes.add((_habitDoc(uid, habit.id), payload));
      }

      final Map<String, DateTime> deletedEvents =
          _localDeletions(_deletedEvents);
      final Map<String, DateTime> deletedHabits =
          _localDeletions(_deletedHabits);
      deletedEvents.forEach((String id, DateTime at) =>
          writes.add((_eventDoc(uid, id), _deletionMarker(id, at))));
      deletedHabits.forEach((String id, DateTime at) =>
          writes.add((_habitDoc(uid, id), _deletionMarker(id, at))));

      for (int i = 0; i < writes.length; i += _maxWritesPerBatch) {
        final WriteBatch batch = _firestore!.batch();
        for (final (doc, payload) in writes.skip(i).take(_maxWritesPerBatch)) {
          batch.set(doc, payload);
        }
        // Offline commits never complete, so give up and retry later.
        await batch.commit().timeout(_cloudTimeout);
      }
      await _forgetDeletions(_deletedEvents, deletedEvents.keys);
      await _forgetDeletions(_deletedHabits, deletedHabits.keys);

      if (skippedAny) {
        await _enqueuePendingSync();
        return false;
      }
      await _syncMetaBox?.put('pending_sync', false);
      await _setLastSyncedNow();
      return true;
    } catch (error) {
      debugPrint('Sync all failed: $error');
      await _enqueuePendingSync();
      _disableCloudSyncIfDatabaseMissing(error);
      return false;
    }
  }

  /// Set [force] for user-initiated restores so they are never throttled.
  Future<RestoreResult> restoreAll({
    ScaffoldMessengerState? messenger,
    bool force = false,
  }) async {
    if (!_canCloudSync() || _eventsBox == null || _habitsBox == null) {
      return const RestoreResult(restored: 0, decryptionFailures: 0);
    }

    // OPTIMIZATION: Skip if synced recently (within 30 seconds)
    // This prevents excessive re-syncing during app startup sequence
    final DateTime? lastSync = lastSyncedAt;
    if (!force && lastSync != null) {
      final Duration timeSinceSync = DateTime.now().difference(lastSync);
      if (timeSinceSync.inSeconds < 30) {
        debugPrint('Restore skipped: synced ${timeSinceSync.inSeconds}s ago');
        return const RestoreResult(restored: 0, decryptionFailures: 0);
      }
    }

    try {
      final String uid = _authService.currentUser!.uid;
      int restoredEvents = 0;
      int restoredHabits = 0;
      int skippedEncrypted = 0;

      await _refreshEncryption();
      if (encryptionStatus == CloudEncryptionStatus.locked) {
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, locked: true);
      }

      // Fetch both collections in parallel
      final results = await Future.wait([
        _firestore!.collection('users').doc(uid).collection('events').get(),
        _firestore.collection('users').doc(uid).collection('habits').get(),
      ]).timeout(_cloudTimeout);
      final eventsSnapshot = results[0];
      final habitsSnapshot = results[1];

      // OPTIMIZATION: Batch write events instead of individual puts (10x faster)
      final Map<String, DateTime> deletedEvents = _localDeletions(_deletedEvents);
      final Map<String, EventModel> eventsToWrite = {};
      for (final doc in eventsSnapshot.docs) {
        final remoteData = doc.data();
        if (await _applyDeletion<EventModel>(remoteData, _eventsBox,
            (EventModel e) => e.updatedAt, deletedEvents)) {
          continue;
        }
        final EventModel? remoteEvent = await _eventFromCloud(remoteData);
        if (remoteEvent == null) {
          if ((remoteData['encrypted'] as bool?) == true) skippedEncrypted++;
          continue;
        }
        final EventModel? local = _eventsBox.get(remoteEvent.id);
        if (local == null || remoteEvent.updatedAt.isAfter(local.updatedAt)) {
          eventsToWrite[remoteEvent.id] = remoteEvent;
          restoredEvents++;
        }
      }

      // Write all events at once (single Hive batch operation)
      // Skip anything the user deleted while this pull was running.
      _localDeletions(_deletedEvents).forEach((String id, DateTime at) {
        if (deletedEvents[id] != at) eventsToWrite.remove(id);
      });
      if (eventsToWrite.isNotEmpty) {
        await _eventsBox.putAll(eventsToWrite);
        await _forgetDeletions(_deletedEvents, eventsToWrite.keys);
      }

      // OPTIMIZATION: Batch write habits instead of individual puts (10x faster)
      final Map<String, DateTime> deletedHabits = _localDeletions(_deletedHabits);
      final Map<String, HabitModel> habitsToWrite = {};
      for (final doc in habitsSnapshot.docs) {
        final remoteData = doc.data();
        if (await _applyDeletion<HabitModel>(remoteData, _habitsBox,
            (HabitModel e) => e.updatedAt, deletedHabits)) {
          continue;
        }
        final HabitModel? remoteHabit = await _habitFromCloud(remoteData);
        if (remoteHabit == null) {
          if ((remoteData['encrypted'] as bool?) == true) skippedEncrypted++;
          continue;
        }
        final HabitModel? local = _habitsBox.get(remoteHabit.id);
        if (local == null || remoteHabit.updatedAt.isAfter(local.updatedAt)) {
          habitsToWrite[remoteHabit.id] = remoteHabit;
          restoredHabits++;
        }
      }

      // Write all habits at once (single Hive batch operation)
      // Skip anything the user deleted while this pull was running.
      _localDeletions(_deletedHabits).forEach((String id, DateTime at) {
        if (deletedHabits[id] != at) habitsToWrite.remove(id);
      });
      if (habitsToWrite.isNotEmpty) {
        await _habitsBox.putAll(habitsToWrite);
        await _forgetDeletions(_deletedHabits, habitsToWrite.keys);
      }

      await _setLastSyncedNow();
      return RestoreResult(
          restored: restoredEvents + restoredHabits, decryptionFailures: skippedEncrypted);
    } catch (error) {
      debugPrint('Restore all failed: $error');
      _disableCloudSyncIfDatabaseMissing(error);
      return const RestoreResult(
          restored: 0, decryptionFailures: 0, failed: true);
    }
  }

  Future<void> syncEvent(EventModel event) async {
    if (_eventsBox != null) await _eventsBox.put(event.id, event);
    await _forgetDeletions(_deletedEvents, <String>[event.id]);
    if (!_canWriteItems()) { await _enqueuePendingSync(); return; }
    final payload = await _eventCloudPayload(event);
    if (payload == null) { await _enqueuePendingSync(); return; }
    _writeInBackground(_eventDoc(_authService.currentUser!.uid, event.id)
        .set(payload));
  }

  Future<void> syncHabit(HabitModel habit) async {
    if (_habitsBox != null) await _habitsBox.put(habit.id, habit);
    await _forgetDeletions(_deletedHabits, <String>[habit.id]);
    if (!_canWriteItems()) { await _enqueuePendingSync(); return; }
    final payload = await _habitCloudPayload(habit);
    if (payload == null) { await _enqueuePendingSync(); return; }
    _writeInBackground(_habitDoc(_authService.currentUser!.uid, habit.id)
        .set(payload));
  }

  Future<void> deleteEvent(String id) async {
    if (_eventsBox != null) await _eventsBox.delete(id);
    final DateTime now = DateTime.now();
    await _saveLocalDeletions(_deletedEvents,
        <String, DateTime>{..._localDeletions(_deletedEvents), id: now});
    if (!_canWriteItems()) { await _enqueuePendingSync(); return; }
    _writeInBackground(
      _eventDoc(_authService.currentUser!.uid, id)
          .set(_deletionMarker(id, now))
          .then((_) => _forgetDeletions(_deletedEvents, <String>[id])),
    );
  }

  Future<void> deleteHabit(String id) async {
    if (_habitsBox != null) await _habitsBox.delete(id);
    final DateTime now = DateTime.now();
    await _saveLocalDeletions(_deletedHabits,
        <String, DateTime>{..._localDeletions(_deletedHabits), id: now});
    if (!_canWriteItems()) { await _enqueuePendingSync(); return; }
    _writeInBackground(
      _habitDoc(_authService.currentUser!.uid, id)
          .set(_deletionMarker(id, now))
          .then((_) => _forgetDeletions(_deletedHabits, <String>[id])),
    );
  }

  Future<void> replayPendingSync() async {
    final bool pending = (_syncMetaBox?.get('pending_sync') as bool?) ?? false;
    if (!pending) return;
    final connectivity = await _connectivity.checkConnectivity();
    if (connectivity.every((e) => e == ConnectivityResult.none)) return;
    try {
      // synchronize clears the pending flag itself, and only on success.
      await synchronize();
    } catch (e) {
      debugPrint('Pending sync replay failed: $e');
    }
  }

  // ── Encryption helpers ────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _eventCloudPayload(EventModel event) =>
      _cloudPayload(event.id, event.updatedAt, event.toJson());

  Future<Map<String, dynamic>?> _habitCloudPayload(HabitModel habit) =>
      _cloudPayload(habit.id, habit.updatedAt, habit.toJson());

  Future<Map<String, dynamic>?> _cloudPayload(
      String id, DateTime updatedAt, Map<String, dynamic> json) async {
    final List<int>? dataKey = _dataKey;
    final Map<String, String>? encrypted = dataKey != null
        ? await _pinSecurityService.encryptWithKey(jsonEncode(json), dataKey)
        : await _pinSecurityService.encryptStringWithPassphrase(
            jsonEncode(json),
            _cloudPassphrase(),
            salt: _cloudSalt,
          );
    if (encrypted == null) return null;
    return <String, dynamic>{
      'id': id,
      'updatedAt': Timestamp.fromDate(updatedAt),
      'encrypted': true,
      'encVersion': dataKey != null ? 3 : 2,
      'payload': encrypted,
    };
  }

  Future<EventModel?> _eventFromCloud(Map<String, dynamic> data) async {
    if ((data['encrypted'] as bool?) != true) {
      return EventModel.fromFirestore(data);
    }
    final Map<String, dynamic>? json = await _decryptCloudPayload(data);
    return json == null ? null : EventModel.fromJson(json);
  }

  Future<HabitModel?> _habitFromCloud(Map<String, dynamic> data) async {
    if ((data['encrypted'] as bool?) != true) {
      return HabitModel.fromFirestore(data);
    }
    final Map<String, dynamic>? json = await _decryptCloudPayload(data);
    return json == null ? null : HabitModel.fromJson(json);
  }

  /// encVersion 1: key that only existed on the original install.
  /// encVersion 2: UID-derived passphrase, survives reinstall.
  /// encVersion 3: end-to-end encrypted with the user's data key.
  Future<Map<String, dynamic>?> _decryptCloudPayload(
      Map<String, dynamic> data) async {
    final dynamic rawPayload = data['payload'];
    if (rawPayload is! Map) return null;
    final Map<String, dynamic> payload = rawPayload.cast<String, dynamic>();
    final int encVersion = (data['encVersion'] as num?)?.toInt() ?? 1;

    if (encVersion == 1) {
      return _pinSecurityService.decryptJson(payload);
    }

    final String? clear;
    if (encVersion == 2) {
      clear = await _pinSecurityService.decryptStringWithPassphrase(
        payload,
        _cloudPassphrase(),
        salt: _cloudSalt,
      );
    } else {
      final List<int>? dataKey = _dataKey;
      if (dataKey == null) return null;
      clear = await _pinSecurityService.decryptWithKey(payload, dataKey);
    }
    if (clear == null) return null;
    final dynamic decoded = jsonDecode(clear);
    return decoded is Map ? decoded.cast<String, dynamic>() : null;
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  bool _canCloudSync() =>
      !_cloudSyncBlocked && _firestore != null && _authService.isSignedIn;

  /// While locked, an upload would bypass the account's encryption.
  bool _canWriteItems() =>
      _canCloudSync() && encryptionStatus != CloudEncryptionStatus.locked;

  void _disableCloudSyncIfDatabaseMissing(Object error) {
    if (error is! FirebaseException) return;
    final String message = (error.message ?? '').toLowerCase();
    if (error.code == 'not-found' &&
        message.contains('database (default) does not exist')) {
      _cloudSyncBlocked = true;
      _syncMetaBox?.put('pending_sync', false);
      _syncMetaBox?.put('cloud_sync_blocked_missing_firestore', true);
    }
  }

  /// Firestore writes only complete once the server responds, so awaiting them
  /// would block the UI while offline. Firestore queues them; failures are
  /// flagged for the next full sync.
  void _writeInBackground(Future<void> write) {
    unawaited(write.then((_) => _setLastSyncedNow()).catchError((Object error) {
      debugPrint('Cloud write failed: $error');
      return _enqueuePendingSync();
    }));
  }

  Future<void> _setLastSyncedNow() async {
    await _syncMetaBox?.put(
        'last_synced_at', DateTime.now().toUtc().toIso8601String());
  }

  Future<void> _enqueuePendingSync() async {
    await _syncMetaBox?.put('pending_sync', true);
  }

  DocumentReference<Map<String, dynamic>> _eventDoc(String uid, String id) =>
      _firestore!.collection('users').doc(uid).collection('events').doc(id);

  DocumentReference<Map<String, dynamic>> _habitDoc(String uid, String id) =>
      _firestore!.collection('users').doc(uid).collection('habits').doc(id);

  Future<void> _deleteDocsInBatches(
    Iterable<DocumentReference<Map<String, dynamic>>> refs,
  ) async {
    final list = refs.toList();
    for (int i = 0; i < list.length; i += _maxWritesPerBatch) {
      final int end =
          (i + _maxWritesPerBatch < list.length) ? i + _maxWritesPerBatch : list.length;
      final WriteBatch batch = _firestore!.batch();
      for (int j = i; j < end; j++) {
        batch.delete(list[j]);
      }
      await batch.commit();
    }
  }

}

// ── Data classes ───────────────────────────────────────────────────────────

enum CloudEncryptionStatus {
  off,
  on,

  /// The account is encrypted but this device does not have the key.
  locked,
}

enum UnlockResult { success, wrongPassphrase, unavailable }

class CloudBackupSummary {
  const CloudBackupSummary({
    required this.eventsCount,
    required this.habitsCount,
  });

  final int eventsCount;
  final int habitsCount;

  bool get hasBackup => eventsCount > 0 || habitsCount > 0;
}

class RestoreResult {
  const RestoreResult({
    required this.restored,
    required this.decryptionFailures,
    this.failed = false,
    this.locked = false,
  });

  final int restored;
  final int decryptionFailures;

  /// True when the cloud could not be read at all.
  final bool failed;

  /// True when the backup is end-to-end encrypted and this device has not been
  /// unlocked with the passphrase yet.
  final bool locked;

  /// True when cloud had data but NONE could be decrypted.
  bool get isDecryptionFailure => decryptionFailures > 0 && restored == 0;
}

