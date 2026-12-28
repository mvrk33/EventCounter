import 'dart:typed_data';

import 'package:event_counter/app/router.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

void main() {
  late ProviderContainer container;
  late FakeAuth auth;
  final DateTime now = DateTime.now();

  EventModel made(String id, int days, {String mode = 'countdown'}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': id,
        'title': id,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': mode,
      });

  setUp(() async {
    final Uint8List none = Uint8List(0);
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(EventModelAdapter());
      Hive.registerAdapter(HabitModelAdapter());
    }
    final Box<EventModel> events =
        await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
    final Box<HabitModel> habits =
        await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.categories, bytes: none);
    final Box<dynamic> meta =
        await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
    await events.putAll(<String, EventModel>{
      'later': made('later', 9),
      'today': made('today', 0, mode: 'countup'),
      'recent': made('recent', -1, mode: 'countup'),
      'old': made('old', -900, mode: 'countup'),
    });
    await habits.put('h', habit('h').copyWith(title: 'Walk'));
    useCloud();
    auth = FakeAuth()..uid = null;
    container = ProviderContainer(overrides: <Override>[
      authServiceProvider.overrideWithValue(auth),
      syncServiceProvider.overrideWithValue(
          serviceFor(auth, FakeConnectivity(), events, habits, meta)),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await Hive.close();
  });

  test("today's event is the star, and the past starts with the latest", () {
    final LookData data = container.read(lookDataProvider);
    expect(data.next?.id, 'today');
    expect(data.coming.map((EventModel e) => e.id), <String>['later']);
    expect(data.past.map((EventModel e) => e.id), <String>['recent', 'old']);
  });

  test('a repeating event that counts up is also ahead', () async {
    // Four years, so that a 29 February stays one.
    EventModel wedding(int days) {
      final DateTime next = DateTime(now.year, now.month, now.day + days);
      return made('wedding', 0, mode: 'countup').copyWith(
          date: DateTime(next.year - 4, next.month, next.day),
          recurrence: EventRecurrence.yearly);
    }

    final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
    await events.clear();
    await events.put('wedding', wedding(44));
    LookData data = container.read(lookDataProvider);
    expect(data.next?.id, 'wedding');
    expect(EventCount.of(data.next!).sentence, '44 days to go');
    expect(data.coming, isEmpty);
    // The days since are still there, and it is one event.
    expect(EventCount.of(data.past.single).isPast, isTrue);
    expect(data.eventCount, 1);

    await events.put('trip', made('trip', 9));
    await events.put('moved', made('moved', -50, mode: 'countup'));
    await pumpEventQueue();
    data = container.read(lookDataProvider);
    expect(data.next?.id, 'trip');
    expect(data.coming.map((EventModel e) => e.id), <String>['wedding']);
    expect(data.past.map((EventModel e) => e.id), <String>['moved', 'wedding']);

    // On the day itself it is the star, and once more in the days since.
    await events.put('wedding', wedding(0));
    await pumpEventQueue();
    data = container.read(lookDataProvider);
    expect(data.next?.id, 'wedding');
    expect(EventCount.of(data.next!).isToday, isTrue);
  });

  testWidgets('switching looks keeps the settings open',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (BuildContext context, WidgetRef ref, _) => MaterialApp(
          theme: ref.watch(lookProvider).theme(Brightness.light),
          themeAnimationStyle: AnimationStyle.noAnimation,
          home: const LookHome(),
        ),
      ),
    ));
    Future<void> settle() async {
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }

    await settle();
    expect(find.text('Board'), findsOneWidget);
    await tester.tap(find.text('Settings').last);
    await settle();
    for (final AppLook look in <AppLook>[
      AppLook.calendar,
      AppLook.scenes,
      AppLook.stickers,
      AppLook.classic,
    ]) {
      await tester.ensureVisible(find.text(look.title));
      await settle();
      await tester.tap(find.text(look.title));
      await settle();
      expect(container.read(lookProvider), look);
      expect(find.byType(SettingsScreen), findsOneWidget, reason: look.name);
    }
    await tester.pumpWidget(const SizedBox());
    // Its timer waits for midnight.
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a past event can become a yearly count since the first one',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    // Made while its date was still ahead.
    final EventModel over = made('over', -20);
    await tester.runAsync(
        () => Hive.box<EventModel>(HiveBoxes.events).put(over.id, over));
    container.read(lookProvider.notifier).state = AppLook.calendar;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: AppLook.calendar.theme(Brightness.light),
          home: EventFormPage(existing: over)),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
    for (final String choice in <String>[
      'Yearly',
      'Days since the first one',
    ]) {
      await tester.ensureVisible(find.text(choice));
      await tester.tap(find.text(choice));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.byType(FilledButton).last);
    await tester.runAsync(settle);
    await tester.pump(const Duration(seconds: 1));
    final EventModel saved =
        Hive.box<EventModel>(HiveBoxes.events).get(over.id)!;
    expect(saved.recurrence, EventRecurrence.yearly);
    expect(saved.mode, EventMode.countup);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  test('after signing out the app starts with the events', () async {
    container.read(settingsOpenProvider.notifier).state = true;
    // Nobody is signed in, and the router hears of it.
    container.read(routerProvider);
    await settle();
    expect(container.read(settingsOpenProvider), isFalse);
  });

  for (final AppLook look in <AppLook>[
    AppLook.calendar,
    AppLook.scenes,
    AppLook.stickers,
  ]) {
    testWidgets(
        'says that the backup is paused for another account: '
        '${look.name}', (WidgetTester tester) async {
      await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.syncMeta)
          .put('local_owner_uid', 'user-1'));
      container.read(lookProvider.notifier).state = look;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: look.theme(Brightness.light), home: const LookHome()),
      ));
      Future<void> settle() async {
        await tester.runAsync(GoogleFonts.pendingFonts);
        await tester.pump(const Duration(seconds: 1));
      }

      await settle();
      expect(find.text('Cloud backup paused'), findsNothing);
      await tester.tap(find.text('Settings').last);
      await settle();
      auth.uid = 'user-2';
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.text('Cloud backup paused'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a habit can be ticked with a screen reader: ${look.name}',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      container.read(lookProvider.notifier).state = look;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: look.theme(Brightness.light), home: const LookHome()),
      ));
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(seconds: 1));
      final SemanticsFinder walk = find.semantics.byPredicate(
          (SemanticsNode node) =>
              node.label.contains('Walk') &&
              node.getSemanticsData().hasAction(SemanticsAction.tap));
      expect(walk, findsAtLeast(1));
      tester.semantics.tap(walk.first);
      await tester.runAsync(settle);
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(habitsProvider).single.isCheckedOn(now), isTrue);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      // Its timer waits for midnight.
      container.dispose();
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
