import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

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

  /// Runs whole sync operations one after another. Overlapping ones could each
  /// see half of the other's work, for example while encryption is changing.
  Future<T> _exclusive<T>(Future<T> Function() operation) {
    final Future<T> result = _lastOperation.then((_) => operation());
    _lastOperation = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _lastOperation = Future<void>.value();

  // Firestore rejects batches of more than 500 writes.
  static const int _maxWritesPerBatch = 450;
  static const Duration _cloudTimeout = Duration(seconds: 30);

  // ── Passphrase-based cloud encryption ─────────────────────────────────────
  // Derived from the user's UID so it's stable across reinstalls and devices.
  // Salt is a constant app-specific string — no per-device secret needed.
  // NOTE: the UID is part of the document path, so this only obscures payloads.
  // Access control comes from firestore.rules. Users who want real secrecy turn
  // on end-to-end encryption, below.
  // Must never change: existing cloud backups could no longer be read.
  // That is why it still has the first name of the app.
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
    _encryptionCheckedFor = _authService.currentUser!.uid;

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
  Future<bool> enableEncryption(String passphrase) =>
      _exclusive(() => _enableEncryption(passphrase));

  Future<bool> _enableEncryption(String passphrase) async {
    if (_syncMetaBox == null || !await _synchronize()) return false;
    if (encryptionStatus != CloudEncryptionStatus.off) return false;
    try {
      final String keyId = _pinSecurityService.newRandomId();
      final List<int> key = _pinSecurityService.newRandomKey();
      // Saved first, so a write that lands after a timeout cannot lock us out.
      await _saveKeyRecord(keyId, key, pending: true);
      await _uploadWrappedKey(keyId, key, passphrase);
      await _saveKeyRecord(keyId, key, pending: false);
      // A full sync, so that ignored cloud items get encrypted as well.
      return await _synchronize();
    } catch (error) {
      debugPrint('Enabling encryption failed: $error');
      return false;
    }
  }

  /// Unlocks an encrypted account on a new device.
  Future<UnlockResult> unlockEncryption(String passphrase) =>
      _exclusive(() => _unlockEncryption(passphrase));

  Future<UnlockResult> _unlockEncryption(String passphrase) async {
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
  Future<bool> changeEncryptionPassphrase(String passphrase) =>
      _exclusive(() => _changeEncryptionPassphrase(passphrase));

  Future<bool> _changeEncryptionPassphrase(String passphrase) async {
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
  Future<bool> disableEncryption() => _exclusive(_disableEncryption);

  Future<bool> _disableEncryption() async {
    // Ignored items must be rewritten too: without the key they would be lost.
    final RestoreResult pulled =
        await _restoreAll(rewriteIgnored: true);
    if (!_canCloudSync() || pulled.failed || pulled.locked) return false;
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
  Future<bool> resetEncryption() => _exclusive(_resetEncryption);

  Future<bool> _resetEncryption() async {
    if (!_canCloudSync() || !await _clearCloudBackup()) return false;
    try {
      await _removeEncryptionConfig();
      await _syncMetaBox?.delete(_keyRecordName);
      await _syncMetaBox?.put(_lockedFlagName, false);
      return await _pushAll();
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
    String kind,
    Map<String, DateTime> localDeletions,
  ) async {
    final String id = remote['id'].toString();
    final DateTime remoteTime =
        _cloudTime(remote) ?? DateTime(1970);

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
    await _forgetDeletions(kind, <String>[id]);
    return false;
  }

  // ── Fresh start ───────────────────────────────────────────────────────────
  // "Start fresh" leaves the cloud backup alone, because other devices may use
  // it, and makes this device ignore cloud items last changed before that time.

  String get _freshStartName => 'fresh_start_${_authService.currentUser?.uid}';

  DateTime? get _freshStartAt =>
      DateTime.tryParse((_syncMetaBox?.get(_freshStartName) as String?) ?? '');

  bool get ignoresOlderCloudData => _freshStartAt != null;

  /// Makes the next pull download the whole cloud backup again.
  Future<void> stopIgnoringOlderCloudData() async {
    await _syncMetaBox?.delete(_freshStartName);
  }

  /// Ignored cloud items whose encryption no longer matches the account. The
  /// next push rewrites them, as they are not among the local items.
  final List<_CloudItem> _ignoredToRewrite = <_CloudItem>[];

  /// Returns true if [remote] predates the fresh start and is unknown here.
  Future<bool> _ignoreOlderItem(
    DocumentReference<Map<String, dynamic>> doc,
    Map<String, dynamic> remote,
    DateTime? freshStartAt, {
    required bool existsLocally,
    required bool rewriteAll,
    required Future<Map<String, dynamic>?> Function() readJson,
  }) async {
    if (freshStartAt == null || existsLocally) return false;
    final DateTime updatedAt =
        _cloudTime(remote) ?? DateTime(1970);
    if (updatedAt.isAfter(freshStartAt)) return false;

    if (rewriteAll || (_dataKey != null && remote['encVersion'] != 3)) {
      final Map<String, dynamic>? json = await readJson();
      if (json != null) {
        _ignoredToRewrite.add(_CloudItem(doc, updatedAt, json));
      }
    }
    return true;
  }

  // ── First restore screen completion flag ────────────────────────────────────
  // Industry standard: show restore backup prompt only once on first login.

  String _restoreScreenCompletedKeyForCurrentUser() {
    final String uid = _authService.currentUser?.uid ?? 'guest';
    return '$_restoreDonePrefix$uid';
  }

  /// Check if the user has already seen and completed the restore screen.
  /// Returns true if already shown, false if it should be shown.
  bool get hasCompletedRestoreScreen =>
      (_syncMetaBox?.get(_restoreScreenCompletedKeyForCurrentUser()) as bool?) ??
      false;

  /// Mark the restore screen as completed for this user.
  /// Call this after the user makes a choice (restore/start fresh).
  Future<void> markRestoreScreenCompleted() async {
    if (_syncMetaBox == null) return;
    await _syncMetaBox.put(_restoreScreenCompletedKeyForCurrentUser(), true);
  }

  // ── Whose data is on this device ──────────────────────────────────────────
  // Set once local data has been synced with an account. Without an owner the
  // items were made as a guest and join whichever account signs in first.

  static const String _ownerName = 'local_owner_uid';
  static const String _restoreDonePrefix = 'restore_screen_completed_';

  String? get _localOwner {
    final String? owner = _syncMetaBox?.get(_ownerName) as String?;
    if (owner != null || lastSyncedAt == null) return owner;
    // Versions before 1.1.1 did not store it. If only one account has ever been
    // used here, synced data must be from that one.
    final List<String> accounts = <String>[
      for (final dynamic key in _syncMetaBox!.keys)
        if (key is String &&
            key.startsWith(_restoreDonePrefix) &&
            key != '${_restoreDonePrefix}guest')
          key.substring(_restoreDonePrefix.length),
    ];
    return accounts.length == 1 ? accounts.single : null;
  }

  /// True while this device holds items of an account other than the one signed
  /// in. Nothing is synced until the user has decided what happens to them.
  bool get hasOtherAccountData {
    final String? uid = _authService.currentUser?.uid;
    final String? owner = _localOwner;
    return uid != null && owner != null && owner != uid && localItemCount > 0;
  }

  /// Set while the cloud backup is known to lack this device's items.
  static const String _cloudClearedName = 'cloud_backup_cleared';

  /// Whether the other account's cloud backup is known to be incomplete.
  bool get otherAccountHasUnsyncedChanges =>
      _hasPendingSync || _syncMetaBox?.get(_cloudClearedName) == true;

  /// Removes the other account's items from this device only.
  Future<void> removeOtherAccountData() => _exclusive(() async {
        if (!hasOtherAccountData) return;
        await _clearLocalData();
        await _takeOver();
      });

  /// Moves the other account's items into the account that is signed in.
  Future<void> adoptOtherAccountData() => _exclusive(() async {
        if (!hasOtherAccountData) return;
        await _takeOver();
        await _enqueuePendingSync();
      });

  Future<void> _takeOver() async {
    // These are about the previous account's cloud data.
    await _syncMetaBox?.deleteAll(
        <String>[
          _deletedEvents,
          _deletedHabits,
          _cloudClearedName,
          'last_synced_at',
        ]);
    await _syncMetaBox?.put('pending_sync', false);
    await _syncMetaBox?.put(_ownerName, _authService.currentUser!.uid);
  }

  /// With no items left there is nothing to ask. Must run before new items are
  /// saved, or they would seem to be the previous account's.
  Future<void> _takeOverIfEmpty() async {
    final String? uid = _authService.currentUser?.uid;
    final String? owner = _localOwner;
    if (uid == null || owner == null || owner == uid) return;
    if (localItemCount == 0) await _takeOver();
  }

  // ── Local data management ─────────────────────────────────────────────────

  int get localItemCount =>
      (_eventsBox?.length ?? 0) + (_habitsBox?.length ?? 0);

  /// Clears this device and ignores what is in the cloud up to now.
  Future<void> startFresh() async {
    if (_eventsBox == null || _habitsBox == null) {
      return;
    }
    // First, so that a pull already in progress notices and stops.
    await _syncMetaBox?.put(
        _freshStartName, DateTime.now().toUtc().toIso8601String());
    await _exclusive(() async {
      await _clearLocalData();
      if (_authService.isSignedIn) await _takeOverIfEmpty();
    });
  }

  Future<void> _clearLocalData() async {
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

  /// Erases the backup in the cloud. Items on this device are kept, and are
  /// uploaded again when something here changes.
  Future<bool> clearCloudBackup() => _exclusive(_clearCloudBackup);

  Future<bool> _clearCloudBackup() async {
    _cloudVersions.clear();
    if (!_canCloudSync()) {
      return false;
    }
    try {
      await _deleteCloudItems(_authService.currentUser!.uid,
          // Without the markers, other devices would upload deleted items again.
          keepDeletionMarkers: true);
      await _syncMetaBox?.put(_cloudClearedName, true);
      return true;
    } catch (error) {
      debugPrint('Failed to clear cloud backup: $error');
      return false;
    }
  }

  Future<void> _deleteCloudItems(String uid,
      {required bool keepDeletionMarkers}) async {
    for (final String name in <String>['events', 'habits']) {
      // From the server: offline, a cache would make this seem to succeed.
      final snapshot = await _firestore!
          .collection('users').doc(uid).collection(name)
          .get(const GetOptions(source: Source.server))
          .timeout(_cloudTimeout);
      await _deleteDocsInBatches(snapshot.docs
          .where((doc) => !keepDeletionMarkers || _isNotDeleted(doc))
          .map((doc) => doc.reference));
    }
  }

  // ── Deleting the account ──────────────────────────────────────────────────

  bool _isDeletingAccount = false;

  /// Erases the account's cloud data, then the account itself with
  /// [deleteUser]. The user must have confirmed their identity just before, or
  /// Firebase refuses the second step. Throws if anything could not be deleted.
  ///
  /// Items on this device stay as guest data unless [removeLocalItems] is set.
  Future<void> deleteAccount({
    required bool removeLocalItems,
    required Future<void> Function() deleteUser,
  }) =>
      _exclusive(() async {
        final String uid = _authService.currentUser!.uid;
        // Edits made meanwhile must not be uploaded again.
        _isDeletingAccount = true;
        try {
          await _deleteCloudItems(uid, keepDeletionMarkers: false);
          final DocumentReference<Map<String, dynamic>> profile = _profileDoc();
          final Map<String, dynamic>? profileData = (await profile
                  .get(const GetOptions(source: Source.server))
                  .timeout(_cloudTimeout))
              .data();
          try {
            await profile.delete().timeout(_cloudTimeout);
            await deleteUser();
          } catch (_) {
            // The account still exists. Without its encryption settings, the
            // next sync would upload everything readable. After a timeout the
            // deletion may still be waiting, and this follows it.
            if (profileData != null) {
              await profile
                  .set(profileData)
                  .timeout(_cloudTimeout)
                  .catchError((Object e) => debugPrint('Profile not restored: $e'));
            }
            rethrow;
          }
          await _forgetAccount(uid, removeLocalItems: removeLocalItems);
        } catch (_) {
          // Part of the backup may be gone, so upload everything again.
          await _enqueuePendingSync();
          rethrow;
        } finally {
          _isDeletingAccount = false;
        }
      });

  Future<void> _forgetAccount(String uid,
      {required bool removeLocalItems}) async {
    final bool ownsLocalItems = _localOwner == null || _localOwner == uid;
    await _syncMetaBox?.deleteAll(<String>[
      'e2e_key_$uid',
      'e2e_locked_$uid',
      'fresh_start_$uid',
      '$_restoreDonePrefix$uid',
    ]);
    if (!ownsLocalItems && !removeLocalItems) return;
    if (removeLocalItems) await _clearLocalData();
    await _syncMetaBox?.deleteAll(<String>[
      _ownerName,
      _deletedEvents,
      _deletedHabits,
      _cloudClearedName,
      'last_synced_at',
      'pending_sync',
    ]);
  }

  Future<CloudBackupSummary> getCloudBackupSummary() async {
    if (!_canCloudSync() || _firestore == null) {
      return const CloudBackupSummary(eventsCount: 0, habitsCount: 0);
    }
    try {
      final String uid = _authService.currentUser!.uid;
      final results = await Future.wait([
        // From the server: an offline cache would look like "no backup".
        for (final String name in <String>['events', 'habits'])
          _firestore.collection('users').doc(uid).collection(name)
              .get(const GetOptions(source: Source.server)),
      ]).timeout(_cloudTimeout);
      return CloudBackupSummary(
        eventsCount: results[0].docs.where(_isNotDeleted).length,
        habitsCount: results[1].docs.where(_isNotDeleted).length,
      );
    } catch (error) {
      _disableCloudSyncIfDatabaseMissing(error);
      return const CloudBackupSummary(
          eventsCount: 0, habitsCount: 0, failed: true);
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
  Future<bool> synchronize() => _exclusive(_synchronize);

  Future<bool> _synchronize() async {
    if (!_canCloudSync()) {
      return false;
    }
    final RestoreResult pulled = await _restoreAll();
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
        if (_isUpToDate(_eventDoc(uid, event.id), event.updatedAt)) continue;
        final Map<String, dynamic>? payload = await _eventCloudPayload(event);
        if (payload == null) {
          skippedAny = true;
          continue;
        }
        writes.add((_eventDoc(uid, event.id), payload));
      }

      for (final HabitModel habit in _habitsBox.values.toList()) {
        if (_isUpToDate(_habitDoc(uid, habit.id), habit.updatedAt)) continue;
        final Map<String, dynamic>? payload = await _habitCloudPayload(habit);
        if (payload == null) {
          skippedAny = true;
          continue;
        }
        writes.add((_habitDoc(uid, habit.id), payload));
      }

      for (final _CloudItem item in _ignoredToRewrite) {
        final Map<String, dynamic>? payload =
            await _cloudPayload(item.doc.id, item.updatedAt, item.json);
        if (payload == null) {
          skippedAny = true;
          continue;
        }
        writes.add((item.doc, payload));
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
      _ignoredToRewrite.clear();
      _cloudVersions.clear();
      await _forgetDeletions(_deletedEvents, deletedEvents.keys);
      await _forgetDeletions(_deletedHabits, deletedHabits.keys);

      if (skippedAny) {
        await _enqueuePendingSync();
        return false;
      }
      await _syncMetaBox?.put('pending_sync', false);
      await _syncMetaBox?.delete(_cloudClearedName);
      await _setLastSyncedNow();
      return true;
    } catch (error) {
      debugPrint('Sync all failed: $error');
      await _enqueuePendingSync();
      _disableCloudSyncIfDatabaseMissing(error);
      return false;
    }
  }

  /// Fires when there is a connection again, which is the time to upload what
  /// was changed without one.
  Stream<void> get onConnected => _connectivity.onConnectivityChanged.where(
      (List<ConnectivityResult> r) =>
          r.any((ConnectivityResult e) => e != ConnectivityResult.none));

  static const Duration _refreshInterval = Duration(minutes: 5);
  ({String uid, DateTime at})? _lastPull;

  /// Fetches changes from other devices, unless that was done a moment ago, and
  /// uploads what is still waiting. For when the app is opened.
  Future<void> refreshIfStale() async {
    final String? uid = _authService.currentUser?.uid;
    // Not before the user has chosen what to do with local and cloud data.
    if (uid == null || !hasCompletedRestoreScreen) return;
    if (_hasPendingSync) return replayPendingSync();
    if (_pulledRecently(uid) || await _isOffline()) return;
    await _exclusive(() async {
      if (_pulledRecently(uid)) return;
      final RestoreResult pulled = await _restoreAll();
      if (!pulled.failed && !pulled.locked && _hasPendingSync) await _pushAll();
    });
  }

  bool _pulledRecently(String uid) {
    final ({String uid, DateTime at})? last = _lastPull;
    if (last == null || last.uid != uid) return false;
    // Negative if the clock was set back.
    final Duration age = DateTime.now().difference(last.at);
    return !age.isNegative && age < _refreshInterval;
  }

  Future<RestoreResult> restoreAll() => _exclusive(_restoreAll);

  Future<RestoreResult> _restoreAll({bool rewriteIgnored = false}) async {
    await _takeOverIfEmpty();
    if (!_canCloudSync() || _eventsBox == null || _habitsBox == null) {
      return const RestoreResult(restored: 0, decryptionFailures: 0);
    }

    try {
      final String uid = _authService.currentUser!.uid;
      int restoredEvents = 0;
      int restoredHabits = 0;
      int skippedEncrypted = 0;
      final DateTime? freshStartAt = _freshStartAt;
      _ignoredToRewrite.clear();
      _cloudVersions.clear();

      await _refreshEncryption();
      if (encryptionStatus == CloudEncryptionStatus.locked) {
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, locked: true);
      }

      // From here on this device's items and the account's are the same set.
      await _syncMetaBox?.put(_ownerName, uid);

      // Fetch both collections in parallel
      final results = await Future.wait([
        for (final String name in <String>['events', 'habits'])
          _firestore!.collection('users').doc(uid).collection(name)
              .get(const GetOptions(source: Source.server)),
      ]).timeout(_cloudTimeout);
      final eventsSnapshot = results[0];
      final habitsSnapshot = results[1];

      // OPTIMIZATION: Batch write events instead of individual puts (10x faster)
      final Map<String, DateTime> deletedEvents = _localDeletions(_deletedEvents);
      final Map<String, EventModel> eventsToWrite = {};
      final Map<String, EventModel?> eventsBefore = {};
      for (final doc in eventsSnapshot.docs) {
        final remoteData = doc.data();
        if (await _applyDeletion<EventModel>(remoteData, _eventsBox,
            (EventModel e) => e.updatedAt, _deletedEvents, deletedEvents)) {
          continue;
        }
        if (await _ignoreOlderItem(
          doc.reference,
          remoteData,
          freshStartAt,
          existsLocally: _eventsBox.containsKey(remoteData['id']),
          rewriteAll: rewriteIgnored,
          readJson: () async => (await _eventFromCloud(remoteData))?.toJson(),
        )) {
          continue;
        }
        _rememberCloudVersion(doc);
        final EventModel? local = _eventsBox.get(remoteData['id']);
        if (local != null &&
            !_isNewer(_cloudTime(remoteData), local.updatedAt)) {
          continue;
        }
        final EventModel? remoteEvent =
            await _eventFromCloud(remoteData, local: local);
        if (remoteEvent == null) {
          if ((remoteData['encrypted'] as bool?) == true) skippedEncrypted++;
          continue;
        }
        eventsToWrite[remoteEvent.id] = remoteEvent;
        eventsBefore[remoteEvent.id] = local;
        restoredEvents++;
      }

      // Write all events at once (single Hive batch operation)
      // Skip anything the user deleted while this pull was running.
      _localDeletions(_deletedEvents).forEach((String id, DateTime at) {
        if (deletedEvents[id] != at) eventsToWrite.remove(id);
      });
      final bool eventsChanged =
          _dropEditedMeanwhile(eventsToWrite, eventsBefore, _eventsBox);
      if (_freshStartAt != freshStartAt) {
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, failed: true);
      }
      if (eventsToWrite.isNotEmpty) {
        await _eventsBox.putAll(eventsToWrite);
        await _forgetDeletions(_deletedEvents, eventsToWrite.keys);
      }

      // OPTIMIZATION: Batch write habits instead of individual puts (10x faster)
      final Map<String, DateTime> deletedHabits = _localDeletions(_deletedHabits);
      final Map<String, HabitModel> habitsToWrite = {};
      final Map<String, HabitModel?> habitsBefore = {};
      bool mergedAny = false;
      for (final doc in habitsSnapshot.docs) {
        final remoteData = doc.data();
        if (await _applyDeletion<HabitModel>(remoteData, _habitsBox,
            (HabitModel e) => e.updatedAt, _deletedHabits, deletedHabits)) {
          continue;
        }
        if (await _ignoreOlderItem(
          doc.reference,
          remoteData,
          freshStartAt,
          existsLocally: _habitsBox.containsKey(remoteData['id']),
          rewriteAll: rewriteIgnored,
          readJson: () async => (await _habitFromCloud(remoteData))?.toJson(),
        )) {
          continue;
        }
        _rememberCloudVersion(doc);
        final HabitModel? local = _habitsBox.get(remoteData['id']);
        if (local != null &&
            _cloudTime(remoteData)?.millisecondsSinceEpoch ==
                local.updatedAt.millisecondsSinceEpoch) {
          continue;
        }
        final HabitModel? remoteHabit = await _habitFromCloud(remoteData);
        if (remoteHabit == null) {
          // A newer local copy replaces it anyway.
          if ((remoteData['encrypted'] as bool?) == true &&
              (local == null ||
                  _isNewer(_cloudTime(remoteData), local.updatedAt))) {
            skippedEncrypted++;
          }
          continue;
        }
        final HabitModel merged =
            local == null ? remoteHabit : _mergeHabits(local, remoteHabit);
        if (identical(merged, local)) continue;
        // A copy, because it now belongs to this version.
        habitsToWrite[remoteHabit.id] = merged.copyWith();
        habitsBefore[remoteHabit.id] = local;
        if (!identical(merged, remoteHabit)) mergedAny = true;
        restoredHabits++;
      }

      // Write all habits at once (single Hive batch operation)
      // Skip anything the user deleted while this pull was running.
      _localDeletions(_deletedHabits).forEach((String id, DateTime at) {
        if (deletedHabits[id] != at) habitsToWrite.remove(id);
      });
      final bool habitsChanged =
          _dropEditedMeanwhile(habitsToWrite, habitsBefore, _habitsBox);
      if (_freshStartAt != freshStartAt) {
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, failed: true);
      }
      if (habitsToWrite.isNotEmpty) {
        await _habitsBox.putAll(habitsToWrite);
        await _forgetDeletions(_deletedHabits, habitsToWrite.keys);
      }

      if (mergedAny || _hasOutdatedEncryption(uid)) await _enqueuePendingSync();
      if (eventsChanged || habitsChanged) {
        // The next sync compares the edited items again.
        await _enqueuePendingSync();
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, failed: true);
      }
      _lastPull = (uid: uid, at: DateTime.now());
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

  /// Whether the cloud holds a current item that was not encrypted the way the
  /// account now requires, as another device had not heard of the change yet.
  bool _hasOutdatedEncryption(String uid) {
    bool isOutdated(
        DocumentReference<Map<String, dynamic>> doc, DateTime updatedAt) {
      return _cloudVersions[doc.path]?.updatedAt ==
              updatedAt.millisecondsSinceEpoch &&
          !_isUpToDate(doc, updatedAt);
    }

    return _eventsBox!.values
            .any((EventModel e) => isOutdated(_eventDoc(uid, e.id), e.updatedAt)) ||
        _habitsBox!.values
            .any((HabitModel h) => isOutdated(_habitDoc(uid, h.id), h.updatedAt));
  }

  /// The newer version of a habit, with the check-ins of both: two devices may
  /// each have checked in on a different day. Returns [local] or [remote] itself
  /// if that one already has them all.
  HabitModel _mergeHabits(HabitModel local, HabitModel remote) {
    final HabitModel newer =
        _isNewer(remote.updatedAt, local.updatedAt) ? remote : local;
    final HabitModel merged =
        newer.mergedWith(identical(newer, local) ? remote : local);
    return identical(merged, newer)
        ? newer
        : merged.copyWith(updatedAt: DateTime.now());
  }

  /// Keeps a pull from replacing items the user changed while it was running.
  /// Returns true if there were any.
  bool _dropEditedMeanwhile<T>(
      Map<String, T> toWrite, Map<String, T?> before, Box<T> box) {
    final int count = toWrite.length;
    toWrite.removeWhere(
        (String id, T _) => !identical(box.get(id), before[id]));
    return toWrite.length != count;
  }

  Future<void> syncEvent(EventModel event) async {
    await _takeOverIfEmpty();
    if (_eventsBox != null) await _eventsBox.put(event.id, event);
    await _forgetDeletions(_deletedEvents, <String>[event.id]);
    if (!await _canWriteItems()) { await _enqueuePendingSync(); return; }
    final payload = await _eventCloudPayload(event);
    if (payload == null) { await _enqueuePendingSync(); return; }
    _writeInBackground(_eventDoc(_authService.currentUser!.uid, event.id)
        .set(payload));
  }

  Future<void> syncHabit(HabitModel habit) async {
    await _takeOverIfEmpty();
    if (_habitsBox != null) await _habitsBox.put(habit.id, habit);
    await _forgetDeletions(_deletedHabits, <String>[habit.id]);
    if (!await _canWriteItems()) { await _enqueuePendingSync(); return; }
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
    if (!await _canWriteItems()) { await _enqueuePendingSync(); return; }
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
    if (!await _canWriteItems()) { await _enqueuePendingSync(); return; }
    _writeInBackground(
      _habitDoc(_authService.currentUser!.uid, id)
          .set(_deletionMarker(id, now))
          .then((_) => _forgetDeletions(_deletedHabits, <String>[id])),
    );
  }

  // ── Importing backup files ────────────────────────────────────────────────

  /// Saves the events that are new or newer than the local copy and returns how
  /// many there were. They are uploaded by the next [synchronize].
  Future<int> importEvents(List<EventModel> events) => _importItems<EventModel>(
        <EventModel>[
          for (final EventModel e in events)
            e.id.trim().isEmpty ? e.copyWith(id: const Uuid().v4()) : e,
        ],
        box: _eventsBox!,
        collection: 'events',
        deletedKind: _deletedEvents,
        idOf: (EventModel e) => e.id,
        updatedAtOf: (EventModel e) => e.updatedAt,
        fromCloud: (Map<String, dynamic> data) => _eventFromCloud(data),
        markEdited: (EventModel e) => e.copyWith(updatedAt: DateTime.now()),
      );

  Future<int> importHabits(List<HabitModel> habits) => _importItems<HabitModel>(
        <HabitModel>[
          for (final HabitModel h in habits)
            h.id.trim().isEmpty ? h.copyWith(id: const Uuid().v4()) : h,
        ],
        box: _habitsBox!,
        collection: 'habits',
        deletedKind: _deletedHabits,
        idOf: (HabitModel h) => h.id,
        updatedAtOf: (HabitModel h) => h.updatedAt,
        fromCloud: _habitFromCloud,
        markEdited: (HabitModel h) => h.copyWith(updatedAt: DateTime.now()),
        merge: _mergeHabits,
      );

  Future<int> _importItems<T>(
    List<T> items, {
    required Box<T> box,
    required String collection,
    required String deletedKind,
    required String Function(T) idOf,
    required DateTime Function(T) updatedAtOf,
    required Future<T?> Function(Map<String, dynamic>) fromCloud,
    required T Function(T) markEdited,
    T Function(T local, T imported)? merge,
  }) async {
    await _takeOverIfEmpty();
    // After a fresh start the cloud may hold newer versions that this device
    // does not know about, and which the import must not overwrite.
    final bool checkCloud = ignoresOlderCloudData && _canCloudSync();
    final Map<String, Map<String, dynamic>>? cloud =
        checkCloud ? await _readCollection(collection) : null;

    final Map<String, T> toSave = <String, T>{};
    for (final T item in items) {
      final String id = idOf(item);
      final T? local = toSave[id] ?? box.get(id);
      if (local != null) {
        final T merged = merge != null
            ? merge(local, item)
            : updatedAtOf(item).isAfter(updatedAtOf(local))
                ? item
                : local;
        if (!identical(merged, local)) toSave[id] = markEdited(merged);
        continue;
      }
      final Map<String, dynamic>? remote = cloud?[id];
      final bool remoteIsNewer = remote != null &&
          remote['deleted'] != true &&
          _isNewer(_cloudTime(remote), updatedAtOf(item));
      if (!checkCloud || (cloud != null && !remoteIsNewer)) {
        toSave[id] = markEdited(item);
        continue;
      }
      // Either the cloud version wins, or it is unknown. In that case keep the
      // backup's own time, so the next sync can compare the two.
      toSave[id] = (remoteIsNewer ? await fromCloud(remote) : null) ?? item;
    }
    if (toSave.isEmpty) return 0;

    // All at once: single saves would each write to disk, upload and rebuild.
    await box.putAll(toSave);
    await _forgetDeletions(deletedKind, toSave.keys);
    await _enqueuePendingSync();
    return toSave.length;
  }

  /// All documents by id, or null if they cannot be read right now.
  Future<Map<String, Map<String, dynamic>>?> _readCollection(
      String name) async {
    try {
      await _refreshEncryption();
      if (encryptionStatus == CloudEncryptionStatus.locked) return null;
      final snapshot = await _firestore!
          .collection('users')
          .doc(_authService.currentUser!.uid)
          .collection(name)
          .get(const GetOptions(source: Source.server))
          .timeout(_cloudTimeout);
      return <String, Map<String, dynamic>>{
        for (final doc in snapshot.docs) doc.id: doc.data(),
      };
    } catch (error) {
      debugPrint('Reading $name failed: $error');
      return null;
    }
  }

  bool get _hasPendingSync =>
      (_syncMetaBox?.get('pending_sync') as bool?) ?? false;

  bool _isReplaying = false;

  /// Retries an upload that failed or was not possible earlier.
  Future<void> replayPendingSync() async {
    // Not before the user has chosen what to do with local and cloud data.
    if (_isReplaying || !_hasPendingSync || !hasCompletedRestoreScreen) return;
    _isReplaying = true;
    try {
      final connectivity = await _connectivity.checkConnectivity();
      if (connectivity.every((e) => e == ConnectivityResult.none)) return;
      await _exclusive(() async {
        // Another sync may have taken care of it in the meantime.
        if (_hasPendingSync) await _synchronize();
      });
    } catch (e) {
      debugPrint('Pending sync replay failed: $e');
    } finally {
      _isReplaying = false;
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
      if (dataKey != null) 'keyId': _keyRecord!['keyId'],
      'payload': encrypted,
    };
  }

  // The document's own timestamp is used for updatedAt. The one inside the
  // payload has no time zone, so other zones would misread it.

  Future<EventModel?> _eventFromCloud(Map<String, dynamic> data,
      {EventModel? local}) async {
    final Map<String, dynamic>? json = await _readCloudItem(data);
    if (json == null) return null;
    final EventModel event =
        EventModel.fromMap(json).copyWith(updatedAt: _cloudTime(data));
    if (local == null || json.containsKey(EventFields.checklistDone)) {
      return event;
    }
    // Saved by a version that does not know about ticked items.
    return event.copyWith(
        checklistDone:
            local.checklistDone.where(event.checklist.contains).toList());
  }

  Future<HabitModel?> _habitFromCloud(Map<String, dynamic> data) async {
    final Map<String, dynamic>? json = await _readCloudItem(data);
    return json == null
        ? null
        : HabitModel.fromMap(json).copyWith(
            updatedAt: _cloudTime(data),
            hasDayLog: json[HabitFields.dayLog] != null);
  }

  /// In milliseconds, which is all that local storage keeps. Otherwise nearly
  /// every unchanged item would look newer in the cloud after a restart.
  static DateTime? _cloudTime(Map<String, dynamic> data) {
    final Timestamp? time = data['updatedAt'] as Timestamp?;
    return time == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(time.millisecondsSinceEpoch);
  }

  static bool _isNewer(DateTime? a, DateTime b) =>
      a != null && a.millisecondsSinceEpoch > b.millisecondsSinceEpoch;

  /// What the last pull saw in the cloud, by document path. Lets the push that
  /// follows skip items that are already there.
  final Map<String, ({int updatedAt, int encVersion, String? keyId})>
      _cloudVersions =
      <String, ({int updatedAt, int encVersion, String? keyId})>{};

  void _rememberCloudVersion(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data();
    final DateTime? time = _cloudTime(data);
    if (time == null || data['deleted'] == true) return;
    _cloudVersions[doc.reference.path] = (
      updatedAt: time.millisecondsSinceEpoch,
      encVersion: (data['encVersion'] as num?)?.toInt() ?? 0,
      keyId: data['keyId'] as String?,
    );
  }

  bool _isUpToDate(
      DocumentReference<Map<String, dynamic>> doc, DateTime updatedAt) {
    return _cloudVersions[doc.path] ==
        (
          updatedAt: updatedAt.millisecondsSinceEpoch,
          encVersion: _dataKey != null ? 3 : 2,
          // An item encrypted with an earlier key must be uploaded again.
          keyId: _dataKey != null ? _keyRecord!['keyId'] as String? : null,
        );
  }

  Future<Map<String, dynamic>?> _readCloudItem(
          Map<String, dynamic> data) async =>
      (data['encrypted'] as bool?) == true ? _decryptCloudPayload(data) : data;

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
      !_cloudSyncBlocked &&
      !_isDeletingAccount &&
      _firestore != null &&
      _authService.isSignedIn &&
      !hasOtherAccountData;

  /// Whether a single item may be uploaded right away. While locked, or before
  /// the account's encryption is known, that could make private data readable.
  /// While offline, the upload would wait and could then replace a newer
  /// version from another device; a full sync compares them first.
  Future<bool> _canWriteItems() async {
    if (!_canCloudSync() ||
        _encryptionCheckedFor != _authService.currentUser!.uid ||
        encryptionStatus == CloudEncryptionStatus.locked) {
      return false;
    }
    return !await _isOffline();
  }

  Future<bool> _isOffline() async {
    try {
      final List<ConnectivityResult> results =
          await _connectivity.checkConnectivity();
      return results.every((ConnectivityResult r) => r == ConnectivityResult.none);
    } catch (_) {
      return false; // Unknown, so just try.
    }
  }

  /// The account whose encryption settings were read since the app started.
  String? _encryptionCheckedFor;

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
      await batch.commit().timeout(_cloudTimeout);
    }
  }

}

// ── Data classes ───────────────────────────────────────────────────────────

/// A decrypted cloud document.
class _CloudItem {
  const _CloudItem(this.doc, this.updatedAt, this.json);

  final DocumentReference<Map<String, dynamic>> doc;
  final DateTime updatedAt;
  final Map<String, dynamic> json;
}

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
    this.failed = false,
  });

  final int eventsCount;
  final int habitsCount;

  /// True when it is unknown whether there is a backup.
  final bool failed;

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

