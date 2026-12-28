// Copied from version 1.4.3 for the tests. Only the imports differ.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import 'event_model.dart';
import 'habit_model.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';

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

  // Firestore allows up to 500 writes at once, but each item is also read.
  static const int _maxItemsPerTransaction = 100;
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

  /// Says that the user turned encryption off, with a proof that only a device
  /// with the key could write. A key that just vanished from the cloud, through
  /// a mistake or an attack, must not make devices upload readable data.
  static const String _encryptionOffField = 'encryptionOff';

  String get _keyRecordName => 'e2e_key_${_authService.currentUser?.uid}';
  String get _lockedFlagName => 'e2e_locked_${_authService.currentUser?.uid}';
  String get _missingFlagName => 'e2e_missing_${_authService.currentUser?.uid}';

  DocumentReference<Map<String, dynamic>> _profileDoc() {
    final String uid = _authService.currentUser!.uid;
    return _firestore!
        .collection('users').doc(uid).collection('profile').doc(uid);
  }

  /// The unlocked key on this device: {keyId, key, pending}. It is `pending`
  /// until the cloud is known to hold the matching wrapped key.
  Map<String, dynamic>? get _keyRecord =>
      (_syncMetaBox?.get(_keyRecordName) as Map?)?.cast<String, dynamic>();

  /// For the account [uid], or the one that is signed in.
  Future<void> _saveKeyRecord(String keyId, List<int> key,
      {required bool pending, String? uid}) async {
    await _syncMetaBox!.put(uid == null ? _keyRecordName : 'e2e_key_$uid',
        <String, dynamic>{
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
    if ((_syncMetaBox?.get(_missingFlagName) as bool?) ?? false) {
      return CloudEncryptionStatus.missing;
    }
    return _dataKey == null
        ? CloudEncryptionStatus.off
        : CloudEncryptionStatus.on;
  }

  /// Reads the encryption settings from the cloud and updates local state.
  /// Throws when the server cannot be reached: guessing could upload readable
  /// data to an encrypted account.
  Future<Map<String, dynamic>?> _refreshEncryption() async {
    final String uid = _authService.currentUser!.uid;
    final Map<String, dynamic> profile = await _readProfile(uid);
    final Map<String, dynamic>? config = _mapIn(profile, _encryptionField);
    // Taken now: another account may sign in while these are being saved.
    final String keyRecordName = _keyRecordName;
    final String lockedFlagName = _lockedFlagName;
    final String missingFlagName = _missingFlagName;
    final bool wasPaused = _syncMetaBox?.get(lockedFlagName) == true ||
        _syncMetaBox?.get(missingFlagName) == true;
    final Map<String, dynamic>? record = _keyRecord;
    // Not while encryption is just being turned on.
    final bool hasKey = record != null && record['pending'] != true;
    _encryptionCheckedFor = uid;

    if (config == null) {
      final Map<String, dynamic>? off = _mapIn(profile, _encryptionOffField);
      _saysTurnedOff = off != null;
      final bool turnedOff = !itemsWereMoved &&
          (hasKey
              ? off != null && await _provesOff(off, record)
              // Without the key the proof cannot be checked.
              : (!wasPaused && !_itemsWereEncrypted) || off != null);
      if (turnedOff && hasKey) await _syncMetaBox!.delete(keyRecordName);
      await _syncMetaBox?.put(missingFlagName, !turnedOff);
      await _syncMetaBox?.put(lockedFlagName, false);
      return null;
    }

    final bool matches = record != null && record['keyId'] == config['keyId'];
    if (matches && record['pending'] == true) {
      await _syncMetaBox!
          .put(keyRecordName, <String, dynamic>{...record, 'pending': false});
    }
    await _syncMetaBox?.put(lockedFlagName, !matches);
    await _syncMetaBox?.put(missingFlagName, false);
    return config;
  }

  /// Whether the cloud says that encryption was turned off, when last read.
  bool _saysTurnedOff = false;

  static Map<String, dynamic>? _mapIn(Map<String, dynamic> data, String key) =>
      (data[key] as Map?)?.cast<String, dynamic>();

  /// Throws if the server cannot be reached or the account is gone.
  Future<Map<String, dynamic>> _readProfile(String uid,
      [Transaction? transaction]) async {
    final snapshot = await (transaction == null
            ? _profileDoc().get(const GetOptions(source: Source.server))
            : transaction.get(_profileDoc()))
        .timeout(_cloudTimeout);
    // Every account has a profile. If it is missing, the account may have been
    // deleted on another device, and nothing may be uploaded to it again.
    if (!snapshot.exists) {
      await _authService.checkAccountExists().timeout(_cloudTimeout);
    }
    _requireSignedInAs(uid);
    return snapshot.data() ?? <String, dynamic>{};
  }

  void _requireSignedInAs(String uid) {
    if (_authService.currentUser?.uid != uid) {
      throw StateError('Another account signed in meanwhile.');
    }
  }

  Future<bool> _provesOff(
      Map<String, dynamic> off, Map<String, dynamic> record) async {
    final dynamic proof = off['proof'];
    if (off['keyId'] != record['keyId'] || proof is! Map) return false;
    return await _pinSecurityService.decryptWithKey(
            proof.cast<String, dynamic>(),
            base64Decode(record['key'] as String)) ==
        _offStatement(record['keyId'] as String);
  }

  static String _offStatement(String keyId) => 'encryption off: $keyId';

  Future<void> _uploadWrappedKey(
      String keyId, List<int> key, String passphrase) async {
    final String uid = _authService.currentUser!.uid;
    final Map<String, dynamic> wrapped =
        await _pinSecurityService.wrapKey(key, passphrase);
    await _changeEncryption(uid, keyId, <String, dynamic>{
      _encryptionField: <String, dynamic>{'keyId': keyId, ...wrapped},
      _encryptionOffField: FieldValue.delete(),
    });
  }

  /// Changes the profile of [uid], unless the account has another key than
  /// [keyId] by now. In a transaction, because a plain write is sent later if
  /// there is no connection, long after the user was told that it failed.
  ///
  /// Throws if somebody else has signed in before or after it.
  Future<void> _changeEncryption(
      String uid, String? keyId, Map<String, dynamic> data,
      {bool replaceAnyKey = false}) async {
    _requireSignedInAs(uid);
    final DocumentReference<Map<String, dynamic>> profile = _profileDoc();
    await _firestore!.runTransaction((Transaction transaction) async {
      final dynamic current = _mapIn(
          await _readProfile(uid, transaction), _encryptionField)?['keyId'];
      if (current != null && current != keyId && !replaceAnyKey) {
        throw StateError('The encryption of the account has changed.');
      }
      transaction.set(profile, data, SetOptions(merge: true));
    }, timeout: _cloudTimeout).timeout(_cloudTimeout);
    _requireSignedInAs(uid);
  }

  /// The key is needed for the proof, and unknown after a forgotten passphrase.
  /// Devices that still have it then ask the user.
  Future<void> _removeEncryptionConfig(String uid,
      {String? keyId, List<int>? key, bool replaceAnyKey = false}) async {
    await _changeEncryption(uid, keyId, <String, dynamic>{
      _encryptionField: FieldValue.delete(),
      _encryptionOffField: <String, dynamic>{
        'keyId': keyId,
        'proof': keyId == null || key == null
            ? null
            : await _pinSecurityService.encryptWithKey(
                _offStatement(keyId), key),
      },
    }, replaceAnyKey: replaceAnyKey);
  }

  /// Turns encryption on and re-uploads everything encrypted. Returns false if
  /// that did not finish; if [encryptionStatus] is then `on`, the remaining
  /// uploads are retried by the next sync.
  Future<bool> enableEncryption(String passphrase) =>
      _exclusive(() => _enableEncryption(passphrase));

  /// Throws if encryption was already on and [passphrase] could not be stored:
  /// only an earlier one is valid then.
  Future<bool> _enableEncryption(String passphrase) async {
    if (_syncMetaBox == null) return false;
    if (encryptionStatus == CloudEncryptionStatus.missing) {
      if (canPutKeyBack || !itemsWereMoved) return _putKeyBack(passphrase);
      // Not before there is a key: a sync would upload them readable.
      if (!_canCloudSync()) return false;
    } else {
      final bool synced = await _synchronize();
      // This device's key is already in the cloud: an earlier attempt only
      // seemed to fail, or another device put it back.
      if (encryptionStatus == CloudEncryptionStatus.on) {
        return _putKeyBack(passphrase);
      }
      // Only known since this sync.
      if (encryptionStatus == CloudEncryptionStatus.missing) {
        return _enableEncryption(passphrase);
      }
      if (!synced || encryptionStatus != CloudEncryptionStatus.off) return false;
    }
    try {
      if (await _refreshEncryption() != null) return false;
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

  /// Stores this device's key in the cloud again after it went missing there. If
  /// it is there already, only the passphrase is replaced, so that the last one
  /// typed is always valid. Throws if that fails while encryption is on.
  Future<bool> _putKeyBack(String passphrase) async {
    if (!_canCloudSync()) return false;
    try {
      await _refreshEncryption();
      final List<int>? key = _dataKey;
      if (encryptionStatus == CloudEncryptionStatus.locked || key == null) {
        return false;
      }
      await _uploadWrappedKey(_keyRecord!['keyId'] as String, key, passphrase);
    } catch (error) {
      debugPrint('Storing the key again failed: $error');
      if (encryptionStatus == CloudEncryptionStatus.on) rethrow;
      return false;
    }
    return _synchronize();
  }

  /// Whether the key is still on this device after it went missing in the cloud.
  bool get canPutKeyBack => _dataKey != null;

  /// Unlocks an encrypted account on a new device.
  Future<UnlockResult> unlockEncryption(String passphrase) =>
      _exclusive(() => _unlockEncryption(passphrase));

  Future<UnlockResult> _unlockEncryption(String passphrase) async {
    if (!_canCloudSync() || _syncMetaBox == null) {
      return UnlockResult.unavailable;
    }
    try {
      final String uid = _authService.currentUser!.uid;
      final Map<String, dynamic>? config = await _refreshEncryption();
      if (config == null) {
        return encryptionStatus == CloudEncryptionStatus.missing
            ? UnlockResult.unavailable
            : UnlockResult.success;
      }
      final List<int>? key =
          await _pinSecurityService.unwrapKey(config, passphrase);
      if (key == null) return UnlockResult.wrongPassphrase;
      _requireSignedInAs(uid);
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
  /// Only for when the user asked for it.
  Future<bool> disableEncryption() => _exclusive(_disableEncryption);

  Future<bool> _disableEncryption() async {
    if (!_canCloudSync()) return false;
    final String uid = _authService.currentUser!.uid;
    // Ignored items must be rewritten too: without the key they would be lost.
    final RestoreResult pulled =
        await _restoreAll(rewriteIgnored: true, evenIfKeyMissing: true);
    if (!_canCloudSync() || pulled.failed || pulled.locked) return false;
    if (_authService.currentUser!.uid != uid) return false;
    final List<int>? key = _dataKey;
    if (key == null) {
      if (encryptionStatus != CloudEncryptionStatus.missing) return true;
      // This device never had the key, so there is nothing to decrypt with.
      try {
        await _removeEncryptionConfig(uid);
        await _syncMetaBox!.put(_missingFlagName, false);
        await _setLocalItems(uid);
        return await _pushAll();
      } catch (error) {
        debugPrint('Disabling encryption failed: $error');
        return false;
      }
    }
    final String keyId = _keyRecord!['keyId'] as String;
    try {
      // A pending key is not used for encrypting.
      await _saveKeyRecord(keyId, key, pending: true);
      if (await _pushAll(turningOff: true)) {
        await _removeEncryptionConfig(uid, keyId: keyId, key: key);
        await Future.wait(<Future<void>>[
          _syncMetaBox!.delete(_keyRecordName),
          _syncMetaBox.put(_missingFlagName, false),
          _setLocalItems(uid),
        ]);
        return true;
      }
    } catch (error) {
      debugPrint('Disabling encryption failed: $error');
    }
    // Another account may have signed in while this was failing.
    await _saveKeyRecord(keyId, key, pending: false, uid: uid);
    await _enqueuePendingSync();
    return false;
  }

  /// For a forgotten passphrase: erases the unreadable cloud copy, turns
  /// encryption off and uploads what is on this device.
  Future<bool> resetEncryption() => _exclusive(_resetEncryption);

  Future<bool> _resetEncryption() async {
    if (!_canCloudSync()) return false;
    final String uid = _authService.currentUser!.uid;
    if (!await _clearCloudBackup()) return false;
    try {
      await _removeEncryptionConfig(uid, replaceAnyKey: true);
      await Future.wait(<Future<void>>[
        if (_syncMetaBox != null) ...<Future<void>>[
          _syncMetaBox.delete(_keyRecordName),
          _syncMetaBox.put(_lockedFlagName, false),
          _syncMetaBox.put(_missingFlagName, false),
        ],
        _setLocalItems(uid),
      ]);
      return await _pushAll();
    } catch (error) {
      debugPrint('Resetting encryption failed: $error');
      await _enqueuePendingSync();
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

  bool get _hasLocalDeletions =>
      _localDeletions(_deletedEvents).isNotEmpty ||
      _localDeletions(_deletedHabits).isNotEmpty;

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
      if (local != null &&
          !updatedAtOf(local).isAfter(remoteTime) &&
          !_wasImportedAfter(remoteTime, kind, id)) {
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

  Map<String, dynamic>? get _localItems => _pinSecurityService.localItemsRecord;

  /// Whether the items here are end-to-end encrypted in the cloud.
  bool get _itemsWereEncrypted => _localItems?['encrypted'] == true;

  /// Whether they were, in another account. Until the user has decided, they are
  /// not uploaded to this one without encryption: [encryptionStatus] is then
  /// `missing`, unless this account is encrypted as well.
  bool get itemsWereMoved => _localItems?['moved'] == true;

  /// Notes whose items are on this device. Null if they are a guest's.
  Future<void> _setLocalItems(String? uid,
          {bool encrypted = false, bool moved = false}) =>
      Future.wait(<Future<void>>[
        if (_syncMetaBox != null)
          uid == null
              ? _syncMetaBox.delete(_ownerName)
              : _syncMetaBox.put(_ownerName, uid),
        _pinSecurityService.saveLocalItemsRecord(<String, dynamic>{
          'uid': uid,
          'encrypted': encrypted,
          'moved': moved,
        }),
      ]);

  String? get _localOwner {
    final String? owner = (_syncMetaBox?.get(_ownerName) ??
        // After Android has restored a backup, only this is left.
        _localItems?['uid']) as String?;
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

  /// Whether the other account's cloud backup could be incomplete.
  bool get otherAccountMayHaveUnsyncedChanges =>
      _hasPendingSync ||
      _syncMetaBox?.get(_cloudClearedName) == true ||
      // The key on this phone may be the last one that can open the backup.
      _syncMetaBox?.get('e2e_missing_$_localOwner') == true ||
      // Unknown after Android has restored a backup.
      lastSyncedAt == null;

  /// Removes the other account's items from this device only.
  Future<void> removeOtherAccountData() => _exclusive(() async {
        if (!hasOtherAccountData) return;
        final String owner = _localOwner!;
        final bool wasEncrypted = _isEncryptedAccount(owner);
        final List<String> own = _addedMeanwhile;
        await _clearLocalData(keep: own);
        await _takeOver();
        if (own.isNotEmpty) await _enqueuePendingSync();
        // Whoever uses this phone now must not open that account's backup
        // without its passphrase.
        await _syncMetaBox?.deleteAll(<String>[
          'e2e_key_$owner',
          'e2e_locked_$owner',
        ]);
        // If its key is not in the cloud when it is used again, sync pauses
        // instead of going on without encryption.
        await _syncMetaBox?.put('e2e_missing_$owner', wasEncrypted);
      });

  /// Moves the other account's items into the account that is signed in.
  Future<void> adoptOtherAccountData() => _exclusive(() async {
        if (!hasOtherAccountData) return;
        final bool moved = itemsWereMoved || _isEncryptedAccount(_localOwner!);
        await _takeOver(moved: moved);
        await _enqueuePendingSync();
      });

  /// As far as this device knows.
  bool _isEncryptedAccount(String uid) =>
      (_localItems?['uid'] == uid && _itemsWereEncrypted) ||
      _syncMetaBox?.get('e2e_key_$uid') != null ||
      _syncMetaBox?.get('e2e_locked_$uid') == true ||
      _syncMetaBox?.get('e2e_missing_$uid') == true;

  /// The items that were added since the other account's were found, and belong
  /// to the one that is signed in.
  static const String _addedMeanwhileName = 'added_meanwhile';

  List<String> get _addedMeanwhile => <String>[
        for (final dynamic id
            in (_syncMetaBox?.get(_addedMeanwhileName) as List?) ?? <dynamic>[])
          if (_eventsBox!.containsKey(id) || _habitsBox!.containsKey(id))
            id as String,
      ];

  int get otherAccountItemCount => localItemCount - _addedMeanwhile.length;

  Future<void> _takeOver({bool moved = false}) async {
    if (_syncMetaBox == null) return;
    // Read again before anything is uploaded.
    _encryptionCheckedFor = null;
    final String uid = _authService.currentUser!.uid;
    final String? owner = _localOwner;
    // All started at once, so that nothing can be changed in between.
    await Future.wait(<Future<void>>[
      // Deletions that still have to be uploaded wait for their own account.
      for (final String kind in <String>[_deletedEvents, _deletedHabits]) ...[
        if (_localDeletions(kind).isNotEmpty)
          _syncMetaBox.put('${kind}_$owner', _syncMetaBox.get(kind)),
        _syncMetaBox.put(
            kind, _syncMetaBox.get('${kind}_$uid') ?? <String, String>{}),
        _syncMetaBox.delete('${kind}_$uid'),
      ],
      // These are about the previous account's cloud data.
      _syncMetaBox.deleteAll(<String>[
        _cloudClearedName,
        _addedMeanwhileName,
        'last_synced_at',
      ]),
      _syncMetaBox.put('pending_sync', _hasLocalDeletions),
      _setLocalItems(uid, moved: moved),
    ]);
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

  Future<void> _clearLocalData({List<String> keep = const <String>[]}) async {
    if (_eventsBox == null || _habitsBox == null) {
      return;
    }
    for (final Box<Object> box in <Box<Object>>[_eventsBox, _habitsBox]) {
      await box.deleteAll(
          box.keys.where((dynamic id) => !keep.contains(id)).toList());
    }
    if (itemsWereMoved) {
      // Nothing is left to decide about.
      await _setLocalItems(_localOwner);
      await _syncMetaBox?.put(_missingFlagName, false);
    }
    if (_syncMetaBox != null) {
      await _syncMetaBox.delete('last_synced_at');
      await _syncMetaBox.put('pending_sync', _hasLocalDeletions);
    }
    unawaited(DamagedBox.deleteCopies());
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
      // Otherwise the next refresh would upload everything again.
      await _clearPendingSync();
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
      final List<DocumentReference<Map<String, dynamic>>> docs =
          <DocumentReference<Map<String, dynamic>>>[
        for (final doc in snapshot.docs)
          if (!keepDeletionMarkers || _isNotDeleted(doc)) doc.reference,
      ];
      for (int i = 0; i < docs.length; i += _maxItemsPerTransaction) {
        await _firestore.runTransaction((Transaction transaction) async {
          // Another device may have replaced an item with a marker meanwhile.
          final List<DocumentSnapshot<Map<String, dynamic>>> current =
              await Future.wait(docs
                  .skip(i)
                  .take(_maxItemsPerTransaction)
                  .map(transaction.get));
          for (final DocumentSnapshot<Map<String, dynamic>> doc in current) {
            if (!keepDeletionMarkers || _isNotDeleted(doc)) {
              transaction.delete(doc.reference);
            }
          }
        }, timeout: _cloudTimeout).timeout(_cloudTimeout);
      }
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
          // Transactions are never sent later, unlike plain writes.
          Future<void> change(void Function(Transaction) write) => _firestore!
              .runTransaction((Transaction t) async => write(t),
                  timeout: _cloudTimeout)
              .timeout(_cloudTimeout);
          try {
            await change((Transaction t) => t.delete(profile));
            await deleteUser();
          } catch (_) {
            // Only if the account certainly exists: its deletion may have worked
            // although the answer was lost. Without a profile, the next sync
            // finds that out, and pauses if the account was encrypted.
            try {
              await _authService.checkAccountExists().timeout(_cloudTimeout);
              if (profileData != null) {
                await change((Transaction t) => t.set(profile, profileData));
              }
            } catch (error) {
              debugPrint('Profile not restored: $error');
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
    final bool moved = itemsWereMoved || _isEncryptedAccount(uid);
    await _syncMetaBox?.deleteAll(<String>[
      'e2e_key_$uid',
      'e2e_locked_$uid',
      'e2e_missing_$uid',
      'fresh_start_$uid',
      '$_restoreDonePrefix$uid',
      '${_deletedEvents}_$uid',
      '${_deletedHabits}_$uid',
    ]);
    if (!ownsLocalItems && !removeLocalItems) return;
    if (removeLocalItems) await _clearLocalData();
    _encryptionCheckedFor = null;
    await _setLocalItems(null, moved: moved && localItemCount > 0);
    await _syncMetaBox?.deleteAll(<String>[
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
          DocumentSnapshot<Map<String, dynamic>> doc) =>
      doc.data()?['deleted'] != true;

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
  Future<bool> _pushAll({bool turningOff = false}) async {
    if (!_canCloudSync()) {
      return false;
    }
    if (_eventsBox == null || _habitsBox == null) {
      return false;
    }
    final String uid = _authService.currentUser!.uid;
    // Another account may have signed in since the pull.
    if (_localOwner != uid) return false;
    final int requestsBefore = _syncRequests;
    try {
      final List<_CloudChange> changes = <_CloudChange>[
        ..._changesOf(_events),
        ..._changesOf(_habits),
        for (final _CloudItem item in _ignoredToRewrite)
          _CloudChange(
            item.doc,
            (Map<String, dynamic>? remote, _) async =>
                remote != null && _cloudTime(remote) == item.updatedAt
                    ? await _cloudPayload(item.doc.id, item.updatedAt, item.json)
                    : null,
          ),
      ];
      for (int i = 0; i < changes.length; i += _maxItemsPerTransaction) {
        await _commit(
            uid, changes.skip(i).take(_maxItemsPerTransaction).toList(),
            turningOff: turningOff);
      }
      _ignoredToRewrite.clear();
      _cloudVersions.clear();

      // Something may have changed, or failed to upload, during this push.
      if (_syncRequests == requestsBefore) await _clearPendingSync();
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

  /// What is not known to be in the cloud as it is here.
  Iterable<_CloudChange> _changesOf<T extends Object>(_ItemKind<T> kind) =>
      <String>{
        for (final T item in kind.box!.values)
          if (!_isUpToDate(kind.doc(kind.idOf(item)), kind.updatedAtOf(item)))
            kind.idOf(item),
        ..._localDeletions(kind.deletedName).keys,
      }.map((String id) => _changeOf(kind, id));

  _CloudChange _changeOf<T extends Object>(_ItemKind<T> kind, String id) =>
      _CloudChange(
        kind.doc(id),
        (Map<String, dynamic>? remote, List<Future<void> Function()> whenDone) =>
            _resolve(kind, id, remote, whenDone),
      );

  /// Writes [changes] in a transaction. So nothing in the cloud can change
  /// between comparing and writing, and without a connection it fails instead of
  /// being sent later, when it could replace something newer.
  ///
  /// Every item is read once more, also if the last pull did not find it: since
  /// then another device may have uploaded it, or a marker that it was deleted.
  /// The profile is read as well, as the account may have been deleted or its
  /// encryption changed in the meantime.
  Future<void> _commit(String uid, List<_CloudChange> changes,
      {bool turningOff = false}) async {
    final List<Future<void> Function()> whenDone = <Future<void> Function()>[];
    await _firestore!.runTransaction((Transaction transaction) async {
      // This runs again if another device changed something meanwhile.
      whenDone.clear();
      await _requireSameEncryption(uid, transaction, turningOff: turningOff);
      final List<DocumentSnapshot<Map<String, dynamic>>> remote =
          await Future.wait(
              changes.map((_CloudChange c) => transaction.get(c.doc)));
      final List<Map<String, dynamic>?> toWrite = <Map<String, dynamic>?>[
        for (int i = 0; i < changes.length; i++)
          await changes[i].resolve(remote[i].data(), whenDone),
      ];
      _requireSignedInAs(uid);
      for (int i = 0; i < changes.length; i++) {
        final Map<String, dynamic>? data = toWrite[i];
        if (data != null) transaction.set(changes[i].doc, data);
      }
    }, timeout: _cloudTimeout).timeout(_cloudTimeout);
    for (final Future<void> Function() action in whenDone) {
      await action();
    }
  }

  /// Compares an item with its cloud copy. Returns what to write to the cloud,
  /// or null for nothing, and adds to [whenDone] what then changes here.
  Future<Map<String, dynamic>?> _resolve<T extends Object>(
    _ItemKind<T> kind,
    String id,
    Map<String, dynamic>? remote,
    List<Future<void> Function()> whenDone,
  ) async {
    final Box<T> box = kind.box!;
    final T? local = box.get(id);
    final DateTime? deletedAt = _localDeletions(kind.deletedName)[id];
    final DateTime? changedAt =
        local != null ? kind.updatedAtOf(local) : deletedAt;
    // Neither here nor deleted here, for example after a fresh start.
    if (changedAt == null) return null;

    void saveHere(T? item) => whenDone.add(() async {
          // If it was changed again meanwhile, that upload is still to come.
          if (!identical(box.get(id), local) ||
              _localDeletions(kind.deletedName)[id] != deletedAt) {
            return;
          }
          await (item == null ? box.delete(id) : box.put(id, item));
          await _forgetDeletions(kind.deletedName, <String>[id]);
        });

    final DateTime? remoteTime = remote == null ? null : _cloudTime(remote);
    final bool remoteIsNewer = _isNewer(remoteTime, changedAt);
    final bool isSameTime = remoteTime != null &&
        !remoteIsNewer &&
        !_isNewer(changedAt, remoteTime);

    final bool isMarker = remote?['deleted'] == true;
    if (isMarker && (remoteIsNewer || isSameTime)) {
      // Imported while this was running: left to the next pull.
      if (local != null &&
          _wasImportedAfter(remoteTime!, kind.deletedName, id)) {
        return null;
      }
      saveHere(null);
      return null;
    }
    final T? remoteItem = remote == null || isMarker || isSameTime
        ? null
        : await kind.fromCloud(remote, local);

    if (local == null) {
      saveHere(remoteIsNewer ? remoteItem : null);
      return remoteIsNewer ? null : _deletionMarker(id, changedAt);
    }
    if (remote != null && _versionOf(remote) == _versionFor(changedAt)) {
      return null; // Already there.
    }
    // Newer, but encrypted with a key that this device does not have.
    if (remoteIsNewer && remoteItem == null) return null;

    final T merged = remoteItem == null ? local : kind.merge(local, remoteItem);
    final DateTime mergedAt = kind.updatedAtOf(merged);
    // A copy, because it now belongs to this version.
    if (!identical(merged, local)) saveHere(kind.withTime(merged, mergedAt));
    return identical(merged, remoteItem)
        ? null
        : _cloudPayload(id, mergedAt, kind.toJson(merged));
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

  Future<RestoreResult> _restoreAll(
      {bool rewriteIgnored = false, bool evenIfKeyMissing = false}) async {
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
      final CloudEncryptionStatus encryption = encryptionStatus;
      if (encryption.pausesSync &&
          !(evenIfKeyMissing && encryption == CloudEncryptionStatus.missing)) {
        // What is added until then belongs to this account too, and must not go
        // to another one without asking.
        await _setLocalItems(uid, encrypted: true, moved: itemsWereMoved);
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, locked: true);
      }

      // From here on this device's items and the account's are the same set.
      await _setLocalItems(uid,
          encrypted: encryption != CloudEncryptionStatus.off,
          // Undecided until the user has turned encryption off for good.
          moved: itemsWereMoved && _dataKey == null);

      // Fetch both collections in parallel
      final results = await Future.wait([
        for (final String name in <String>['events', 'habits'])
          _firestore!.collection('users').doc(uid).collection(name)
              .get(const GetOptions(source: Source.server)),
      ]).timeout(_cloudTimeout);
      _requireSignedInAs(uid);
      // Turning encryption off, or resetting it, leaves no encrypted items. So
      // the key has vanished, which this device could not know.
      if (encryption == CloudEncryptionStatus.off &&
          !_saysTurnedOff &&
          results.any((snapshot) => snapshot.docs
              .any((doc) =>
                  _isNotDeleted(doc) && doc.data()['encVersion'] == 3))) {
        await Future.wait(<Future<void>>[
          if (_syncMetaBox != null) _syncMetaBox.put(_missingFlagName, true),
          _setLocalItems(uid, encrypted: true, moved: itemsWereMoved),
        ]);
        if (!evenIfKeyMissing) {
          return const RestoreResult(
              restored: 0, decryptionFailures: 0, locked: true);
        }
      }
      final eventsSnapshot = results[0];
      final habitsSnapshot = results[1];
      await _keepImported(
          eventsSnapshot, _events, _importedEvents, _eventWithTime);
      await _keepImported(
          habitsSnapshot, _habits, _importedHabits, _habitWithTime);

      // OPTIMIZATION: Batch write events instead of individual puts (10x faster)
      final Map<String, DateTime> deletedEvents = _localDeletions(_deletedEvents);
      final Map<String, EventModel> eventsToWrite = {};
      final Map<String, EventModel?> eventsBefore = {};
      // Changes that never reached the cloud, or were replaced there by an older
      // version that another device sent late.
      bool cloudIsBehind = false;
      for (final doc in eventsSnapshot.docs.where(_isUsableDoc)) {
        final remoteData = doc.data();
        _rememberCloudVersion(doc);
        final DateTime? changedHere =
            _eventsBox.get(remoteData['id'])?.updatedAt;
        cloudIsBehind |= changedHere != null &&
            _isNewer(changedHere, _cloudTime(remoteData) ?? DateTime(1970));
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
      for (final doc in habitsSnapshot.docs.where(_isUsableDoc)) {
        final remoteData = doc.data();
        _rememberCloudVersion(doc);
        final DateTime? changedHere =
            _habitsBox.get(remoteData['id'])?.updatedAt;
        cloudIsBehind |= changedHere != null &&
            _isNewer(changedHere, _cloudTime(remoteData) ?? DateTime(1970));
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
        restoredHabits++;
        if (!identical(merged, remoteHabit)) {
          // Left to the push. If each device saved its own result here, they
          // could have different ones with the same time.
          mergedAny = true;
          continue;
        }
        // A copy, because it now belongs to this version.
        habitsToWrite[remoteHabit.id] = merged.copyWith();
        habitsBefore[remoteHabit.id] = local;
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

      // After clearing the backup here, that waits until something changes.
      if (_syncMetaBox?.get(_cloudClearedName) != true) {
        cloudIsBehind |= _isMissingInCloud(_events) || _isMissingInCloud(_habits);
      }
      if (mergedAny || cloudIsBehind || _hasOutdatedEncryption(uid)) {
        await _enqueuePendingSync();
      }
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

  /// False for documents that no version of the app writes. The app could not
  /// start again with such an item.
  static bool _isUsableDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      doc.data()['id'] == doc.id && _isUsableId(doc.id);

  bool _isMissingInCloud<T extends Object>(_ItemKind<T> kind) =>
      kind.box!.values.any((T e) =>
          !_cloudVersions.containsKey(kind.doc(kind.idOf(e)).path));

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
        // Not the current time: nobody has edited the habit now, and that would
        // win over a real edit or deletion which another device made before.
        : merged.copyWith(
            updatedAt: newer.updatedAt.add(const Duration(milliseconds: 1)));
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

  Future<void> syncEvent(EventModel event) =>
      _changeItem(_events, event.id, event);

  Future<void> syncHabit(HabitModel habit) =>
      _changeItem(_habits, habit.id, habit);

  Future<void> deleteEvent(String id) =>
      _changeItem<EventModel>(_events, id, null);

  Future<void> deleteHabit(String id) =>
      _changeItem<HabitModel>(_habits, id, null);

  /// A time just after the one of the version that was changed. Random, so that
  /// two devices do not give different versions the same time, and later than the
  /// one millisecond of [_mergeHabits].
  static DateTime _justAfter(DateTime time) =>
      time.add(Duration(milliseconds: 2 + math.Random().nextInt(50)));

  /// Saves [item], or deletes what is there if it is null, and uploads that in
  /// the background.
  ///
  /// Everything is started without waiting in between. Hive then has it in
  /// memory right away, so a second change in the same moment builds on this one.
  Future<void> _changeItem<T extends Object>(
      _ItemKind<T> kind, String id, T? item) async {
    final Box<T>? box = kind.box;
    if (box == null) return;
    final T? before = box.get(id);
    // The clock may have been set back, or be behind that of another device. A
    // change must still count as newer than what it changed.
    DateTime time = item == null ? DateTime.now() : kind.updatedAtOf(item);
    if (before != null && !_isNewer(time, kind.updatedAtOf(before))) {
      time = _justAfter(kind.updatedAtOf(before));
    }
    final List<String> added = _addedMeanwhile;
    // Deleting an item of another account only removes it from this device.
    final bool recordDeletion = item == null && !hasOtherAccountData;
    final List<Future<void>> saving = <Future<void>>[
      _takeOverIfEmpty(),
      _beginItemWrite(),
      if (item != null && before == null && hasOtherAccountData)
        _syncMetaBox!.put(_addedMeanwhileName, <String>[...added, id]),
      if (item == null)
        box.delete(id)
      else
        box.put(id, kind.withTime(item, time)),
      if (recordDeletion)
        _saveLocalDeletions(kind.deletedName, <String, DateTime>{
          ..._localDeletions(kind.deletedName),
          id: time,
        })
      else
        _forgetDeletions(kind.deletedName, <String>[id]),
    ];
    _uploadInBackground(kind, id);
    await Future.wait(saving);
  }

  // ── Importing backup files ────────────────────────────────────────────────

  // Imported items keep the time of the file, so that a newer edit on another
  // device wins at the next sync.

  /// Saves the events that are new or newer than the local copy and returns how
  /// many there were. They are uploaded by the next [synchronize].
  Future<int> importEvents(List<EventModel> events) =>
      _importItems<EventModel>(
        _withUsableIds(events, _eventContent, (EventModel e) => e.id,
            (EventModel e, String id) => e.copyWith(id: id)),
        box: _eventsBox!,
        deletedKind: _deletedEvents,
        importedKind: _importedEvents,
        idOf: (EventModel e) => e.id,
        contentOf: _eventContent,
        updatedAtOf: (EventModel e) => e.updatedAt,
        withTime: _eventWithTime,
        merge: (EventModel newer, EventModel older) => newer,
      );

  Future<int> importHabits(List<HabitModel> habits) =>
      _importItems<HabitModel>(
        _withUsableIds(
            <HabitModel>[
              // Works out the streaks again, and drops repeated days.
              for (final HabitModel h in habits)
                h.withCheckIns(h.checkIns).copyWith(hasDayLog: h.hasDayLog),
            ],
            _habitContent,
            (HabitModel h) => h.id,
            (HabitModel h, String id) =>
                h.copyWith(id: id, hasDayLog: h.hasDayLog)),
        box: _habitsBox!,
        deletedKind: _deletedHabits,
        importedKind: _importedHabits,
        idOf: (HabitModel h) => h.id,
        contentOf: _habitContent,
        updatedAtOf: (HabitModel h) => h.updatedAt,
        withTime: _habitWithTime,
        merge: (HabitModel newer, HabitModel older) =>
            newer.mergedWith(older),
      );

  static EventModel _eventWithTime(EventModel e, DateTime at) =>
      e.copyWith(updatedAt: at);

  static HabitModel _habitWithTime(HabitModel h, DateTime at) =>
      h.copyWith(updatedAt: at, hasDayLog: h.hasDayLog);

  static String _eventContent(EventModel e) => jsonEncode(e.toJson()
    ..remove(EventFields.id)
    ..remove(EventFields.createdAt)
    ..remove(EventFields.updatedAt));

  /// Without the check-ins, which are merged.
  static String _habitContent(HabitModel h) =>
      jsonEncode(<dynamic>[h.title, h.color, h.emoji]);

  /// Whether [id] can be the name of a Firestore document and a key in local
  /// storage. Others would make every later sync or start of the app fail.
  static bool _isUsableId(String id) =>
      id.trim().isNotEmpty &&
      !id.contains('/') &&
      id != '.' &&
      id != '..' &&
      !RegExp(r'^__.*__$').hasMatch(id) &&
      utf8.encode(id).length <= 255;

  /// Replaces ids that cannot be used. The new ones are the same each time, so
  /// that importing a file twice adds nothing.
  static List<T> _withUsableIds<T>(
    List<T> items,
    String Function(T) contentOf,
    String Function(T) idOf,
    T Function(T, String) withId,
  ) {
    // Items without an id are numbered, as several can look the same.
    final Map<String, int> alike = <String, int>{};
    return items.map((T item) {
      String source = idOf(item);
      if (_isUsableId(source)) return item;
      if (source.trim().isEmpty) {
        source = contentOf(item);
        source += '${alike.update(source, (int n) => n + 1, ifAbsent: () => 0)}';
      }
      return withId(item, const Uuid().v5(Namespace.url.value, source));
    }).toList();
  }

  Future<int> _importItems<T>(
    List<T> items, {
    required Box<T> box,
    required String deletedKind,
    required String importedKind,
    required String Function(T) idOf,
    required String Function(T) contentOf,
    required DateTime Function(T) updatedAtOf,
    required T Function(T, DateTime) withTime,
    required T Function(T newer, T older) merge,
  }) async {
    final DateTime now = DateTime.now();
    final Map<String, DateTime> deletions = _localDeletions(deletedKind);
    final Map<String, T> toSave = <String, T>{};
    for (final T read in items) {
      final String id = idOf(read);
      // A time in the future would win over every edit until then.
      final T item = updatedAtOf(read).isAfter(now) ? withTime(read, now) : read;
      final T? local = toSave[id] ?? box.get(id);
      if (local == null) {
        // Newer than a deletion that has not been uploaded yet, as in
        // [_keepImported]. Otherwise the version before it would come back.
        final DateTime? deletedAt = deletions[id];
        toSave[id] =
            deletedAt == null || _isNewer(updatedAtOf(item), deletedAt)
                ? item
                : withTime(
                    item, deletedAt.add(const Duration(milliseconds: 1)));
      } else {
        final int fileTime = updatedAtOf(item).millisecondsSinceEpoch;
        final int localTime = updatedAtOf(local).millisecondsSinceEpoch;
        // With the same time but other content, it was edited in the file.
        final bool useFile =
            fileTime >= localTime && contentOf(item) != contentOf(local);
        final T merged = useFile ? merge(item, local) : merge(local, item);
        if (identical(merged, local)) continue;
        // An edit or a merge is only just newer than what it is based on, so
        // that it does not win over later edits on other devices.
        toSave[id] = identical(merged, item) && fileTime > localTime
            ? item
            : withTime(
                merged,
                _justAfter(DateTime.fromMillisecondsSinceEpoch(
                    math.max(fileTime, localTime))));
      }
    }
    if (toSave.isEmpty) return 0;

    final List<String> added = <String>[
      ..._addedMeanwhile,
      for (final String id in toSave.keys)
        if (!box.containsKey(id)) id,
    ];
    // Without waiting in between, as in [_changeItem], and not for a sync that is
    // running: that notices what has changed, and leaves it to the next one.
    await Future.wait(<Future<void>>[
      _takeOverIfEmpty(),
      _enqueuePendingSync(),
      if (hasOtherAccountData) _syncMetaBox!.put(_addedMeanwhileName, added),
      _saveLocalDeletions(importedKind, <String, DateTime>{
        ..._localDeletions(importedKind),
        for (final String id in toSave.keys) id: now,
      }),
      // All at once: single saves would each write to disk, upload and rebuild.
      box.putAll(toSave),
      _forgetDeletions(deletedKind, toSave.keys),
    ]);
    return toSave.length;
  }

  // An import also brings back items that were deleted. As they keep their old
  // time, the next pull has to know about them: {id: time of the import}.
  static const String _importedEvents = 'imported_events';
  static const String _importedHabits = 'imported_habits';

  /// Whether an item was imported again after it had been deleted at [deletedAt].
  bool _wasImportedAfter(DateTime deletedAt, String deletedKind, String id) {
    final DateTime? importedAt = _localDeletions(
        deletedKind == _deletedEvents ? _importedEvents : _importedHabits)[id];
    return importedAt != null && !_isNewer(deletedAt, importedAt);
  }

  /// Makes imported items newer than a deletion from before the import, but not
  /// than an edit that another device made since and has not uploaded yet.
  Future<void> _keepImported<T extends Object>(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    _ItemKind<T> kind,
    String importedKind,
    T Function(T, DateTime) withTime,
  ) async {
    final Map<String, DateTime> imported = _localDeletions(importedKind);
    if (imported.isEmpty) return;
    for (final doc in snapshot.docs) {
      final Map<String, dynamic> remote = doc.data();
      final DateTime? importedAt = imported[remote['id']];
      final DateTime? deletedAt =
          remote['deleted'] == true ? _cloudTime(remote) : null;
      final T? item = kind.box!.get(remote['id']);
      if (importedAt != null &&
          deletedAt != null &&
          item != null &&
          !_isNewer(deletedAt, importedAt) &&
          !_isNewer(kind.updatedAtOf(item), deletedAt)) {
        await kind.box!.put(
            remote['id'],
            withTime(
                item, deletedAt.add(const Duration(milliseconds: 1))));
      }
    }
    await _forgetDeletions(importedKind, imported.keys);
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

  Future<Map<String, dynamic>> _cloudPayload(
      String id, DateTime updatedAt, Map<String, dynamic> json) async {
    final List<int>? dataKey = _dataKey;
    final Map<String, String>? encrypted = dataKey != null
        ? await _pinSecurityService.encryptWithKey(jsonEncode(json), dataKey)
        : await _pinSecurityService.encryptStringWithPassphrase(
            jsonEncode(json),
            _cloudPassphrase(),
            salt: _cloudSalt,
          );
    if (encrypted == null) throw StateError('An item could not be encrypted.');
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
    if (json == null || !_isAboutItself(data, json)) return null;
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
    return json == null || !_isAboutItself(data, json)
        ? null
        : HabitModel.fromMap(json).copyWith(
            updatedAt: _cloudTime(data),
            hasDayLog: json[HabitFields.dayLog] != null);
  }

  /// False for contents that were moved here from another item. They would
  /// replace that one, and make every later sync fail.
  static bool _isAboutItself(
          Map<String, dynamic> data, Map<String, dynamic> json) =>
      data['id'] == json['id'];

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
  final Map<String, _CloudVersion> _cloudVersions = <String, _CloudVersion>{};

  void _rememberCloudVersion(
          QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _cloudVersions[doc.reference.path] = _versionOf(doc.data());

  static _CloudVersion _versionOf(Map<String, dynamic> data) => (
        updatedAt: _cloudTime(data)?.millisecondsSinceEpoch ?? 0,
        // 0 for deletion markers, so that they never look like an item.
        encVersion: (data['encVersion'] as num?)?.toInt() ?? 0,
        keyId: data['keyId'] as String?,
      );

  /// How an item changed at [updatedAt] would be uploaded now.
  _CloudVersion _versionFor(DateTime updatedAt) => (
        updatedAt: updatedAt.millisecondsSinceEpoch,
        encVersion: _dataKey != null ? 3 : 2,
        // An item encrypted with an earlier key must be uploaded again.
        keyId: _dataKey != null ? _keyRecord!['keyId'] as String? : null,
      );

  bool _isUpToDate(
          DocumentReference<Map<String, dynamic>> doc, DateTime updatedAt) =>
      _cloudVersions[doc.path] == _versionFor(updatedAt);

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
      // Also while encryption is being turned off, which makes the key pending.
      final String? key = _keyRecord?['key'] as String?;
      if (key == null) return null;
      clear =
          await _pinSecurityService.decryptWithKey(payload, base64Decode(key));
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
  Future<bool> _canWriteItems() async {
    if (!_canCloudSync() ||
        _encryptionCheckedFor != _authService.currentUser!.uid ||
        encryptionStatus.pausesSync) {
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

  /// Uploads what this device has for [id] when its turn comes, which can be a
  /// later version than now. Takes turns with whole syncs, as each could
  /// otherwise replace what the other has just written.
  void _uploadInBackground<T extends Object>(_ItemKind<T> kind, String id) {
    final String? uid = _authService.currentUser?.uid;
    final int failuresBefore = _failedItemWrites;
    final String name = '${kind.deletedName} $id';
    final Object turn = _lastTurnOf[name] = Object();
    unawaited(_exclusive(() async {
      // Changed again since, so the upload for that takes care of it.
      if (_lastTurnOf[name] != turn) return _endItemWrite();
      _lastTurnOf.remove(name);
      try {
        // Without a connection every item would wait for the timeout.
        if (_failedItemWrites != failuresBefore ||
            _authService.currentUser?.uid != uid ||
            !await _canWriteItems()) {
          return await _failItemWrite();
        }
        // The backup was cleared here, so the other items are missing as well.
        if (_syncMetaBox?.get(_cloudClearedName) == true) {
          if (!await _synchronize()) return await _failItemWrite();
        } else {
          await _commit(uid!, <_CloudChange>[_changeOf(kind, id)]);
          // It works again, so also upload what failed before.
          if (_hasPendingSync &&
              !_pendingForItemsOnly &&
              hasCompletedRestoreScreen) {
            await _synchronize();
          } else {
            await _setLastSyncedNow();
          }
        }
        await _endItemWrite();
      } catch (error) {
        debugPrint('Cloud write failed: $error');
        await _failItemWrite();
      }
    }));
  }

  final Map<String, Object> _lastTurnOf = <String, Object>{};

  /// Another device may have changed the encryption since the last sync. Throws
  /// if items would not be encrypted the way the account now requires. While
  /// [turningOff], the cloud still has the key that is about to be removed.
  Future<void> _requireSameEncryption(String uid, Transaction transaction,
      {required bool turningOff}) async {
    final Object? cloudKeyId = _mapIn(
        await _readProfile(uid, transaction), _encryptionField)?['keyId'];
    if (cloudKeyId != _versionFor(DateTime(1970)).keyId &&
        !(turningOff && cloudKeyId == _keyRecord?['keyId'])) {
      throw StateError('The encryption of the account has changed.');
    }
  }

  // The app can be closed at any point between saving an item and its arrival in
  // the cloud. So a sync counts as pending from before the item is saved until
  // the server has confirmed it.

  int _itemWrites = 0;
  int _failedItemWrites = 0;

  @visibleForTesting
  bool get isUploadingItems => _itemWrites > 0;

  /// Whether a sync is only pending because of [_itemWrites].
  bool _pendingForItemsOnly = false;

  Future<void> _beginItemWrite() async {
    _itemWrites++;
    if (_hasPendingSync) return;
    _pendingForItemsOnly = true;
    await _syncMetaBox?.put('pending_sync', true);
  }

  Future<void> _endItemWrite() async {
    _itemWrites--;
    if (_itemWrites == 0 && _pendingForItemsOnly) await _clearPendingSync();
  }

  /// Leaves the item to the next full sync.
  Future<void> _failItemWrite() async {
    _itemWrites--;
    _failedItemWrites++;
    await _enqueuePendingSync();
  }

  Future<void> _setLastSyncedNow() async {
    await _syncMetaBox?.put(
        'last_synced_at', DateTime.now().toUtc().toIso8601String());
  }

  /// Counts everything that asked for a sync, so that a push can tell whether
  /// that happened while it was running.
  int _syncRequests = 0;

  Future<void> _enqueuePendingSync() async {
    _syncRequests++;
    _pendingForItemsOnly = false;
    await _syncMetaBox?.put('pending_sync', true);
  }

  Future<void> _clearPendingSync() async {
    // Uploads that are still under way end it themselves.
    _pendingForItemsOnly = _itemWrites > 0;
    if (!_pendingForItemsOnly) await _syncMetaBox?.put('pending_sync', false);
  }

  late final _ItemKind<EventModel> _events = _ItemKind<EventModel>(
    box: _eventsBox,
    deletedName: _deletedEvents,
    doc: (String id) => _eventDoc(_authService.currentUser!.uid, id),
    idOf: (EventModel e) => e.id,
    updatedAtOf: (EventModel e) => e.updatedAt,
    withTime: (EventModel e, DateTime time) => e.copyWith(updatedAt: time),
    toJson: (EventModel e) => e.toJson(),
    fromCloud: (Map<String, dynamic> data, EventModel? local) =>
        _eventFromCloud(data, local: local),
    merge: (EventModel local, EventModel remote) =>
        _isNewer(remote.updatedAt, local.updatedAt) ? remote : local,
  );

  late final _ItemKind<HabitModel> _habits = _ItemKind<HabitModel>(
    box: _habitsBox,
    deletedName: _deletedHabits,
    doc: (String id) => _habitDoc(_authService.currentUser!.uid, id),
    idOf: (HabitModel h) => h.id,
    updatedAtOf: (HabitModel h) => h.updatedAt,
    withTime: (HabitModel h, DateTime time) => h.copyWith(updatedAt: time),
    toJson: (HabitModel h) => h.toJson(),
    fromCloud: (Map<String, dynamic> data, _) => _habitFromCloud(data),
    merge: _mergeHabits,
  );

  DocumentReference<Map<String, dynamic>> _eventDoc(String uid, String id) =>
      _firestore!.collection('users').doc(uid).collection('events').doc(id);

  DocumentReference<Map<String, dynamic>> _habitDoc(String uid, String id) =>
      _firestore!.collection('users').doc(uid).collection('habits').doc(id);

}

// ── Data classes ───────────────────────────────────────────────────────────

/// What differs between events and habits.
class _ItemKind<T extends Object> {
  const _ItemKind({
    required this.box,
    required this.deletedName,
    required this.doc,
    required this.idOf,
    required this.updatedAtOf,
    required this.withTime,
    required this.toJson,
    required this.fromCloud,
    required this.merge,
  });

  final Box<T>? box;
  final String deletedName;
  final DocumentReference<Map<String, dynamic>> Function(String id) doc;
  final String Function(T) idOf;
  final DateTime Function(T) updatedAtOf;
  final T Function(T, DateTime) withTime;
  final Map<String, dynamic> Function(T) toJson;
  final Future<T?> Function(Map<String, dynamic> data, T? local) fromCloud;

  /// Returns one of the two itself if it already has everything.
  final T Function(T local, T remote) merge;
}

/// A document to bring up to date. [resolve] gets what it holds now and returns
/// what to write, or null for nothing.
class _CloudChange {
  const _CloudChange(this.doc, this.resolve);

  final DocumentReference<Map<String, dynamic>> doc;
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic>? remote,
      List<Future<void> Function()> whenDone) resolve;
}

/// The state of a cloud document, without its contents.
typedef _CloudVersion = ({int updatedAt, int encVersion, String? keyId});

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

  /// The account was encrypted, but its key is gone from the cloud and nothing
  /// proves that the user turned encryption off. The user has to decide.
  missing;

  /// Whether nothing is synced until the user has done something.
  bool get pausesSync => this == locked || this == missing;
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

