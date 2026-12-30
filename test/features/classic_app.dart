import 'dart:async';

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

class TestUser extends Fake implements User {
  TestUser({this.displayName = 'Alexandria'});

  @override
  String get uid => 'user-1';

  @override
  final String? displayName;

  @override
  String? get email => 'alexandria@example.com';

  @override
  String? get photoURL => null;

  @override
  bool get emailVerified => false;
}

/// Signed out until [user] is set.
class TestAuth extends AuthService {
  final StreamController<User?> _changes = StreamController<User?>.broadcast();
  User? _user;

  /// Google's own sign-out, which follows after the app is signed out.
  final Completer<void> googleSignOut = Completer<void>();
  int googleSignIns = 0;

  set user(User? user) {
    _user = user;
    _changes.add(user);
  }

  @override
  User? get currentUser => _user;

  @override
  Stream<User?> get authStateChanges =>
      Stream<User?>.multi((MultiStreamController<User?> listener) {
        listener.add(_user);
        listener.onCancel = _changes.stream.listen(listener.add).cancel;
      });

  @override
  Future<void> signOut() {
    user = null;
    return googleSignOut.future;
  }

  @override
  Future<UserCredential?> signInWithGoogle() {
    googleSignIns++;
    return Completer<UserCredential?>().future;
  }
}

/// Saves on the device only.
class TestSync extends SyncService {
  TestSync(TestAuth auth)
      : super(
          authService: auth,
          pinSecurityService: PinSecurityService(settingsBox: null),
          firestore: null,
          eventsBox: eventsBox,
          habitsBox: habitsBox,
          foldersBox: foldersBox,
          careBox: careBox,
          syncMetaBox: Hive.box<dynamic>(HiveBoxes.syncMeta),
          connectivity: FakeConnectivity(),
        );

  /// Thrown by the next save.
  Object? saveError;

  /// Set to keep the next saves waiting.
  Completer<void>? saving;
  bool canSync = true;

  void _failOnce() {
    final Object? error = saveError;
    saveError = null;
    if (error != null) throw error;
  }

  @override
  Stream<void> get onConnected => const Stream<void>.empty();

  @override
  Future<void> syncEvent(EventModel event) async {
    _failOnce();
    await super.syncEvent(event);
  }

  @override
  Future<void> syncHabit(HabitModel habit) async {
    _failOnce();
    await saving?.future;
    await super.syncHabit(habit);
  }

  @override
  Future<bool> synchronize() async {
    if (canSync) {
      await Hive.box<dynamic>(HiveBoxes.syncMeta)
          .put('last_synced_at', DateTime.now().toUtc().toIso8601String());
    }
    return canSync;
  }
}

class TestNotifications extends NotificationService {
  /// Set while the phone asks for the permission.
  Completer<bool>? asking;
  int reminderSyncs = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasNotificationPermission() async => asking == null;

  @override
  Future<bool> requestPermissions({bool openSettings = true}) => asking!.future;

  @override
  Future<void> syncEventReminders(List<EventModel> events) async =>
      reminderSyncs++;

  @override
  Future<void> showLiveEventNotification(List<EventModel> allEvents) async {}

  @override
  Future<void> scheduleDailyReminders() async {}

  @override
  Future<void> syncSpecialMornings(List<SpecialMorning> mornings) async {}
}

late TestAuth auth;
late TestSync sync;
late TestNotifications notifications;

Box<EventModel> get eventsBox => Hive.box<EventModel>(HiveBoxes.events);
Box<HabitModel> get habitsBox => Hive.box<HabitModel>(HiveBoxes.habits);
Box<Folder> get foldersBox => Hive.box<Folder>(HiveBoxes.folders);
Box<CareTask> get careBox => Hive.box<CareTask>(HiveBoxes.care);

/// Call at the start of main(). Each test starts empty and signed out.
void useClassicApp() {
  setUpAll(() async {
    Hive.registerAdapter(EventModelAdapter());
    Hive.registerAdapter(HabitModelAdapter());
    Hive.registerAdapter(FolderAdapter());
    Hive.registerAdapter(CareTaskAdapter());
    final Uint8List none = Uint8List(0);
    await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
    await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
    await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
    await Hive.openBox<CareTask>(HiveBoxes.care, bytes: none);
    for (final String name in <String>[
      HiveBoxes.settings,
      HiveBoxes.categories,
      HiveBoxes.syncMeta,
    ]) {
      await Hive.openBox<dynamic>(name, bytes: none);
    }
  });

  setUp(() async {
    await eventsBox.clear();
    await habitsBox.clear();
    await foldersBox.clear();
    await careBox.clear();
    await Hive.box<dynamic>(HiveBoxes.settings).clear();
    await Hive.box<dynamic>(HiveBoxes.syncMeta).clear();
    auth = TestAuth();
    sync = TestSync(auth);
    notifications = TestNotifications();
    // Notifications are allowed.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            (MethodCall call) async =>
                call.method == 'checkPermissionStatus' ? 1 : null);
  });

  tearDownAll(Hive.close);
}

/// Shows [home] on a screen that is tall enough for everything on it, and
/// follows changes of the look.
Future<void> showScreen(WidgetTester tester, Widget home,
    {Size size = const Size(400, 2800)}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await showApp(
    tester,
    Consumer(
      builder: (_, WidgetRef ref, __) => MaterialApp(
        theme: ref.watch(lookProvider).theme(Brightness.light),
        themeAnimationStyle: AnimationStyle.noAnimation,
        home: home,
      ),
    ),
  );
}

Future<void> showApp(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(ProviderScope(
    overrides: <Override>[
      authServiceProvider.overrideWithValue(auth),
      syncServiceProvider.overrideWithValue(sync),
      notificationServiceProvider.overrideWithValue(notifications),
    ],
    child: app,
  ));
  // Timers and fonts must not outlive the test.
  addTearDown(() => tester.runAsync(GoogleFonts.pendingFonts));
  await settleApp(tester);
}

/// For animations, delayed work and fonts.
Future<void> settleApp(WidgetTester tester) async {
  for (int i = 0; i < 3; i++) {
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  // The emoji before a name is a picture.
  final Finder named = find.byWidgetPredicate(
      (Widget w) => w is EmojiText && '${w.emoji} ${w.text}' == text);
  final Finder shown =
      named.evaluate().isEmpty ? find.text(text).last : named.last;
  await tester.ensureVisible(shown);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(shown);
  await settleApp(tester);
}

/// Ends timers, such as those that refresh the notifications.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

/// How readable [text] is on [background], from 1 to 21. 4.5 is the minimum.
double contrast(Color text, Color background) {
  final double a = Color.alphaBlend(text, background).computeLuminance() + 0.05;
  final double b = background.computeLuminance() + 0.05;
  return a > b ? a / b : b / a;
}
