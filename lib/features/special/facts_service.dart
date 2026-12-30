import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/hive_boxes.dart';
import '../updates/update_service.dart';
import 'day_facts.dart';
import 'facts_engine.dart';
import 'facts_file.dart';

final Provider<FactsService> factsServiceProvider = Provider<FactsService>(
    (Ref ref) => FactsService(ref.watch(updateServiceProvider)),
    dependencies: <ProviderOrFamily>[updateServiceProvider]);

/// Reads the facts about days, and now and then asks GitHub for newer ones: for
/// the same file for everybody, so that it tells nothing about the user.
class FactsService {
  FactsService(
    this._updates, {
    Future<Uint8List> Function(String url)? fetch,
    Future<Uint8List> Function()? builtIn,
    Future<Directory> Function()? folder,
    DateTime Function()? now,
  })  : _fetch = fetch ?? _fetchBytes,
        _builtIn = builtIn ?? _readAsset,
        _folder = folder ?? getApplicationSupportDirectory,
        _now = now ?? DateTime.now;

  /// Knows whether the user allows it.
  final UpdateService _updates;
  final Future<Uint8List> Function(String url) _fetch;
  final Future<Uint8List> Function() _builtIn;
  final Future<Directory> Function() _folder;
  final DateTime Function() _now;

  @visibleForTesting
  static const String url = 'https://raw.githubusercontent.com/mvrk33/'
      'EventCounter/main/assets/facts/facts.json';

  static const String _checkedKey = 'facts_checked_at';
  static const Duration _pause = Duration(days: 7);

  Box<dynamic> get _settings => Hive.box<dynamic>(HiveBoxes.settings);

  /// Reads the facts, and then looks for newer ones. [show] gets them, twice if
  /// there were any. Never fails: without facts, the app only says less.
  Future<void> start(void Function(DayFacts facts) show) async {
    try {
      final FileFacts facts = await load();
      show(facts);
      final FileFacts? newer = await update(facts.version);
      if (newer != null) show(newer);
    } catch (e) {
      debugPrint('No facts about days: $e');
    }
  }

  /// Those of the app, or later ones that were fetched before.
  @visibleForTesting
  Future<FileFacts> load() async {
    final Uint8List own = await _builtIn();
    final int version = _versionOf(own);
    try {
      final File file = await _file();
      if (await file.exists()) {
        if (await file.length() <= FactsFile.maxBytes) {
          final Uint8List bytes = await file.readAsBytes();
          if (_versionOf(bytes) > version) {
            return FileFacts(await compute(FactsFile.read, bytes));
          }
        }
        // Damaged, or the app has caught up.
        await file.delete();
      }
    } catch (e) {
      debugPrint('The newer facts were not read: $e');
      await _file()
          .then<void>((File file) => file.delete())
          .catchError((Object _) {});
    }
    return FileFacts(await compute(FactsFile.read, own));
  }

  /// Newer facts than those of [version], if the user lets the app look for
  /// updates and it has not looked for a week.
  @visibleForTesting
  Future<FileFacts?> update(int version) async {
    try {
      if (!_updates.isAutomatic || !await _updates.isUsed || _isEarly) {
        return null;
      }
      final Uint8List bytes;
      try {
        bytes = await _fetch(url);
      } on SocketException {
        // Without a connection, nobody was asked.
        return null;
      } catch (_) {
        await _markChecked();
        rethrow;
      }
      await _markChecked();
      if (bytes.length > FactsFile.maxBytes || _versionOf(bytes) <= version) {
        return null;
      }
      final FactsFile facts = await compute(FactsFile.read, bytes);
      final DateTime tomorrow = _now().add(const Duration(days: 2));
      if (facts.version >
          tomorrow.year * 10000 + tomorrow.month * 100 + tomorrow.day) {
        // It would keep out all others until then.
        throw const FormatException('From the future');
      }
      final File file = await _file();
      await file.parent.create(recursive: true);
      // If the app ends while it writes, the old one is still whole.
      final File part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
      return FileFacts(facts);
    } catch (e) {
      debugPrint('No newer facts: $e');
      return null;
    }
  }

  Future<void> _markChecked() =>
      _settings.put(_checkedKey, _now().millisecondsSinceEpoch);

  bool get _isEarly {
    final dynamic at = _settings.get(_checkedKey);
    if (at is! int) return false;
    final int age = _now().millisecondsSinceEpoch - at;
    // Negative if the clock was set back.
    return age >= 0 && age < _pause.inMilliseconds;
  }

  Future<File> _file() async => File('${(await _folder()).path}/facts.json');

  /// From the first line, without reading all of it. 0 if there is none.
  static int _versionOf(Uint8List bytes) {
    final String start = latin1
        .decode(Uint8List.sublistView(bytes, 0, bytes.length.clamp(0, 80)));
    final String? version =
        RegExp(r'^\{"form":1,\s*"version":(\d{8}),').firstMatch(start)?[1];
    return version == null ? 0 : int.parse(version);
  }

  static Future<Uint8List> _readAsset() async => Uint8List.sublistView(
      await rootBundle.load('assets/facts/facts.json'));

  static Future<Uint8List> _fetchBytes(String url) async {
    // The name says nothing about the user or the phone.
    final HttpClient client = HttpClient()
      ..userAgent = 'EventCounter'
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      return await _read(client, Uri.parse(url))
          .timeout(const Duration(seconds: 30));
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> _read(HttpClient client, Uri url) async {
    final HttpClientRequest request = await client.getUrl(url);
    // It is where it is: nowhere else.
    request.followRedirects = false;
    final HttpClientResponse response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub answered ${response.statusCode}');
    }
    final BytesBuilder bytes = BytesBuilder(copy: false);
    await for (final List<int> chunk in response) {
      bytes.add(chunk);
      if (bytes.length > FactsFile.maxBytes) {
        throw const HttpException('The file is too long');
      }
    }
    return bytes.takeBytes();
  }
}
