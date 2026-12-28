import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/hive_boxes.dart';

/// A version that is newer than the one installed.
@immutable
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.notes,
    required this.page,
    this.apk,
  });

  /// For example "1.4.0".
  final String version;

  /// What has changed, as plain text.
  final String notes;

  /// The page of the release, for downloading it with the browser.
  final String page;

  /// Null if the release has none.
  final UpdateFile? apk;
}

/// The APK of a release.
@immutable
class UpdateFile {
  const UpdateFile({required this.url, required this.size, this.sha256});

  final String url;

  /// In bytes.
  final int size;

  /// In hexadecimal digits, if GitHub gives it.
  final String? sha256;
}

enum InstallStart {
  /// Android's own screen asks the user from here on.
  started,

  /// The user first has to allow this app to install others. The settings for
  /// that were opened.
  needsPermission,

  /// The file is not a newer version of this app.
  refused,
}

final Provider<UpdateService> updateServiceProvider =
    Provider<UpdateService>((Ref ref) => UpdateService());

/// Whether this installation gets its updates from GitHub.
final FutureProvider<bool> usesGitHubUpdatesProvider =
    FutureProvider<bool>((Ref ref) => ref.watch(updateServiceProvider).isUsed);

/// Asks GitHub whether there is a newer release, and downloads it. Android
/// installs the APK, and only if it has the same signature as this app.
class UpdateService {
  UpdateService({
    Future<String> Function(String url)? fetch,
    Future<Stream<List<int>>> Function(HttpClient client, String url)? open,
    DateTime Function()? now,
  })  : _fetch = fetch ?? _fetchText,
        _open = open ?? _openUrl,
        _now = now ?? DateTime.now;

  final Future<String> Function(String url) _fetch;
  final Future<Stream<List<int>>> Function(HttpClient client, String url) _open;
  final DateTime Function() _now;

  static const String _repository = 'mvrk33/EventCounter';
  static const String _releases = 'https://github.com/$_repository/releases';

  /// A file of the latest release with the same description as [api].
  @visibleForTesting
  static const String description = '$_releases/latest/download/latest.json';

  /// Answers only 60 times an hour for one address, and all phones of a mobile
  /// network can have the same.
  @visibleForTesting
  static const String api =
      'https://api.github.com/repos/$_repository/releases/latest';

  static const String _automaticKey = 'update_check';
  static const String _checkedKey = 'update_checked_at';
  static const String _shownKey = 'update_shown';

  Box<dynamic> get _settings => Hive.box<dynamic>(HiveBoxes.settings);

  /// Google Play does its own updates, and there are only releases for Android.
  Future<bool> get isUsed async =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      (await PackageInfo.fromPlatform()).installerStore !=
          'com.android.vending';

  /// Whether to look for updates without being asked. Not before the user has
  /// agreed: GitHub then sees the address of the phone.
  bool get isAutomatic => _settings.get(_automaticKey) == true;

  Future<void> setAutomatic(bool on) => _settings.put(_automaticKey, on);

  /// Whether the user still has to be asked.
  bool get isUndecided => !_settings.containsKey(_automaticKey);

  /// The latest release if it is newer than this app. Throws if that cannot be
  /// found out.
  Future<AppUpdate?> check() async {
    final String installed = (await PackageInfo.fromPlatform()).version;
    final AppUpdate? latest = readRelease(await _fetchLatest());
    return latest != null && isNewer(latest.version, installed) ? latest : null;
  }

  Future<String> _fetchLatest() async {
    try {
      return await _fetch(description);
    } on HttpException catch (e) {
      debugPrint('No description of the latest release: $e');
      return _fetch(api);
    }
  }

  /// The same as [check], for when the app is opened: at most once a day, only
  /// if the user has not been told about that version, and without ever failing.
  Future<AppUpdate?> checkQuietly() async {
    try {
      if (!isAutomatic || _checkedRecently || !await isUsed) return null;
      final AppUpdate? update = await check();
      if (update != null && update.version != _settings.get(_shownKey)) {
        return update;
      }
      await _settings.put(_checkedKey, _now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('Looking for an update failed: $e');
    }
    return null;
  }

  bool get _checkedRecently {
    final int? at = _settings.get(_checkedKey) as int?;
    if (at == null) return false;
    // Negative if the clock was set back.
    final int age = _now().millisecondsSinceEpoch - at;
    return age >= 0 && age < const Duration(days: 1).inMilliseconds;
  }

  /// Call this when the user has closed the notice about [update]. Until then it
  /// is offered again whenever the app is opened: Android 11 ends the app when
  /// the user allows it to install updates.
  Future<void> markShown(AppUpdate update) =>
      _settings.putAll(<String, dynamic>{
        _shownKey: update.version,
        _checkedKey: _now().millisecondsSinceEpoch,
      });

  /// Reads GitHub's description of a release. Null if it is not a version of the
  /// app that users should get.
  /// [processor] is that of this phone: "arm64", "arm" or "x64".
  @visibleForTesting
  static AppUpdate? readRelease(String json, {String? processor}) {
    final dynamic release = jsonDecode(json);
    if (release is! Map ||
        release['draft'] == true ||
        release['prerelease'] == true) {
      return null;
    }
    final String version =
        (release['tag_name'] ?? '').toString().replaceFirst('v', '');
    if (_numbers(version) == null) return null;
    // By the start of their names, see [_kind].
    final Map<String?, UpdateFile> apks = <String?, UpdateFile>{};
    final dynamic assets = release['assets'];
    for (final dynamic asset in assets is List ? assets : const <dynamic>[]) {
      final String link =
          asset is Map ? asset['browser_download_url'].toString() : '';
      // Nothing from anywhere else.
      final dynamic size = asset is Map ? asset['size'] : null;
      if (link.startsWith('$_releases/download/') &&
          link.endsWith('.apk') &&
          size is int &&
          size > 0 &&
          size <= _maxApkBytes) {
        final RegExpMatch? digest = RegExp(r'^sha256:([0-9a-f]{64})$')
            .firstMatch((asset as Map)['digest'].toString());
        apks.putIfAbsent(_kind(link),
            () => UpdateFile(url: link, size: size, sha256: digest?[1]));
      }
    }
    return AppUpdate(
        version: version,
        notes: _plainText((release['body'] ?? '').toString()),
        page: '$_releases/tag/v$version',
        apk: apks[processor ?? _processor] ?? apks[null]);
  }

  /// "arm64" for event-counter-arm64-1.4.3.apk, which only runs on phones with
  /// that processor. Null for event-counter-1.4.3.apk, which runs on all.
  static String? _kind(String link) =>
      switch (RegExp(r'/event-counter-(arm64|arm32|x86_64)-[^/]*$')
          .firstMatch(link)?[1]) {
        'arm32' => 'arm',
        'x86_64' => 'x64',
        final String? kind => kind,
      };

  /// What the app runs as: ... on "android_arm64".
  static final String? _processor =
      RegExp(r'_(\w+)"$').firstMatch(Platform.version)?[1];

  static const int _maxApkBytes = 300 * 1024 * 1024;
  static const MethodChannel _appChannel = MethodChannel('event_counter/app');

  static Future<Directory> _folder() async =>
      Directory('${(await getTemporaryDirectory()).path}/updates');

  bool _hasCleanedUp = false;

  /// Removes the file of an update that was installed or given up. Only the
  /// first time, right after the app was started: later it may still be needed.
  Future<void> cleanUp() async {
    if (_hasCleanedUp) return;
    _hasCleanedUp = true;
    try {
      final Directory folder = await _folder();
      if (await folder.exists()) await folder.delete(recursive: true);
    } catch (e) {
      debugPrint('The downloaded update was not removed: $e');
    }
  }

  /// Downloads [apk] and returns the file, whose contents have been checked.
  /// [onProgress] gets the bytes so far. Stops with an error once [isCancelled].
  Future<File> download(
    UpdateFile apk, {
    required void Function(int bytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    final Directory folder = await _folder();
    // Left from an earlier update.
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);
    // A name of its own: a cancelled download that ends late removes its file.
    final File file =
        File('${folder.path}/${DateTime.now().microsecondsSinceEpoch}.apk');
    final HttpClient client = HttpClient()
      ..userAgent = _userAgent
      ..connectionTimeout = const Duration(seconds: 15);
    final IOSink sink = file.openWrite();
    try {
      final HashSink hash = Sha256().toSync().newHashSink();
      int bytes = 0;
      // Without a connection, nothing would ever come: neither an answer nor the
      // next part.
      const Duration patience = Duration(seconds: 30);
      final Stream<List<int>> chunks =
          (await _open(client, apk.url).timeout(patience)).timeout(patience);
      await for (final List<int> chunk in chunks) {
        if (isCancelled()) throw const HttpException('Cancelled');
        bytes += chunk.length;
        if (bytes > apk.size) break;
        sink.add(chunk);
        hash.add(chunk);
        onProgress(bytes);
        // So that the memory does not fill up if the storage is slow.
        await sink.flush();
      }
      hash.close();
      final String sha256 = (await hash.hash())
          .bytes
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      if (bytes != apk.size || (apk.sha256 != null && apk.sha256 != sha256)) {
        throw const HttpException('The download is not complete');
      }
      await sink.close();
      return file;
    } catch (_) {
      await sink.close().catchError((_) {});
      await file.delete().catchError((_) => file);
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static Future<Stream<List<int>>> _openUrl(
      HttpClient client, String url) async {
    final HttpClientResponse response =
        await (await client.getUrl(Uri.parse(url))).close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub answered ${response.statusCode}');
    }
    return response;
  }

  /// Opens Android's screen for installing [file].
  Future<InstallStart> install(File file) async {
    final String? answer =
        await _appChannel.invokeMethod<String>('installUpdate', file.path);
    return InstallStart.values.asNameMap()[answer] ?? InstallStart.refused;
  }

  /// The notes are Markdown, with headings and lists only.
  static String _plainText(String markdown) => markdown
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'^#+ *', multiLine: true), '')
      .replaceAll(RegExp(r'^[-*] +', multiLine: true), '• ')
      .replaceAll(RegExp(r'[*`]'), '')
      .trim();

  @visibleForTesting
  static bool isNewer(String version, String installed) {
    final List<int>? a = _numbers(version);
    final List<int>? b = _numbers(installed);
    if (a == null || b == null) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static List<int>? _numbers(String version) {
    final RegExpMatch? match =
        RegExp(r'^(\d{1,6})\.(\d{1,6})\.(\d{1,6})$').firstMatch(version);
    return match == null
        ? null
        : <int>[for (int i = 1; i <= 3; i++) int.parse(match[i]!)];
  }

  /// GitHub requires a name. It says nothing about the user or the phone.
  static const String _userAgent = 'EventCounter';

  static Future<String> _fetchText(String url) async {
    final HttpClient client = HttpClient()..userAgent = _userAgent;
    try {
      return await _read(client, url).timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _read(HttpClient client, String url) async {
    final Stream<List<int>> response = await _openUrl(client, url);
    final BytesBuilder bytes = BytesBuilder(copy: false);
    await for (final List<int> chunk in response) {
      bytes.add(chunk);
      if (bytes.length > 1024 * 1024) {
        throw const HttpException('The answer is too long');
      }
    }
    return utf8.decode(bytes.takeBytes());
  }
}
