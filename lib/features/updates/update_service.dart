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
import 'release_notes.dart';

/// A version that is newer than the one installed.
@immutable
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.notes,
    required this.page,
    this.apk,
    this.installed,
  });

  /// For example "1.4.0".
  final String version;

  /// What has changed, in Markdown. See [readReleaseNotes].
  final String notes;

  /// The page of the release, for downloading it with the browser.
  final String page;

  /// Null if the release has none for this phone.
  final UpdateFile? apk;

  /// The version the user has now, if that is an older one.
  final String? installed;
}

/// The APK of a release.
@immutable
class UpdateFile {
  const UpdateFile({required this.url, required this.size, this.sha256});

  final String url;

  /// In bytes.
  final int size;

  /// In hexadecimal digits. A file without one is never installed.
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
    Provider<UpdateService>((Ref ref) => UpdateService(),
        dependencies: const <ProviderOrFamily>[]);

/// What a server sends of a file.
typedef FilePart = ({Stream<List<int>> bytes, int from});

/// Whether this installation gets its updates from GitHub.
final FutureProvider<bool> usesGitHubUpdatesProvider =
    FutureProvider<bool>((Ref ref) => ref.watch(updateServiceProvider).isUsed);

/// Asks GitHub whether there is a newer release, and downloads it. Android
/// installs the APK, and only if it has the same signature as this app.
class UpdateService {
  UpdateService({
    Future<String> Function(String url)? fetch,
    Future<FilePart> Function(HttpClient client, String url, int from)? open,
    DateTime Function()? now,
  })  : _fetch = fetch ?? _fetchText,
        _open = open ?? _openPart,
        _now = now ?? DateTime.now;

  final Future<String> Function(String url) _fetch;
  /// Asks for the file at a URL without the first bytes. The answer can begin
  /// earlier all the same.
  final Future<FilePart> Function(HttpClient client, String url, int from)
      _open;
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

  /// The version the user does not want to be told about again.
  static const String _shownKey = 'update_shown';

  /// The last day on which an update was offered, or the notes of the installed
  /// version were shown.
  static const String _dayKey = 'update_told_on';

  /// The version the user has begun to install.
  static const String _startedKey = 'update_started';

  /// The version that was offered last, and its notes.
  static const String _offeredKey = 'update_offered';

  /// When GitHub answered last, and the latest version then.
  static const String _lookedKey = 'update_looked_at';
  static const String _newestKey = 'update_newest';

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

  /// Tells when [isAutomatic] changes: the app also asks by itself.
  ValueListenable<Box<dynamic>> get automaticChanges =>
      _settings.listenable(keys: <String>[_automaticKey]);

  Future<void> setAutomatic(bool on) => _settings.put(_automaticKey, on);

  /// Whether the user still has to be asked.
  bool get isUndecided => !_settings.containsKey(_automaticKey);

  /// The latest release if it is newer than this app. Throws if that cannot be
  /// found out.
  Future<AppUpdate?> check() async {
    final String installed = (await PackageInfo.fromPlatform()).version;
    final AppUpdate latest = await _fetchLatest(installed);
    await _settings.putAll(<String, dynamic>{
      _lookedKey: _now().millisecondsSinceEpoch,
      _newestKey: latest.version,
    });
    return isNewer(latest.version, installed) ? latest : null;
  }

  /// When GitHub answered last, or null if it was never asked.
  DateTime? get lookedAt => switch (_settings.get(_lookedKey)) {
        final int at => DateTime.fromMillisecondsSinceEpoch(at),
        _ => null,
      };

  /// The latest version at [lookedAt], if it is newer than [installed].
  String? newerThan(String installed) => switch (_settings.get(_newestKey)) {
        final String version when isNewer(version, installed) => version,
        _ => null,
      };

  /// Whether the user has said that [update] should not come up by itself.
  bool isSkipped(AppUpdate update) => _settings.get(_shownKey) == update.version;

  Future<AppUpdate> _fetchLatest(String installed) async {
    Future<AppUpdate> from(String url) async =>
        readRelease(await _fetch(url), installed: installed) ??
        (throw const FormatException('This is no release'));
    try {
      return await from(description);
    } on Exception catch (e) {
      // The file is missing or damaged. Without a connection, the other address
      // would not answer either.
      if (e is! HttpException && e is! FormatException) rethrow;
      debugPrint('No description of the latest release: $e');
      return from(api);
    }
  }

  /// The same as [check], for when the app is opened: at most once a day, only
  /// if the user has not been told about that version, and without ever failing.
  Future<AppUpdate?> checkQuietly() async {
    try {
      if (!isAutomatic || !await isUsed) return null;
      final bool isInstalling = await _isInstalling;
      if (!isInstalling && (_wasToldToday || _checkedRecently)) return null;
      final AppUpdate? update = await check();
      if (update != null &&
          (isInstalling || update.version != _settings.get(_shownKey))) {
        return update;
      }
      // What the user has begun to install is no longer there.
      if (update == null) await _settings.delete(_startedKey);
      await _settings.put(_checkedKey, _now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('Looking for an update failed: $e');
    }
    return null;
  }

  /// Whether the user was in the middle of an update when the app ended. Then
  /// it is offered again right away: Android 11 ends the app when the user
  /// allows it to install updates.
  Future<bool> get _isInstalling async {
    final dynamic started = _settings.get(_startedKey);
    return started is String &&
        isNewer(started, (await PackageInfo.fromPlatform()).version);
  }

  bool get _checkedRecently {
    final int? at = _settings.get(_checkedKey) as int?;
    if (at == null) return false;
    // Negative if the clock was set back.
    final int age = _now().millisecondsSinceEpoch - at;
    return age >= 0 && age < const Duration(days: 1).inMilliseconds;
  }

  /// For example "2027-01-31".
  String get _today => _now().toIso8601String().substring(0, 10);

  bool get _wasToldToday => _settings.get(_dayKey) == _today;

  /// Call this when [update] is offered. Keeps the notes for [justInstalled],
  /// and nothing comes up by itself for the rest of the day.
  Future<void> markOffered(AppUpdate update) =>
      _settings.putAll(<String, dynamic>{
        _dayKey: _today,
        _offeredKey: <String, String>{
          'version': update.version,
          'notes': update.notes,
        },
      });

  /// Call this when the user has decided to install [update]. Until the card is
  /// closed, it comes back whenever the app is opened.
  Future<void> markStarted(AppUpdate update) =>
      _settings.put(_startedKey, update.version);

  /// Call this when the user has cancelled the download.
  Future<void> markStopped() => _settings.delete(_startedKey);

  /// "Skip this version": this version is not offered again by itself, only in the settings.
  /// A newer one is.
  Future<void> markShown(AppUpdate update) async {
    await _settings.putAll(<String, dynamic>{
      _shownKey: update.version,
      _checkedKey: _now().millisecondsSinceEpoch,
    });
    await _settings.delete(_startedKey);
  }

  /// "Not now": the latest version is offered again from tomorrow on.
  Future<void> remindTomorrow() async {
    await _settings.put(_dayKey, _today);
    // Tomorrow can be less than a day away.
    await _settings.deleteAll(<String>[_shownKey, _checkedKey, _startedKey]);
  }

  /// This version with its notes, if the app was updated to it since it was
  /// offered. Null for a new installation. Never asks GitHub and never fails.
  Future<AppUpdate?> justInstalled() async {
    try {
      final dynamic offered = _settings.get(_offeredKey);
      if (offered is! Map) return null;
      final String version = offered['version'].toString();
      final String installed = (await PackageInfo.fromPlatform()).version;
      if (isNewer(version, installed)) return null;
      final String notes = offered['notes'].toString();
      if (version == installed && readReleaseNotes(notes).isNotEmpty) {
        return AppUpdate(
            version: version, notes: notes, page: '$_releases/tag/v$version');
      }
      // There is nothing to say, or another way led to a later version, whose
      // notes are not known.
      await _settings.delete(_offeredKey);
    } catch (e) {
      debugPrint('The notes of this version were not read: $e');
    }
    return null;
  }

  /// Call this when the user is told what [justInstalled] says, which is once.
  Future<void> markWelcomed() async {
    await _settings.put(_dayKey, _today);
    await _settings.deleteAll(<String>[_offeredKey, _startedKey]);
  }

  /// Reads GitHub's description of a release. Null if it is not a version of the
  /// app that users should get.
  /// [processor] is that of this phone: "arm64", "arm" or "x64".
  @visibleForTesting
  static AppUpdate? readRelease(String json,
      {String? processor, String? installed}) {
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
      // Parsing resolves "..", which would lead to another repository.
      final String link =
          '${Uri.tryParse(asset is Map ? asset['browser_download_url'].toString() : '')}';
      // Nothing from anywhere else.
      final dynamic size = asset is Map ? asset['size'] : null;
      if (link.startsWith('$_releases/download/') &&
          link.endsWith('.apk') &&
          size is int &&
          size > 0 &&
          size <= _maxApkBytes) {
        final RegExpMatch? digest = RegExp(r'^sha256:([0-9a-f]{64})$')
            .firstMatch((asset as Map)['digest'].toString());
        // Without a checksum, the user gets the page of the release instead.
        if (digest == null) continue;
        apks.putIfAbsent(_kind(link),
            () => UpdateFile(url: link, size: size, sha256: digest[1]));
      }
    }
    final String notes = (release['body'] ?? '').toString();
    return AppUpdate(
        version: version,
        notes: notes.substring(0, notes.length.clamp(0, maxNotesLength)),
        page: '$_releases/tag/v$version',
        apk: apks[processor ?? _processor] ?? apks[null],
        installed: installed);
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
  /// What there is of one that the user still wants stays, see [download].
  Future<void> cleanUp() async {
    if (_hasCleanedUp) return;
    _hasCleanedUp = true;
    try {
      final Directory folder = await _folder();
      if (!await _isInstalling) await _clear(folder);
    } catch (e) {
      debugPrint('The downloaded update was not removed: $e');
    }
  }

  /// Those that are being written now.
  static final Set<String> _inUse = <String>{};

  /// Removes the files in [folder], except [keep].
  static Future<void> _clear(Directory folder, {File? keep}) async {
    if (!await folder.exists()) return;
    for (final FileSystemEntity file in await folder.list().toList()) {
      if (file.path == keep?.path) continue;
      await file.delete(recursive: true).catchError((_) => file);
    }
  }

  /// The beginning of [apk], left from a download that was interrupted, or all
  /// of it if the app ended before it was installed. The checksum in its name
  /// tells that it is the same file.
  static Future<File?> _partOf(UpdateFile apk, Directory folder) async {
    final String? sha256 = apk.sha256;
    if (sha256 == null || !await folder.exists()) return null;
    File? longest;
    int length = 0;
    for (final FileSystemEntity file in await folder.list().toList()) {
      if (file is! File ||
          !file.uri.pathSegments.last.startsWith('$sha256-') ||
          _inUse.contains(file.path)) {
        continue;
      }
      final int size = await file.length();
      if (size > length && size <= apk.size) (longest, length) = (file, size);
    }
    return longest;
  }

  /// How many downloads want the screen to stay on: with it off, Android soon
  /// cuts off the app.
  static int _awake = 0;

  static Future<void> _keepScreenOn(bool on) async {
    _awake += on ? 1 : -1;
    if (_awake != (on ? 1 : 0)) return;
    try {
      await _appChannel.invokeMethod<void>('keepScreenOn', on);
    } catch (e) {
      debugPrint('keepScreenOn failed: $e');
    }
  }

  /// Downloads [apk] and returns the file, whose contents have been checked.
  /// [onProgress] gets the bytes so far. Stops with an error once [isCancelled].
  ///
  /// If the connection breaks, the part that has come is kept, and the next
  /// download of the same file goes on from there. If all of it is there already,
  /// it is only checked again.
  Future<File> download(
    UpdateFile apk, {
    required void Function(int bytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    final Directory folder = await _folder();
    final File? part = await _partOf(apk, folder);
    // Left from an earlier update.
    await _clear(folder, keep: part);
    await folder.create(recursive: true);
    // A name of its own: a cancelled download that ends late removes its file.
    final File file = part ??
        File('${folder.path}/${apk.sha256 ?? ''}-'
            '${DateTime.now().microsecondsSinceEpoch}.part');
    _inUse.add(file.path);
    final HttpClient client = HttpClient()
      ..userAgent = _userAgent
      ..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    int bytes = 0;
    await _keepScreenOn(true);
    try {
      final int start = part == null ? 0 : await part.length();
      // Without a connection, nothing would ever come: neither an answer nor the
      // next part.
      const Duration patience = Duration(seconds: 30);
      final FilePart answer = start == apk.size
          ? (bytes: const Stream<List<int>>.empty(), from: start)
          : await _open(client, apk.url, start).timeout(patience);
      if (answer.from != 0 && answer.from != start) {
        throw const _WrongFile('GitHub sent another part');
      }
      final HashSink hash = Sha256().toSync().newHashSink();
      if (answer.from > 0) {
        await for (final List<int> chunk in file.openRead(0, start)) {
          if (isCancelled()) throw const _WrongFile('Cancelled');
          hash.add(chunk);
        }
        bytes = start;
        onProgress(bytes);
      }
      sink = file.openWrite(
          mode: answer.from > 0 ? FileMode.append : FileMode.write);
      await for (final List<int> chunk in answer.bytes.timeout(patience)) {
        if (isCancelled()) throw const _WrongFile('Cancelled');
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
      if (bytes < apk.size) {
        throw const HttpException('The download is not complete');
      }
      if (bytes > apk.size || apk.sha256 != sha256) {
        throw const _WrongFile('This is not the file GitHub describes');
      }
      await sink.close();
      return await file.rename(file.path.replaceFirst(RegExp(r'part$'), 'apk'));
    } catch (e) {
      await sink?.close().catchError((_) {});
      // Without a checksum, nothing tells what it is a part of. And if the
      // storage is full, it must not stay so.
      final bool isInterrupted = apk.sha256 != null &&
          (bytes > 0 || part != null) &&
          !isCancelled() &&
          e is! _WrongFile &&
          (e is TimeoutException || e is IOException) &&
          e is! FileSystemException;
      if (!isInterrupted) await file.delete().catchError((_) => file);
      rethrow;
    } finally {
      _inUse.remove(file.path);
      client.close(force: true);
      await _keepScreenOn(false);
    }
  }

  static Future<FilePart> _openPart(
      HttpClient client, String url, int from) async {
    final HttpClientRequest request = await client.getUrl(Uri.parse(url));
    if (from > 0) {
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-');
    }
    final HttpClientResponse response = await request.close();
    switch (response.statusCode) {
      case HttpStatus.ok:
        return (bytes: response, from: 0);
      case HttpStatus.partialContent:
        final String range =
            response.headers.value(HttpHeaders.contentRangeHeader) ?? '';
        final String? begin = RegExp(r'^bytes (\d+)-').firstMatch(range)?[1];
        return (bytes: response, from: int.tryParse(begin ?? '') ?? -1);
      case HttpStatus.requestedRangeNotSatisfiable:
        throw const _WrongFile('GitHub has no such part');
      case final int status:
        throw HttpException('GitHub answered $status');
    }
  }

  static Future<HttpClientResponse> _openUrl(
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

/// A download that cannot go on from what has come so far.
class _WrongFile extends HttpException {
  const _WrongFile(super.message);
}
