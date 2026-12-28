import 'dart:async';

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// Not allowed yet; [answer] is what the user does when asked.
class _FakeNotifications extends Fake implements NotificationService {
  Future<bool> Function() answer = () async => false;
  bool opensSettings = false;

  @override
  Future<bool> hasNotificationPermission() async => false;

  @override
  Future<bool> requestPermissions({bool openSettings = true}) {
    opensSettings |= openSettings;
    return answer();
  }

  @override
  Future<void> showLiveEventNotification(List<EventModel> events) async {}

  @override
  Future<void> syncEventReminders(List<EventModel> events) async {}
}

void main() {
  late ProviderContainer container;
  late _FakeNotifications notifications;
  final DateTime now = DateTime.now();

  Box<EventModel> events() => Hive.box<EventModel>(HiveBoxes.events);
  final EventModel trip = EventModel.fromMap(<String, dynamic>{
    'id': 'trip',
    'title': 'Trip',
    'date': DateTime(now.year, now.month, now.day + 40).toIso8601String(),
    'emoji': '⭐',
    'color': 0xFF00FF00,
    'category': 'My own',
    'reminderDays': <int>[2],
    'notes': List<String>.filled(150, 'A line of notes').join('\n'),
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
    final Box<dynamic> meta =
        await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
    await events.put(trip.id, trip);
    useCloud();
    notifications = _FakeNotifications();
    final FakeAuth auth = FakeAuth()..uid = null;
    container = ProviderContainer(overrides: <Override>[
      authServiceProvider.overrideWithValue(auth),
      notificationServiceProvider.overrideWithValue(notifications),
      syncServiceProvider.overrideWithValue(
          serviceFor(auth, FakeConnectivity(), events, habits, meta)),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await Hive.close();
  });

  Future<void> wait(WidgetTester tester) async {
    await tester.runAsync(GoogleFonts.pendingFonts);
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  /// Opens [page] above a page that says "home".
  Future<void> open(WidgetTester tester, Widget page,
      {AppLook look = AppLook.calendar,
      Size size = const Size(400, 1400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container.read(lookProvider.notifier).state = look;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: look.theme(Brightness.light),
        home: const Scaffold(body: Text('home')),
      ),
    ));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => page))
        .ignore();
    await wait(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  }

  Finder field(String text) => find.widgetWithText(TextField, text);

  testWidgets('back does nothing while an event is saved',
      (WidgetTester tester) async {
    final Completer<bool> answer = Completer<bool>();
    notifications.answer = () => answer.future;
    await open(tester, const EventFormPage());
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tester.tap(find.text('Save event'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.tap(find.byTooltip('Close'), warnIfMissed: false);
    await tester.tap(find.text('Pick a date'), warnIfMissed: false);
    await tester.tap(find.text('Save event'));
    await wait(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(EventFormPage), findsOneWidget);

    answer.complete(false);
    await wait(tester);
    expect(find.byType(EventFormPage), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(events().values.where((EventModel e) => e.title == 'Zork'),
        hasLength(1));
    // Saving is no reason to leave the app, but no reminder will come.
    expect(notifications.opensSettings, isFalse);
    expect(
        find.textContaining(RegExp(r'^Zork: 7 days to go\. Notifications are off')),
        findsOneWidget);
    await close(tester);
  });

  testWidgets('a failed save can be tried again', (WidgetTester tester) async {
    notifications.answer = () async => throw StateError('no');
    await open(tester, const EventFormPage());
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tester.tap(find.text('Save event'));
    await wait(tester);
    expect(find.text('Could not save the event. Please try again.'),
        findsOneWidget);
    expect(find.byType(EventFormPage), findsOneWidget);

    notifications.answer = () async => true;
    await tester.tap(find.text('Save event'));
    await wait(tester);
    expect(find.byType(EventFormPage), findsNothing);
    expect(events().length, 2);
    await close(tester);
  });

  testWidgets('says that notifications are off only if that matters',
      (WidgetTester tester) async {
    // As the plugin does while it is already asking.
    notifications.answer = () async => throw PlatformException(code: 'busy');
    final Finder hint = find.textContaining('Notifications are off');
    for (final (String? reminder, Matcher shown) in <(String?, Matcher)>[
      (null, findsNothing),
      ('3 days before', findsOneWidget),
    ]) {
      await open(tester, EventFormPage(existing: events().get('trip')));
      await tester.enterText(find.byType(TextField).first, 'Trip $reminder');
      if (reminder != null) {
        await tester.tap(find.text('Reminders'));
        await wait(tester);
        await tester.tap(find.text(reminder));
      }
      await tester.tap(find.text('Save'));
      await wait(tester);
      expect(find.byType(EventFormPage), findsNothing);
      expect(events().get('trip')!.title, 'Trip $reminder');
      expect(hint, shown);
    }
    await close(tester);
  });

  testWidgets('a new emoji replaces the old one on either side of it',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip));
    await tester.tap(find.text('More options'));
    await wait(tester);
    await tester.enterText(field('⭐'), '🦄⭐');
    expect(field('🦄'), findsOneWidget);
    await tester.enterText(field('🦄'), '🦄✈️');
    expect(field('✈️'), findsOneWidget);
    for (final String words in <String>[
      'a ✈️b',
      'Café time',
      'It’s fun',
      'नमस्ते',
    ]) {
      await tester.enterText(field('✈️'), words);
      expect(field('✈️'), findsOneWidget, reason: words);
    }
    String shown = '✈️';
    for (final String emoji in <String>['1️⃣', '❤️', '🇩🇪', '👍🏽', '‼️']) {
      await tester.enterText(field(shown), emoji);
      expect(field(emoji), findsOneWidget);
      shown = emoji;
    }
    await close(tester);
  });

  testWidgets('counting since the first one survives a new name',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage());
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Our anniversary today');
    await wait(tester);
    await tester.tap(find.text('Days since the first one'));
    await tester.enterText(name, 'Our day');
    await wait(tester);
    await tester.tap(find.text('Save event'));
    await wait(tester);
    final EventModel saved =
        events().values.singleWhere((EventModel e) => e.title == 'Our day');
    expect(saved.recurrence, EventRecurrence.yearly);
    expect(saved.mode, EventMode.countup);
    await close(tester);
  });

  testWidgets("an event's own colour, category and reminder stay on offer",
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip));
    await tester.tap(find.text('Reminders'));
    await wait(tester);
    await tester.tap(find.text('2 days before'));
    await wait(tester);
    expect(find.text('2 days before'), findsOneWidget);

    await tester.tap(find.text('More options'));
    await wait(tester);
    await tester.ensureVisible(find.bySemanticsLabel('Colour 1'));
    await tester.tap(find.bySemanticsLabel('Colour 1'));
    await wait(tester);
    expect(find.bySemanticsLabel('Own colour'), findsOneWidget);

    final Finder category = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(category);
    for (final String choice in <String>['Pet', 'My own']) {
      await tester.tap(category);
      await wait(tester);
      await tester.tap(find.text(choice).last);
      await wait(tester);
    }
    expect(tester.state<FormFieldState<String>>(category).value, 'My own');
    await close(tester);
  });

  testWidgets('what was typed for the checklist is not lost',
      (WidgetTester tester) async {
    await open(tester, const EventPage(id: 'trip'), size: const Size(400, 700));
    // Two without a new frame between them.
    for (final String item in <String>['One', 'Two']) {
      final TextField add = tester.widget(find.byType(TextField));
      add.controller!.text = item;
      add.onSubmitted!(item);
      await tester.idle();
    }
    await wait(tester);
    expect(events().get('trip')!.checklist, <String>['One', 'Two']);

    await tester.enterText(find.byType(TextField), 'Three');
    FocusManager.instance.primaryFocus?.unfocus();
    // The list only knows how long it is after the first time.
    for (int i = 0; i < 2; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -2500));
      await wait(tester);
    }
    expect(find.byType(TextField).hitTestable(), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 4000));
    await wait(tester);
    expect(field('Three'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await wait(tester);
    expect(find.text('home'), findsOneWidget);
    expect(events().get('trip')!.checklist, <String>['One', 'Two', 'Three']);
    await close(tester);
  });

  for (final AppLook look in AppLook.values.skip(1)) {
    testWidgets('the name field says all it has to say: ${look.name}',
        (WidgetTester tester) async {
      await open(tester, const EventFormPage(),
          look: look, size: const Size(320, 568));
      await tester.tap(find.text('Save event'));
      await wait(tester);
      for (final String text in <String>[
        'What are you counting to?',
        'Give it a name first, like "Paris trip".',
      ]) {
        final RenderParagraph shown = tester.renderObject(find.descendant(
            of: find.text(text), matching: find.byType(RichText)));
        expect(shown.didExceedMaxLines, isFalse, reason: text);
      }
      await close(tester);
    });
  }

  test('a huge number in a name is no date', () {
    for (final String unit in <String>['days', 'weeks', 'months']) {
      expect(SuggestionEngine.analyze('Trip in 99999999 $unit')!.suggestedDate,
          isNull);
      expect(SuggestionEngine.analyze('Trip in 9999 $unit')!.suggestedDate,
          isNotNull);
    }
  });
}
