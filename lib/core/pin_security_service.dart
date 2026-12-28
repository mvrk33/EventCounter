import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'hive_boxes.dart';

/// Derives encryption key from a passphrase using PBKDF2.
/// Returns the base64-encoded derived key (32 bytes).
Future<String> deriveKeyFromPassphrase(
  String passphrase, {
  required String salt,
  int iterations = 100000,
}) async {
  final List<int> passphraseBytes = utf8.encode(passphrase);
  final List<int> saltBytes = utf8.encode(salt);

  final Pbkdf2 pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac(Sha256()),
    iterations: iterations,
    bits: 256,
  );

  final SecretKey derivedKey = await pbkdf2.deriveKey(
    secretKey: SecretKey(passphraseBytes),
    nonce: saltBytes,
  );

  return base64Encode(await derivedKey.extractBytes());
}

final Provider<PinSecurityService> pinSecurityServiceProvider =
    Provider<PinSecurityService>((Ref ref) {
  return PinSecurityService(
    settingsBox: Hive.isBoxOpen(HiveBoxes.settings)
        ? Hive.box<dynamic>(HiveBoxes.settings)
        : null,
  );
});

/// True when the app lock screen should be shown.
final StateProvider<bool> appLockedProvider = StateProvider<bool>(
    (Ref ref) => ref.read(pinSecurityServiceProvider).isAppLockEnabled);

/// True while the settings ask for a fingerprint or PIN. That prompt covers the
/// app, which must not bring up the lock screen with a second one.
final StateProvider<bool> confirmingIdentityProvider =
    StateProvider<bool>((Ref ref) => false);

class PinSecurityService {
  PinSecurityService({required Box<dynamic>? settingsBox})
      : _settingsBox = settingsBox;

  final Box<dynamic>? _settingsBox;
  final Cipher _cipher = AesGcm.with256bits();

  static const String _keyKey = 'security_key_b64_v1';
  static const String _appLockKey = 'security_app_lock_enabled_v1';
  static const String _localItemsKey = 'sync_local_items_v1';

  // Encryption is always on — these getters kept for backward compat with
  // export_service.dart and sync_service.dart which check them.
  bool get isLocalBackupEncryptionEnabled => true;
  bool get isCloudBackupEncryptionEnabled => true;

  // App lock via system biometrics / device credential.
  bool get isAppLockEnabled {
    return (_settingsBox?.get(_appLockKey) as bool?) ?? false;
  }

  /// Tells when the app lock was turned on or off.
  Listenable? get appLockChanges =>
      _settingsBox?.listenable(keys: <String>[_appLockKey]);

  Future<void> setAppLockEnabled(bool enabled) async {
    if (_settingsBox == null) return;
    await _settingsBox.put(_appLockKey, enabled);
    await applyPreviewProtection();
  }

  /// Keeps events out of the preview in Android's list of recent apps while the
  /// app lock is on. iOS already shows the lock screen there.
  Future<void> applyPreviewProtection() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await const MethodChannel('event_counter/app')
          .invokeMethod<void>('hidePreview', isAppLockEnabled);
    } catch (e) {
      debugPrint('Hiding the preview failed: $e');
    }
  }

  /// Whose items are on this device, as {uid, encrypted, moved}. Kept here
  /// because Android backs up the settings, but not what sync remembers: that
  /// holds the key of end-to-end encryption.
  Map<String, dynamic>? get localItemsRecord =>
      (_settingsBox?.get(_localItemsKey) as Map?)?.cast<String, dynamic>();

  Future<void> saveLocalItemsRecord(Map<String, dynamic>? record) async {
    if (mapEquals(record, localItemsRecord)) return;
    await _settingsBox?.put(_localItemsKey, record);
  }

  Future<void> ensureEncryptionKey() async {
    if (_settingsBox == null) return;
    if (_currentKeyBytes() != null) return;
    await _settingsBox.put(_keyKey, base64Encode(_randomBytes(32)));
  }

  Future<Map<String, String>?> encryptJson(Map<String, dynamic> json) async {
    await ensureEncryptionKey();
    final List<int>? key = _currentKeyBytes();
    if (key == null) return null;

    final List<int> nonce = _randomBytes(12);
    final SecretBox box = await _cipher.encrypt(
      utf8.encode(jsonEncode(json)),
      secretKey: SecretKey(key),
      nonce: nonce,
    );

    return <String, String>{
      'nonce': base64Encode(nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  Future<Map<String, dynamic>?> decryptJson(
      Map<String, dynamic> payload) async {
    final List<int>? key = _currentKeyBytes();
    if (key == null) return null;

    try {
      final String nonceRaw = (payload['nonce'] ?? '').toString();
      final String cipherRaw = (payload['ciphertext'] ?? '').toString();
      final String macRaw = (payload['mac'] ?? '').toString();
      if (nonceRaw.isEmpty || cipherRaw.isEmpty || macRaw.isEmpty) return null;

      final SecretBox box = SecretBox(
        base64Decode(cipherRaw),
        nonce: base64Decode(nonceRaw),
        mac: Mac(base64Decode(macRaw)),
      );
      final List<int> clear = await _cipher.decrypt(
        box,
        secretKey: SecretKey(key),
      );
      final dynamic decoded = jsonDecode(utf8.decode(clear));
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return decoded.cast<String, dynamic>();
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>?> encryptString(String clearText) async {
    await ensureEncryptionKey();
    final List<int>? key = _currentKeyBytes();
    if (key == null) return null;

    final List<int> nonce = _randomBytes(12);
    final SecretBox box = await _cipher.encrypt(
      utf8.encode(clearText),
      secretKey: SecretKey(key),
      nonce: nonce,
    );

    return <String, String>{
      'nonce': base64Encode(nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  Future<String?> decryptString(Map<String, dynamic> payload) async {
    final List<int>? key = _currentKeyBytes();
    if (key == null) return null;

    try {
      final String nonceRaw = (payload['nonce'] ?? '').toString();
      final String cipherRaw = (payload['ciphertext'] ?? '').toString();
      final String macRaw = (payload['mac'] ?? '').toString();
      if (nonceRaw.isEmpty || cipherRaw.isEmpty || macRaw.isEmpty) return null;
      final SecretBox box = SecretBox(
        base64Decode(cipherRaw),
        nonce: base64Decode(nonceRaw),
        mac: Mac(base64Decode(macRaw)),
      );
      final List<int> clear = await _cipher.decrypt(
        box,
        secretKey: SecretKey(key),
      );
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  // Kept for import backward-compat with old passphrase-encrypted backups.
  bool get isPassphraseBackupEncryptionEnabled => false;
  String? get passphraseBackupSalt => null;

  Future<Map<String, String>?> encryptStringWithPassphrase(
    String clearText,
    String passphrase, {
    required String salt,
  }) async {
    return encryptWithKey(clearText, await _keyFor(passphrase, salt));
  }

  Future<String?> decryptStringWithPassphrase(
    Map<String, dynamic> payload,
    String passphrase, {
    required String salt,
  }) async {
    return decryptWithKey(payload, await _keyFor(passphrase, salt));
  }

  /// Key derivation is deliberately slow, so derived keys are kept in memory:
  /// a sync would otherwise repeat it for every single item.
  final Map<(String, String), Future<List<int>>> _derivedKeys =
      <(String, String), Future<List<int>>>{};

  Future<List<int>> _keyFor(String passphrase, String salt) {
    return _derivedKeys[(passphrase, salt)] ??=
        _deriveInBackground(passphrase, salt, 100000);
  }

  // ── End-to-end encryption primitives ──────────────────────────────────────

  static const int _wrapIterations = 600000;

  /// More would keep the phone busy for minutes, and only comes from damaged or
  /// forged settings.
  static const int _maxWrapIterations = 5000000;

  List<int> newRandomKey() => _randomBytes(32);

  String newRandomId() => base64Encode(_randomBytes(16));

  /// Encrypts [dataKey] with a key derived from [passphrase]. The result is
  /// safe to store in the cloud: it is useless without the passphrase.
  Future<Map<String, dynamic>> wrapKey(
      List<int> dataKey, String passphrase) async {
    final String salt = newRandomId();
    final List<int> wrappingKey =
        await _deriveInBackground(passphrase, salt, _wrapIterations);
    return <String, dynamic>{
      'salt': salt,
      'iterations': _wrapIterations,
      'wrappedKey': await encryptWithKey(base64Encode(dataKey), wrappingKey),
    };
  }

  /// Reverses [wrapKey]. Returns null if [passphrase] is wrong, and throws if
  /// [wrapped] is damaged.
  Future<List<int>?> unwrapKey(
      Map<String, dynamic> wrapped, String passphrase) async {
    final dynamic payload = wrapped['wrappedKey'];
    if (payload is! Map) return null;
    final int iterations = (wrapped['iterations'] as num).toInt();
    if (iterations < 1 || iterations > _maxWrapIterations) {
      throw const FormatException('Damaged encryption settings');
    }
    final List<int> wrappingKey = await _deriveInBackground(
      passphrase,
      wrapped['salt'].toString(),
      iterations,
    );
    final String? clear =
        await decryptWithKey(payload.cast<String, dynamic>(), wrappingKey);
    return clear == null ? null : base64Decode(clear);
  }

  static Future<List<int>> _deriveInBackground(
      String passphrase, String salt, int iterations) async {
    return base64Decode(await Isolate.run(() => deriveKeyFromPassphrase(
        passphrase, salt: salt, iterations: iterations)));
  }

  Future<Map<String, String>> encryptWithKey(
      String clearText, List<int> key) async {
    final List<int> nonce = _randomBytes(12);
    final SecretBox box = await _cipher.encrypt(
      utf8.encode(clearText),
      secretKey: SecretKey(key),
      nonce: nonce,
    );
    return <String, String>{
      'nonce': base64Encode(nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  /// Returns null if [payload] is malformed or [key] is wrong.
  Future<String?> decryptWithKey(
      Map<String, dynamic> payload, List<int> key) async {
    try {
      final SecretBox box = SecretBox(
        base64Decode(payload['ciphertext'].toString()),
        nonce: base64Decode(payload['nonce'].toString()),
        mac: Mac(base64Decode(payload['mac'].toString())),
      );
      return utf8.decode(
          await _cipher.decrypt(box, secretKey: SecretKey(key)));
    } catch (_) {
      return null;
    }
  }

  List<int>? _currentKeyBytes() {
    final String? raw = _settingsBox?.get(_keyKey) as String?;
    if (raw == null || raw.isEmpty) return null;
    return base64Decode(raw);
  }

  List<int> _randomBytes(int length) {
    final Random random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256),
        growable: false);
  }
}
