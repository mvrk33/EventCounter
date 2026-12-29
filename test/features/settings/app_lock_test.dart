import 'dart:async';

import 'package:event_counter/app/app.dart';
import 'package:event_counter/app/router.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/auth/screens/app_lock_screen.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:event_counter/features/settings/widgets/settings_tiles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart';

/// The phone's own prompt, answered by the test.
class _FakePrompt extends LocalAuthPlatform {
  bool hasScreenLock = true;
  final List<Completer<bool>> asked = <Completer<bool>>[];

  @override
  Future<bool> deviceSupportsBiometrics() async => true;

  @override
  Future<bool> isDeviceSupported() async => hasScreenLock;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) {
    asked.add(Completer<bool>());
    return asked.last.future;
  }
}

void main() {
  late FakeAuth auth;
  late SyncService sync;
  late _FakePrompt prompt;
  late Box<dynamic> settings;
  final List<Object?> hidden = <Object?>[];

  setUpAll(() async {
    Hive.registerAdapter(EventModelAdapter());
    Hive.registerAdapter(HabitModelAdapter());
    Hive.registerAdapter(FolderAdapter());
    Hive.registerAdapter(CareTaskAdapter());
    final Uint8List none = Uint8List(0);
    final events = await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
    final habits = await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
    await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
    await Hive.openBox<CareTask>(HiveBoxes.care, bytes: none);
    settings = await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: none);
    final meta = await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
    useCloud();
    auth = FakeAuth()..uid = null;
    sync = serviceFor(auth, FakeConnectivity(), events, habits, meta);
  });

  tearDownAll(Hive.close);

  /// Opens the settings with the app lock on, past the lock screen.
  Future<PinSecurityService> openSettings(WidgetTester tester) async {
    prompt = _FakePrompt();
    LocalAuthPlatform.instance = prompt;
    hidden.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('event_counter/app'), (MethodCall call) async {
      if (call.method == 'hidePreview') hidden.add(call.arguments);
      return null;
    });
    final PinSecurityService security =
        PinSecurityService(settingsBox: settings);
    await tester.runAsync(() => security.setAppLockEnabled(true));
    // Starting the app must hide it again.
    hidden.clear();
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final GoRouter router = GoRouter(routes: <GoRoute>[
      GoRoute(path: '/', builder: (_, __) => const SettingsScreen()),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        routerProvider.overrideWithValue(router),
        authServiceProvider.overrideWithValue(auth),
        syncServiceProvider.overrideWithValue(sync),
        pinSecurityServiceProvider.overrideWithValue(security),
      ],
      child: const EventCounterApp(),
    ));
    await tester.pump();
    expect(find.byType(AppLockScreen), findsOneWidget);
    prompt.asked.single.complete(true);
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppLockScreen), findsNothing);
    return security;
  }

  final Finder lockSwitch = find.descendant(
      of: find.ancestor(
          of: find.text('App lock'), matching: find.byType(SettingsTile)),
      matching: find.byType(Switch));

  Future<void> tapSwitch(WidgetTester tester) async {
    await tester.tap(lockSwitch);
    await tester.pump();
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.runAsync(() async {
      await GoogleFonts.pendingFonts();
      await settle();
    });
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('turning the app lock off asks who it is, once', (tester) async {
    final PinSecurityService security = await openSettings(tester);
    await tapSwitch(tester);
    expect(prompt.asked, hasLength(2));
    expect(security.isAppLockEnabled, isTrue);

    // The prompt takes the focus from the app.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byType(AppLockScreen), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    prompt.asked.last.complete(true);
    await finish(tester);
    expect(security.isAppLockEnabled, isFalse);
    expect(prompt.asked, hasLength(2));
  });

  testWidgets('a double tap asks only once', (tester) async {
    final PinSecurityService security = await openSettings(tester);
    await tester.tap(lockSwitch);
    await tester.tap(lockSwitch);
    await tester.pump();
    await tester.pump();
    expect(prompt.asked, hasLength(2));
    prompt.asked.last.complete(true);
    await finish(tester);
    expect(security.isAppLockEnabled, isFalse);
  });

  testWidgets('it can be tried again after it was cancelled', (tester) async {
    final PinSecurityService security = await openSettings(tester);
    prompt.hasScreenLock = false;
    await tapSwitch(tester);
    expect(security.isAppLockEnabled, isFalse);
    prompt.hasScreenLock = true;
    await tapSwitch(tester);
    prompt.asked.last.complete(false);
    await tester.pump();
    await tapSwitch(tester);
    expect(prompt.asked, hasLength(3));
    prompt.asked.last.complete(true);
    await finish(tester);
    expect(security.isAppLockEnabled, isTrue);
  });

  testWidgets('it stays on, and locks, if that fails', (tester) async {
    final PinSecurityService security = await openSettings(tester);
    await tapSwitch(tester);
    prompt.asked.last.complete(false);
    await tester.pump();
    await tester.pump();
    expect(security.isAppLockEnabled, isTrue);
    expect(find.byType(AppLockScreen), findsOneWidget);
    await finish(tester);
  });

  testWidgets('it can be turned off on a phone without a screen lock',
      (tester) async {
    final PinSecurityService security = await openSettings(tester);
    prompt.hasScreenLock = false;
    await tapSwitch(tester);
    await finish(tester);
    expect(prompt.asked, hasLength(1));
    expect(security.isAppLockEnabled, isFalse);
  });

  testWidgets('messages do not appear on the lock screen', (tester) async {
    await openSettings(tester);
    ScaffoldMessenger.of(tester.element(find.byType(SettingsScreen)))
        .showSnackBar(const SnackBar(content: Text('Secret party: 12 days')));
    await tester.pump();
    expect(find.text('Secret party: 12 days'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.text('Secret party: 12 days'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await finish(tester);
  });

  testWidgets('Back does not get past the lock', (tester) async {
    await openSettings(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    await tester.pump();
    prompt.asked.last.complete(false);
    await tester.pump();
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.text('Could not unlock. Try again.'), findsOneWidget);
    // Nothing behind it can be seen or reached.
    expect(find.text('Backup and files'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await finish(tester);
  });

  testWidgets('the preview is hidden while the lock is on', (tester) async {
    final PinSecurityService security = await openSettings(tester);
    expect(hidden, isNotEmpty);
    expect(hidden.toSet(), <Object?>{true});
    await tester.runAsync(() => security.setAppLockEnabled(false));
    expect(hidden.last, isFalse);
    await finish(tester);
  });
}
