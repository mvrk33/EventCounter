import 'dart:async';
import 'dart:io';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/auth/screens/app_lock_screen.dart';
import 'package:event_counter/features/auth/screens/lock_step_screen.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/main.dart' as app;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import 'core/fake_devices.dart' show careTask, event, habit;

/// Writes one event the way another version of the app might.
class _OtherVersionAdapter extends EventModelAdapter {
  _OtherVersionAdapter({this.fields = 14, this.recurrence = 0});

  final int fields;
  final int recurrence;

  @override
  void write(BinaryWriter writer, EventModel obj) {
    final List<dynamic> values = <dynamic>[
      obj.id, obj.title, obj.date, obj.category, obj.color, obj.emoji, //
      obj.notes, obj.mode.index, obj.reminderDays, obj.createdAt,
      obj.updatedAt, obj.countUnit.index, obj.isPinned, recurrence,
    ];
    writer.writeByte(fields);
    for (int i = 0; i < fields; i++) {
      writer
        ..writeByte(i)
        ..write(values[i]);
    }
  }
}

/// A phone without free storage: files can be read and moved, but not copied.
final class _FullPhone extends IOOverrides {
  @override
  File createFile(String path) {
    final File file = super.createFile(path);
    return path.endsWith('.hive') ? _FileOnFullPhone(file) : file;
  }
}

class _FileOnFullPhone implements File {
  _FileOnFullPhone(this._file);

  final File _file;

  @override
  String get path => _file.path;
  @override
  Directory get parent => _file.parent;
  @override
  Future<bool> exists() => _file.exists();
  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) =>
      _file.create(recursive: recursive, exclusive: exclusive);
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      _file.open(mode: mode);
  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();
  @override
  Future<File> rename(String newPath) => _file.rename(newPath);
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _file.delete(recursive: recursive);
  @override
  Future<File> copy(String newPath) async => throw FileSystemException(
      'Cannot copy file', path, const OSError('No space left on device', 28));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The phone's own prompt.
class _FakePrompt extends LocalAuthPlatform {
  _FakePrompt({this.answer});

  /// Without one, the user cancels.
  bool? answer;
  int asked = 0;

  @override
  Future<bool> deviceSupportsBiometrics() async => true;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    asked++;
    return answer ??
        (throw const LocalAuthException(
            code: LocalAuthExceptionCode.userCanceled));
  }
}

/// Runs the real main() with real files.
void main() {
  late Directory dir;
  File file(String box) => File('${dir.path}/$box.hive');
  List<File> copies() => dir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.contains('damaged_'))
      .toList();

  setUp(() {
    dir = Directory.systemTemp.createTempSync('startup_test');
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (MethodCall call) async => dir.path);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        (MethodCall call) async => null);
    LocalAuthPlatform.instance = _FakePrompt();
    Hive
      ..registerAdapter<EventModel>(EventModelAdapter(), override: true)
      ..registerAdapter<HabitModel>(HabitModelAdapter(), override: true);
  });

  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows may still hold a file.
    }
  });

  /// Leaves files as if from an earlier run.
  Future<void> seed(WidgetTester tester, List<EventModel> events,
      {TypeAdapter<EventModel>? adapter, bool locked = false}) async {
    if (adapter != null) {
      Hive.registerAdapter<EventModel>(adapter, override: true);
    }
    await tester.runAsync(() async {
      Hive.init(dir.path);
      final Box<EventModel> box =
          await Hive.openBox<EventModel>(HiveBoxes.events);
      await box.putAll(<String, EventModel>{
        for (final EventModel e in events) e.id: e,
      });
      final Box<HabitModel> habits =
          await Hive.openBox<HabitModel>(HiveBoxes.habits);
      await habits.put('h', habit('h'));
      final Box<dynamic> settings =
          await Hive.openBox<dynamic>(HiveBoxes.settings);
      await settings.put('board_view_mode_v1', 'grid');
      // Last, as the tests damage the end of this file.
      await settings.put('security_app_lock_enabled_v1', locked);
      await Hive.close();
    });
    Hive.registerAdapter<EventModel>(EventModelAdapter(), override: true);
  }

  /// Lets work with files go on, both inside and outside of the test's clock.
  Future<void> pumpUntil(WidgetTester tester, bool Function() isDone) async {
    // Files can be slow while other tests run.
    for (int i = 0; i < 3000 && !isDone(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(isDone(), isTrue);
  }

  Future<void> start(WidgetTester tester) async {
    await tester.runAsync(() {
      final Completer<void> started = Completer<void>();
      // Hive also reports a file it cannot open as an uncaught error.
      runZonedGuarded(
          () => app.main().then((_) => started.complete()), (_, __) {});
      // A failed test must not leave the next ones waiting for minutes.
      return started.future.timeout(const Duration(seconds: 20));
    });
    await tester.pump();
  }

  Future<void> stop(WidgetTester tester) async {
    final Iterable<UncontrolledProviderScope> scopes = tester
        .widgetList<UncontrolledProviderScope>(
            find.byType(UncontrolledProviderScope))
        .toList();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    // What lives as long as the app, such as the care reminders.
    for (final UncontrolledProviderScope scope in scopes) {
      scope.container.dispose();
    }
    bool isClosed = false;
    Hive.close().then((_) => isClosed = true).ignore();
    await pumpUntil(tester, () => isClosed);
  }

  /// Closes the files after a failure too. Otherwise the next test would wait
  /// for them until it times out.
  void testStart(String description, WidgetTesterCallback body) =>
      testWidgets(description, (WidgetTester tester) async {
        try {
          await body(tester);
        } catch (_) {
          await stop(tester);
          rethrow;
        }
      }, timeout: const Timeout(Duration(minutes: 1)));

  Box<EventModel> events() => Hive.box<EventModel>(HiveBoxes.events);

  /// Changes a byte inside the title of an event.
  void damage(String title) {
    final Uint8List bytes = file(HiveBoxes.events).readAsBytesSync();
    final int at = String.fromCharCodes(bytes).indexOf(title);
    bytes[at] ^= 0xFF;
    file(HiveBoxes.events).writeAsBytesSync(bytes);
  }

  testStart('reads what was ticked in notifications at the start',
      (WidgetTester tester) async {
    const MethodChannel channel = MethodChannel('event_counter/app');
    final List<String> calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (MethodCall call) async {
      calls.add(call.method);
      return call.method == 'readCareInbox' ? <String>[] : null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    // Also while the app is locked.
    await seed(tester, <EventModel>[event('e')], locked: true);
    await start(tester);
    await pumpUntil(tester, () => calls.contains('setCarePlan'));
    expect(calls.indexOf('readCareInbox'),
        lessThan(calls.indexOf('setCarePlan')));
    await stop(tester);
  });

  testStart('only a new installation is asked about the lock',
      (WidgetTester tester) async {
    await start(tester);
    expect(hasLockStep, isTrue);
    await stop(tester);
    for (final File f in dir.listSync().whereType<File>()) {
      f.deleteSync();
    }
    await seed(tester, <EventModel>[event('e')]);
    await start(tester);
    expect(hasLockStep, isFalse);
    await stop(tester);
  });

  // The privacy page names everything the app contacts by itself.
  testStart('never loads a font from the internet',
      (WidgetTester tester) async {
    GoogleFonts.config.allowRuntimeFetching = true;
    await start(tester);
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
    await stop(tester);
  });

  testStart('opens data from other versions', (WidgetTester tester) async {
    final EventModel old =
        event('e', title: 'Old').copyWith(date: DateTime(2020, 2, 29));
    for (final _OtherVersionAdapter adapter in <_OtherVersionAdapter>[
      _OtherVersionAdapter(fields: 13),
      _OtherVersionAdapter(recurrence: 99),
    ]) {
      await seed(tester, <EventModel>[old], adapter: adapter);
      await start(tester);
      final EventModel read = events().get('e')!;
      expect((read.title, read.date, read.recurrence),
          ('Old', DateTime(2020, 2, 29), EventRecurrence.once));
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      expect(settings.get('look_layout_classic'), 'cards');
      await stop(tester);
    }
  });

  testStart('keeps a copy of a file that is damaged in part',
      (WidgetTester tester) async {
    await seed(tester, <EventModel>[
      for (int i = 0; i < 10; i++) event('e$i', title: 'Title $i'),
    ]);
    damage('Title 6');
    final Uint8List before = file(HiveBoxes.events).readAsBytesSync();
    await start(tester);

    expect(events().length, 6);
    expect(copies().single.readAsBytesSync(), before);
    expect(find.text('Some data was damaged'), findsOneWidget);
    expect(find.text('Save the damaged file'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Some data was damaged'), findsNothing);
    await stop(tester);

    // Told once only.
    await start(tester);
    expect(find.text('Some data was damaged'), findsNothing);
    await stop(tester);
  });

  /// Where the records of a file with events start, and where the last ends.
  List<int> recordsOf(Uint8List bytes) {
    final List<int> starts = <int>[0];
    while (starts.last < bytes.length) {
      starts.add(starts.last +
          ByteData.sublistView(bytes).getUint32(starts.last, Endian.little));
    }
    return starts;
  }

  Future<Uint8List> seedTen(WidgetTester tester) async {
    await seed(tester, <EventModel>[
      for (int i = 0; i < 10; i++) event('e$i', title: 'Title $i'),
    ]);
    return file(HiveBoxes.events).readAsBytesSync();
  }

  testStart('tells a save that did not finish from damage',
      (WidgetTester tester) async {
    final Uint8List whole = await seedTen(tester);
    final List<int> starts = recordsOf(whole);
    expect(starts.length, 11);
    expect(endsUnfinished(whole), isFalse);
    for (int end = starts[9] + 1; end < whole.length; end++) {
      expect(endsUnfinished(whole.sublist(0, end)), isTrue, reason: '$end');
    }

    Uint8List changed(int at, {int? end}) =>
        Uint8List.fromList(whole.sublist(0, end))..[at] ^= 0x40;
    // In the last record, but that one was complete.
    expect(endsUnfinished(changed(starts[9] + 30)), isFalse);
    // In the middle, also if the last record is unfinished as well.
    for (final int? end in <int?>[null, whole.length - 9]) {
      expect(endsUnfinished(changed(starts[2] + 30, end: end)), isFalse);
      // A length that is now longer than the file.
      expect(endsUnfinished(changed(starts[2] + 1, end: end)), isFalse);
    }
    // Not the start of a record at all.
    expect(
        endsUnfinished(Uint8List.fromList(
            <int>[...whole.sublist(0, starts[5]), ...List<int>.filled(99, 7)])),
        isFalse);
  });

  for (final bool isFull in <bool>[false, true]) {
    testStart(
        'a save that did not finish is no reason to worry'
        '${isFull ? ', also without free storage' : ''}',
        (WidgetTester tester) async {
      final Uint8List whole = await seedTen(tester);
      file(HiveBoxes.events)
          .writeAsBytesSync(whole.sublist(0, whole.length - 9));
      if (isFull) IOOverrides.global = _FullPhone();
      addTearDown(() => IOOverrides.global = null);
      await start(tester);
      IOOverrides.global = null;

      expect(find.text('Startup failed'), findsNothing);
      expect(find.text('Some data was damaged'), findsNothing);
      expect(events().length, 9);
      expect(copies().length, isFull ? 0 : 1);
      await stop(tester);
    });
  }

  testStart('names a damaged file of care tasks, and offers it',
      (WidgetTester tester) async {
    await seed(tester, <EventModel>[]);
    await tester.runAsync(() async {
      Hive
        ..init(dir.path)
        ..registerAdapter<CareTask>(CareTaskAdapter(), override: true);
      final Box<CareTask> box = await Hive.openBox<CareTask>(HiveBoxes.care);
      for (int i = 0; i < 3; i++) {
        await box.put('t$i', careTask('t$i', title: 'Title $i'));
      }
      await Hive.close();
    });
    final Uint8List bytes = file(HiveBoxes.care).readAsBytesSync();
    bytes[String.fromCharCodes(bytes).indexOf('Title 1')] ^= 0xFF;
    file(HiveBoxes.care).writeAsBytesSync(bytes);
    await start(tester);

    expect(Hive.box<CareTask>(HiveBoxes.care).keys, <String>['t0']);
    expect(copies().single.readAsBytesSync(), bytes);
    expect(find.textContaining('The file with your reminders was damaged'),
        findsOneWidget);
    expect(find.textContaining('app lock'), findsNothing);
    expect(find.text('Save the damaged file'), findsOneWidget);
    await stop(tester);
  });

  testStart('without storage for a copy, a damaged file is left alone',
      (WidgetTester tester) async {
    await seedTen(tester);
    damage('Title 6');
    final Uint8List before = file(HiveBoxes.events).readAsBytesSync();
    IOOverrides.global = _FullPhone();
    addTearDown(() => IOOverrides.global = null);
    await start(tester);
    expect(find.text('Startup failed'), findsOneWidget);
    expect(find.textContaining('has no free storage'), findsOneWidget);
    expect(find.text('Start without your events'), findsNothing);

    IOOverrides.global = null;
    expect(file(HiveBoxes.events).readAsBytesSync(), before);
    await start(tester);
    expect(find.text('Some data was damaged'), findsOneWidget);
    expect(events().length, 6);
    expect(copies().single.readAsBytesSync(), before);
    await stop(tester);
  });

  testStart('a file can be set aside without free storage',
      (WidgetTester tester) async {
    final File data = file(HiveBoxes.events)..writeAsStringSync('x');
    await tester.runAsync(() async {
      final DamagedBox box =
          DamagedBox(HiveBoxes.events, _FileOnFullPhone(data));
      await box.setAside();
      // Again, after another file failed.
      await box.setAside();
    });
    expect(data.existsSync(), isFalse);
    expect(copies().single.readAsStringSync(), 'x');
  });

  testStart('says that events were lost even if starting failed first',
      (WidgetTester tester) async {
    await seedTen(tester);
    damage('Title 6');
    final File kept = file(HiveBoxes.habits).renameSync('${dir.path}/kept');
    final Directory inTheWay = Directory(file(HiveBoxes.habits).path)
      ..createSync();
    await start(tester);
    expect(find.text('Startup failed'), findsOneWidget);
    expect(find.textContaining('your events was also damaged'), findsOneWidget);
    // They are in use, so there is no offer to go on without them.
    expect(find.textContaining('Start without'), findsNothing);

    inTheWay.deleteSync();
    kept.renameSync(file(HiveBoxes.habits).path);
    // As if tapped twice.
    await tester.runAsync(
        () => Future.wait<void>(<Future<void>>[app.main(), app.main()]));
    await tester.pump();
    expect(find.text('Some data was damaged'), findsOneWidget);
    expect(copies().length, 1);
    // However often it was started.
    final List<LicenseEntry> licences = (await tester.runAsync(() =>
        LicenseRegistry.licenses
            .where((LicenseEntry l) => l.packages.contains('Fluent Emoji'))
            .toList()))!;
    expect(licences.single.paragraphs.map((LicenseParagraph p) => p.text),
        contains(contains('Microsoft')));
    await stop(tester);
  });

  /// Leaves settings with the app lock on that cannot be opened, or only the
  /// part before the lock.
  Future<void> seedSettings(WidgetTester tester, {required bool opens}) async {
    await seed(tester, <EventModel>[event('e')], locked: true);
    if (opens) {
      final Uint8List bytes = file(HiveBoxes.settings).readAsBytesSync();
      bytes[bytes.length - 5] ^= 0xFF;
      file(HiveBoxes.settings).writeAsBytesSync(bytes);
      return;
    }
    await tester.runAsync(() async {
      final Box<dynamic> settings =
          await Hive.openBox<dynamic>(HiveBoxes.settings);
      await settings.put('ü' * 130, true);
      await Hive.close();
    });
  }

  testStart('says that the app lock can be off after settings were lost',
      (WidgetTester tester) async {
    await seedSettings(tester, opens: true);
    await start(tester);
    expect(find.textContaining('turn the app lock on again'), findsOneWidget);
    await stop(tester);

    // This file does not hold the app lock.
    await tester.runAsync(() async {
      Hive.init(dir.path);
      await (await Hive.openBox<dynamic>(HiveBoxes.syncMeta)).put('a', 'b');
      await Hive.close();
    });
    final Uint8List bytes = file(HiveBoxes.syncMeta).readAsBytesSync();
    bytes[bytes.length - 5] ^= 0xFF;
    file(HiveBoxes.syncMeta).writeAsBytesSync(bytes);
    await start(tester);
    expect(find.text('Some data was damaged'), findsOneWidget);
    expect(find.textContaining('app lock'), findsNothing);
    await stop(tester);
  });

  testStart('starting without the settings needs the fingerprint or PIN',
      (WidgetTester tester) async {
    final _FakePrompt prompt = _FakePrompt();
    LocalAuthPlatform.instance = prompt;
    await seedSettings(tester, opens: false);
    await start(tester);

    Future<void> startWithout() async {
      await tester.tap(find.text('Start without your settings'));
      await tester.pumpAndSettle();
      expect(find.textContaining('turn the app lock on again'), findsOneWidget);
      // Settings are never in the cloud.
      expect(find.textContaining('cloud'), findsNothing);
      await tester.tap(find.text('Start without'));
    }

    for (final bool? answer in <bool?>[null, false]) {
      prompt.answer = answer;
      await startWithout();
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      expect(copies(), isEmpty);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }
    prompt.answer = true;
    await startWithout();
    await pumpUntil(
        tester, () => find.text('Startup failed').evaluate().isEmpty);
    expect(prompt.asked, 3);
    expect(copies().length, 1);
    expect(events().length, 1);
    await stop(tester);
  });

  testStart('a file that cannot be read is only set aside when asked to',
      (WidgetTester tester) async {
    // A name this long is what version 1.3.0 could import.
    await seed(tester, <EventModel>[event('ü' * 130), event('e')]);
    final Uint8List before = file(HiveBoxes.events).readAsBytesSync();
    await start(tester);
    expect(find.text('Startup failed'), findsOneWidget);
    expect(file(HiveBoxes.events).readAsBytesSync(), before);

    await tester.tap(find.text('Start without your events'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(copies(), isEmpty);

    await tester.tap(find.text('Start without your events'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start without'));
    await pumpUntil(
        tester, () => find.text('Startup failed').evaluate().isEmpty);
    expect(events().isEmpty, isTrue);
    expect(Hive.box<HabitModel>(HiveBoxes.habits).length, 1);
    expect(copies().single.readAsBytesSync(), before);
    await stop(tester);
  });

  testStart('trying again works once a file can be opened',
      (WidgetTester tester) async {
    await seed(tester, <EventModel>[event('e')]);
    final File kept = file(HiveBoxes.events).renameSync('${dir.path}/kept');
    final Directory inTheWay = Directory(file(HiveBoxes.events).path)
      ..createSync();
    await start(tester);
    expect(find.text('Startup failed'), findsOneWidget);
    // The file may be fine, so there is no offer to go on without it.
    expect(find.text('Start without your events'), findsNothing);

    inTheWay.deleteSync();
    kept.renameSync(file(HiveBoxes.events).path);
    await tester.tap(find.text('Try again'));
    await pumpUntil(
        tester, () => find.text('Startup failed').evaluate().isEmpty);
    expect(events().keys, <String>['e']);
    await stop(tester);
  });

  testStart('damaged data stays behind the app lock',
      (WidgetTester tester) async {
    await seed(tester, <EventModel>[event('ü' * 130)], locked: true);
    await start(tester);
    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.text('Save the damaged file'), findsNothing);
    await stop(tester);
  });

  testStart('the app lock also covers an open question',
      (WidgetTester tester) async {
    final _FakePrompt prompt = _FakePrompt(answer: true);
    LocalAuthPlatform.instance = prompt;
    await seed(tester, <EventModel>[event('ü' * 130)], locked: true);
    await start(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AppLockScreen), findsNothing);
    await tester.tap(find.text('Start without your events'));
    await tester.pumpAndSettle();

    prompt.answer = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AppLockScreen).hitTestable(), findsOneWidget);
    expect(find.text('Start without'), findsNothing);

    prompt.answer = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Start without').hitTestable(), findsOneWidget);
    expect(copies(), isEmpty);
    await stop(tester);
  });

  testStart('removes exports of older versions once, and nothing else',
      (WidgetTester tester) async {
    final File json = File('${dir.path}/event_counter_events.json');
    final File csv = File('${dir.path}/event_counter_events.csv');
    final File other = File('${dir.path}/event_counter_events (1).json');
    for (final File f in <File>[json, csv, other]) {
      f.writeAsStringSync('x');
    }
    await start(tester);
    await stop(tester);
    expect(<bool>[
      for (final File f in <File>[json, csv, other]) f.existsSync()
    ], <bool>[
      false,
      false,
      true
    ]);

    json.writeAsStringSync('Saved here by the user');
    await start(tester);
    await stop(tester);
    expect(json.existsSync(), isTrue);
  });

  testStart('copies of damaged files can be removed, and nothing else',
      (WidgetTester tester) async {
    final File copy = File('${dir.path}/damaged_events_box_1.hive')
      ..writeAsStringSync('x');
    final File other = File('${dir.path}/other.hive')..writeAsStringSync('x');
    await tester.runAsync(DamagedBox.deleteCopies);
    expect(copy.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);

    // Exports and shared pictures are readable, and stay in the temporary folder.
    final List<File> exports = <File>[
      for (final String name in <String>['events.json', 'events.csv', 'share.png'])
        File('${dir.path}/event_counter_$name')..writeAsStringSync('x'),
    ];
    await tester.runAsync(DamagedBox.deleteCopies);
    expect(exports.where((File f) => f.existsSync()), isEmpty);

    // Sharing and choosing a file leave copies in folders of their own.
    for (final String name in <String>[
      'share_plus/event_counter_events.json',
      'file_picker/some-id/My backup.json',
      'flutter_file_picker/some-id/My backup.json',
      'other_folder/other.json',
    ]) {
      File('${dir.path}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
    }
    await tester.runAsync(DamagedBox.deleteCopies);
    expect(<String>[
      for (final Directory d in dir.listSync().whereType<Directory>())
        d.path.split(RegExp(r'[/\\]')).last,
    ], <String>['other_folder']);

    // One folder that cannot be read does not keep the copies in the other.
    copy.writeAsStringSync('x');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (MethodCall call) async => call.method == 'getTemporaryDirectory'
            ? dir.path
            : '${dir.path}/missing');
    await tester.runAsync(DamagedBox.deleteCopies);
    expect(copy.existsSync(), isFalse);
  });

  testStart('starts without the unused categories file',
      (WidgetTester tester) async {
    Directory(file(HiveBoxes.categories).path).createSync();
    await start(tester);
    expect(find.text('Startup failed'), findsNothing);
    await stop(tester);
  });
}
