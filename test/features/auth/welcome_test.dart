import 'package:event_counter/app/app.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/features/auth/screens/app_lock_screen.dart';
import 'package:event_counter/features/auth/screens/lock_step_screen.dart';
import 'package:event_counter/features/auth/screens/login_screen.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/export_service.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/wave_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show event;
import '../classic_app.dart';

/// The phone's own prompt.
class _Prompt extends LocalAuthPlatform {
  bool hasScreenLock = true;
  bool answer = true;
  int asked = 0;

  @override
  Future<bool> deviceSupportsBiometrics() async => hasScreenLock;

  @override
  Future<bool> isDeviceSupported() async => hasScreenLock;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    asked++;
    return answer;
  }
}

class _Files extends ExportService {
  const _Files(this.data);

  final BackupData? data;

  @override
  Future<BackupData?> importFromPicker(
          {PinSecurityService? security, String? passphraseForRestore}) async =>
      data;
}

void main() {
  useClassicApp();
  late _Prompt prompt;
  setUp(() {
    LocalAuthPlatform.instance = prompt = _Prompt();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('event_counter/app'),
            (MethodCall call) async => null);
  });

  Box<dynamic> settings() => Hive.box<dynamic>(HiveBoxes.settings);
  Future<void> prepare() => prepareLockStep(<Box<dynamic>>[
        eventsBox,
        habitsBox,
        foldersBox,
        careBox,
        settings(),
        Hive.box<dynamic>(HiveBoxes.syncMeta),
      ]);
  bool isLockOn() =>
      PinSecurityService(settingsBox: settings()).isAppLockEnabled;

  Future<void> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showApp(tester, EventCounterApp(key: UniqueKey()));
  }

  test('only someone who has nothing at all is new', () async {
    await prepare();
    expect(hasLockStep, isTrue);
    // Also at the next start, until it was seen.
    await prepare();
    expect(hasLockStep, isTrue);

    await settings().clear();
    await settings().put('days_stored_without_time_zone', true);
    await prepare();
    expect(hasLockStep, isFalse);

    // After the settings were lost.
    await settings().clear();
    await eventsBox.put('a', event('a'));
    await prepare();
    expect(hasLockStep, isFalse);
  });

  testWidgets('someone new is asked for the lock once, and it is off',
      (tester) async {
    await tester.runAsync(prepare);
    await start(tester);
    await tapText(tester, 'Start without an account');
    expect(find.byType(LockStepScreen), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await closeApp(tester);

    // Closed before it was answered.
    await start(tester);
    expect(find.byType(LockStepScreen), findsOneWidget);
    await tapText(tester, 'Finish');
    expect(find.byType(LookHome), findsOneWidget);
    expect((prompt.asked, isLockOn()), (0, false));
    await closeApp(tester);

    await start(tester);
    expect(find.byType(LookHome), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('someone who used the app before is not asked', (tester) async {
    await tester.runAsync(() => settings().put('look', 'classic'));
    await tester.runAsync(prepare);
    await start(tester);
    await tapText(tester, 'Start without an account');
    expect(find.byType(LookHome), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the lock is only on once the phone has confirmed it',
      (tester) async {
    await tester.runAsync(prepare);
    await start(tester);
    await tapText(tester, 'Start without an account');
    Future<void> tapSwitch() async {
      await tester.tap(find.byType(Switch));
      await settleApp(tester);
    }

    prompt.hasScreenLock = false;
    await tapSwitch();
    expect(find.textContaining('Set up a screen lock'), findsOneWidget);
    prompt
      ..hasScreenLock = true
      ..answer = false;
    await tapSwitch();
    expect((prompt.asked, isLockOn()), (1, false));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    prompt.answer = true;
    await tapSwitch();
    expect((prompt.asked, isLockOn()), (2, true));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    // The message lies over the button for a moment.
    await tester.pump(const Duration(seconds: 5));
    await settleApp(tester);
    await tapText(tester, 'Finish');
    expect(find.byType(LookHome), findsOneWidget);

    // From now on it is there at every start.
    await closeApp(tester);
    prompt.answer = false;
    await start(tester);
    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.text('Could not unlock. Try again.'), findsOneWidget);
    prompt.answer = true;
    await tapText(tester, 'Unlock');
    expect(find.byType(AppLockScreen), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a backup file starts the app without an account',
      (tester) async {
    Future<void> open(BackupData? data) async {
      final GoRouter router = GoRouter(
        initialLocation: '/login',
        routes: <GoRoute>[
          GoRoute(
              path: '/login',
              builder: (_, __) =>
                  LoginScreen(key: UniqueKey(), exportService: _Files(data))),
          GoRoute(path: '/home', builder: (_, __) => const Text('Home')),
        ],
      );
      addTearDown(router.dispose);
      await showApp(
          tester,
          MaterialApp.router(
              key: UniqueKey(),
              theme: AppLook.classic.theme(Brightness.light),
              routerConfig: router));
      await tapText(tester, 'I have a backup file');
    }

    await open(null);
    expect(find.text('Home'), findsNothing);
    await open(const BackupData());
    expect(find.text('Home'), findsNothing);
    expect(find.text('This file is not a backup of Event Counter.'),
        findsOneWidget);
    // Someone may choose another file, or start in another way.
    await tapText(tester, 'Continue with Google');
    expect(auth.googleSignIns, 1);
    await open(BackupData(events: <EventModel>[event('a')]));
    expect(find.text('Home'), findsOneWidget);
    expect(eventsBox.keys, <String>['a']);
    await closeApp(tester);
  });

  testWidgets('all ways to begin are there', (tester) async {
    await start(tester);
    for (final String way in <String>[
      'Continue with Google',
      'Start without an account',
      'Continue with email',
      'I have a backup file',
      'Privacy policy',
    ]) {
      expect(find.text(way), findsOneWidget, reason: way);
    }
    await tapText(tester, 'Continue with email');
    expect(find.byType(AlertDialog), findsOneWidget);
    await closeApp(tester);
  });

  test('white can be read on the page in every look and accent', () {
    for (final AppLook look in AppLook.values) {
      for (final Brightness brightness in Brightness.values) {
        for (final Tint? accent in readyAccents.values) {
          final LookStyle style = look
              .theme(brightness, LookColours(accent: accent))
              .extension<LookStyle>()!;
          for (final Color shade in <Color>[
            pageShade(style),
            mainShade(style),
          ]) {
            expect(contrast(Colors.white, shade), greaterThanOrEqualTo(4.5),
                reason: '${look.name} ${brightness.name} $accent');
          }
        }
      }
    }
    expect(contrast(Colors.white, pageShade(null)), greaterThan(4.5));
  });
}
