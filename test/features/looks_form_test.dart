import 'dart:async';

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/look_fields.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// [answer] is what the user does when asked.
class _FakeNotifications extends Fake implements NotificationService {
  bool isAllowed = false;

  /// Thrown instead of an answer.
  Object? error;
  Future<bool> Function() answer = () async => false;
  bool opensSettings = false;

  @override
  Future<bool> hasNotificationPermission() async =>
      error == null ? isAllowed : throw error!;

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
      Hive.registerAdapter(FolderAdapter());
      Hive.registerAdapter(CareTaskAdapter());
    }
    final Box<EventModel> events =
        await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
    final Box<HabitModel> habits =
        await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
    await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
    await Hive.openBox<CareTask>(HiveBoxes.care, bytes: none);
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
      {AppLook look = AppLook.classic,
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

  bool isOn(WidgetTester tester, String label) => tester
      .widget<LookChoice>(find.widgetWithText(LookChoice, label))
      .selected;

  Finder field(String text) => find.widgetWithText(TextField, text);

  Finder choice(String emoji) => find.byWidgetPredicate(
      (Widget w) => w is QuietEmoji && w.emoji == emoji);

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
    await tester.tap(find.text('Look and details'));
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

    await tester.tap(find.text('Look and details'));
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
    await tap(tester, find.byTooltip('Add an item'));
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
    await tester.binding.handlePopRoute();
    await wait(tester);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(EventPage), findsOneWidget);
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
      'Next',
      '${longDate(full.nextOccurrenceDate)}, '
          '${EventCount.of(full.copyWith(mode: EventMode.countdown)).sentence}',
      'Repeats', full.recurrence.label, //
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
        <String>[
          'Details', 'Repeats', 'Every year', //
          'Created', longDate(bare.createdAt),
        ]);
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
    await tap(tester, find.text('Look and details'));
    // Not guessed, although they are suggested.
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
      for (final String text in <String>['Look and details', '2 h 30 min']) {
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
    await tap(tester, find.text('Look and details'));
    await tap(tester, find.text('Notes and checklist'));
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
    await tester.tap(find.textContaining('Add Passport'));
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
    await tap(tester, find.text('Look and details'));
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
      for (final String none in <String>['', '0', '-3', 'ten', '367'])
        (none, findsOneWidget),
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

  testWidgets('the checklist can be filled in the form',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tap(tester, find.text('Notes and checklist'));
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
    await tap(tester, find.text('Notes and checklist'));
    await tester.enterText(field('Add an item'), 'Tent');
    await tap(tester, find.byTooltip('Close'));
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    expect((await save(tester)).checklist, <String>['Tent']);
    await close(tester);
  });

  testWidgets('a started event is only thrown away after a question',
      (WidgetTester tester) async {
    // Nothing is typed yet: it just closes.
    await open(tester, const EventFormPage());
    await tap(tester, find.byTooltip('Close'));
    expect(find.text('home'), findsOneWidget);

    await open(tester, const EventFormPage());
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tap(tester, find.byTooltip('Close'));
    expect(find.text('Discard this event?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    expect(field('Zork'), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));
    await tap(tester, find.text('Discard'));
    expect(find.byType(EventFormPage), findsNothing);
    expect(events().length, 1);
    await close(tester);
  });

  for (final (String label, Type opened) in <(String, Type)>[
    ('Edit', EventFormPage),
    ('Delete', AlertDialog),
    ('Put on home screen', EventWidgetDialog),
  ]) {
    testWidgets('$label works right after an event is unpinned',
        (WidgetTester tester) async {
      await events().put('trip', trip.copyWith(isPinned: true, notes: ''));
      await open(tester, const EventPage(id: 'trip'));
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Unpin'));
      if (label != 'Edit') await tap(tester, find.byTooltip('More'));
      await tap(
          tester, label == 'Edit' ? find.byTooltip(label) : find.text(label));
      expect(find.byType(opened), findsOneWidget);
      expect(events().get('trip')!.isPinned, isFalse);
      await close(tester);
    });
  }

  testWidgets('one of two equal items can be removed',
      (WidgetTester tester) async {
    await events().put('trip', full);
    await open(tester, EventFormPage(existing: full), size: tall);
    await tap(tester, find.text('Notes and checklist'));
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
    await tap(tester, find.text('Notes and checklist'));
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
    await tap(tester, find.text('Notes and checklist'));
    await tap(tester, find.byTooltip('Remove Hotel').first);
    expect((await save(tester)).checklistDone, <String>['Hotel']);
    await close(tester);
  });

  testWidgets('the folded options say what is set',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: full), size: tall);
    expect(find.text('Travel, 2 h 30 min, travel needed, high energy'),
        findsOneWidget);
    expect(find.text('3 to do, notes'), findsOneWidget);
    // One switch for all events, on the main screen.
    expect(find.text('Count in'), findsNothing);
    await close(tester);
  });

  testWidgets('a guessed category can be seen without opening anything',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    const String usual = 'Emoji, colour, category, folder';
    expect(find.text(usual), findsOneWidget);
    expect(find.text('Do not guess'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Parents visit');
    await wait(tester);
    // Not Finance because of "rent".
    expect(find.text('Personal'), findsNWidgets(2));
    expect(isOn(tester, 'Personal'), isTrue);
    // Not a birthday before the word is complete.
    await tester.enterText(find.byType(TextField).first, 'Birthda');
    await wait(tester);
    expect(find.text(usual), findsOneWidget);
    expect(find.text('Do not guess'), findsNothing);
    await close(tester);
  });

  testWidgets('emojis that fit the category can be tapped',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Vacation');
    await tap(tester, find.text('Look and details'));
    expect(choice('🌍'), findsOneWidget);
    await tap(tester, choice('🌍'));
    expect(field('🌍'), findsOneWidget);
    // Chosen now, so another name does not replace it.
    await tester.enterText(name, 'Gym');
    await wait(tester);
    expect(choice('🏋️'), findsOneWidget);
    expect((await save(tester)).emoji, '🌍');
    await close(tester);
  });

  testWidgets('a name that was there before is filled in the same way',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, trip.title);
    await wait(tester);
    expect(find.text('Filled in as for "${trip.title}"'), findsOneWidget);
    expect((await save(tester)).category, trip.category);
    await close(tester);
  });

  testWidgets('what is filled in from before can be refused',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, trip.title);
    await wait(tester);
    await tap(tester, find.text('Do not guess'));
    expect(find.textContaining('Filled in as for'), findsNothing);
    await close(tester);
  });

  testWidgets('an own category has emojis to choose from as well',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    await tap(tester, find.text('Look and details'));
    await tap(tester, choice('🎯'));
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
    for (final (String text, String repeat) in <(String, String)>[
      ('Pay rent', 'Monthly'),
      ('Parents visit', 'Once'),
      ("Mum's birthday", 'Yearly'),
      // As people call their anniversary.
      ('Wedding day', 'Yearly'),
      ('Our wedding day', 'Yearly'),
      ("Mum and Dad's marriage day", 'Yearly'),
      ('Wedding day shopping', 'Once'),
      // It is still to come, or has been.
      ("Priya's wedding", 'Once'),
      ('Our wedding 4 April 2024', 'Yearly'),
      ('Taxi to airport', 'Once'),
    ]) {
      await tester.enterText(name, text);
      await wait(tester);
      expect(isOn(tester, repeat), isTrue, reason: text);
    }
    expect((await save(tester)).recurrence, EventRecurrence.once);
    await close(tester);
  });

  /// The date that the form shows.
  Finder shownDate(DateTime date) => find.textContaining('${longDate(date)}, ');

  testWidgets('the words for the date can be taken out of the name',
      (WidgetTester tester) async {
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    Future<void> type(String text) async {
      await tester.enterText(name, text);
      await wait(tester);
    }

    await type('Dentist tomorrow');
    expect(shownDate(inDays(1)), findsOneWidget);
    // By hand.
    await type('Dentist');
    expect(shownDate(inDays(1)), findsOneWidget);
    expect(find.textContaining('as the name'), findsNothing);
    // Another day.
    await type('Dentist in 3 days');
    expect(shownDate(inDays(3)), findsOneWidget);
    await tap(tester, find.text('Use "Dentist" as the name'));
    expect(field('Dentist'), findsOneWidget);
    expect(shownDate(inDays(3)), findsOneWidget);
    expect(find.textContaining('as the name'), findsNothing);
    await type('Dentist with Mum');
    expect(shownDate(inDays(3)), findsOneWidget);
    // It says another day now, although not one that is worked out.
    await type('Dentist 5/1');
    expect(shownDate(inDays(7)), findsOneWidget);
    await type('Dentist in 3 days');
    expect(shownDate(inDays(3)), findsOneWidget);
    // Nothing is left of the name, nor of what it said.
    await tap(tester, find.byTooltip('Clear the name'));
    expect(shownDate(inDays(7)), findsOneWidget);
    expect(find.byTooltip('Clear the name'), findsNothing);

    await tap(tester, find.text('Tomorrow'));
    await type('Dentist in 3 days');
    expect(shownDate(inDays(1)), findsOneWidget);
    // Saved as typed if nobody asks for more.
    final EventModel saved = await save(tester);
    expect(saved.title, 'Dentist in 3 days');
    expect(saved.date, inDays(1));
    await close(tester);
  });

  DateTime nextDay(int month, int day) {
    final DateTime date = DateTime(now.year, month, day);
    return date.isBefore(DateTime(now.year, now.month, now.day))
        ? DateTime(now.year + 1, month, day)
        : date;
  }

  testWidgets('a date that is written in the name fills the date',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    Future<void> type(String text) async {
      await tester.enterText(name, text);
      await wait(tester);
    }

    final DateTime date = nextDay(2, 28);
    final Finder said = find.text('Date from the name: ${longDate(date)}');
    // As it is typed.
    for (final (String text, Matcher shown) in <(String, Matcher)>[
      ('Anniversary 28', findsNothing),
      ('Anniversary 28 F', findsNothing),
      ('Anniversary 28 Feb', findsOneWidget),
      ('Anniversary 28 February', findsOneWidget),
    ]) {
      await type(text);
      expect(said, shown, reason: text);
      // In the week before, it is the usual date as well.
      if (shown == findsOneWidget) expect(shownDate(date), shown, reason: text);
    }
    expect(isOn(tester, 'Yearly'), isTrue);
    expect(find.text('Use "Anniversary" as the name'), findsOneWidget);
    // A year that is still typed is not this one.
    await type('Anniversary 28 February 20');
    expect(find.textContaining('Date from the name'), findsNothing);
    await type('Anniversary 28 February 2019');
    expect(shownDate(DateTime(2019, 2, 28)), findsOneWidget);
    // As typed.
    await type('Anniversary 28 Feb');
    final EventModel saved = await save(tester);
    expect(saved.title, 'Anniversary 28 Feb');
    expect(saved.date, date);
    expect(saved.recurrence, EventRecurrence.yearly);
    await close(tester);
  });

  testWidgets('a date in a name without a category can be refused',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Zork 28 Feb');
    await wait(tester);
    expect(shownDate(nextDay(2, 28)), findsOneWidget);
    await tap(tester, find.text('Do not guess'));
    final DateTime usual = DateTime(now.year, now.month, now.day + 7);
    expect(shownDate(usual), findsOneWidget);
    expect(find.textContaining('Date from the name'), findsNothing);
    expect((await save(tester)).date, usual);
    await close(tester);
  });

  testWidgets('a picked date and that of an old event stay',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tap(tester, find.text('Tomorrow'));
    await tester.enterText(find.byType(TextField).first, 'Zork 28 Aug');
    await wait(tester);
    expect(find.textContaining('Date from the name'), findsNothing);
    expect(
        (await save(tester)).date, DateTime(now.year, now.month, now.day + 1));

    await open(tester, EventFormPage(existing: trip), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Trip 28 Aug');
    await wait(tester);
    expect(find.textContaining('Date from the name'), findsNothing);
    expect((await save(tester)).date, trip.date);
    await close(tester);
  });

  testWidgets('February 29 follows the repetition that is chosen',
      (WidgetTester tester) async {
    int leap = now.year;
    bool isLeap(int year) => DateTime(year, 2, 29).day == 29;
    while (!isLeap(leap) ||
        DateTime(leap, 2, 29)
            .isBefore(DateTime(now.year, now.month, now.day))) {
      leap++;
    }
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Zork 29 Feb');
    await wait(tester);
    expect(shownDate(DateTime(leap, 2, 29)), findsOneWidget);
    await tap(tester, find.text('Use "Zork" as the name'));
    await tap(tester, find.text('Yearly'));
    expect(shownDate(DateTime(leap, 2, 29)), findsNothing);
    await tap(tester, find.text('Once'));
    expect(shownDate(DateTime(leap, 2, 29)), findsOneWidget);
    await tap(tester, find.text('Yearly'));
    final EventModel saved = await save(tester);
    expect((saved.date.month, saved.date.day), (2, 29));
    expect(saved.nextOccurrenceDate.difference(now).inDays, lessThan(367));
    await close(tester);
    // On that day it is the same one.
  }, skip: now.month == 2 && now.day == 29);

  testWidgets('a name that was only a date does not keep it for the next one',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    for (final String text in <String>['28 Feb', 'Paris trip']) {
      await tester.enterText(find.byType(TextField).first, text);
      await wait(tester);
    }
    expect(shownDate(DateTime(now.year, now.month, now.day + 7)),
        findsOneWidget);
    await close(tester);
  });

  testWidgets('the shorter name has no leftovers', (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    for (final (String typed, String name) in <(String, String)>[
      ('Dentist on Friday', 'Dentist'),
      ('Dentist on next Monday with Mum', 'Dentist with Mum'),
      ('Birthday party tomorrow!', 'Birthday party!'),
      ('Today, dentist', 'dentist'),
      ("Sunday's dinner party", 'dinner party'),
      ('Dentist on the 5th of March!', 'Dentist!'),
      ('5 March: dentist', 'dentist'),
      ('Zork 5 March', 'Zork'),
    ]) {
      await tester.enterText(find.byType(TextField).first, typed);
      await wait(tester);
      expect(find.text('Use "$name" as the name'), findsOneWidget,
          reason: typed);
    }
    await close(tester);
  });

  testWidgets('no shorter name is offered if little sense would be left',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    for (final String typed in <String>[
      'Trip from Friday to Sunday',
      'Trip until Sunday',
      'Trip Friday - Sunday',
      'Trip from 5 to 8 March',
      'Trip 28 Feb - 3 March',
      'Dentist (5 March)',
      '5 March',
      'Dentist (Friday)',
      'Gym every Monday',
      'Dinner, Friday, with Sam',
    ]) {
      await tester.enterText(name, typed);
      await wait(tester);
      expect(find.textContaining('as the name'), findsNothing, reason: typed);
    }
    await tester.enterText(name, 'Dentist tomorrow at 5:30pm');
    await wait(tester);
    expect(find.text('Use "Dentist" as the name'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a date from the name goes when the name is about something else',
      (WidgetTester tester) async {
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    for (final (String then, int days) in <(String, int)>[
      ('Team dinner', 1),
      ('Din', 1),
      ('Dinner with Sam', 1),
      ('Paris trip', 7),
      ('Zork', 7),
    ]) {
      await tester.enterText(name, 'Dinner tomorrow');
      await wait(tester);
      expect(shownDate(inDays(1)), findsOneWidget);
      await tester.enterText(name, then);
      await wait(tester);
      expect(shownDate(inDays(days)), findsOneWidget, reason: then);
    }
    await close(tester);
  });

  testWidgets('a date from the name goes when it is not clear any more',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    await tester.enterText(name, 'Party tomorrow');
    await wait(tester);
    expect(shownDate(inDays(1)), findsOneWidget);
    await tester.enterText(name, 'Party tomorrow or Friday');
    await wait(tester);
    expect(shownDate(inDays(7)), findsOneWidget);
    await tester.enterText(name, 'Party the day after tomorrow');
    await wait(tester);
    expect(shownDate(inDays(2)), findsOneWidget);
    await tap(tester, find.text('Use "Party" as the name'));
    final EventModel saved = await save(tester);
    expect((saved.title, saved.date), ('Party', inDays(2)));
    await close(tester);
  });

  testWidgets('date words stay in the name of an event with another date',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Dentist tomorrow');
    await wait(tester);
    expect(find.textContaining('as the name'), findsNothing);
    await close(tester);
  });

  testWidgets('another category that fits the name can be tapped',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Wedding anniversary');
    await wait(tester);
    expect(find.text('Category, guessed from the name'), findsOneWidget);
    expect(isOn(tester, 'Anniversary'), isTrue);
    await tap(tester, find.text('Milestone'));
    expect(isOn(tester, 'Milestone'), isTrue);
    expect(isOn(tester, 'Anniversary'), isFalse);
    expect(find.text('Category, guessed from the name'), findsNothing);
    await tester.enterText(name, 'Trip');
    await wait(tester);
    // It was chosen, so there is nothing to guess any more.
    expect(find.text('Do not guess'), findsNothing);
    final EventModel saved = await save(tester);
    expect(saved.category, 'Milestone');
    expect(saved.emoji, '🏆');
    await close(tester);
  });

  testWidgets('a guess can be refused', (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, "Mum's birthday tomorrow");
    await wait(tester);
    await tap(tester, find.text('Monthly'));
    await tap(tester, find.text('Do not guess'));
    expect(find.text('Do not guess'), findsNothing);
    expect(find.textContaining('as the name'), findsNothing);
    await tester.enterText(name, 'Trip in 3 days');
    await wait(tester);
    expect(find.text('Do not guess'), findsNothing);
    await tap(tester, find.text('Notes and checklist'));
    expect(find.byIcon(Icons.playlist_add_rounded), findsNothing);
    final EventModel saved = await save(tester);
    expect(saved.title, 'Trip in 3 days');
    expect(saved.date, DateTime(now.year, now.month, now.day + 7));
    expect(saved.category, 'Other');
    expect(saved.emoji, '⭐');
    expect(saved.color, lookColors[7]);
    expect(saved.reminderDays, <int>[0, 1]);
    // This was chosen.
    expect(saved.recurrence, EventRecurrence.monthly);
    await close(tester);
  });

  testWidgets('a date whose words are gone stays when the guess is refused',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Dentist tomorrow');
    await wait(tester);
    await tap(tester, find.text('Use "Dentist" as the name'));
    await tap(tester, find.text('Do not guess'));
    final EventModel saved = await save(tester);
    expect(saved.category, 'Other');
    expect(saved.date, DateTime(now.year, now.month, now.day + 1));
    await close(tester);
  });

  testWidgets('a renamed event is offered the category that fits',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, "Mum's birthday");
    await wait(tester);
    expect(isOn(tester, 'My own'), isTrue);
    await tap(tester, find.text('Birthday'));
    expect(isOn(tester, 'Birthday'), isTrue);
    // And back.
    await tap(tester, find.text('My own').first);
    await tap(tester, find.text('Birthday'));
    final EventModel saved = await save(tester);
    expect(saved.category, 'Birthday');
    // The star is what an event gets that has none of its own.
    expect(saved.emoji, '🎂');
    expect(saved.recurrence, EventRecurrence.once);
    expect(saved.color, trip.color);
    await close(tester);
  });

  Future<void> chooseCategory(WidgetTester tester, String category) async {
    await tap(tester, find.byType(DropdownButtonFormField<String>));
    await tap(tester, find.text(category).last);
  }

  testWidgets('a category brings its emoji, unless one was picked',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Zork');
    await tap(tester, find.text('Look and details'));
    await chooseCategory(tester, 'Pet');
    expect(field('🐾'), findsOneWidget);
    for (final String text in <String>['Zork party', 'Zork trip']) {
      await tester.enterText(name, text);
      await wait(tester);
      expect(field('🐾'), findsOneWidget, reason: text);
    }
    await chooseCategory(tester, 'Travel');
    expect(field('✈️'), findsOneWidget);
    await tap(tester, choice('🏆'));
    await chooseCategory(tester, 'Food');
    expect(field('🏆'), findsOneWidget);

    // Picked when the event was made.
    final EventModel own = trip.copyWith(emoji: '🦄');
    await open(tester, EventFormPage(existing: own), size: tall);
    await tap(tester, find.text('Look and details'));
    await chooseCategory(tester, 'Food');
    expect(field('🦄'), findsOneWidget);
    await close(tester);
  });

  testWidgets('any colour can be picked, and the one before is kept',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    await tap(tester, find.text('Look and details'));
    final Finder own = find.bySemanticsLabel('Own colour');
    // Black on light green.
    expect(
        tester
            .widget<Icon>(find.descendant(
                of: own, matching: find.byIcon(Icons.check_rounded)))
            .color,
        Colors.black);

    await tap(tester, find.text('Other colour'));
    await tap(tester, find.text('Cancel'));
    expect(find.bySemanticsLabel('Own colour 2'), findsNothing);
    await tap(tester, find.text('Other colour'));
    await tap(
        tester,
        find.byWidgetPredicate((Widget w) =>
            w is ColorIndicator &&
            w.color.toARGB32() == Colors.indigo.toARGB32()));
    await tap(tester, find.text('OK'));
    expect(own, findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Colour 1'));
    await tap(tester, find.bySemanticsLabel('Own colour 2'));
    expect((await save(tester)).color, Colors.indigo.shade500.toARGB32());
    await close(tester);
  });

  testWidgets(
      'a picked colour stays with another name, a cancelled one does not',
      (WidgetTester tester) async {
    Future<int> colourOf({required bool isPicked}) async {
      await open(tester, const EventFormPage(), size: tall);
      await tap(tester, find.text('Look and details'));
      await tap(tester, find.text('Other colour'));
      if (isPicked) {
        await tap(
            tester,
            find.byWidgetPredicate((Widget w) =>
                w is ColorIndicator &&
                w.color.toARGB32() == Colors.indigo.toARGB32()));
      }
      await tap(tester, find.text(isPicked ? 'OK' : 'Cancel'));
      await tester.enterText(find.byType(TextField).first, 'Dentist');
      await wait(tester);
      final EventModel saved = await save(tester);
      await events().delete(saved.id);
      expect(saved.category, 'Health');
      return saved.color;
    }

    expect(await colourOf(isPicked: true), Colors.indigo.shade500.toARGB32());
    final int guessed = await colourOf(isPicked: false);
    expect(lookColors, contains(guessed));
    expect(guessed, isNot(lookColors[7]));
    await close(tester);
  });

  testWidgets('going back to the old name takes the offer away',
      (WidgetTester tester) async {
    await open(tester, EventFormPage(existing: trip), size: tall);
    final Finder name = find.byType(TextField).first;
    // "Trip" itself fits a category too.
    final Finder birthday = find.widgetWithText(LookChoice, 'Birthday');
    await tester.enterText(name, "Mum's birthday");
    await wait(tester);
    expect(birthday, findsOneWidget);
    await tester.enterText(name, trip.title);
    await wait(tester);
    expect(birthday, findsNothing);
    await close(tester);
  });

  testWidgets('duration, mood and travel that fit the name are offered',
      (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Concert with Tom');
    await tap(tester, find.text('Look and details'));
    const String all = 'Set 2 h 30 min, high energy, travel needed';
    expect(find.text(all), findsOneWidget);
    // What was set, even back to nothing, is left alone.
    await tap(tester, find.text('Low energy'));
    await tap(tester, find.text('None'));
    expect(find.text(all), findsNothing);
    await tap(tester, find.text('Set 2 h 30 min, travel needed'));
    expect(find.textContaining('Set 2 h'), findsNothing);
    final EventModel saved = await save(tester);
    expect(saved.duration, const Duration(minutes: 150));
    expect(saved.mood, isNull);
    expect(saved.requiresTravel, isTrue);
    await close(tester);
  });

  testWidgets('items can be ticked in the form', (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, 'Zork');
    await tap(tester, find.text('Notes and checklist'));
    for (final String item in <String>['One', 'Two']) {
      await tester.enterText(field('Add an item'), item);
      await tap(tester, find.byTooltip('Add'));
    }
    await tap(tester, find.text('One'));
    expect(find.text('1 to do'), findsOneWidget);
    await tap(tester, find.text('Two'));
    expect(find.text('All done'), findsOneWidget);
    await tap(tester, find.text('Two'));
    EventModel saved = await save(tester);
    expect(saved.checklist, <String>['One', 'Two']);
    expect(saved.checklistDone, <String>['One']);

    await open(tester, EventFormPage(existing: saved), size: tall);
    await tap(tester, find.text('Notes and checklist'));
    await tap(tester, find.text('One'));
    await tap(tester, find.text('Two'));
    await tap(tester, find.text('Save'));
    saved = events().get(saved.id)!;
    expect(saved.checklistDone, <String>['Two']);
    await close(tester);
  });

  testWidgets('common emojis are offered once', (WidgetTester tester) async {
    await open(tester, const EventFormPage(), size: tall);
    await tester.enterText(find.byType(TextField).first, "Mum's birthday");
    await tap(tester, find.text('Look and details'));
    for (final String emoji in <String>['🎂', '🎉', '✈️', '❤️', '🎓']) {
      expect(
          find.descendant(
              of: find.byType(InkResponse), matching: choice(emoji)),
          findsOneWidget,
          reason: emoji);
    }
    await close(tester);
  });

  testWidgets('the form says when no notification can appear',
      (WidgetTester tester) async {
    Future<void> comeBack() async {
      for (final AppLifecycleState state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await wait(tester);
    }

    const String off = 'Notifications are off';
    await open(tester, const EventFormPage(), size: tall);
    expect(find.text(off), findsOneWidget);
    await tap(tester, find.text('Reminders'));
    expect(find.textContaining(off), findsOneWidget);
    // Neither a reminder nor the switch is on.
    await tap(tester, find.text('On the day'));
    await tap(tester, find.text('1 day before'));
    expect(find.textContaining(off), findsNothing);
    await tap(tester, find.text('Keep in my notifications'));
    expect(find.textContaining(off), findsOneWidget);
    expect(
        find.text('No reminders\nShown in your notifications'), findsOneWidget);

    // Refused, and then not possible at all.
    await tap(tester, find.text('Turn on notifications'));
    expect(notifications.opensSettings, isTrue);
    expect(find.textContaining(off), findsOneWidget);
    notifications
      ..answer = (() async => throw StateError('no'))
      ..error = PlatformException(code: 'busy');
    await tap(tester, find.text('Turn on notifications'));
    expect(find.textContaining(off), findsOneWidget);
    notifications.error = null;
    notifications.answer = () async => notifications.isAllowed = true;
    await tap(tester, find.text('Turn on notifications'));
    expect(find.textContaining(off), findsNothing);

    notifications.isAllowed = false;
    await comeBack();
    expect(find.textContaining(off), findsOneWidget);
    notifications.isAllowed = true;
    await comeBack();
    expect(find.textContaining(off), findsNothing);
    await close(tester);
  });

  testWidgets('an event can be saved without the plugin for notifications',
      (WidgetTester tester) async {
    notifications.error = MissingPluginException();
    await open(tester, const EventFormPage(), size: tall);
    expect(find.text('Notifications are off'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Zork');
    expect((await save(tester)).title, 'Zork');
    await close(tester);
  });

  testWidgets('the form stays clear of a camera at the side',
      (WidgetTester tester) async {
    tester.view.viewPadding = const FakeViewPadding(left: 60, right: 40);
    tester.view.padding = const FakeViewPadding(left: 60, right: 40);
    await open(tester, const EventFormPage(), size: const Size(640, 3400));
    for (final Element card in find.byType(LookSection).evaluate()) {
      final Rect box =
          tester.getRect(find.byElementPredicate((Element e) => e == card));
      expect(box.left, greaterThanOrEqualTo(60));
      expect(box.right, lessThanOrEqualTo(600));
    }
    await close(tester);
  });

  for (final AppLook look in AppLook.values) {
    for (final (Size size, double textScale) in <(Size, double)>[
      (const Size(320, 568), 1),
      (const Size(720, 340), 1),
      (const Size(320, 640), 2),
      (const Size(640, 320), 2),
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
        Future<void> scrollTo(Finder finder) async {
          await tester.scrollUntilVisible(finder, 100,
              scrollable: find
                  .descendant(
                      of: find.byType(ListView),
                      matching: find.byType(Scrollable))
                  .first);
          await tester.ensureVisible(finder);
          await wait(tester);
        }

        // With all that can be said below the name.
        await scrollTo(find.byType(TextField));
        await tester.enterText(
            find.byType(TextField), 'Dentist and dinner party tomorrow');
        await wait(tester);
        expect(find.text('Do not guess', skipOffstage: false), findsOneWidget);
        for (final String fold in <String>[
          'Reminders',
          'Notes and checklist',
          'Look and details',
        ]) {
          await scrollTo(find.text(fold));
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
