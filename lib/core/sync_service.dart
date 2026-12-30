import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../features/care/models/care_task.dart';
import '../features/events/models/event_model.dart';
import '../features/events/services/event_choices.dart';
import '../features/folders/models/folder.dart';
import '../features/habits/models/habit_model.dart';
import '../features/share/share_store.dart';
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
    foldersBox: Hive.isBoxOpen(HiveBoxes.folders)
        ? Hive.box<Folder>(HiveBoxes.folders)
        : null,
    careBox: Hive.isBoxOpen(HiveBoxes.care)
        ? Hive.box<CareTask>(HiveBoxes.care)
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
    required Box<Folder>? foldersBox,
    required Box<CareTask>? careBox,
    required Box<dynamic>? syncMetaBox,
    required Connectivity connectivity,
  })  : _authService = authService,
        _pinSecurityService = pinSecurityService,
        _firestore = firestore,
        _eventsBox = eventsBox,
        _habitsBox = habitsBox,
        _foldersBox = foldersBox,
        _careBox = careBox,
        _syncMetaBox = syncMetaBox,
        _connectivity = connectivity;

  final AuthService _authService;
  final PinSecurityService _pinSecurityService;
  final FirebaseFirestore? _firestore;
  final Box<EventModel>? _eventsBox;
  final Box<HabitModel>? _habitsBox;
  final Box<Folder>? _foldersBox;
  final Box<CareTask>? _careBox;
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

  /// The unlocked key on this device: {keyId, key, pending, converting}. It is
  /// `pending` until the cloud is known to hold the matching wrapped key. For
  /// `converting`, see [_isUnprotected].
  Map<String, dynamic>? get _keyRecord =>
      (_syncMetaBox?.get(_keyRecordName) as Map?)?.cast<String, dynamic>();

  /// The key from before encryption was turned off on another device, kept until
  /// this one has read what an older version of the app left encrypted with it.
  Map<String, dynamic>? get _oldKeyRecord =>
      (_syncMetaBox?.get('e2e_old_key_${_authService.currentUser?.uid}')
              as Map?)
          ?.cast<String, dynamic>();

  Future<void> _forgetOldKey() async {
    if (_oldKeyRecord == null) return;
    await _syncMetaBox!.delete('e2e_old_key_${_authService.currentUser!.uid}');
  }

  /// For the account [uid], or the one that is signed in.
  Future<void> _saveKeyRecord(String keyId, List<int> key,
      {required bool pending, bool converting = false, String? uid}) async {
    await _syncMetaBox!.put(uid == null ? _keyRecordName : 'e2e_key_$uid',
        <String, dynamic>{
      'keyId': keyId,
      'key': base64Encode(key),
      'pending': pending,
      if (converting) 'converting': true,
    });
  }

  /// Whether [data] could have been written by somebody who has the password of
  /// the account but not the passphrase, although this account is encrypted. Such
  /// an item must neither add nor replace anything here, or it would then even be
  /// encrypted with the real key. It stays in the cloud and is counted.
  ///
  /// Devices that have the item upload it again with the key. An older version of
  /// the app that turns encryption on leaves behind what it does not know. If no
  /// device has that any more, nothing in it tells it from a forged one, also not
  /// its time. So the user decides, see [takeUnprotectedItems].
  ///
  /// While this device itself turns encryption on or off, items are still in the
  /// form from before. That is `converting`, until all of them are done.
  bool _isUnprotected(Map<String, dynamic> data) =>
      _dataKey != null &&
      _keyRecord!['converting'] != true &&
      data['deleted'] != true &&
      (data['encrypted'] != true || _encVersionOf(data) == 2);

  static int _encVersionOf(Map<String, dynamic> data) =>
      (data['encVersion'] as num?)?.toInt() ?? 1;

  String get _unprotectedName =>
      'e2e_unprotected_${_authService.currentUser?.uid}';

  /// How many items in the cloud are left out, as they are not encrypted with the
  /// key although the account is. As of the last pull.
  int get unprotectedCount => encryptionStatus == CloudEncryptionStatus.on
      ? (_syncMetaBox?.get(_unprotectedName) as int?) ?? 0
      : 0;

  Future<void> _saveUnprotectedCount(int count) async {
    if (count == ((_syncMetaBox?.get(_unprotectedName) as int?) ?? 0)) return;
    await (count == 0
        ? _syncMetaBox?.delete(_unprotectedName)
        : _syncMetaBox?.put(_unprotectedName, count));
  }

  /// Takes the items of [unprotectedCount] after all and encrypts them. Only for
  /// when the user says that they are theirs.
  Future<bool> takeUnprotectedItems() => _exclusive(() async {
        final Map<String, dynamic>? record = _keyRecord;
        if (record == null || _dataKey == null) return false;
        await _syncMetaBox!.put(_keyRecordName,
            <String, dynamic>{...record, 'converting': true});
        return _synchronize();
      });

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
      if (turnedOff && hasKey) {
        await _syncMetaBox!.put('e2e_old_key_$uid', record);
        await _syncMetaBox.delete(keyRecordName);
      }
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
      if (!synced && _tooLargeId == null ||
          encryptionStatus != CloudEncryptionStatus.off) {
        return false;
      }
    }
    try {
      if (await _refreshEncryption() != null) return false;
      final String keyId = _pinSecurityService.newRandomId();
      final List<int> key = _pinSecurityService.newRandomKey();
      // Saved first, so a write that lands after a timeout cannot lock us out.
      await _saveKeyRecord(keyId, key, pending: true, converting: true);
      await _uploadWrappedKey(keyId, key, passphrase);
      await _saveKeyRecord(keyId, key, pending: false, converting: true);
      // A full sync, so that ignored cloud items get encrypted as well. What is
      // too large for the cloud is not there, so there is nothing to encrypt.
      return await _synchronize() || _tooLargeId != null;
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
      // A pending key is not used for encrypting. If this fails, part of the
      // items are without it, and have to be encrypted again.
      await _saveKeyRecord(keyId, key, pending: true, converting: true);
      if (await _pushAll(turningOff: true)) {
        await _removeEncryptionConfig(uid, keyId: keyId, key: key);
        await Future.wait(<Future<void>>[
          _syncMetaBox!.delete(_keyRecordName),
          _syncMetaBox.put(_missingFlagName, false),
          _setLocalItems(uid),
        ]);
        // Without encryption, what was left out counts like all the others.
        if (pulled.unprotected > 0) await _synchronize();
        return true;
      }
    } catch (error) {
      debugPrint('Disabling encryption failed: $error');
    }
    // Another account may have signed in while this was failing.
    await _saveKeyRecord(keyId, key,
        pending: false, converting: true, uid: uid);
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

  Map<String, DateTime> _localDeletions(String name) {
    final Map<dynamic, dynamic> raw =
        (_syncMetaBox?.get(name) as Map?) ?? <dynamic, dynamic>{};
    return raw.map((dynamic id, dynamic at) =>
        MapEntry<String, DateTime>(
            id as String, DateTime.parse(at as String).toLocal()));
  }

  Future<void> _saveLocalDeletions(
      String name, Map<String, DateTime> deletions) async {
    await _syncMetaBox?.put(
      name,
      // In UTC, or it would be another moment once the phone is in another time
      // zone, and the deletion could then seem older than the item.
      deletions.map((String id, DateTime at) =>
          MapEntry<String, String>(id, at.toUtc().toIso8601String())),
    );
  }

  Future<void> _forgetDeletions(String name, Iterable<String> ids) async {
    final Map<String, DateTime> deletions = _localDeletions(name);
    final int before = deletions.length;
    ids.forEach(deletions.remove);
    if (deletions.length != before) await _saveLocalDeletions(name, deletions);
  }

  bool get _hasLocalDeletions => _kinds.any((_ItemKind<Object> kind) =>
      _localDeletions(kind.deletedName).isNotEmpty);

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
  Future<bool> _applyDeletion<T extends Object>(
    _ItemKind<T> kind,
    Map<String, dynamic> remote,
    Map<String, DateTime> localDeletions,
  ) async {
    final Box<T> box = kind.box!;
    final String id = remote['id'].toString();
    final DateTime remoteTime =
        _cloudTime(remote) ?? DateTime(1970);

    if (remote['deleted'] == true) {
      final T? local = box.get(id);
      if (local != null &&
          !kind.updatedAtOf(local).isAfter(remoteTime) &&
          !_wasImportedAfter(remoteTime, kind, id)) {
        await box.delete(id);
      }
      return true;
    }

    final DateTime? deletedHere = localDeletions[id];
    if (deletedHere == null) return false;
    if (!remoteTime.isAfter(deletedHere)) return true;
    // Edited elsewhere after it was deleted here: the edit wins.
    await _forgetDeletions(kind.deletedName, <String>[id]);
    return false;
  }

  // ── What was changed here ─────────────────────────────────────────────────
  // Two phones can change different parts of the same event. To keep both, this
  // one remembers the version that its changes started from until they are in the
  // cloud: {id: [version, ...]}. After it come the last versions that were sent
  // without an answer. The cloud may have those too.
  //
  // It only helps if that version was in the cloud, as then the others started
  // from it as well. So the times of all that were are kept too, as {id: time}.
  // Without them, for example after an update, the later version just wins.

  static const String _syncedName = 'synced_events';
  static const String _changedName = 'changed_events';
  static const int _maxUnanswered = 3;

  Map<dynamic, dynamic> get _syncedTimes =>
      (_syncMetaBox?.get(_syncedName) as Map?) ?? <dynamic, dynamic>{};

  Map<dynamic, dynamic> get _changedFrom =>
      (_syncMetaBox?.get(_changedName) as Map?) ?? <dynamic, dynamic>{};

  static int _timeOf<T extends Object>(_ItemKind<T> kind, T item) =>
      kind.updatedAtOf(item).millisecondsSinceEpoch;

  static String _saved<T extends Object>(_ItemKind<T> kind, T item) =>
      jsonEncode(kind.toJson(item));

  /// Takes note that [before], or a new item if it is null, is about to change.
  Future<void> _noteChange<T extends Object>(
      _ItemKind<T> kind, String id, T? before) async {
    if (kind.withEdits == null) return;
    final Map<dynamic, dynamic> changed = Map<dynamic, dynamic>.of(_changedFrom);
    if (before == null) {
      if (changed.remove(id) == null) return;
    } else if (_syncedTimes[id] == _timeOf(kind, before)) {
      changed[id] = <String>[_saved(kind, before)];
    } else {
      // Changed before, and that is noted if it can be.
      return;
    }
    await _syncMetaBox?.put(_changedName, changed);
  }

  /// Takes note that the cloud may soon have what is in [sent]. Returns whether
  /// there is something to save.
  bool _noteAttempt<T extends Object>(_ItemKind<T> kind, String id, T sent) {
    final List<dynamic>? versions = _changedFrom[id] as List?;
    if (kind.withEdits == null || versions == null) return false;
    final String version = _saved(kind, sent);
    if (versions.last == version) return false;
    final List<dynamic> unanswered = <dynamic>[...versions.skip(1), version];
    _changedFrom[id] = <dynamic>[
      versions.first,
      ...unanswered.skip(math.max(0, unanswered.length - _maxUnanswered)),
    ];
    return true;
  }

  /// Takes note that the cloud now has what is in [uploaded], with the time [at].
  /// Saved by [_saveNotes], as that is slow for each of many items.
  void _noteUpload<T extends Object>(
      _ItemKind<T> kind, String id, T uploaded, DateTime at) {
    if (kind.withEdits == null || _syncMetaBox == null) return;
    for (final String name in <String>[_syncedName, _changedName]) {
      if (_syncMetaBox.get(name) == null) {
        _syncMetaBox.put(name, <String, dynamic>{}).ignore();
      }
    }
    _syncedTimes[id] = at.millisecondsSinceEpoch;
    final T? here = kind.box!.get(id);
    if (here == null || _timeOf(kind, here) == at.millisecondsSinceEpoch) {
      _changedFrom.remove(id);
    } else {
      // Changed again meanwhile.
      _changedFrom[id] = <String>[_saved(kind, uploaded)];
    }
    _hasNotes = true;
  }

  bool _hasNotes = false;

  Future<void> _saveNotes() async {
    if (!_hasNotes) return;
    _hasNotes = false;
    await Future.wait(<Future<void>>[
      _syncMetaBox!.put(_syncedName, _syncedTimes),
      _syncMetaBox.put(_changedName, _changedFrom),
    ]);
  }

  /// Takes note of everything that a pull found to be the same here and there.
  Future<void> _notePull<T extends Object>(
      _ItemKind<T> kind, QuerySnapshot<Map<String, dynamic>> snapshot) async {
    if (kind.withEdits == null || _syncMetaBox == null) return;
    final Map<String, int> synced = <String, int>{
      for (final doc in snapshot.docs.where(kind.isUsable))
        if (kind.box!.get(doc.data()['id']) case final T here
            when _isNotDeleted(doc) &&
                !_isUnprotected(doc.data()) &&
                _cloudTime(doc.data())?.millisecondsSinceEpoch ==
                    _timeOf(kind, here))
          kind.idOf(here): _timeOf(kind, here),
    };
    final Map<dynamic, dynamic> changed = Map<dynamic, dynamic>.of(_changedFrom)
      ..removeWhere((dynamic id, _) =>
          synced.containsKey(id) || !kind.box!.containsKey(id));
    await Future.wait(<Future<void>>[
      if (!mapEquals<dynamic, dynamic>(synced, _syncedTimes))
        _syncMetaBox.put(_syncedName, synced),
      if (changed.length != _changedFrom.length)
        _syncMetaBox.put(_changedName, changed),
    ]);
  }

  /// [newer] with what only [older] has changed. One of them is what was changed
  /// here, and the other one, [remote], comes from another phone.
  T _withBothEdits<T extends Object>(
      _ItemKind<T> kind, T newer, T older, T remote) {
    final T Function(T, T, T)? withEdits = kind.withEdits;
    final List<dynamic>? versions = _changedFrom[kind.idOf(remote)] as List?;
    if (withEdits == null ||
        versions == null ||
        _timeOf(kind, newer) == _timeOf(kind, older)) {
      return newer;
    }
    T read(dynamic text) =>
        kind.fromJson(jsonDecode(text as String) as Map<String, dynamic>, null);
    final T start = read(versions.first);
    // An older version can come back after the backup was cleared.
    if (!_isNewer(kind.updatedAtOf(remote), kind.updatedAtOf(start))) {
      return newer;
    }
    // As it is saved, or a day would differ from the same one with a time. An
    // older version of the app can lack a part, which it has not removed.
    T asSaved(T item) => kind.combine(read(_saved(kind, item)), start);
    // The latest version from here that the other phone knew: it has all that was
    // changed in it.
    bool has(T sent) =>
        !_isNewer(kind.updatedAtOf(sent), kind.updatedAtOf(remote)) &&
        kind.contentOf(withEdits(asSaved(remote), start, asSaved(sent))) ==
            kind.contentOf(withEdits(asSaved(remote), start, start));
    final T before = versions.skip(1).toList().reversed.map(read).firstWhere(has,
        orElse: () => start);
    final T merged = kind.combine(
        kind.combine(
            withEdits(asSaved(older), asSaved(before), asSaved(newer)), newer),
        older);
    return kind.contentOf(merged) == kind.contentOf(newer) ? newer : merged;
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
  Future<bool> _ignoreOlderItem<T extends Object>(
    _ItemKind<T> kind,
    DocumentReference<Map<String, dynamic>> doc,
    Map<String, dynamic> remote,
    DateTime? freshStartAt, {
    required bool rewriteAll,
  }) async {
    final String id = remote['id'] as String;
    if (freshStartAt == null || kind.box!.containsKey(id)) return false;
    final DateTime updatedAt =
        _cloudTime(remote) ?? DateTime(1970);
    if (updatedAt.isAfter(freshStartAt)) return false;

    if (rewriteAll ||
        (_dataKey != null && remote['encVersion'] != 3) ||
        (_oldKeyRecord != null && _isLeftBehind(kind, remote))) {
      final T? item = await _itemFromCloud(kind, remote);
      if (item != null) {
        _ignoredToRewrite
            .add(_CloudItem(kind, doc, id, updatedAt, kind.toJson(item)));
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
          'e2e_old_key_$owner',
          'e2e_locked_$owner',
          'e2e_unprotected_$owner',
        ]);
        // If its key is not in the cloud when it is used again, sync pauses
        // instead of going on without encryption.
        await _syncMetaBox?.put('e2e_missing_$owner', wasEncrypted);
      });

  /// Moves the other account's items into the account that is signed in.
  Future<void> adoptOtherAccountData() => _exclusive(() async {
        if (!hasOtherAccountData) return;
        final bool moved = itemsWereMoved || _isEncryptedAccount(_localOwner!);
        await _bringItems(_kinds);
        await _takeOver(moved: moved);
        await _enqueuePendingSync();
      });

  /// Items that come into an account count as imported now. Otherwise those that
  /// were in it before and were deleted there would vanish again. The first folder
  /// of a kind even has the same id in every account.
  Future<void> _bringItems(List<_ItemKind<Object>> kinds) async {
    final DateTime now = DateTime.now();
    for (final _ItemKind<Object> kind in kinds) {
      final Iterable<String> ids = kind.box!.keys.cast<String>();
      if (ids.isEmpty) continue;
      await _saveLocalDeletions(kind.importedName, <String, DateTime>{
        ..._localDeletions(kind.importedName),
        for (final String id in ids) id: now,
      });
    }
  }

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
          if (_kinds
              .any((_ItemKind<Object> kind) => kind.box!.containsKey(id)))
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
      for (final String name in _kinds
          .map((_ItemKind<Object> kind) => kind.deletedName)) ...<Future<void>>[
        if (_localDeletions(name).isNotEmpty)
          _syncMetaBox.put('${name}_$owner', _syncMetaBox.get(name)),
        _syncMetaBox.put(
            name, _syncMetaBox.get('${name}_$uid') ?? <String, String>{}),
        _syncMetaBox.delete('${name}_$uid'),
      ],
      // These are about the previous account's cloud data.
      _syncMetaBox.deleteAll(<String>[
        _cloudClearedName,
        _addedMeanwhileName,
        'last_synced_at',
        _syncedName,
        _changedName,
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

  int get localItemCount => _kinds.fold(0,
      (int count, _ItemKind<Object> kind) => count + (kind.box?.length ?? 0));

  bool get _isStorageOpen =>
      _kinds.every((_ItemKind<Object> kind) => kind.box != null);

  /// Clears this device and ignores what is in the cloud up to now.
  Future<void> startFresh() async {
    if (!_isStorageOpen) {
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
    if (!_isStorageOpen) {
      return;
    }
    for (final _ItemKind<Object> kind in _kinds) {
      final Box<Object> box = kind.box!;
      await box.deleteAll(
          box.keys.where((dynamic id) => !keep.contains(id)).toList());
    }
    if (itemsWereMoved) {
      // Nothing is left to decide about.
      await _setLocalItems(_localOwner);
      await _syncMetaBox?.put(_missingFlagName, false);
    }
    if (_syncMetaBox != null) {
      await _syncMetaBox.deleteAll(
          <String>['last_synced_at', _syncedName, _changedName]);
      await _syncMetaBox.put('pending_sync', _hasLocalDeletions);
    }
    if (keep.isEmpty) {
      await const ShareStore().clear();
    } else {
      await const ShareStore().keepOnly(keep.toSet());
    }
    await EventChoices.keepOnly(keep.toSet());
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
    for (final String name in _collections) {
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

  // ── Signing out ───────────────────────────────────────────────────────────

  bool _isSigningOut = false;

  /// Whether something on this phone may be missing in the cloud backup.
  bool get mayHaveUnsyncedItems =>
      hasOtherAccountData ||
      encryptionStatus.pausesSync ||
      otherAccountMayHaveUnsyncedChanges;

  /// Signs out with [signOut]. Before that, removes all items and the key of the
  /// encrypted backup from this phone if [removeLocalItems] is set. Otherwise
  /// only the key goes, and only if nothing can be lost with it.
  ///
  /// Returns whether the key is still on this phone.
  Future<bool> signOut({
    required bool removeLocalItems,
    required Future<void> Function() signOut,
  }) async {
    final String? uid = _authService.currentUser?.uid;
    // After a second tap.
    if (uid == null) return false;
    try {
      await _exclusive(() async {
        if (!removeLocalItems) await _forgetKeyIfSafe();
        // Until the user is signed out, a sync would bring everything back.
        _isSigningOut = true;
        if (removeLocalItems) await _removeEverything(uid);
      });
      // Google's own sign-out can take longer. Nothing has to wait for it.
      await Future.any<void>(<Future<void>>[
        signOut(),
        _authService.authStateChanges.firstWhere((Object? u) => u == null),
      ]);
    } finally {
      _isSigningOut = false;
    }
    return _syncMetaBox?.get('e2e_key_$uid') != null;
  }

  Future<void> _removeEverything(String uid) async {
    // The items can also be from an account that was used before.
    final Map<String, bool> wasEncrypted = <String, bool>{
      for (final String account in <String>{uid, _localOwner ?? uid})
        account: _isEncryptedAccount(account),
    };
    await _forgetAccount(uid, removeLocalItems: true);
    await _syncMetaBox?.delete(_addedMeanwhileName);
    for (final MapEntry<String, bool> account in wasEncrypted.entries) {
      await _syncMetaBox?.deleteAll(<String>[
        'e2e_key_${account.key}',
        'e2e_locked_${account.key}',
      ]);
      // As in [removeOtherAccountData].
      await _syncMetaBox?.put('e2e_missing_${account.key}', account.value);
    }
  }

  /// The items stay here, so the key is only needed for what is in the cloud and
  /// not on this phone, and if the cloud has lost its copy of the key.
  Future<void> _forgetKeyIfSafe() async {
    bool isSafe() =>
        encryptionStatus == CloudEncryptionStatus.on &&
        !mayHaveUnsyncedItems &&
        !ignoresOlderCloudData;
    if (!_canCloudSync() || !isSafe() || await _isOffline()) return;
    final String keyName = _keyRecordName;
    final String lockedName = _lockedFlagName;
    try {
      await _refreshEncryption().timeout(const Duration(seconds: 10));
      if (!isSafe()) return;
      await _syncMetaBox!.put(lockedName, true);
      await _syncMetaBox.delete(keyName);
    } catch (error) {
      debugPrint('The key stays on this phone: $error');
    }
  }

  Future<void> _forgetAccount(String uid,
      {required bool removeLocalItems}) async {
    final bool ownsLocalItems = _localOwner == null || _localOwner == uid;
    final bool moved = itemsWereMoved || _isEncryptedAccount(uid);
    await _syncMetaBox?.deleteAll(<String>[
      'e2e_key_$uid',
      'e2e_old_key_$uid',
      'e2e_locked_$uid',
      'e2e_missing_$uid',
      'e2e_unprotected_$uid',
      'fresh_start_$uid',
      '$_restoreDonePrefix$uid',
      for (final _ItemKind<Object> kind in _kinds) '${kind.deletedName}_$uid',
    ]);
    if (!ownsLocalItems && !removeLocalItems) return;
    if (removeLocalItems) await _clearLocalData();
    _encryptionCheckedFor = null;
    await _setLocalItems(null, moved: moved && localItemCount > 0);
    await _syncMetaBox?.deleteAll(<String>[
      for (final _ItemKind<Object> kind in _kinds) kind.deletedName,
      _cloudClearedName,
      'last_synced_at',
      'pending_sync',
      _syncedName,
      _changedName,
    ]);
  }

  Future<CloudBackupSummary> getCloudBackupSummary() async {
    if (!_canCloudSync() || _firestore == null) {
      return const CloudBackupSummary(eventsCount: 0, habitsCount: 0);
    }
    try {
      final Map<String, QuerySnapshot<Map<String, dynamic>>> snapshots =
          await _readCollections(_authService.currentUser!.uid);
      int countOf(_ItemKind<Object> kind) =>
          snapshots[kind.collection]!
              .docs
              .where((doc) => kind.isUsable(doc) && _isNotDeleted(doc))
              .length;
      return CloudBackupSummary(
        eventsCount: countOf(_events),
        habitsCount: countOf(_habits),
        foldersCount: countOf(_folders),
        careCount: countOf(_care),
      );
    } catch (error) {
      _disableCloudSyncIfDatabaseMissing(error);
      return const CloudBackupSummary(
          eventsCount: 0, habitsCount: 0, failed: true);
    }
  }

  /// Everything the account [uid] has in the cloud, by collection.
  Future<Map<String, QuerySnapshot<Map<String, dynamic>>>> _readCollections(
      String uid) async {
    final List<QuerySnapshot<Map<String, dynamic>>> snapshots =
        await Future.wait(<Future<QuerySnapshot<Map<String, dynamic>>>>[
      // From the server: an offline cache would look like "no backup".
      for (final String name in _collections)
        _firestore!.collection('users').doc(uid).collection(name)
            .get(const GetOptions(source: Source.server)),
    ]).timeout(_cloudTimeout);
    return Map<String, QuerySnapshot<Map<String, dynamic>>>.fromIterables(
        _collections, snapshots);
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
    _tooLargeId = null;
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
    if (!_isStorageOpen) {
      return false;
    }
    final String uid = _authService.currentUser!.uid;
    // Another account may have signed in since the pull.
    if (_localOwner != uid) return false;
    final int requestsBefore = _syncRequests;
    try {
      final List<_CloudChange> changes = <_CloudChange>[
        for (final _ItemKind<Object> kind in _kinds)
          ...kind.withType(_changesOf),
        for (final _CloudItem item in _ignoredToRewrite)
          _CloudChange(
            item.doc,
            (Map<String, dynamic>? remote, _) async =>
                remote != null && _cloudTime(remote) == item.updatedAt
                    ? await _cloudPayload(
                        item.kind, item.id, item.updatedAt, item.json)
                    : null,
          ),
      ];
      bool isComplete = true;
      Future<void> commit(List<_CloudChange> changes) async {
        try {
          isComplete &= await _commit(uid, changes, turningOff: turningOff);
        } on _TooMuchAtOnce {
          final int half = changes.length ~/ 2;
          await commit(changes.sublist(0, half));
          await commit(changes.sublist(half));
        }
      }

      _tooLargeId = null;
      for (int i = 0; i < changes.length; i += _maxItemsPerTransaction) {
        await commit(changes.skip(i).take(_maxItemsPerTransaction).toList());
      }
      _ignoredToRewrite.clear();
      _cloudVersions.clear();
      // Not the key of an account that has just signed in.
      _requireSignedInAs(uid);
      // The pull before this has seen everything, and it is encrypted now.
      final Map<String, dynamic>? record = _keyRecord;
      if (_dataKey != null && record!['converting'] == true) {
        await _syncMetaBox!.put(_keyRecordName,
            <String, dynamic>{...record}..remove('converting'));
      }
      if (!turningOff) await _forgetOldKey();
      if (!isComplete) {
        await _enqueuePendingSync();
        // It is not in the cloud, so it does not keep the encryption on.
        return turningOff;
      }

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
          if (!_isUpToDate(kind, item)) kind.idOf(item),
        ..._localDeletions(kind.deletedName).keys,
      }.map((String id) => _changeOf(kind, id));

  _CloudChange _changeOf<T extends Object>(_ItemKind<T> kind, String id) =>
      _CloudChange(
        _docOf(kind, id),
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
  ///
  /// Returns false if an item was left out as the cloud takes none of its size.
  /// It would otherwise keep all others from being uploaded.
  Future<bool> _commit(String uid, List<_CloudChange> changes,
      {bool turningOff = false}) async {
    final List<Future<void> Function()> whenDone = <Future<void> Function()>[];
    bool isComplete = true;
    await _firestore!.runTransaction((Transaction transaction) async {
      // This runs again if another device changed something meanwhile.
      whenDone.clear();
      isComplete = true;
      await _requireSameEncryption(uid, transaction, turningOff: turningOff);
      final List<DocumentSnapshot<Map<String, dynamic>>> remote =
          await Future.wait(
              changes.map((_CloudChange c) => transaction.get(c.doc)));
      final List<Map<String, dynamic>?> toWrite = <Map<String, dynamic>?>[];
      int total = 0;
      for (int i = 0; i < changes.length; i++) {
        final int actions = whenDone.length;
        final Map<String, dynamic>? data =
            await changes[i].resolve(remote[i].data(), whenDone);
        final int size = data == null ? 0 : _sizeOf(data);
        if (size > _maxItemSize) {
          whenDone.length = actions;
          isComplete = false;
          _tooLargeId = data!['id'] as String;
          toWrite.add(null);
          continue;
        }
        total += size;
        if (total > _maxTransactionSize && changes.length > 1) {
          throw const _TooMuchAtOnce();
        }
        toWrite.add(data);
      }
      await _saveNotes();
      _requireSignedInAs(uid);
      for (int i = 0; i < changes.length; i++) {
        final Map<String, dynamic>? data = toWrite[i];
        if (data != null) transaction.set(changes[i].doc, data);
      }
    }, timeout: _cloudTimeout).timeout(_cloudTimeout);
    for (final Future<void> Function() action in whenDone) {
      await action();
    }
    await _saveNotes();
    return isComplete;
  }

  /// The encrypted contents are nearly all of it. The rest is much less than what
  /// the limits leave.
  static int _sizeOf(Map<String, dynamic> data) => data.values
      .whereType<Map<String, String>>()
      .expand((Map<String, String> content) => content.values)
      .fold(0, (int size, String text) => size + text.length);

  // Firestore takes 1 MiB for a document and 10 MiB for a request.
  static const int _maxItemSize = 1024 * 1024 - 4096;
  static const int _maxTransactionSize = 8 * 1024 * 1024;

  String? _tooLargeId;

  /// The name of an item that is too large for the cloud, if there was one in the
  /// last sync. That then failed, although all others were uploaded.
  String? get tooLargeTitle {
    final String? id = _tooLargeId;
    if (id == null) return null;
    return _eventsBox?.get(id)?.title ??
        _habitsBox?.get(id)?.title ??
        _foldersBox?.get(id)?.name ??
        _careBox?.get(id)?.title;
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

    // What is here once this is done, unless it is changed again meanwhile.
    T? held = local;
    void saveHere(T? item) => whenDone.add(() async {
          // If it was changed again meanwhile, that upload is still to come.
          if (!identical(box.get(id), local) ||
              _localDeletions(kind.deletedName)[id] != deletedAt) {
            return;
          }
          held = item;
          await (item == null ? box.delete(id) : box.put(id, item));
          await _forgetDeletions(kind.deletedName, <String>[id]);
        });

    void noteUpload(DateTime at) => whenDone.add(() async {
          if (held case final T uploaded) _noteUpload(kind, id, uploaded, at);
        });

    final DateTime? remoteTime = remote == null ? null : _cloudTime(remote);
    final bool remoteIsNewer = _isNewer(remoteTime, changedAt);
    final bool isSameTime = remoteTime != null &&
        !remoteIsNewer &&
        !_isNewer(changedAt, remoteTime);

    final bool isMarker = remote?['deleted'] == true;
    // The cloud has got a part of this version that is missing here, after the
    // last pull.
    final bool isShortHere = isSameTime &&
        local != null &&
        !kind.hasNewField(local) &&
        _hasNewField(remote!) &&
        !_isUnprotected(remote);
    if (isMarker && (remoteIsNewer || isSameTime)) {
      // Imported while this was running: left to the next pull.
      if (local != null &&
          _wasImportedAfter(remoteTime!, kind, id)) {
        return null;
      }
      saveHere(null);
      return null;
    }
    final bool isUnprotected = remote != null && _isUnprotected(remote);
    // Left as it is. A deletion here waits until it is known what that is.
    if (isUnprotected && remoteIsNewer) return null;
    final T? remoteItem = remote == null ||
            isMarker ||
            isUnprotected ||
            (isSameTime && !isShortHere)
        ? null
        : await _itemFromCloud(kind, remote, local: local);

    if (local == null) {
      saveHere(remoteIsNewer ? remoteItem : null);
      if (remoteIsNewer) return null;
      final String path = _docOf(kind, id).path;
      whenDone.add(() async => _deletedInCloud[path] = changedAt);
      return _deletionMarker(id, changedAt);
    }
    if (remote != null &&
        !isShortHere &&
        _isCurrent(_versionOf(remote), kind, local)) {
      noteUpload(changedAt);
      return null; // Already there.
    }
    // Newer, but encrypted with a key that this device does not have.
    if (remoteIsNewer && remoteItem == null && !_isLeftBehind(kind, remote!)) {
      return null;
    }

    final T merged =
        remoteItem == null ? local : _merge(kind, local, remoteItem);
    final DateTime mergedAt = kind.updatedAtOf(merged);
    // A copy, because it now belongs to this version.
    if (!identical(merged, local)) saveHere(kind.withTime(merged, mergedAt));
    noteUpload(mergedAt);
    if (identical(merged, remoteItem)) return null;
    // Saved before anything is sent: the app can be closed before the answer.
    if (_noteAttempt(kind, id, local)) _hasNotes = true;
    return _cloudPayload(kind, id, mergedAt, kind.toJson(merged));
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
    if (!_canCloudSync() || !_isStorageOpen) {
      return const RestoreResult(restored: 0, decryptionFailures: 0);
    }

    try {
      final String uid = _authService.currentUser!.uid;
      final DateTime? freshStartAt = _freshStartAt;
      _ignoredToRewrite.clear();
      _cloudVersions.clear();
      // Made as a guest.
      if (_localOwner == null) {
        await _bringItems(<_ItemKind<Object>>[_folders]);
      }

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

      final Map<String, QuerySnapshot<Map<String, dynamic>>> snapshots =
          await _readCollections(uid);
      _requireSignedInAs(uid);
      // Turning encryption off, or resetting it, leaves no encrypted items. So
      // the key has vanished, which this device could not know.
      if (encryption == CloudEncryptionStatus.off &&
          !_saysTurnedOff &&
          snapshots.values.any((snapshot) => snapshot.docs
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
      for (final _ItemKind<Object> kind in _kinds) {
        await kind.withType(<T extends Object>(_ItemKind<T> kind) =>
            _keepImported(kind, snapshots[kind.collection]!));
      }

      int restored = 0;
      int decryptionFailures = 0;
      int unprotected = 0;
      bool needsPush = false;
      bool editedMeanwhile = false;
      for (final _ItemKind<Object> kind in _kinds) {
        final _PulledKind? pulled = await kind.withType(
            <T extends Object>(_ItemKind<T> kind) => _pullKind(
                kind, snapshots[kind.collection]!, freshStartAt,
                rewriteIgnored: rewriteIgnored));
        if (pulled == null) {
          return const RestoreResult(
              restored: 0, decryptionFailures: 0, failed: true);
        }
        restored += pulled.restored;
        // Older versions leave behind what they do not know when they change the
        // encryption. That must not look as if the events were lost.
        if (!kind.isSkippedByOld) {
          decryptionFailures += pulled.decryptionFailures;
        }
        unprotected += pulled.unprotected;
        needsPush |= pulled.needsPush;
        editedMeanwhile |= pulled.editedMeanwhile;
      }

      await _saveUnprotectedCount(unprotected);
      if (_oldKeyRecord != null) {
        // The push can still need it.
        needsPush |= _ignoredToRewrite.isNotEmpty;
        if (!needsPush && !editedMeanwhile) await _forgetOldKey();
      }

      // After clearing the backup here, that waits until something changes.
      if (_syncMetaBox?.get(_cloudClearedName) != true) {
        needsPush |= _kinds.any(
            (_ItemKind<Object> kind) => kind.withType(_isMissingInCloud));
      }
      if (needsPush ||
          _kinds.any((_ItemKind<Object> kind) => kind.withType(
              <T extends Object>(_ItemKind<T> kind) =>
                  _isOutdatedInCloud(kind, uid)))) {
        await _enqueuePendingSync();
      }
      if (editedMeanwhile) {
        // The next sync compares the edited items again.
        await _enqueuePendingSync();
        return const RestoreResult(
            restored: 0, decryptionFailures: 0, failed: true);
      }
      _lastPull = (uid: uid, at: DateTime.now());
      // Otherwise the upload that follows does it, if it works.
      if (!_hasPendingSync) await _setLastSyncedNow();
      return RestoreResult(
          restored: restored,
          decryptionFailures: decryptionFailures,
          unprotected: unprotected);
    } catch (error) {
      debugPrint('Restore all failed: $error');
      _disableCloudSyncIfDatabaseMissing(error);
      return const RestoreResult(
          restored: 0, decryptionFailures: 0, failed: true);
    }
  }

  /// Takes over what is newer in the cloud. Returns null, and saves nothing of
  /// this kind, if the user has started fresh meanwhile.
  Future<_PulledKind?> _pullKind<T extends Object>(
    _ItemKind<T> kind,
    QuerySnapshot<Map<String, dynamic>> snapshot,
    DateTime? freshStartAt, {
    required bool rewriteIgnored,
  }) async {
    final Box<T> box = kind.box!;
    final Map<String, DateTime> deletions = _localDeletions(kind.deletedName);
    final Map<String, T> toWrite = <String, T>{};
    final Map<String, T?> before = <String, T?>{};
    int restored = 0;
    int decryptionFailures = 0;
    int unprotected = 0;
    bool needsPush = false;
    for (final doc in snapshot.docs.where(kind.isUsable)) {
      final Map<String, dynamic> remote = doc.data();
      final String id = remote['id'] as String;
      final DateTime? remoteTime = _cloudTime(remote);
      _rememberCloudVersion(doc);
      final T? here = box.get(id);
      // A change that never reached the cloud, or was replaced there by an older
      // version that another device sent late.
      needsPush |= here != null &&
          _isNewer(kind.updatedAtOf(here), remoteTime ?? DateTime(1970));
      if (_isUnprotected(remote)) {
        // The push replaces it with what is here, unless that is older.
        final bool isIgnored = here == null &&
            (_isNewer(deletions[id], remoteTime ?? DateTime(1970)) ||
                (freshStartAt != null && !_isNewer(remoteTime, freshStartAt)));
        if (!isIgnored &&
            (here == null || _isNewer(remoteTime, kind.updatedAtOf(here)))) {
          unprotected++;
        }
        continue;
      }
      if (await _applyDeletion(kind, remote, deletions)) continue;
      if (await _ignoreOlderItem(kind, doc.reference, remote, freshStartAt,
          rewriteAll: rewriteIgnored)) {
        continue;
      }
      final T? local = box.get(id);
      final bool remoteIsNewer =
          local == null || _isNewer(remoteTime, kind.updatedAtOf(local));
      final bool isSameTime = local != null &&
          remoteTime?.millisecondsSinceEpoch ==
              kind.updatedAtOf(local).millisecondsSinceEpoch;
      // It came here through an older version of the app, which lost a part.
      final bool isShortHere =
          isSameTime && !kind.hasNewField(local) && _hasNewField(remote);
      if (!remoteIsNewer &&
          !isShortHere &&
          (!kind.mergesOlder || isSameTime)) {
        continue;
      }
      final T? remoteItem = await _itemFromCloud(kind, remote, local: local);
      if (remoteItem == null) {
        needsPush |= local != null && _isLeftBehind(kind, remote);
        // A newer local copy replaces it anyway.
        if ((remote['encrypted'] as bool?) == true && remoteIsNewer) {
          decryptionFailures++;
        }
        continue;
      }
      final T merged =
          local == null ? remoteItem : _merge(kind, local, remoteItem);
      if (identical(merged, local)) continue;
      restored++;
      if (!identical(merged, remoteItem)) {
        // Left to the push. If each device saved its own result here, they
        // could have different ones with the same time.
        needsPush = true;
        continue;
      }
      // A copy, because it now belongs to this version.
      toWrite[id] = kind.withTime(merged, kind.updatedAtOf(merged));
      before[id] = local;
    }

    // Skip anything the user deleted while this pull was running.
    _localDeletions(kind.deletedName).forEach((String id, DateTime at) {
      if (deletions[id] != at) toWrite.remove(id);
    });
    final bool editedMeanwhile = _dropEditedMeanwhile(toWrite, before, box);
    if (_freshStartAt != freshStartAt) return null;
    if (toWrite.isNotEmpty) {
      // All at once, which is much faster than one by one.
      await box.putAll(toWrite);
      await _forgetDeletions(kind.deletedName, toWrite.keys);
    }
    await _notePull(kind, snapshot);
    return (
      restored: restored,
      decryptionFailures: decryptionFailures,
      unprotected: unprotected,
      needsPush: needsPush,
      editedMeanwhile: editedMeanwhile,
    );
  }

  bool _isMissingInCloud<T extends Object>(_ItemKind<T> kind) =>
      kind.box!.values.any((T e) =>
          !_cloudVersions.containsKey(_docOf(kind, kind.idOf(e)).path));

  /// Whether the cloud holds a current item that was not encrypted the way the
  /// account now requires, as another device had not heard of the change yet, or
  /// that lacks a part which an older version of the app does not know.
  bool _isOutdatedInCloud<T extends Object>(_ItemKind<T> kind, String uid) =>
      kind.box!.values.any((T item) {
        final _CloudVersion? cloud =
            _cloudVersions[_docOf(kind, kind.idOf(item), uid: uid).path];
        return cloud?.updatedAt ==
                kind.updatedAtOf(item).millisecondsSinceEpoch &&
            !_isCurrent(cloud!, kind, item);
      });

  /// The newer version, with what the other one adds: two devices may each have
  /// checked in a habit on a different day. Returns [local] or [remote] itself
  /// if that one already has everything.
  T _merge<T extends Object>(_ItemKind<T> kind, T local, T remote) {
    final DateTime localTime = kind.updatedAtOf(local);
    final DateTime remoteTime = kind.updatedAtOf(remote);
    final T newer = _isNewer(remoteTime, localTime) ||
            // The same version, but [local] has lost a part of it.
            (!_isNewer(localTime, remoteTime) &&
                kind.hasNewField(remote) &&
                !kind.hasNewField(local))
        ? remote
        : local;
    final T older = identical(newer, local) ? remote : local;
    final T merged =
        kind.combine(_withBothEdits(kind, newer, older, remote), older);
    return identical(merged, newer)
        ? newer
        // Not the current time: nobody has edited the item now, and that would
        // win over a real edit or deletion which another device made before.
        : kind.withTime(merged,
            kind.updatedAtOf(newer).add(const Duration(milliseconds: 1)));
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

  Future<void> syncFolder(Folder folder) =>
      _changeItem(_folders, folder.id, folder);

  Future<void> syncCare(CareTask task) => _changeItem(_care, task.id, task);

  Future<void> deleteEvent(String id) =>
      _changeItem<EventModel>(_events, id, null);

  Future<void> deleteHabit(String id) =>
      _changeItem<HabitModel>(_habits, id, null);

  /// Only the folder. What is in it keeps its id, so that nothing has to be
  /// written to every item, and is then in no folder.
  Future<void> deleteFolder(String id) =>
      _changeItem<Folder>(_folders, id, null);

  Future<void> deleteCare(String id) => _changeItem<CareTask>(_care, id, null);

  /// A time just after the one of the version that was changed. Random, so that
  /// two devices do not give different versions the same time, and later than the
  /// one millisecond of [_merge].
  static DateTime _justAfter(DateTime time) =>
      time.add(Duration(milliseconds: 2 + math.Random().nextInt(50)));

  /// When the item with this id was deleted, as far as this device knows. The
  /// first folder of a kind gets the id of the one before it.
  DateTime? _knownDeletion(_ItemKind<Object> kind, String id) =>
      _localDeletions(kind.deletedName)[id] ??
      (_canCloudSync() ? _deletedInCloud[_docOf(kind, id).path] : null);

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
    final DateTime? timeBefore = before != null
        ? kind.updatedAtOf(before)
        : item != null
            ? _knownDeletion(kind, id)
            : null;
    if (timeBefore != null && !_isNewer(time, timeBefore)) {
      time = _justAfter(timeBefore);
    }
    final List<String> added = _addedMeanwhile;
    // Deleting an item of another account only removes it from this device.
    final bool recordDeletion = item == null && !hasOtherAccountData;
    final List<Future<void>> saving = <Future<void>>[
      _takeOverIfEmpty(),
      _beginItemWrite(),
      _noteChange(kind, id, item == null ? null : before),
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
      _importItems(_events, events);

  Future<int> importHabits(List<HabitModel> habits) =>
      _importItems(_habits, <HabitModel>[
        // Works out the streaks again, and drops repeated days.
        for (final HabitModel h in habits)
          h.withCheckIns(h.checkIns).copyWith(hasDayLog: h.hasDayLog),
      ]);

  Future<int> importFolders(List<Folder> folders) =>
      _importItems(_folders, folders);

  Future<int> importCare(List<CareTask> tasks) => _importItems(_care, tasks);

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
  static List<T> _withUsableIds<T extends Object>(
      _ItemKind<T> kind, List<T> items) {
    // Items without an id are numbered, as several can look the same.
    final Map<String, int> alike = <String, int>{};
    return items.map((T item) {
      String source = kind.idOf(item);
      if (_isUsableId(source) &&
          // An event must not take the place of a folder in the cloud.
          !_prefixes.any((String p) => source.startsWith(p))) {
        return item;
      }
      if (source.trim().isEmpty) {
        source = kind.contentOf(item);
        source += '${alike.update(source, (int n) => n + 1, ifAbsent: () => 0)}';
      }
      return kind.withId(item, const Uuid().v5(Namespace.url.value, source));
    }).toList();
  }

  Future<int> _importItems<T extends Object>(
      _ItemKind<T> kind, List<T> items) async {
    final Box<T> box = kind.box!;
    final DateTime now = DateTime.now();
    final Map<String, DateTime> deletions = _localDeletions(kind.deletedName);
    final Map<String, T> toSave = <String, T>{};
    for (final T read in _withUsableIds(kind, items)) {
      final String id = kind.idOf(read);
      // A time in the future would win over every edit until then. The cloud takes
      // none from before the year 1, which 0000-00-00 is.
      final T item = kind.updatedAtOf(read).isAfter(now)
          ? kind.withTimeAsRead(read, now)
          : kind.updatedAtOf(read).isBefore(DateTime(1970))
              ? kind.withTimeAsRead(read, DateTime(1970))
              : read;
      final T? local = toSave[id] ?? box.get(id);
      if (local == null) {
        // Newer than a deletion that has not been uploaded yet, as in
        // [_keepImported]. Otherwise the version before it would come back.
        final DateTime? deletedAt = deletions[id];
        toSave[id] =
            deletedAt == null || _isNewer(kind.updatedAtOf(item), deletedAt)
                ? item
                : kind.withTimeAsRead(
                    item, deletedAt.add(const Duration(milliseconds: 1)));
      } else {
        final int fileTime = kind.updatedAtOf(item).millisecondsSinceEpoch;
        final int localTime = kind.updatedAtOf(local).millisecondsSinceEpoch;
        final T fromFile = kind.combine(item, local);
        // With the same time but other content, it was edited in the file.
        final bool useFile = fileTime >= localTime &&
            kind.contentOf(fromFile) != kind.contentOf(local);
        final T merged = useFile ? fromFile : kind.combine(local, item);
        if (identical(merged, local)) continue;
        // An edit or a merge is only just newer than what it is based on, so
        // that it does not win over later edits on other devices.
        final DateTime time = _justAfter(DateTime.fromMillisecondsSinceEpoch(
            math.max(fileTime, localTime)));
        toSave[id] = identical(merged, item) && fileTime > localTime
            ? item
            : useFile && fileTime == localTime && kind.withEditTime != null
                ? kind.withEditTime!(merged, time)
                : kind.withTimeAsRead(merged, time);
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
      _saveLocalDeletions(kind.importedName, <String, DateTime>{
        ..._localDeletions(kind.importedName),
        for (final String id in toSave.keys) id: now,
      }),
      // All at once: single saves would each write to disk, upload and rebuild.
      box.putAll(toSave),
      _forgetDeletions(kind.deletedName, toSave.keys),
    ]);
    return toSave.length;
  }

  // An import also brings back items that were deleted. As they keep their old
  // time, the next pull has to know about them: {id: time of the import}.

  /// Whether an item was imported again after it had been deleted at [deletedAt].
  bool _wasImportedAfter(
      DateTime deletedAt, _ItemKind<Object> kind, String id) {
    final DateTime? importedAt = _localDeletions(kind.importedName)[id];
    return importedAt != null && !_isNewer(deletedAt, importedAt);
  }

  /// Makes imported items newer than a deletion from before the import, but not
  /// than an edit that another device made since and has not uploaded yet.
  Future<void> _keepImported<T extends Object>(_ItemKind<T> kind,
      QuerySnapshot<Map<String, dynamic>> snapshot) async {
    final Map<String, DateTime> imported = _localDeletions(kind.importedName);
    if (imported.isEmpty) return;
    for (final doc in snapshot.docs.where(kind.isUsable)) {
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
            kind.withTimeAsRead(
                item, deletedAt.add(const Duration(milliseconds: 1))));
      }
    }
    await _forgetDeletions(kind.importedName, imported.keys);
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

  Future<Map<String, dynamic>> _cloudPayload(_ItemKind<Object> kind, String id,
      DateTime updatedAt, Map<String, dynamic> json) async {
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
      if (json.containsKey(kind.newField)) _fieldsField: 2,
      kind.contentField: encrypted,
    };
  }

  /// Says, readable for all devices, that a document has the [_ItemKind.newField]
  /// of its kind. Older versions of the app write neither. They can upload an
  /// item again without giving it a new time, for example when encryption is
  /// turned on, and only this shows that a part of it is gone.
  static const String _fieldsField = 'fields';

  static bool _hasNewField(Map<String, dynamic> data) {
    final Object? fields = data[_fieldsField];
    return fields is num && fields >= 2;
  }

  /// Null if it cannot be decrypted. [local] is what this device has of it. Never
  /// call it for one that [_isUnprotected].
  Future<T?> _itemFromCloud<T extends Object>(
      _ItemKind<T> kind, Map<String, dynamic> data,
      {T? local}) async {
    final Map<String, dynamic>? json =
        await _readCloudItem(data, kind.contentField);
    if (json == null || !_isAboutItself(data, json)) return null;
    final T item;
    try {
      item = kind.fromJson(json, local);
    } catch (error) {
      // An error would stop the sync of all others, on every phone.
      debugPrint('A cloud item could not be read: $error');
      return null;
    }
    // The document's own timestamp is used for updatedAt. The one inside the
    // payload has no time zone, so other zones would misread it.
    return kind.withTimeAsRead(
        item, _cloudTime(data) ?? kind.updatedAtOf(item));
  }

  static EventModel _eventFromJson(
      Map<String, dynamic> json, EventModel? local) {
    final EventModel event = EventModel.fromMap(json);
    if (local == null || json.containsKey(EventFields.checklistDone)) {
      return event;
    }
    // Saved by a version that does not know about ticked items.
    return event.copyWith(
        checklistDone:
            local.checklistDone.where(event.checklist.contains).toList());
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

  /// The times of the deletion markers that this device has seen since the app
  /// was started, by document path.
  final Map<String, DateTime> _deletedInCloud = <String, DateTime>{};

  void _rememberCloudVersion(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data();
    final String path = doc.reference.path;
    _cloudVersions[path] = _versionOf(data);
    if (data['deleted'] == true) {
      _deletedInCloud[path] = _cloudTime(data) ?? DateTime(1970);
    }
  }

  static _CloudVersion _versionOf(Map<String, dynamic> data) => (
        updatedAt: _cloudTime(data)?.millisecondsSinceEpoch ?? 0,
        // 0 for deletion markers, so that they never look like an item.
        encVersion: (data['encVersion'] as num?)?.toInt() ?? 0,
        keyId: data['keyId'] as String?,
        hasNewField: _hasNewField(data),
      );

  /// Whether [remote] is a folder or care task with an earlier key. Versions that
  /// do not know them leave those behind when they change the encryption. An older
  /// copy on this device is then better than none: if another one still has the
  /// newer version, it uploads that again.
  bool _isLeftBehind(_ItemKind<Object> kind, Map<String, dynamic> remote) =>
      kind.isSkippedByOld &&
      remote['encVersion'] == 3 &&
      remote['keyId'] != _keyRecord?['keyId'];

  /// The key that items are encrypted with now, or null without end-to-end
  /// encryption.
  String? get _usedKeyId =>
      _dataKey != null ? _keyRecord!['keyId'] as String? : null;

  /// Whether [cloud] is what this device would upload for [item] now.
  bool _isCurrent<T extends Object>(
          _CloudVersion cloud, _ItemKind<T> kind, T item) =>
      cloud.updatedAt == kind.updatedAtOf(item).millisecondsSinceEpoch &&
      cloud.encVersion == (_dataKey != null ? 3 : 2) &&
      // An item encrypted with an earlier key must be uploaded again.
      cloud.keyId == _usedKeyId &&
      (cloud.hasNewField || !kind.hasNewField(item));

  bool _isUpToDate<T extends Object>(_ItemKind<T> kind, T item) {
    final _CloudVersion? cloud =
        _cloudVersions[_docOf(kind, kind.idOf(item)).path];
    return cloud != null && _isCurrent(cloud, kind, item);
  }

  Future<Map<String, dynamic>?> _readCloudItem(
          Map<String, dynamic> data, String contentField) async =>
      (data['encrypted'] as bool?) == true
          ? _decryptCloudPayload(data, contentField)
          // Without what is about the document, or an item would keep it.
          : <String, dynamic>{
              for (final MapEntry<String, dynamic> field in data.entries)
                if (field.value is! Timestamp || _timeFields.contains(field.key))
                  if (!_documentFields.contains(field.key))
                    field.key: field.value,
            };

  static const Set<String> _timeFields = <String>{
    'date', 'createdAt', 'updatedAt', //
  };
  static const Set<String> _documentFields = <String>{
    'encrypted', 'encVersion', 'keyId', 'deleted', _fieldsField, //
  };

  /// encVersion 1: key that only existed on the original install.
  /// encVersion 2: UID-derived passphrase, survives reinstall.
  /// encVersion 3: end-to-end encrypted with the user's data key.
  Future<Map<String, dynamic>?> _decryptCloudPayload(
      Map<String, dynamic> data, String contentField) async {
    final dynamic rawPayload = data[contentField];
    if (rawPayload is! Map) return null;
    final Map<String, dynamic> payload = rawPayload.cast<String, dynamic>();
    final int encVersion = _encVersionOf(data);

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
      final Map<String, dynamic>? old = _oldKeyRecord;
      final Map<String, dynamic>? record =
          old != null && old['keyId'] == data['keyId'] ? old : _keyRecord;
      final String? key = record?['key'] as String?;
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
      !_isSigningOut &&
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
          if (!await _commit(uid!, <_CloudChange>[_changeOf(kind, id)])) {
            return await _failItemWrite();
          }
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
    if (cloudKeyId != _usedKeyId &&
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

  // ── Kinds of items ────────────────────────────────────────────────────────

  /// Everything that is synced. The names must never change, as they are used in
  /// the cloud and in local storage.
  late final List<_ItemKind<Object>> _kinds = <_ItemKind<Object>>[
    _events,
    _habits,
    _folders,
    _care,
  ];

  /// All collections with items. firestore.rules allows no others.
  static const List<String> _collections = <String>['events', 'habits'];

  late final _ItemKind<EventModel> _events = _ItemKind<EventModel>(
    box: _eventsBox,
    collection: 'events',
    idPrefix: '',
    contentField: 'payload',
    deletedName: 'deleted_events',
    importedName: 'imported_events',
    idOf: (EventModel e) => e.id,
    withId: (EventModel e, String id) => e.copyWith(id: id),
    updatedAtOf: (EventModel e) => e.updatedAt,
    withTime: _eventWithTime,
    withTimeAsRead: _eventWithTime,
    contentOf: (EventModel e) => jsonEncode(e.toJson()
      ..remove(EventFields.id)
      ..remove(EventFields.createdAt)
      ..remove(EventFields.updatedAt)),
    toJson: (EventModel e) => e.toJson(),
    fromJson: _eventFromJson,
    combine: _withLostPartsOf,
    withEdits: (EventModel e, EventModel before, EventModel after) =>
        e.withEdits(before, after),
    mergesOlder: false,
    newField: EventFields.folderId,
    hasNewField: (EventModel e) => e.hasFolderField,
  );

  /// Versions up to 1.4.3 do not know folders. If one of them saved [newer], the
  /// event stays where it was. What was chosen for a leap day and for single
  /// milestones is lost by all versions before 1.6.3.
  static EventModel _withLostPartsOf(EventModel newer, EventModel older) {
    final EventModel whole = newer.withChoicesOf(older);
    return whole.hasFolderField || !older.hasFolderField
        ? whole
        : whole.copyWith(folderId: () => older.folderId);
  }

  static EventModel _eventWithTime(EventModel e, DateTime at) =>
      e.copyWith(updatedAt: at);

  late final _ItemKind<HabitModel> _habits = _ItemKind<HabitModel>(
    box: _habitsBox,
    collection: 'habits',
    idPrefix: '',
    contentField: 'payload',
    deletedName: 'deleted_habits',
    importedName: 'imported_habits',
    idOf: (HabitModel h) => h.id,
    withId: (HabitModel h, String id) =>
        h.copyWith(id: id, hasDayLog: h.hasDayLog),
    updatedAtOf: (HabitModel h) => h.updatedAt,
    withTime: (HabitModel h, DateTime at) => h.copyWith(updatedAt: at),
    withTimeAsRead: (HabitModel h, DateTime at) =>
        h.copyWith(updatedAt: at, hasDayLog: h.hasDayLog),
    // Without the check-ins, which are merged.
    contentOf: (HabitModel h) =>
        jsonEncode(<dynamic>[h.title, h.color, h.emoji]),
    toJson: (HabitModel h) => h.toJson(),
    fromJson: (Map<String, dynamic> json, _) => HabitModel.fromMap(json),
    combine: (HabitModel newer, HabitModel older) => newer.mergedWith(older),
    mergesOlder: true,
  );

  // Folders are among the events, as the published firestore.rules allow no other
  // collection, and as old versions delete them there with the account. The id
  // of the document differs from the one inside, so that versions up to 1.4.3
  // skip it. For those before 1.3.1, which do not look at that, the content has
  // another name as well.
  late final _ItemKind<Folder> _folders = _ItemKind<Folder>(
    box: _foldersBox,
    collection: 'events',
    idPrefix: _prefixes[0],
    contentField: 'item',
    deletedName: 'deleted_folders',
    importedName: 'imported_folders',
    idOf: (Folder f) => f.id,
    withId: (Folder f, String id) => f.copyWith(id: id),
    updatedAtOf: (Folder f) => f.updatedAt,
    withTime: _folderWithTime,
    withTimeAsRead: _folderWithTime,
    contentOf: (Folder f) => jsonEncode(f.toJson()
      ..remove(FolderFields.id)
      ..remove(FolderFields.createdAt)
      ..remove(FolderFields.updatedAt)),
    toJson: (Folder f) => f.toJson(),
    fromJson: (Map<String, dynamic> json, _) => Folder.fromMap(json),
    combine: _withPrivacyOf,
    mergesOlder: false,
  );

  /// Two phones can each have made the first folder of a kind, which are then one.
  /// If one of them hides the names, the other must not bring them back onto the
  /// lock screen. In a later version of the same folder, the user chose that.
  static Folder _withPrivacyOf(Folder newer, Folder older) =>
      older.hideNames &&
              !newer.hideNames &&
              older.createdAt.millisecondsSinceEpoch !=
                  newer.createdAt.millisecondsSinceEpoch
          ? newer.copyWith(hideNames: true)
          : newer;

  static Folder _folderWithTime(Folder f, DateTime at) =>
      f.copyWith(updatedAt: at);

  // Among the events for the same reasons. Version 1.5.0 skips them as well.
  late final _ItemKind<CareTask> _care = _ItemKind<CareTask>(
    box: _careBox,
    collection: 'events',
    idPrefix: _prefixes[1],
    contentField: 'item',
    deletedName: 'deleted_care',
    importedName: 'imported_care',
    idOf: (CareTask t) => t.id,
    withId: (CareTask t, String id) => t.copyWith(id: id),
    updatedAtOf: (CareTask t) => t.updatedAt,
    withTime: _careWithTime,
    withTimeAsRead: _careWithTime,
    withEditTime: (CareTask t, DateTime at) =>
        t.copyWith(editedAt: at, updatedAt: at),
    // Without the log, which is merged.
    contentOf: (CareTask t) => jsonEncode(t.toJson()
      ..remove(CareFields.id)
      ..remove(CareFields.log)
      ..remove(CareFields.createdAt)
      ..remove(CareFields.editedAt)
      ..remove(CareFields.updatedAt)),
    toJson: (CareTask t) => t.toJson(),
    fromJson: (Map<String, dynamic> json, _) => CareTask.fromMap(json),
    combine: (CareTask newer, CareTask older) => newer.mergedWith(older),
    mergesOlder: true,
  );

  static CareTask _careWithTime(CareTask t, DateTime at) => t.changedAt(at);

  /// What document ids of other kinds in the collection of the events start with.
  static const List<String> _prefixes = <String>['folder~', 'care~'];

  /// Of the account [uid], or the one that is signed in.
  DocumentReference<Map<String, dynamic>> _docOf(
          _ItemKind<Object> kind, String id, {String? uid}) =>
      _firestore!
          .collection('users').doc(uid ?? _authService.currentUser!.uid)
          .collection(kind.collection).doc('${kind.idPrefix}$id');
}

// ── Data classes ───────────────────────────────────────────────────────────

/// What differs between the kinds of items that are synced, such as events and
/// habits.
class _ItemKind<T extends Object> {
  const _ItemKind({
    required this.box,
    required this.collection,
    required this.idPrefix,
    required this.contentField,
    required this.deletedName,
    required this.importedName,
    required this.idOf,
    required this.withId,
    required this.updatedAtOf,
    required this.withTime,
    required this.withTimeAsRead,
    this.withEditTime,
    required this.contentOf,
    required this.toJson,
    required this.fromJson,
    required this.combine,
    this.withEdits,
    required this.mergesOlder,
    this.newField,
    this.hasNewField = _hasNone,
  });

  final Box<T>? box;

  /// Where the documents are in the cloud. Several kinds can share a collection
  /// if they have different prefixes.
  final String collection;

  /// Comes before the id of an item in the id of its document.
  final String idPrefix;

  /// Whether versions that came before this kind skip its documents.
  bool get isSkippedByOld => idPrefix.isNotEmpty;

  /// The field of a document that holds the encrypted item.
  final String contentField;

  /// Where deletions that are not in the cloud yet are kept locally.
  final String deletedName;

  /// Where the times of imports are kept until the next pull.
  final String importedName;

  final String Function(T) idOf;
  final T Function(T, String id) withId;
  final DateTime Function(T) updatedAtOf;
  final T Function(T, DateTime) withTime;

  /// Like [withTime], but the item still counts as written by the version of the
  /// app that it was read from.
  final T Function(T, DateTime) withTimeAsRead;

  /// Like [withTimeAsRead], for a version that was edited at that time, if a kind
  /// keeps the time of edits apart from that of other changes.
  final T Function(T, DateTime)? withEditTime;

  /// Tells whether a file has another version, apart from what is merged.
  final String Function(T) contentOf;
  final Map<String, dynamic> Function(T) toJson;
  final T Function(Map<String, dynamic> json, T? local) fromJson;

  /// Returns [newer] itself if the other version adds nothing to it.
  final T Function(T newer, T older) combine;

  /// Returns the item with what was changed between the two others, if a kind
  /// combines edits of different parts. Only for the events so far.
  final T Function(T, T before, T after)? withEdits;

  /// Whether an older version in the cloud can still add something. If not, it
  /// is not even decrypted.
  final bool mergesOlder;

  /// A field of the JSON that older versions of the app lose, if there is one.
  final String? newField;

  /// Whether an item has the [newField].
  final bool Function(T) hasNewField;

  static bool _hasNone(Object item) => false;

  /// Calls [action] with the type of the items, which is lost in a list of kinds.
  R withType<R>(R Function<S extends Object>(_ItemKind<S> kind) action) =>
      action<T>(this);

  /// False for documents of another kind, and for those that no version of the
  /// app writes. The app could not start again with such an item.
  bool isUsable(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final Object? id = doc.data()['id'];
    return id is String &&
        doc.id == '$idPrefix$id' &&
        SyncService._isUsableId(id);
  }
}

/// What a pull did with the items of one kind.
typedef _PulledKind = ({
  int restored,
  int decryptionFailures,

  /// How many were left out, see [SyncService.unprotectedCount].
  int unprotected,

  /// Whether this device has something that the cloud lacks.
  bool needsPush,

  /// Whether the user changed items that the pull would have replaced.
  bool editedMeanwhile,
});

/// A document to bring up to date. [resolve] gets what it holds now and returns
/// what to write, or null for nothing.
class _CloudChange {
  const _CloudChange(this.doc, this.resolve);

  final DocumentReference<Map<String, dynamic>> doc;
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic>? remote,
      List<Future<void> Function()> whenDone) resolve;
}

/// Says that the changes have to be written in more than one transaction.
class _TooMuchAtOnce implements Exception {
  const _TooMuchAtOnce();
}

/// The state of a cloud document, without its contents.
typedef _CloudVersion = ({
  int updatedAt,
  int encVersion,
  String? keyId,
  bool hasNewField,
});

/// A decrypted cloud document.
class _CloudItem {
  const _CloudItem(this.kind, this.doc, this.id, this.updatedAt, this.json);

  final _ItemKind<Object> kind;
  final DocumentReference<Map<String, dynamic>> doc;
  final String id;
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
    this.foldersCount = 0,
    this.careCount = 0,
    this.failed = false,
  });

  final int eventsCount;
  final int habitsCount;
  final int foldersCount;
  final int careCount;

  /// True when it is unknown whether there is a backup.
  final bool failed;

  bool get hasBackup =>
      eventsCount > 0 || habitsCount > 0 || foldersCount > 0 || careCount > 0;
}

class RestoreResult {
  const RestoreResult({
    required this.restored,
    required this.decryptionFailures,
    this.unprotected = 0,
    this.failed = false,
    this.locked = false,
  });

  final int restored;
  final int decryptionFailures;

  /// How many were left out, see [SyncService.unprotectedCount].
  final int unprotected;

  /// True when the cloud could not be read at all.
  final bool failed;

  /// True when the backup is end-to-end encrypted and this device has not been
  /// unlocked with the passphrase yet.
  final bool locked;

  /// True when cloud had data but NONE could be decrypted.
  bool get isDecryptionFailure => decryptionFailures > 0 && restored == 0;
}

