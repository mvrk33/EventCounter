import 'dart:async';

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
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
      Size size = const Size(400, 1400),
      double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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

  /// High enough for the whole form with everything open.
  const Size tall = Size(400, 3400);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await wait(tester);
  }

  Future<EventModel> save(WidgetTester tester) async {
    final bool isNew = find.text('Save event').evaluate().isNotEmpty;
    await tap(tester, find.text(isNew ? 'Save event' : 'Save'));
    expect(find.byType(EventFormPage), findsNothing);
    return isNew
        ? events().values.singleWhere((EventModel e) => e.id != 'trip')
        : events().get('trip')!;
  }

  /// With something to say in every row of the details.
  final EventModel full = trip.copyWith(
    title: 'Our first long journey together',
    date: DateTime(now.year - 3, now.month, now.day - 40),
    category: 'Travel',
    mode: EventMode.countup,
    recurrence: EventRecurrence.yearly,
    countUnit: EventCountUnit.years,
    duration: () => const Duration(minutes: 150),
    requiresTravel: true,
    mood: () => 'High Energy',
    notes: 'By the sea',
    checklist: <String>['Hotel', 'Hotel', 'Photos', 'Done'],
    checklistDone: <String>['Done'],
    createdAt: DateTime(now.year - 1, 3, 9),
  );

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
        find.textContaining(
            RegExp(r'^Zork: 7 days to go\. Notifications are off')),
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

  /// The text of a section of the event page, row by row.
  List<String> section(WidgetTester tester, String title) => tester
      .widgetList<Text>(find.descendant(
          of: find.ancestor(
              of: find.text(title), matching: find.byType(LookSection)),
          matching: find.byType(Text)))
      .map((Text text) => text.data!)
      .toList();

  testWidgets('the event page shows the details that say something',
      (WidgetTester tester) async {
    await events().put('trip', full);
    await open(tester, const EventPage(id: 'trip'), size: tall);
    expect(section(tester, 'Details'), <String>[
      'Details',
      'Exactly', EventCount.exactly(full)!, //
      'Next', longDate(full.nextOccurrenceDate), //
      'Category', 'Travel', //
      'Duration', '2 h 30 min', //
      'Travel', 'Needed', //
      'Mood', 'High energy', //
      'Created', longDate(full.createdAt), //
    ]);

    final EventModel bare = EventModel.fromMap(<String, dynamic>{
      'id': 'trip',
      'title': 'Zork',
      'date': DateTime(now.year, now.month, now.day + 9).toIso8601String(),
      'recurrence': 'yearly',
      'mood': 'Neutral',
      'durationMinutes': 0,
    });
    await events().put('trip', bare);
    await wait(tester);
    expect(section(tester, 'Details'),
        <String>['Details', 'Created', longDate(bare.createdAt)]);
    await close(tester);
  });

  testWidgets('an anniversary that counts up says that it is today',
      (WidgetTester tester) async {
    await events().put(
        'trip',
        full.copyWith(
            date: DateTime(now.year - 4, now.month, now.day),
            recurrence: EventRecurrence.monthly));
    await open(tester, const EventPage(id: 'trip'), size: tall);
    expect(section(tester, 'Details'),
        containsAllInOrder(<String>['Next', 'Today']));
    await close(tester);
  });

  testWidgets('the tasks for the name are offered while there are none',
      (WidgetTester tester) async {
    const String offer = 'Add Passport, Charger, Toiletries, Tickets';
    await open(tester, const EventPage(id: 'trip'), size: tall);
    await tap(tester, find.text(offer));
    expect(events().get('trip')!.checklist,
        <String>['Passport', 'Charger', 'Toiletries', 'Tickets']);
    expect(find.text(offer), findsNothing);

    // One that counts up from the first time still comes back.
    await events().put(
        'trip',
        full.copyWith(
            title: "Mum's birthday", checklist: <String>[], notes: ''));
    await wait(tester);
    expect(find.text('Add Buy gift, Order cake, Send invites'), findsOneWidget);

    // Nothing is left to prepare for what is over, nor known about a "Zork".
    // A part of a word is not enough for an offer that stays.
    for (final EventModel event in <EventModel>[
      trip.copyWith(
          date: DateTime(now.year - 1), mode: EventMode.countup, notes: ''),
      trip.copyWith(title: 'Zork'),
      trip.copyWith(title: 'Strip the paint'),
    ]) {
      await events().put('trip', event);
      await wait(tester);
      expect(find.text('Checklist'), findsOneWidget);
      expect(find.byIcon(Icons.playlist_add_rounded), findsNothing);
    }
    await close(tester);
  });

  testWidgets('duration, travel and mood of a new event are saved',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Dinner party');
    await tap(tester, find.text('More options'));
    // Not guessed, although Classic would suggest them.
    expect(find.text('Food'), findsWidgets);
    await tap(tester, find.text('Choose'));
    expect(find.text('AM'), findsNothing);
    await tap(tester, find.text('OK'));
    await tap(tester, find.text('Low energy'));
    await tap(tester, find.text('Travel needed'));
    final EventModel saved = await save(tester);
    expect(saved.duration, const Duration(hours: 1));
    expect(saved.mood, 'Low Energy');
    expect(saved.requiresTravel, isTrue);
    await close(tester);
  });

  for (final (Size size, double textScale) in <(Size, double)>[
    (const Size(640, 320), 1),
    (const Size(640, 320), 2),
    (const Size(320, 568), 2),
  ]) {
    testWidgets(
        'the duration can be confirmed on a small phone: '
        '${size.width.round()} wide, text $textScale',
        (WidgetTester tester) async {
      await open(tester, EventFormPage(existing: full),
          size: size, textScale: textScale);
      for (final String text in <String>['More options', '2 h 30 min']) {
        await tester.scrollUntilVisible(find.text(text), 100,
            scrollable: find
                .descendant(
                    of: find.byType(ListView),
                    matching: find.byType(Scrollable))
                .first);
        await tester.ensureVisible(find.text(text));
        await wait(tester);
        await tap(tester, find.text(text));
      }
      expect(find.byType(TimePickerDialog), findsOneWidget);
      expect(find.text('OK').hitTestable(), findsOneWidget);
      await tap(tester, find.text('OK'));
      expect(find.byType(TimePickerDialog), findsNothing);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('what a sync brings while the form is open is kept',
      (WidgetTester tester) async {
    await events().put('trip', full);
    await open(tester, EventFormPage(existing: full), size: tall);
    await tap(tester, find.text('More options'));
    await tap(tester, find.text('Low energy'));
    await tester.enterText(field('Add an item'), 'Tent');
    await events().put(
        'trip',
        full.copyWith(
            requiresTravel: false,
            duration: () => null,
            checklist: <String>['Hotel', 'Photos', 'Done', 'Boat']));
    final EventModel saved = await save(tester);
    expect(saved.mood, 'Low Energy');
    expect(saved.requiresTravel, isFalse);
    expect(saved.duration, isNull);
    expect(
        saved.checklist, <String>['Hotel', 'Photos', 'Done', 'Boat', 'Tent']);
    expect(saved.checklistDone, <String>['Done']);
    await close(tester);
  });

  testWidgets('tasks are not added to an event that a sync has deleted',
      (WidgetTester tester) async {
    await open(tester, const EventPage(id: 'trip'), size: tall);
    await events().delete('trip');
    await tester.tap(find.byIcon(Icons.playlist_add_rounded));
    await wait(tester);
    expect(events().containsKey('trip'), isFalse);
    expect(find.text('This event is no longer here.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nothing is set that was not chosen',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Concert with Tom');
    final EventModel saved = await save(tester);
    expect(saved.duration, isNull);
    expect(saved.mood, isNull);
    expect(saved.requiresTravel, isFalse);
    expect(saved.checklist, isEmpty);
    await close(tester);
  });

  testWidgets('an edit keeps what was not touched, and can remove the rest',
      (WidgetTester tester) async {
    final EventModel own = full.copyWith(
        mood: () => 'Dreamy', duration: () => const Duration(hours: 30));
    await events().put('trip', own);
    await open(tester, EventFormPage(existing: own), size: tall);
    await tester.enterText(
        find.byType(TextField).first, "Rent, bills and Mum's birthday");
    EventModel saved = await save(tester);
    expect(
        (saved.toJson()..remove('updatedAt')).toString(),
        (own.copyWith(title: "Rent, bills and Mum's birthday").toJson()
              ..remove('updatedAt'))
            .toString());

    await open(tester, EventFormPage(existing: saved), size: tall);
    await tap(tester, find.text('More options'));
    // Longer than a day, which the clock does not know.
    await tap(tester, find.text('30 h'));
    expect(
        tester
            .widget<TimePickerDialog>(find.byType(TimePickerDialog))
            .initialTime
            .hour,
        23);
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.text('Not set'));
    await tap(tester, find.text('Low energy'));
    await tap(tester, find.text('Dreamy'));
    await tap(tester, find.text('None'));
    await tap(tester, find.text('Travel needed'));
    saved = await save(tester);
    expect(saved.duration, isNull);
    expect(saved.mood, isNull);
    expect(saved.requiresTravel, isFalse);
    await close(tester);
  });

  testWidgets('any number of days can be chosen for a reminder',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tap(tester, find.text('Reminders'));
    for (final (String days, Matcher refused) in <(String, Matcher)>[
      ('367', findsOneWidget),
      ('10', findsNothing),
    ]) {
      if (find.byType(AlertDialog).evaluate().isEmpty) {
        await tap(tester, find.text('Other'));
      }
      await tester.enterText(field('e.g. 10'), days);
      await tap(tester, find.text('Add'));
      expect(find.text('Enter a number from 1 to 366.'), refused);
    }
    // Stays on offer when it is taken back.
    await tap(tester, find.text('10 days before'));
    expect(find.text('10 days before'), findsOneWidget);
    await tap(tester, find.text('10 days before'));
    // One that is there already is not added twice.
    await tap(tester, find.text('Other'));
    await tester.enterText(field('e.g. 10'), '1');
    await tap(tester, find.text('Add'));
    expect((await save(tester)).reminderDays, <int>[0, 1, 10]);
    await close(tester);
  });

  testWidgets('the to do list can be filled in the form',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tap(tester, find.text('More options'));
    final Finder add = field('Add an item');
    for (final String item in <String>['One', 'Two', 'One']) {
      await tester.enterText(add, item);
      await tap(tester, find.byTooltip('Add'));
    }
    expect(find.text('2 to do', findRichText: true), findsOneWidget);
    await tester.enterText(add, ' Three ');
    expect((await save(tester)).checklist, <String>['One', 'Two', 'Three']);
    await close(tester);
  });

  testWidgets('an item that is only typed is not lost by closing',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    await tap(tester, find.text('More options'));
    await tester.enterText(field('Add an item'), 'Tent');
    await tap(tester, find.byTooltip('Close'));
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    expect((await save(tester)).checklist, <String>['Tent']);
    await close(tester);
  });

  testWidgets('one of two equal items can be removed',
      (WidgetTester tester) async {
    await events().put('trip', full);
    await open(tester, EventFormPage(existing: full), size: tall);
    await tap(tester, find.text('More options'));
    await tap(tester, find.byTooltip('Remove Hotel').first);
    final EventModel saved = await save(tester);
    expect(saved.checklist, <String>['Hotel', 'Photos', 'Done']);
    expect(saved.checklistDone, <String>['Done']);
    await close(tester);
  });

  testWidgets('an item that is removed and added again is not done',
      (WidgetTester tester) async {
    await events().put('trip', full);
    await open(tester, EventFormPage(existing: full), size: tall);
    await tap(tester, find.text('More options'));
    await tap(tester, find.byTooltip('Remove Done'));
    await tester.enterText(field('Add an item'), 'Done');
    await tap(tester, find.byTooltip('Add'));
    final EventModel saved = await save(tester);
    expect(saved.checklist, <String>['Hotel', 'Hotel', 'Photos', 'Done']);
    expect(saved.checklistDone, isEmpty);
    await close(tester);
  });

  testWidgets('one of two equal items that are done stays done',
      (WidgetTester tester) async {
    final EventModel twice = full.copyWith(checklistDone: <String>['Hotel']);
    await events().put('trip', twice);
    await open(tester, EventFormPage(existing: twice), size: tall);
    await tap(tester, find.text('More options'));
    await tap(tester, find.byTooltip('Remove Hotel').first);
    expect((await save(tester)).checklistDone, <String>['Hotel']);
    await close(tester);
  });

  testWidgets('the folded options say what is set',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: full), size: tall);
    expect(
        find.text('Travel, counts in years, 2 h 30 min, travel needed, '
            'high energy, 3 to do, notes'),
        findsOneWidget);
    await close(tester);
  });

  testWidgets('a guessed category can be seen without opening anything',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    expect(find.text('Look, to do list, notes'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Parents visit');
    await wait(tester);
    // Not Finance because of "rent".
    expect(find.text('Personal'), findsOneWidget);
    // Not a birthday before the word is complete.
    await tester.enterText(find.byType(TextField).first, 'Birthda');
    await wait(tester);
    expect(find.text('Look, to do list, notes'), findsOneWidget);
    await close(tester);
  });

  testWidgets('emojis that fit the category can be tapped',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Trip');
    await tap(tester, find.text('More options'));
    expect(find.text('🌍'), findsOneWidget);
    await tap(tester, find.text('🌍'));
    expect(field('🌍'), findsOneWidget);
    // Chosen now, so another name does not replace it.
    await tester.enterText(name, 'Gym');
    await wait(tester);
    expect(find.text('🏋️'), findsOneWidget);
    expect((await save(tester)).emoji, '🌍');
    await close(tester);
  });

  testWidgets('an own category has emojis to choose from as well',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    await tap(tester, find.text('More options'));
    await tap(tester, find.text('🎯'));
    final EventModel saved = await save(tester);
    expect(saved.emoji, '🎯');
    expect(saved.category, 'My own');
    await close(tester);
  });

  testWidgets('the name adds reminders until the user chooses some',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    for (final (String text, String days) in <(String, String)>[
      ("Mum's birthday", 'On the day, 1 day before and 7 days before'),
      // Its own days are 1 and 3, but none of the usual ones is lost.
      ('Pay rent', 'On the day, 1 day before and 3 days before'),
      ('Parents visit', 'On the day and 1 day before'),
      ('Zork', 'On the day and 1 day before'),
    ]) {
      await tester.enterText(name, text);
      await wait(tester);
      expect(find.text('$days, at 9:00'), findsOneWidget, reason: text);
    }
    await tap(tester, find.text('Reminders'));
    await tap(tester, find.text('1 day before'));
    await tester.enterText(name, "Mum's birthday");
    await wait(tester);
    expect((await save(tester)).reminderDays, <int>[0]);
    await close(tester);
  });

  testWidgets('only a whole word of the name makes a new event repeat',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    bool isOn(String label) => tester
        .widget<LookChoice>(find.widgetWithText(LookChoice, label))
        .selected;
    for (final (String text, String repeat) in <(String, String)>[
      ('Pay rent', 'Monthly'),
      ('Parents visit', 'Once'),
      ("Mum's birthday", 'Yearly'),
      ('Taxi to airport', 'Once'),
    ]) {
      await tester.enterText(name, text);
      await wait(tester);
      expect(isOn(repeat), isTrue, reason: text);
    }
    expect((await save(tester)).recurrence, EventRecurrence.once);
    await close(tester);
  });

  for (final AppLook look in AppLook.values.skip(1)) {
    for (final (Size size, double textScale) in <(Size, double)>[
      (const Size(320, 568), 1),
      (const Size(720, 340), 1),
      (const Size(320, 640), 2),
    ]) {
      testWidgets(
          'details and all options fit: ${look.name} '
          '${size.width.round()} wide, text $textScale',
          (WidgetTester tester) async {
        await events().put('trip', full);
        // An overflow is an error, but text that is cut off is not.
        Future<void> scrollThrough() async {
          final ScrollPosition position = tester
              .state<ScrollableState>(find
                  .descendant(
                      of: find.byType(ListView),
                      matching: find.byType(Scrollable))
                  .first)
              .position;
          for (double y = 0;; y += 200) {
            position.jumpTo(y.clamp(0, position.maxScrollExtent));
            await tester.pump(const Duration(milliseconds: 400));
            for (final RenderParagraph text in tester
                .renderObjectList<RenderParagraph>(find.byType(RichText))) {
              if (!text.hasSize || text.size.isEmpty) continue;
              expect(text.didExceedMaxLines, isFalse,
                  reason: 'Shortened: ${text.text.toPlainText()}');
              expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
                  lessThanOrEqualTo(text.size.height + 1),
                  reason: 'Cut off: ${text.text.toPlainText()}');
            }
            if (y >= position.maxScrollExtent) return;
          }
        }

        for (final EventModel event in <EventModel>[
          full,
          trip.copyWith(notes: ''),
        ]) {
          await events().put('trip', event);
          await open(tester, const EventPage(id: 'trip'),
              look: look, size: size, textScale: textScale);
          await scrollThrough();
          expect(tester.takeException(), isNull);
        }

        await open(tester, EventFormPage(existing: full),
            look: look, size: size, textScale: textScale);
        for (final String fold in <String>['Reminders', 'More options']) {
          await tester.scrollUntilVisible(find.text(fold), 100,
              scrollable: find
                  .descendant(
                      of: find.byType(ListView),
                      matching: find.byType(Scrollable))
                  .first);
          await tester.ensureVisible(find.text(fold));
          await wait(tester);
          await tap(tester, find.text(fold));
        }
        expect(find.byTooltip('Remove Photos', skipOffstage: false),
            findsOneWidget);
        await scrollThrough();
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }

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
