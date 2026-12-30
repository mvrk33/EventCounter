import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/features/settings/screens/about_screen.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:event_counter/features/settings/screens/updates_screen.dart';
import 'package:event_counter/features/settings/widgets/settings_tiles.dart';
import 'package:event_counter/features/updates/release_notes.dart';
import 'package:event_counter/features/updates/update_dialog.dart';
import 'package:event_counter/features/updates/update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/fake_devices.dart' show careTask, event;
import '../classic_app.dart';

const String _download =
    'https://github.com/mvrk33/EventCounter/releases/download';

String _release(String tag, {List<Object>? assets, bool prerelease = false}) =>
    jsonEncode(<String, dynamic>{
      'tag_name': tag,
      'prerelease': prerelease,
      'body': '### Added\r\n- **Updates** in the app',
      'assets': assets ??
          <Object>[
            <String, dynamic>{
              'browser_download_url': '$_download/$tag/app.apk',
              'size': 4,
              'digest': 'sha256:${'a' * 64}',
            },
          ],
    });

/// Tests are given a client that never connects.
class _RealHttp extends HttpOverrides {}

/// Finds version 9.0.0, and downloads and installs as the test wants.
class _FakeUpdates extends UpdateService {
  _FakeUpdates({List<Object>? assets, super.now})
      : super(fetch: (_) async => _release('v9.0.0', assets: assets));

  Completer<File> file = Completer<File>();
  InstallStart answer = InstallStart.started;
  int downloads = 0;
  int installs = 0;
  late bool Function() isCancelled;

  @override
  Future<File> download(UpdateFile apk,
      {required void Function(int bytes) onProgress,
      required bool Function() isCancelled}) {
    downloads++;
    this.isCancelled = isCancelled;
    onProgress(2);
    return file.future;
  }

  @override
  Future<InstallStart> install(File file) async {
    installs++;
    return answer;
  }
}

void main() {
  useClassicApp();

  void install({String version = '1.3.1', String? store}) =>
      PackageInfo.setMockInitialValues(
          appName: 'Event Counter',
          packageName: 'com.mvrk.event_counter',
          version: version,
          buildNumber: '7',
          buildSignature: '',
          installerStore: store);

  setUp(install);

  test('versions are compared by number', () {
    expect(UpdateService.isNewer('1.10.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewer('1.3.1', '1.3.1'), isFalse);
    expect(UpdateService.isNewer('1.3.0', '1.3.1'), isFalse);
    expect(UpdateService.isNewer('2.0.0', 'unknown'), isFalse);
  });

  test('only files of this repository are offered', () {
    AppUpdate? read(List<Object> assets) =>
        UpdateService.readRelease(_release('v1.4.0', assets: assets));
    Map<String, dynamic> asset(String url, {Object size = 4, String? digest}) =>
        <String, dynamic>{
          'browser_download_url': url,
          'size': size,
          'digest': digest,
        };

    final AppUpdate update = read(<Object>[
      asset('https://github.com/other/EventCounter/releases/download/a.apk'),
      asset('$_download/v1.4.0/notes.txt'),
      // The same as other/EventCounter/a.apk.
      for (final String up in <String>['..', '%2e%2E'])
        asset('$_download/$up/$up/$up/$up/other/EventCounter/a.apk',
            digest: 'sha256:${'b' * 64}'),
      asset('http${_download.substring(5)}/v1.4.0/a.apk',
          digest: 'sha256:${'b' * 64}'),
      'nonsense',
      asset('$_download/v1.4.0/app.apk', digest: 'sha256:${'a' * 64}'),
    ])!;
    expect(update.version, '1.4.0');
    expect(readReleaseNotes(update.notes).join('\n'),
        'heading: Added\nbullet: **Updates** in the app');
    expect(update.apk!.url, '$_download/v1.4.0/app.apk');
    expect(update.apk!.sha256, 'a' * 64);
    expect(update.page,
        'https://github.com/mvrk33/EventCounter/releases/tag/v1.4.0');

    expect(
        read(<Object>[
          asset('$_download/v1.4.0/app.apk',
              size: 1 << 40, digest: 'sha256:${'a' * 64}'),
        ])!
            .apk,
        isNull);
    // Then the user gets the page of the release.
    for (final String? digest in <String?>[null, 'sha256:', 'md5:abc']) {
      expect(
          read(<Object>[asset('$_download/v1.4.0/app.apk', digest: digest)])!
              .apk,
          isNull);
    }
    expect(UpdateService.readRelease(_release('v1.4.0', prerelease: true)),
        isNull);
    expect(UpdateService.readRelease(_release('nightly')), isNull);
  });

  test('every phone gets the smallest file that runs on it', () {
    String? file(String processor, List<String> names) =>
        UpdateService.readRelease(
          _release('v1.5.0', assets: <Object>[
            for (final String name in names)
              <String, dynamic>{
                'browser_download_url': '$_download/v1.5.0/$name',
                'size': 4,
                'digest': 'sha256:${'a' * 64}',
              },
          ]),
          processor: processor,
        )!
            .apk
            ?.url
            .split('/')
            .last;

    const String all = 'event-counter-1.5.0.apk';
    const String arm64 = 'event-counter-arm64-1.5.0.apk';
    const String arm32 = 'event-counter-arm32-1.5.0.apk';
    const String x64 = 'event-counter-x86_64-1.5.0.apk';
    for (final List<String> names in <List<String>>[
      <String>[all, arm32, arm64, 'latest.json', x64],
      <String>[x64, arm64, arm32, all],
    ]) {
      expect(file('arm64', names), arm64);
      expect(file('arm', names), arm32);
      expect(file('x64', names), x64);
      expect(file('riscv64', names), all);
    }
    expect(file('arm64', <String>[all]), all);
    // Better the page of the release than a file that cannot be installed.
    expect(file('arm', <String>[arm64]), isNull);
    // Versions up to 1.4.2 take the first file, and GitHub sorts by name.
    expect((<String>[x64, arm64, arm32, all]..sort()).first, all);
  });

  test('the limited address is only asked if the release lacks the file',
      () async {
    final List<String> asked = <String>[];
    UpdateService service(Map<String, Object> answers) => UpdateService(
          fetch: (String url) async {
            asked.add(url);
            final Object answer = answers[url]!;
            return answer is String ? answer : throw answer;
          },
        );

    expect(
        (await service(<String, Object>{
          UpdateService.description: _release('v1.4.0'),
        }).check())
            ?.version,
        '1.4.0');
    expect(asked, <String>[UpdateService.description]);

    asked.clear();
    expect(
        (await service(<String, Object>{
          UpdateService.description: const HttpException('404'),
          UpdateService.api: _release('v1.5.0'),
        }).check())
            ?.version,
        '1.5.0');
    expect(asked, <String>[UpdateService.description, UpdateService.api]);

    asked.clear();
    await expectLater(
        service(<String, Object>{
          UpdateService.description: const SocketException('offline'),
        }).check(),
        throwsA(isA<SocketException>()));
    expect(asked, <String>[UpdateService.description]);

    // A file that was damaged when it was added must not hide the release.
    for (final String damaged in <String>['', '{"tag_name": "1.6"}', '[]']) {
      asked.clear();
      expect(
          (await service(<String, Object>{
            UpdateService.description: damaged,
            UpdateService.api: _release('v1.5.0'),
          }).check())
              ?.version,
          '1.5.0');
      expect(asked, <String>[UpdateService.description, UpdateService.api]);
    }
  });

  test('never says that this is the latest version without knowing it',
      () async {
    await expectLater(
        UpdateService(fetch: (_) async => '{"message": "Not Found"}').check(),
        throwsA(isA<FormatException>()));
  });

  group('looking for updates unasked', () {
    late DateTime now;
    late int requests;
    late String tag;
    UpdateService service() => UpdateService(
          now: () => now,
          fetch: (_) async {
            requests++;
            if (tag.isEmpty) throw const SocketException('offline');
            return _release(tag);
          },
        );

    setUp(() {
      now = DateTime(2027);
      Hive.box<dynamic>(HiveBoxes.settings).put('update_check', true);
      requests = 0;
      tag = 'v1.4.0';
    });

    test('tells about each version once, and asks once a day', () async {
      final UpdateService updates = service();
      final AppUpdate update = (await updates.checkQuietly())!;
      // Not shown yet, for example because a form was open.
      expect(await updates.checkQuietly(), isNotNull);
      await updates.markShown(update);
      expect(await updates.checkQuietly(), isNull);
      expect(requests, 2);

      now = now.add(const Duration(hours: 25));
      expect(await updates.checkQuietly(), isNull);
      expect(requests, 3);
      now = now.add(const Duration(hours: 25));
      tag = 'v1.5.0';
      expect((await updates.checkQuietly())?.version, '1.5.0');
    });

    test('comes back on the next day after "Not today"', () async {
      now = DateTime(2027, 1, 5, 23, 50);
      final UpdateService updates = service();
      await updates.markOffered((await updates.checkQuietly())!);
      await updates.remindTomorrow();
      now = DateTime(2027, 1, 5, 23, 59);
      expect(await updates.checkQuietly(), isNull);
      expect(requests, 1);

      // Less than a day later, and the latest version by then.
      now = DateTime(2027, 1, 6, 0, 10);
      tag = 'v1.5.0';
      expect((await updates.checkQuietly())?.version, '1.5.0');
    });

    test('"Not today" takes back an earlier "Later"', () async {
      final UpdateService updates = service();
      final AppUpdate update = (await updates.checkQuietly())!;
      await updates.markShown(update);
      // Then looked for in the settings.
      await updates.remindTomorrow();
      expect(await updates.checkQuietly(), isNull);
      now = now.add(const Duration(days: 1));
      expect((await updates.checkQuietly())?.version, '1.4.0');
    });

    test('never offers anything twice a day', () async {
      final UpdateService updates = service();
      // The app was closed without an answer.
      await updates.markOffered((await updates.checkQuietly())!);
      tag = 'v1.5.0';
      now = now.add(const Duration(hours: 20));
      expect(await updates.checkQuietly(), isNull);
      now = now.add(const Duration(hours: 4));
      expect((await updates.checkQuietly())?.version, '1.5.0');
    });

    test('comes back at once if the app ended during the update', () async {
      final UpdateService updates = service();
      final AppUpdate update = (await updates.checkQuietly())!;
      await updates.markShown(update);
      // Looked for in the settings, although it was told about today.
      await updates.markOffered(update);
      await updates.markStarted(update);
      expect((await service().checkQuietly())?.version, '1.4.0');

      // Not once the user has closed it, or it is installed.
      await updates.markShown(update);
      expect(await service().checkQuietly(), isNull);
      await updates.markStarted(update);
      install(version: '1.4.0');
      expect(await service().checkQuietly(), isNull);
    });

    test('asks once a day again if the update was taken back', () async {
      final UpdateService updates = service();
      await updates.markStarted((await updates.checkQuietly())!);
      requests = 0;
      tag = 'v1.3.1';
      expect(await service().checkQuietly(), isNull);
      expect(await service().checkQuietly(), isNull);
      expect(requests, 1);
    });

    test('is silent without a connection, and tries again', () async {
      tag = '';
      expect(await service().checkQuietly(), isNull);
      tag = 'v1.4.0';
      expect(await service().checkQuietly(), isNotNull);
    });

    test('can be turned off, and is off for Google Play', () async {
      final UpdateService updates = service();
      await updates.setAutomatic(false);
      expect(await updates.checkQuietly(), isNull);
      await updates.setAutomatic(true);
      install(store: 'com.android.vending');
      expect(await updates.checkQuietly(), isNull);
      expect(await updates.isUsed, isFalse);
      expect(requests, 0);
    });
  });

  group('the notes of the version that was installed', () {
    Future<void> offer(String tag) async {
      final UpdateService updates =
          UpdateService(fetch: (_) async => _release(tag));
      await updates.markOffered((await updates.check())!);
    }

    UpdateService offline() =>
        UpdateService(fetch: (_) => throw const SocketException('offline'));

    test('are kept from when it was offered, and told once', () async {
      await offer('v1.4.0');
      expect(await offline().justInstalled(), isNull);
      install(version: '1.4.0');
      final AppUpdate update = (await offline().justInstalled())!;
      expect(update.version, '1.4.0');
      expect(update.notes, contains('**Updates** in the app'));
      await offline().markWelcomed();
      expect(await offline().justInstalled(), isNull);
    });

    test('are not shown for a new installation or another version', () async {
      expect(await offline().justInstalled(), isNull);
      await offer('v1.4.0');
      install(version: '1.5.0');
      expect(await offline().justInstalled(), isNull);
      // Forgotten, not only skipped.
      install(version: '1.4.0');
      expect(await offline().justInstalled(), isNull);
    });

    test('are not worth a card if there are none', () async {
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      for (final Object damaged in <Object>[
        'nonsense',
        <String, String>{'version': '1.3.1', 'notes': '  \n\n'},
      ]) {
        await settings.put('update_offered', damaged);
        expect(await offline().justInstalled(), isNull, reason: '$damaged');
      }
    });
  });

  group('a download', () {
    late Directory temp;
    const List<int> contents = <int>[1, 2, 3, 4];

    setUp(() {
      temp = Directory.systemTemp.createTempSync('updates');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (MethodCall call) async => temp.path);
      addTearDown(() => temp.deleteSync(recursive: true));
    });

    const String checksum =
        '9f64a747e1b97f131fabb6b447296c9b6f0201e79fb3c5356e6c77e89b6a806a';

    Future<File> download(List<List<int>> chunks,
            {String? sha256 = checksum, bool Function()? isCancelled}) =>
        UpdateService(
          open: (_, __, ___) async =>
              (bytes: Stream<List<int>>.fromIterable(chunks), from: 0),
        ).download(
          UpdateFile(url: '', size: 4, sha256: sha256),
          onProgress: (_) {},
          isCancelled: isCancelled ?? () => false,
        );

    List<FileSystemEntity> left() => temp
        .listSync(recursive: true)
        .whereType<File>()
        .toList(growable: false);

    test('is kept if it is what GitHub describes', () async {
      final String sha256 = (await Sha256().hash(contents))
          .bytes
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      final File file = await download(<List<int>>[
        <int>[1, 2],
        <int>[3, 4]
      ], sha256: sha256);
      expect(file.readAsBytesSync(), contents);
    });

    test('is removed at the next start, but not while it is needed', () async {
      final File file = await download(<List<int>>[contents]);
      final UpdateService updates = UpdateService();
      await updates.cleanUp();
      expect(file.existsSync(), isFalse);
      final File next = await download(<List<int>>[contents]);
      await updates.cleanUp();
      expect(next.existsSync(), isTrue);
    });

    test('does not remove the file of the next one when it ends late',
        () async {
      final StreamController<List<int>> stalled = StreamController<List<int>>();
      bool cancelled = false;
      final Future<File> first = UpdateService(
        open: (_, __, ___) async => (bytes: stalled.stream, from: 0),
      ).download(
        const UpdateFile(url: '', size: 4),
        onProgress: (_) {},
        isCancelled: () => cancelled,
      );
      stalled.add(<int>[1]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      cancelled = true;
      final Set<String> names = <String>{
        for (final FileSystemEntity f in left()) f.path,
      };
      stalled.add(<int>[2]);
      await expectLater(first, throwsA(isA<HttpException>()));
      final File second = await download(<List<int>>[contents]);
      expect(names, isNot(contains(second.path)));
      expect(second.existsSync(), isTrue);
      await stalled.close();
    });

    test('is removed if it is changed, too long or cancelled',
        () async {
      for (final Future<File> Function() bad in <Future<File> Function()>[
        () => download(<List<int>>[contents], sha256: '0' * 64),
        () => download(<List<int>>[contents], sha256: null),
        () => download(<List<int>>[
              contents,
              <int>[5]
            ]),
        () => download(<List<int>>[contents], isCancelled: () => true),
      ]) {
        await expectLater(bad(), throwsA(isA<HttpException>()));
        expect(left(), isEmpty);
      }
    });

    group('that was interrupted', () {
      late String sha256;
      late List<int> askedFrom;

      setUp(() async {
        askedFrom = <int>[];
        sha256 = (await Sha256().hash(contents))
            .bytes
            .map((int b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
      });

      /// Gives [bytes] beginning at [from], or at what was asked for.
      Future<File> load(List<int> bytes,
              {int? from,
              Object? error,
              String? checksum,
              bool Function()? isCancelled}) =>
          UpdateService(open: (_, __, int asked) async {
            askedFrom.add(asked);
            if (error != null && bytes.isEmpty) throw error;
            return (
              bytes: () async* {
                yield bytes;
                if (error != null) throw error;
              }(),
              from: from ?? asked,
            );
          }).download(
            UpdateFile(url: '', size: 4, sha256: checksum ?? sha256),
            onProgress: (_) {},
            isCancelled: isCancelled ?? () => false,
          );

      Future<void> interrupt() => expectLater(
          load(<int>[1, 2], error: const SocketException('gone')),
          throwsA(isA<SocketException>()));

      test('goes on from there, also after another failure', () async {
        await interrupt();
        expect(left(), hasLength(1));
        await expectLater(
            load(<int>[], error: const SocketException('still gone')),
            throwsA(isA<SocketException>()));
        await expectLater(
            load(<int>[3], error: TimeoutException('slow')),
            throwsA(isA<TimeoutException>()));
        final File file = await load(<int>[4]);
        expect(askedFrom, <int>[0, 2, 2, 3]);
        expect(file.readAsBytesSync(), contents);
        expect(file.path, endsWith('.apk'));
        expect(left(), hasLength(1));
      });

      test('begins again if the server gives all of it', () async {
        await interrupt();
        final File file = await load(contents, from: 0);
        expect(file.readAsBytesSync(), contents);
      });

      test('is given up if the rest does not fit', () async {
        for (final Future<File> Function() bad in <Future<File> Function()>[
          () => load(<int>[9, 9]),
          () => load(<int>[4], from: 3),
          () => load(<int>[3, 4, 5]),
          () => load(<int>[3], isCancelled: () => true),
          () => load(<int>[3], error: const FileSystemException('full')),
        ]) {
          await interrupt();
          await expectLater(bad(), throwsA(isA<IOException>()));
          expect(left(), isEmpty);
        }
      });

      test('is not used for another file', () async {
        await interrupt();
        askedFrom.clear();
        await expectLater(load(contents, checksum: '0' * 64),
            throwsA(isA<HttpException>()));
        expect(askedFrom, <int>[0]);
        expect(left(), isEmpty);
      });

      test('stays at the next start only while the user wants the update',
          () async {
        await interrupt();
        await Hive.box<dynamic>(HiveBoxes.settings).put('update_started', '9.0.0');
        await UpdateService().cleanUp();
        expect(left(), hasLength(1));
        await Hive.box<dynamic>(HiveBoxes.settings).delete('update_started');
        await UpdateService().cleanUp();
        expect(left(), isEmpty);
      });

      // Android 11 ends the app when the user allows it to install updates.
      test('after its end is not loaded again', () async {
        final File file = await load(contents);
        await Hive.box<dynamic>(HiveBoxes.settings).put('update_started', '9.0.0');
        await UpdateService().cleanUp();
        askedFrom.clear();
        final File again = await load(<int>[9]);
        expect(askedFrom, isEmpty);
        expect(again.readAsBytesSync(), contents);
        expect(left(), hasLength(1));

        // Damaged meanwhile.
        file.writeAsBytesSync(<int>[1, 2, 3, 5]);
        await expectLater(load(<int>[]), throwsA(isA<HttpException>()));
        expect(left(), isEmpty);
      });

      test('asks a real server only for the rest', () async {
        final HttpServer server =
            await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final List<String?> ranges = <String?>[];
        server.listen((HttpRequest request) async {
          // GitHub sends to another address first.
          if (request.uri.path == '/a') {
            await request.response.redirect(Uri.parse('/b'));
            return;
          }
          final String? range = request.headers.value('range');
          ranges.add(range);
          if (range != null) {
            request.response
              ..statusCode = HttpStatus.partialContent
              ..headers.set('content-range', 'bytes 2-3/4')
              ..add(<int>[3, 4]);
          } else {
            request.response.add(contents);
          }
          await request.response.close();
        });
        await interrupt();
        await HttpOverrides.runZoned(() async {
          final File file = await UpdateService().download(
            UpdateFile(
                url: 'http://127.0.0.1:${server.port}/a',
                size: 4,
                sha256: sha256),
            onProgress: (_) {},
            isCancelled: () => false,
          );
          expect(file.readAsBytesSync(), contents);
        }, createHttpClient: _RealHttp().createHttpClient);
        expect(ranges, <String?>['bytes=2-']);
      });
    });
  });

  group('the question whether to look for updates', () {
    Future<void> open(WidgetTester tester) => showScreen(
          tester,
          ProviderScope(
            overrides: <Override>[
              updateServiceProvider.overrideWithValue(_FakeUpdates()),
            ],
            child: const UpdateNotice(child: Scaffold(body: Text('home'))),
          ),
        );

    testWidgets('waits until the app is in use', (tester) async {
      await open(tester);
      await settleApp(tester);
      expect(find.text('Look for updates?'), findsNothing);
      expect(find.textContaining('Event Counter 9'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('also comes to those who only use reminders', (tester) async {
      await tester.runAsync(() => careBox.put('c', careTask('c')));
      await open(tester);
      await settleApp(tester);
      expect(find.text('Look for updates?'), findsOneWidget);
      // The same yes also lets the app fetch the festivals.
      expect(find.textContaining('once a week for newer dates of festivals'),
          findsOneWidget);
      await closeApp(tester);
    });

    for (final bool agrees in <bool>[true, false]) {
      testWidgets('is asked once, and ${agrees ? 'yes' : 'no'} counts',
          (tester) async {
        await tester.runAsync(() => eventsBox.put('e', event('e')));
        await open(tester);
        await settleApp(tester);
        expect(find.text('Look for updates?'), findsOneWidget);
        expect(find.textContaining('Event Counter 9'), findsNothing);
        await tester.tap(find.text(agrees ? 'Yes' : 'No, thanks'));
        await settleApp(tester);
        expect(find.text('Event Counter 9.0.0'),
            agrees ? findsOneWidget : findsNothing);
        await closeApp(tester);

        await open(tester);
        await settleApp(tester);
        expect(find.text('Look for updates?'), findsNothing);
        await closeApp(tester);
      });
    }

    for (final bool usesGitHub in <bool>[true, false]) {
      testWidgets(
          'the settings ${usesGitHub ? '' : 'do not '}look for updates',
          (tester) async {
        await showScreen(
          tester,
          ProviderScope(
            overrides: <Override>[
              updateServiceProvider.overrideWithValue(_FakeUpdates()),
              usesGitHubUpdatesProvider.overrideWith((_) => usesGitHub),
            ],
            child: const SettingsScreen(),
          ),
        );
        // The version stands beside one of the two.
        expect(
            find.descendant(
                of: find.widgetWithText(
                    SettingsTile, usesGitHub ? 'Updates' : 'About'),
                matching: find.text('1.3.1')),
            findsOneWidget);
        expect(find.text('Updates'), usesGitHub ? findsOneWidget : findsNothing);
        if (usesGitHub) {
          await tapText(tester, 'Updates');
          expect(find.byType(UpdatesScreen), findsOneWidget);
          await tester.binding.handlePopRoute();
          await settleApp(tester);
        }
        await tapText(tester, 'About');
        expect(find.byType(AboutScreen), findsOneWidget);
        await closeApp(tester);
      });
    }

    testWidgets('shows its answer in the settings behind it', (tester) async {
      await tester.runAsync(() => eventsBox.put('e', event('e')));
      final _FakeUpdates updates = _FakeUpdates();
      await showScreen(
        tester,
        ProviderScope(
          overrides: <Override>[
            updateServiceProvider.overrideWithValue(updates),
          ],
          child: const UpdateNotice(child: UpdatesScreen(version: '1.3.1')),
        ),
      );
      final Finder row = find.ancestor(
          of: find.text('Look for updates'), matching: find.byType(SettingsTile));
      bool isOn() => tester
          .widget<Switch>(
              find.descendant(of: row, matching: find.byType(Switch)))
          .value;
      expect(isOn(), isFalse);
      expect(
          find.descendant(
              of: row, matching: find.textContaining('dates of festivals')),
          findsOneWidget);
      await tester.tap(find.text('Yes'));
      await settleApp(tester);
      await tester.tap(find.text('Not now'));
      await settleApp(tester);
      expect(isOn(), isTrue);

      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await settleApp(tester);
      expect(isOn(), isFalse);
      expect(Hive.box<dynamic>(HiveBoxes.settings).get('update_check'), isFalse);
      await closeApp(tester);
    });
  });

  group('the page', () {
    Future<_FakeUpdates> open(WidgetTester tester,
        {_FakeUpdates? service, Size size = const Size(412, 1600)}) async {
      final _FakeUpdates updates = service ?? _FakeUpdates();
      await showScreen(
          tester,
          ProviderScope(
            overrides: <Override>[
              updateServiceProvider.overrideWithValue(updates),
            ],
            child: const UpdatesScreen(version: '1.3.1'),
          ),
          size: size);
      return updates;
    }

    testWidgets('asks only after a tap, and leads to the update',
        (tester) async {
      final _FakeUpdates updates = await open(tester);
      expect(find.text('Version 1.3.1'), findsOneWidget);
      expect(find.textContaining('has not looked'), findsOneWidget);
      expect(find.text('What is new'), findsNothing);
      await tapText(tester, 'Check now');
      expect(find.text('Event Counter 9.0.0'), findsOneWidget);
      expect(find.textContaining('Last looked: today'), findsOneWidget);

      await tapText(tester, 'What is new');
      expect(find.byType(UpdateDialog), findsOneWidget);
      expect(find.text('Skip this version'), findsOneWidget);
      await tapText(tester, 'Close');
      expect(find.byType(UpdateDialog), findsNothing);

      // Goes on while something else is open.
      await tester.ensureVisible(find.text('Update now'));
      await tester.tap(find.text('Update now'));
      await tester.pump();
      expect(find.byType(UpdateProgress), findsOneWidget);
      await tester.tap(find.text('What is new'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Downloading'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      expect(updates.isCancelled(), isFalse);
      await tapText(tester, 'Cancel');
      expect(updates.isCancelled(), isTrue);
      expect(find.text('Update now'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeApp(tester);
    });

    testWidgets('a version that was skipped can still be had', (tester) async {
      await open(tester);
      await tapText(tester, 'Check now');
      await tapText(tester, 'Skip this version');
      expect(find.textContaining('You skipped this version'), findsOneWidget);
      expect(find.text('Skip this version'), findsNothing);
      expect(find.text('Update now'), findsOneWidget);
      expect(
          Hive.box<dynamic>(HiveBoxes.settings).get('update_shown'), '9.0.0');
      await closeApp(tester);
      // After a start, it does not claim that there is nothing newer.
      await open(tester);
      expect(find.text('Version 9.0.0 is here'), findsOneWidget);
      expect(find.text('You have the newest version'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('says how a look went', (tester) async {
      await Hive.box<dynamic>(HiveBoxes.settings).putAll(<String, dynamic>{
        'update_looked_at': DateTime.now().millisecondsSinceEpoch,
        'update_newest': '1.3.1',
      });
      await open(tester);
      expect(find.text('You have the newest version'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, size: const Size(320, 568));
      await tapText(tester, 'Check now');
      expect(tester.takeException(), isNull);
      await closeApp(tester);
    });
  });

  group('the dialog', () {
    Future<_FakeUpdates> open(WidgetTester tester) async {
      final _FakeUpdates updates = _FakeUpdates();
      await updates.setAutomatic(true);
      await showScreen(
        tester,
        ProviderScope(
          overrides: <Override>[
            updateServiceProvider.overrideWithValue(updates),
          ],
          child: const UpdateNotice(child: Scaffold(body: Text('home'))),
        ),
      );
      await settleApp(tester);
      expect(find.text('Event Counter 9.0.0'), findsOneWidget);
      return updates;
    }

    testWidgets('downloads, asks for permission and installs', (tester) async {
      final _FakeUpdates updates = await open(tester);
      updates.answer = InstallStart.needsPermission;
      await tester.tap(find.text('Update now'));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      updates.file.complete(File('update.apk'));
      await settleApp(tester);
      expect(find.textContaining('come back and tap Install'), findsOneWidget);

      updates.answer = InstallStart.started;
      await tester.tap(find.text('Install'));
      await settleApp(tester);
      expect(updates.installs, 2);
      expect(find.textContaining('come back and tap Install'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('says when the download failed', (tester) async {
      final _FakeUpdates updates = await open(tester);
      await tester.tap(find.text('Update now'));
      await tester.pump();
      updates.file.completeError(const HttpException('no'));
      await settleApp(tester);
      expect(find.textContaining('The download failed'), findsOneWidget);
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text('Open in the browser'), findsOneWidget);

      updates.file = Completer<File>();
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(find.text('Downloading'), findsOneWidget);
      updates.file.complete(File('update.apk'));
      await settleApp(tester);
      expect(updates.installs, 1);
      await closeApp(tester);
    });

    testWidgets('loads a file again that is gone, and stays in view',
        (tester) async {
      final _FakeUpdates updates = await open(tester);
      updates.answer = InstallStart.refused;
      await tester.tap(find.text('Update now'));
      updates.file.complete(File('update.apk'));
      await settleApp(tester);
      expect(find.textContaining('cannot be installed'), findsOneWidget);
      updates.answer = InstallStart.started;
      await tester.tap(find.text('Try again'));
      await settleApp(tester);
      expect(updates.downloads, 2);
      expect(find.text('Ready to install'), findsOneWidget);
      // Closing the app now would offer it again.
      expect(Hive.box<dynamic>(HiveBoxes.settings).get('update_shown'), isNull);
      await closeApp(tester);
    });

    testWidgets('opens only once', (tester) async {
      final _FakeUpdates updates = await open(tester);
      final BuildContext context = tester.element(find.text('home'));
      unawaited(showUpdateDialog(context, updates, (await updates.check())!));
      await settleApp(tester);
      expect(find.byType(UpdateDialog), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('ends the download when it is closed', (tester) async {
      final _FakeUpdates updates = await open(tester);
      await tester.tap(find.text('Update now'));
      await tester.pump();
      expect(updates.isCancelled(), isFalse);
      await tester.tap(find.text('Cancel'));
      await settleApp(tester);
      expect(updates.isCancelled(), isTrue);
      expect(updates.installs, 0);
      // It was told about this version.
      expect(
          Hive.box<dynamic>(HiveBoxes.settings).get('update_shown'), '9.0.0');
      await closeApp(tester);
    });

    testWidgets('ends the download with Back, but not with a tap beside it',
        (tester) async {
      final _FakeUpdates updates = await open(tester);
      await tester.tap(find.text('Update now'));
      await tester.pump();
      await tester.tapAt(const Offset(5, 5));
      await settleApp(tester);
      expect(updates.isCancelled(), isFalse);
      expect(find.text('Downloading'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settleApp(tester);
      expect(updates.isCancelled(), isTrue);
      expect(find.byType(UpdateDialog), findsNothing);
      expect(find.text('home'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('"Skip this version" says where the update waits', (tester) async {
      await open(tester);
      await tester.tap(find.text('Skip this version'));
      await settleApp(tester);
      expect(find.textContaining('in the settings, under Updates'), findsOneWidget);
      expect(
          Hive.box<dynamic>(HiveBoxes.settings).get('update_shown'), '9.0.0');
      await closeApp(tester);
    });

    testWidgets('"Not now" does not end the notices', (tester) async {
      await open(tester);
      await tester.tap(find.text('Not now'));
      await settleApp(tester);
      expect(find.byType(UpdateDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      expect(settings.get('update_shown'), isNull);
      expect(settings.get('update_told_on'), isNotNull);
      await closeApp(tester);

      Future<void> openOn(DateTime day) async {
        await showScreen(
            tester,
            ProviderScope(
              overrides: <Override>[
                updateServiceProvider
                    .overrideWithValue(_FakeUpdates(now: () => day)),
              ],
              child: const UpdateNotice(child: Scaffold(body: Text('home'))),
            ));
        await settleApp(tester);
      }

      final DateTime today = DateTime.now();
      await openOn(today);
      expect(find.byType(UpdateDialog), findsNothing);
      await closeApp(tester);
      await openOn(DateTime(today.year, today.month, today.day + 1));
      expect(find.byType(UpdateDialog), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('from the settings promises nothing if notices are off',
        (tester) async {
      final _FakeUpdates updates = _FakeUpdates();
      await updates.setAutomatic(false);
      await showScreen(tester, const Scaffold(body: Text('home')));
      final AppUpdate? found =
          await tester.runAsync<AppUpdate?>(updates.check);
      unawaited(showUpdateDialog(
          tester.element(find.text('home')), updates, found!));
      await settleApp(tester);
      expect(find.text('Event Counter 9.0.0'), findsOneWidget);
      expect(find.text('You have 1.3.1 · 0\u00A0MB'), findsOneWidget);
      expect(find.text('Skip this version'), findsNothing);
      await tester.tap(find.text('Not now'));
      await settleApp(tester);
      expect(find.byType(SnackBar), findsNothing);
      await closeApp(tester);
    });

    testWidgets('leads to the browser if no file fits the phone',
        (tester) async {
      final _FakeUpdates updates = _FakeUpdates(assets: <Object>[]);
      await showScreen(tester, const Scaffold(body: Text('home')));
      final AppUpdate? found =
          await tester.runAsync<AppUpdate?>(updates.check);
      unawaited(showUpdateDialog(
          tester.element(find.text('home')), updates, found!));
      await settleApp(tester);
      expect(find.widgetWithText(FilledButton, 'Open in the browser'),
          findsOneWidget);
      expect(find.text('Update now'), findsNothing);
      expect(find.text('You have 1.3.1'), findsOneWidget);
      await closeApp(tester);
    });
  });

  group('after an update', () {
    Future<void> open(WidgetTester tester) => showScreen(
          tester,
          ProviderScope(
            overrides: <Override>[
              updateServiceProvider.overrideWithValue(_FakeUpdates()),
            ],
            child: const UpdateNotice(child: Scaffold(body: Text('home'))),
          ),
        );

    setUp(() async {
      final _FakeUpdates updates = _FakeUpdates();
      await updates.setAutomatic(true);
      await updates.markOffered((await updates.check())!);
      // The update came a day later.
      await Hive.box<dynamic>(HiveBoxes.settings).delete('update_told_on');
      install(version: '9.0.0');
    });

    testWidgets('its notes are shown once', (tester) async {
      await open(tester);
      await settleApp(tester);
      expect(find.text('Just updated'), findsOneWidget);
      expect(find.text('Event Counter 9.0.0'), findsOneWidget);
      expect(find.textContaining('Updates in the app', findRichText: true),
          findsOneWidget);
      await tester.tap(find.text('Continue'));
      await settleApp(tester);
      expect(find.text('Just updated'), findsNothing);
      await closeApp(tester);

      await open(tester);
      await settleApp(tester);
      expect(find.text('Just updated'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('nothing appears while the app is locked', (tester) async {
      await showScreen(
        tester,
        ProviderScope(
          overrides: <Override>[
            updateServiceProvider.overrideWithValue(_FakeUpdates()),
            appLockedProvider.overrideWith((_) => true),
          ],
          child: const UpdateNotice(child: Scaffold(body: Text('home'))),
        ),
      );
      await settleApp(tester);
      expect(find.text('Just updated'), findsNothing);
      ProviderScope.containerOf(tester.element(find.text('home')))
          .read(appLockedProvider.notifier)
          .state = false;
      await settleApp(tester);
      expect(find.text('Just updated'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('it waits while something else is open', (tester) async {
      await open(tester);
      final BuildContext context = tester.element(find.text('home'));
      expect(find.text('Just updated'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await settleApp(tester);
      // The next version, while a form is open.
      final _FakeUpdates updates = _FakeUpdates();
      install();
      final AppUpdate update = (await updates.check())!;
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('form')))));
      await settleApp(tester);
      await showUpdateDialog(context, updates, update);
      await settleApp(tester);
      expect(find.byType(UpdateDialog), findsNothing);
      await closeApp(tester);
    });
  });
}
