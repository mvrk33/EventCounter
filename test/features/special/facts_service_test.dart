import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/facts_engine.dart';
import 'package:event_counter/features/special/facts_file.dart';
import 'package:event_counter/features/special/facts_service.dart';
import 'package:event_counter/features/updates/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

class _Updates extends UpdateService {
  bool isAllowed = true;
  bool isFromGitHub = true;

  @override
  bool get isAutomatic => isAllowed;
  @override
  Future<bool> get isUsed async => isFromGitHub;
}

final String builtIn =
    File('assets/facts/facts.json').readAsStringSync();

/// The built-in file as one of another day.
Uint8List of(int version, {String find = '', String put = ''}) =>
    utf8.encode(builtIn
        .replaceFirst(RegExp(r'"version":\d+'), '"version":$version')
        .replaceFirst(find, put));

void main() {
  late Directory folder;
  late _Updates updates;
  late DateTime now;
  late FutureOr<Uint8List> Function() answer;
  late List<String> asked;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('facts');
    Hive.init(folder.path);
    await Hive.openBox<dynamic>(HiveBoxes.settings);
    updates = _Updates();
    now = DateTime(2027, 3, 1, 10);
    asked = <String>[];
    answer = () => of(20270301);
  });
  tearDown(() async {
    await Hive.close();
    await folder.delete(recursive: true);
  });

  FactsService service({int own = 20261230}) => FactsService(updates,
      fetch: (String url) async {
        asked.add(url);
        return answer();
      },
      builtIn: () async => of(own),
      folder: () async => Directory('${folder.path}/support'),
      now: () => now);

  File stored() => File('${folder.path}/support/facts.json');

  Future<List<int>> versions(FactsService service) async {
    final List<int> shown = <int>[];
    await service
        .start((DayFacts facts) => shown.add((facts as FileFacts).version));
    return shown;
  }

  test('Newer facts are fetched, kept and used at the next start', () async {
    expect(await versions(service()), <int>[20261230, 20270301]);
    expect(asked, <String>[FactsService.url]);
    expect(Uri.parse(FactsService.url).scheme, 'https');
    expect(await versions(service()), <int>[20270301]);
    // Not again before a week has gone by.
    now = now.add(const Duration(days: 6, hours: 23));
    await versions(service());
    expect(asked, hasLength(1));
    now = now.add(const Duration(hours: 2));
    await versions(service());
    expect(asked, hasLength(2));
  });

  test('Nobody is asked without the consent of the user', () async {
    updates.isAllowed = false;
    expect(await versions(service()), <int>[20261230]);
    updates
      ..isAllowed = true
      ..isFromGitHub = false;
    expect(await versions(service()), <int>[20261230]);
    expect(asked, isEmpty);
  });

  test('The facts of a newer app take the place of those fetched', () async {
    await versions(service());
    expect(stored().existsSync(), isTrue);
    expect(await versions(service(own: 20270601)), <int>[20270601]);
    expect(stored().existsSync(), isFalse);
  });

  test('What is odd, old or from the future is not kept', () async {
    for (final Uint8List bad in <Uint8List>[
      of(20261230),
      of(20200101),
      of(20270401),
      of(20270301, find: 'Kerala', put: 'https://example.com'),
      of(20270301, find: '"form":1', put: '"form":2'),
      Uint8List.sublistView(of(20270301), 0, 20000),
      utf8.encode('<html>Not found</html>'),
      Uint8List(FactsFile.maxBytes + 1),
      Uint8List(0),
    ]) {
      await Hive.box<dynamic>(HiveBoxes.settings).clear();
      answer = () => bad;
      expect(await versions(service()), <int>[20261230]);
      expect(stored().existsSync(), isFalse);
    }
  });

  test('Without a connection it is tried again, after an error in a week',
      () async {
    answer = () => throw const SocketException('No network');
    await versions(service());
    await versions(service());
    expect(asked, hasLength(2));
    answer = () => throw const HttpException('GitHub answered 404');
    await versions(service());
    await versions(service());
    expect(asked, hasLength(3));
  });

  test('A file that was damaged on the phone does no harm', () async {
    updates.isAllowed = false;
    for (final List<int> damaged in <List<int>>[
      Uint8List.sublistView(of(20270301), 0, 30000),
      <int>[1, 2, 3],
      <int>[],
    ]) {
      await stored().create(recursive: true);
      await stored().writeAsBytes(damaged);
      expect(await versions(service()), <int>[20261230]);
      expect(stored().existsSync(), isFalse);
    }
  });
}
