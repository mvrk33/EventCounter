import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/folders/providers/folder_summaries_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/week_strip.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_order_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/folder_parts.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/settings/screens/account_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show folder;
import '../classic_app.dart';

void main() {
  useClassicApp();

  final DateTime now = DateTime.now();

  Future<void> add(WidgetTester tester, String title, int days,
          {String category = 'Other', String? inFolder}) =>
      tester.runAsync(() => eventsBox.put(
            title,
            EventModel.fromMap(<String, dynamic>{
              'id': title,
              'title': title,
              'emoji': title.characters.first,
              'date': DateTime(now.year, now.month, now.day + days)
                  .toIso8601String(),
              'mode': days < 0 ? 'countup' : 'countdown',
              'category': category,
              if (inFolder != null) 'folderId': inFolder,
            }),
          ));

  Future<void> addFolder(WidgetTester tester, String name,
          {List<String> categories = const <String>[], String? id}) =>
      tester.runAsync(() => foldersBox.put(
          id ?? name,
          folder(id ?? name, name: name, categories: categories)
              .copyWith(order: foldersBox.length)));

  Future<void> show(WidgetTester tester, Widget page,
      {AppLook look = AppLook.classic,
      Size size = const Size(400, 2800)}) async {
    await tester.runAsync(() =>
        Hive.box<dynamic>(HiveBoxes.settings).put(lookSettingKey, look.name));
    await showScreen(tester, page, size: size);
  }

  Finder spoken(String label) => find.bySemanticsLabel(label);

  /// Some looks write more than the name into the same text.
  Finder named(String event) => find.textContaining(event, findRichText: true);

  String? folderIdOf(String event) => eventsBox.get(event)!.folderId;

  test('a folder says the one thing to know about it', () {
    FolderSummary of(int count, int? days) =>
        FolderSummary(folder('f'), count: count, daysToNext: days);
    expect(<String>[
      for (final FolderSummary f in <FolderSummary>[
        of(0, null), of(1, null), of(4, null), of(4, 0), of(4, 1), of(4, 7), //
      ])
        '${f.status} | ${f.details}',
    ], <String>[
      'Empty | Empty',
      '1 event | 1 event',
      '4 events | 4 events',
      'Today | 4 events, next today',
      'Tomorrow | 4 events, next tomorrow',
      'in 7 days | 4 events, next in 7 days',
    ]);
  });

  for (final AppLook look in AppLook.values) {
    group(look.name, () {
      testWidgets('shows a row of folders that stays when events are filtered',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await add(tester, 'Rome', 3, category: 'Travel');
        await add(tester, 'Exam', 5, category: 'Education');
        await add(tester, 'Vet', 9, category: 'Pet');
        await add(tester, 'Puppy day', -4, category: 'Pet');
        await show(tester, const LookHome(), look: look);
        // An empty row says nothing. The first one is made with the plus.
        expect(find.byType(FolderRow), findsNothing);

        await addFolder(tester, 'Dog', categories: <String>['Pet']);
        await addFolder(tester, 'Cycling');
        await settleApp(tester);
        expect(spoken('Folder Dog, in 9 days'), findsOneWidget);
        expect(spoken('Folder Cycling, Empty'), findsOneWidget);
        // The large event is seen first.
        final double top = tester.getTopLeft(find.byType(FolderRow)).dy;
        expect(tester.getTopLeft(named('Rome').first).dy, lessThan(top));

        // They stay, whatever is chosen above the events.
        final ProviderContainer container =
            ProviderScope.containerOf(tester.element(find.byType(LookShell)));
        for (final EventFilters filters in const <EventFilters>[
          EventFilters(category: 'Education'),
          EventFilters(sort: EventSort.titleAz),
        ]) {
          container.read(eventFiltersProvider.notifier).state = filters;
          await settleApp(tester);
          expect(spoken('Folder Dog, in 9 days'), findsOneWidget);
          expect(tester.getTopLeft(find.byType(FolderRow)).dy,
              greaterThan(tester.getBottomLeft(find.byType(WeekStrip)).dy - 1));
        }

        await tester.tap(spoken('Folder Dog, in 9 days'));
        await settleApp(tester);
        expect(find.byType(FolderPage), findsOneWidget);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('opens a folder with its events in groups',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await add(tester, 'Vet', 9, category: 'Pet');
        await add(tester, 'Puppy day', -4, category: 'Pet');
        await add(tester, 'Rome', 3, category: 'Travel');
        await addFolder(tester, 'Dog', categories: <String>['Pet']);
        await show(tester, const FolderPage(id: 'Dog'), look: look);
        expect(find.text('Dog'), findsOneWidget);
        expect(find.text('2 events, next in 9 days'), findsOneWidget);
        expect(spoken('Coming up, 1 event'), findsOneWidget);
        expect(spoken('Days since, 1 event'), findsOneWidget);
        expect(find.text('Rome'), findsNothing);

        await tester.tap(named('Vet').last);
        await settleApp(tester);
        expect(find.byType(EventPage), findsOneWidget);
        // And back from the event.
        await tapText(tester, 'Folder');
        expect(find.byType(FolderPage), findsOneWidget);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('offers a folder once, and never again if refused',
          (WidgetTester tester) async {
        for (int i = 0; i < 3; i++) {
          await add(tester, 'Party $i', 5 + i, category: 'Birthday');
          await add(tester, 'Vet $i', 15 + i, category: 'Pet');
        }
        await show(tester, const LookHome(), look: look);
        // One question at a time.
        expect(find.text('Put them in a folder?'), findsOneWidget);
        await tapText(tester, '3 birthdays');
        expect(find.byType(FolderFormPage), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Birthdays'), findsOneWidget);
        expect(foldersBox, isEmpty);
        await tester.tap(find.byTooltip('Close'));
        await settleApp(tester);

        await tester.ensureVisible(find.byTooltip('No, thanks'));
        await tester.runAsync(() => tester.tap(find.byTooltip('No, thanks')));
        await settleApp(tester);
        expect(find.text('3 birthdays'), findsNothing);
        expect(find.text('3 pet events'), findsOneWidget);
        await closeApp(tester);
        await show(tester, const LookHome(), look: look);
        expect(find.text('3 birthdays'), findsNothing);
        await closeApp(tester);
      });

      testWidgets('brings back birthdays made with the day of birth',
          (WidgetTester tester) async {
        await addFolder(tester, 'Family',
            id: FolderKind.birthdays.firstId, categories: <String>['Birthday']);
        await add(tester, 'Amma', -365 * 50, category: 'Birthday');
        await add(tester, 'Vet', -20, category: 'Pet');
        await add(tester, 'Trip', 2);
        await show(tester, const LookHome(), look: look);
        await tapText(tester, '1 birthday does not repeat');
        await settleApp(tester);
        expect(eventsBox.get('Amma')!.recurrence, EventRecurrence.yearly);
        expect(eventsBox.get('Vet')!.recurrence, EventRecurrence.once);
        expect(find.text('1 birthday does not repeat'), findsNothing);
        final LookData data =
            ProviderScope.containerOf(tester.element(find.byType(LookHome)))
                .read(boardDataProvider);
        // In a folder, and still in the list by date.
        expect(
            data.ahead
                .where((EventModel e) => !isMilestone(e))
                .map((EventModel e) => e.title),
            <String>['Trip', 'Amma']);
        expect(data.past.map((EventModel e) => e.title), <String>['Vet']);
        await tester.runAsync(() => tester.tap(find.text('Undo')));
        await settleApp(tester);
        expect(eventsBox.get('Amma')!.recurrence, EventRecurrence.once);

        await tester.runAsync(() => tester.tap(find.byTooltip('No, thanks')));
        await settleApp(tester);
        expect(find.text('1 birthday does not repeat'), findsNothing);
        await closeApp(tester);
        await show(tester, const LookHome(), look: look);
        expect(find.text('1 birthday does not repeat'), findsNothing);
        await closeApp(tester);
      });

      testWidgets('says that a folder is empty, or gone',
          (WidgetTester tester) async {
        await addFolder(tester, 'Cycling');
        await show(tester, const FolderPage(id: 'Cycling'), look: look);
        expect(find.text('Nothing in here yet'), findsOneWidget);
        expect(find.text('Empty'), findsOneWidget);
        await tester.runAsync(foldersBox.clear);
        await settleApp(tester);
        expect(find.text('This folder is no longer here.'), findsOneWidget);
        await closeApp(tester);
      });
    });
  }

  group('a new folder', () {
    testWidgets('can be made without any, from the menu for the layout',
        (WidgetTester tester) async {
      await add(tester, 'Vet', 9, category: 'Pet');
      await add(tester, 'Dog food', 12, category: 'Pet');
      await show(tester, const LookHome());
      await tester.tap(find.byTooltip('Order and view'));
      await settleApp(tester);
      await tapText(tester, 'New folder');
      expect(find.byType(FolderFormPage), findsOneWidget);

      await tapText(tester, 'Save folder');
      expect(find.textContaining('Give it a name first'), findsOneWidget);
      await tapText(tester, '🐾 Pet');
      expect(
          find.textContaining('Pet events go in by themselves, new ones too. '
              'Now: 2 events, Vet and Dog food.'),
          findsOneWidget);
      // A name that was typed stays when the kind changes.
      await tester.enterText(find.byType(TextField).first, 'Bruno');
      await tapText(tester, '🚗 Car');
      await tapText(tester, '🐾 Pet');
      await tapText(tester, 'Save folder');
      // Shows what it has made.
      expect(find.byType(FolderPage), findsOneWidget);
      expect(find.text('2 events, next in 9 days'), findsOneWidget);
      final Folder made = foldersBox.values.single;
      expect((made.id, made.name, made.categories.single),
          ('kind-pet', 'Bruno', 'Pet'));
      await closeApp(tester);
    });

    testWidgets('cannot take a category from another one, and says why',
        (WidgetTester tester) async {
      await add(tester, 'Vet', 9, category: 'Pet');
      await add(tester, 'Rome', 9, category: 'Travel');
      await addFolder(tester, 'Dog', categories: <String>['Pet']);
      await show(tester, const FolderFormPage(kind: FolderKind.pet));
      expect(
          find.text('Already in another folder: Pet (Dog).'), findsOneWidget);
      LookChoice choice(String label) =>
          tester.widget(find.widgetWithText(LookChoice, label));
      expect(choice('Pet').onTap, isNull);
      expect(choice('Travel').selected, isFalse);
      await tapText(tester, 'Travel');
      expect(choice('Travel').selected, isTrue);
      expect(find.text('Finance'), findsNothing);
      await tapText(tester, 'More');
      expect(find.text('Finance'), findsOneWidget);
      await tapText(tester, 'Save folder');
      expect(
          foldersBox.values.firstWhere((Folder f) => f.id != 'Dog').categories,
          <String>['Travel']);
      await closeApp(tester);
    });

    testWidgets('names the events of the last one of its kind',
        (WidgetTester tester) async {
      await add(tester, 'Walk', 9, inFolder: FolderKind.pet.firstId);
      await show(tester, const FolderFormPage(kind: FolderKind.pet));
      expect(
          find.textContaining(
              'Back in from your last folder of this kind: Walk.'),
          findsOneWidget);
      await tapText(tester, 'Something else');
      expect(find.textContaining('Back in'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('asks before what was typed is lost',
        (WidgetTester tester) async {
      await show(tester, const FolderFormPage());
      await tester.enterText(find.byType(TextField).first, 'Dog');
      await tester.tap(find.byTooltip('Close'));
      await settleApp(tester);
      expect(find.text('Discard this folder?'), findsOneWidget);
      await tapText(tester, 'Keep editing');
      expect(find.widgetWithText(TextField, 'Dog'), findsOneWidget);
      await closeApp(tester);
    });
  });

  testWidgets('the names of its reminders can be hidden',
      (WidgetTester tester) async {
    await addFolder(tester, 'Health');
    for (final bool hides in <bool>[true, false]) {
      await show(tester, FolderFormPage(existing: foldersBox.get('Health')));
      await tapText(tester, 'Hide the names of reminders');
      await tapText(tester, 'Save');
      expect(foldersBox.get('Health')!.hideNames, hides);
      await closeApp(tester);
    }
  });

  testWidgets('an edit changes only what was touched',
      (WidgetTester tester) async {
    await addFolder(tester, 'Dog', categories: <String>['Pet']);
    await show(tester, FolderFormPage(existing: foldersBox.get('Dog')));
    // A sync brings another category meanwhile.
    await tester.runAsync(() => foldersBox.put('Dog',
        foldersBox.get('Dog')!.copyWith(categories: <String>['Travel'])));
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tapText(tester, 'Save');
    final Folder saved = foldersBox.get('Dog')!;
    expect((saved.name, saved.emoji), ('Bruno', '📁'));
    expect(saved.categories, <String>['Travel']);
    await closeApp(tester);
  });

  testWidgets('the form stays open if the folder was deleted meanwhile',
      (WidgetTester tester) async {
    await addFolder(tester, 'Dog');
    await show(tester, FolderFormPage(existing: foldersBox.get('Dog')));
    await tester.enterText(find.byType(TextField).first, 'Rex');
    await tester.runAsync(() => foldersBox.delete('Dog'));
    await tapText(tester, 'Save');
    expect(find.text('Not saved: this folder was deleted meanwhile.'),
        findsOneWidget);
    expect(find.widgetWithText(TextField, 'Rex'), findsOneWidget);
    expect(foldersBox, isEmpty);
    await closeApp(tester);
  });

  testWidgets('events to choose from show the date they are sorted by',
      (WidgetTester tester) async {
    await add(tester, 'Wedding', 5);
    final EventModel wedding = eventsBox.values.single;
    await tester.runAsync(() => eventsBox.put(
        wedding.id,
        wedding.copyWith(
            date: DateTime(
                wedding.date.year - 4, wedding.date.month, wedding.date.day),
            mode: EventMode.countup,
            recurrence: EventRecurrence.yearly)));
    await addFolder(tester, 'Us');
    await show(tester, const FolderPage(id: 'Us'), size: const Size(400, 900));
    await tapText(tester, 'Add or remove events');
    expect(find.text(shortDate(wedding.date)), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('events are put in and taken out by hand',
      (WidgetTester tester) async {
    await add(tester, 'Vet', 9, category: 'Pet');
    await add(tester, 'Rome', 3);
    await add(tester, 'Oslo', 4, category: 'Travel', inFolder: 'Dog');
    await addFolder(tester, 'Dog', categories: <String>['Pet']);
    await addFolder(tester, 'Trips', categories: <String>['Travel']);
    await show(tester, const FolderPage(id: 'Dog'), size: const Size(400, 900));
    await tapText(tester, 'Add or remove events');
    expect(find.text('What is in Dog?'), findsOneWidget);
    Finder tick(String event) => find.widgetWithText(CheckboxListTile, event);
    bool isIn(String event) =>
        tester.widget<CheckboxListTile>(tick(event)).value!;
    expect(<bool>[isIn('Vet'), isIn('Oslo'), isIn('Rome')],
        <bool>[true, true, false]);
    for (final String event in <String>['Vet', 'Oslo', 'Rome']) {
      await tester.tap(tick(event));
      await settleApp(tester);
    }
    // Its category would bring it back in.
    expect(folderIdOf('Vet'), EventModel.noFolder);
    // To the folder of its category.
    expect(folderIdOf('Oslo'), isNull);
    expect(find.textContaining('now in Trips'), findsOneWidget);
    expect(folderIdOf('Rome'), 'Dog');
    // Nothing goes away under the finger.
    expect(tester.getTopLeft(tick('Vet')).dy,
        lessThan(tester.getTopLeft(tick('Rome')).dy));

    await tester.enterText(find.byType(TextField), 'rom');
    await settleApp(tester);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await tapText(tester, 'Done');
    expect(find.text('1 event, next in 3 days'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the switch stops and starts collecting the same categories',
      (WidgetTester tester) async {
    await add(tester, 'Vet', 9, category: 'Pet');
    await add(tester, 'Doctor', 4, category: 'Health');
    await addFolder(tester, 'Care', categories: <String>['Pet', 'Health']);
    await show(tester, const FolderPage(id: 'Care'));
    const String row = 'Pet and Health events go in here by themselves';
    await tapText(tester, row);
    expect(foldersBox.get('Care')!.categories, isEmpty);
    expect(find.text('Nothing in here yet'), findsOneWidget);
    await tapText(tester, row);
    expect(foldersBox.get('Care')!.categories, <String>['Pet', 'Health']);
    expect(find.text('2 events, next in 4 days'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a folder from a newer version can only be looked at',
      (WidgetTester tester) async {
    await add(tester, 'Vet', 9, category: 'Pet');
    await tester.runAsync(() => foldersBox.put(
        'Dog',
        Folder.fromMap(<String, dynamic>{
          ...folder('Dog', name: 'Dog', categories: <String>['Pet']).toJson(),
          'needs': Folder.format + 1,
        })));
    await show(tester, const FolderPage(id: 'Dog'));
    expect(find.text('Vet'), findsOneWidget);
    expect(find.textContaining('Update the app'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await closeApp(tester);
  });

  group('deleting', () {
    Future<void> ask(WidgetTester tester) async {
      await add(tester, 'Vet', 9, category: 'Pet');
      await add(tester, 'Walk', 3, inFolder: 'Dog');
      await add(tester, 'Rome', 3);
      await addFolder(tester, 'Dog', categories: <String>['Pet']);
      await show(tester, const LookHome());
      await tapText(tester, 'Dog');
      await tester.tap(find.byTooltip('More'));
      await settleApp(tester);
      await tapText(tester, 'Delete');
      expect(find.text('Delete the folder Dog?'), findsOneWidget);
    }

    testWidgets('takes only the folder, if nothing else is chosen',
        (WidgetTester tester) async {
      await ask(tester);
      await tapText(tester, 'Cancel');
      expect(foldersBox, isNotEmpty);
      await tester.tap(find.byTooltip('More'));
      await settleApp(tester);
      await tapText(tester, 'Delete');
      await tapText(tester, 'Delete');
      expect(foldersBox, isEmpty);
      expect(eventsBox.length, 3);
      expect(
          find.text('The folder Dog was deleted. Its 2 events are still '
              'there.'),
          findsOneWidget);
      expect(find.byType(FolderPage), findsNothing);
      await closeApp(tester);
    });

    testWidgets('takes the events too, if the user wants that',
        (WidgetTester tester) async {
      await ask(tester);
      await tapText(tester, 'The folder and its 2 events');
      await tapText(tester, 'Delete');
      expect(foldersBox, isEmpty);
      expect(eventsBox.keys, <String>['Rome']);
      expect(find.text('The folder Dog and 2 events were deleted.'),
          findsOneWidget);
      await closeApp(tester);
    });
  });

  testWidgets('folders are dragged into another order',
      (WidgetTester tester) async {
    for (final String name in <String>['A', 'B', 'C']) {
      await addFolder(tester, name);
    }
    await show(tester, const FolderPage(id: 'A'), size: const Size(400, 900));
    await tester.tap(find.byTooltip('More'));
    await settleApp(tester);
    await tapText(tester, 'Change the order');
    expect(find.byType(FolderOrderPage), findsOneWidget);
    final TestGesture drag = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle_rounded).first));
    await tester.pump(const Duration(milliseconds: 100));
    for (int i = 0; i < 14; i++) {
      await drag.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await drag.up();
    await settleApp(tester);
    expect(
        (foldersBox.values.toList()
              ..sort((Folder a, Folder b) => a.order.compareTo(b.order)))
            .map((Folder f) => f.id),
        <String>['B', 'C', 'A']);
    expect(tester.getTopLeft(find.text('B')).dy,
        lessThan(tester.getTopLeft(find.text('A')).dy));
    await closeApp(tester);
  });

  group('the form of an event', () {
    Future<void> openDetails(WidgetTester tester) =>
        tapText(tester, 'Look and details');

    testWidgets('says into which folder the category puts it',
        (WidgetTester tester) async {
      await addFolder(tester, 'Dog', categories: <String>['Pet']);
      await addFolder(tester, 'Trips');
      await show(tester, const EventFormPage());
      await openDetails(tester);
      expect(find.text('No folder'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Vet');
      await settleApp(tester);
      expect(find.text('Pet, folder Dog'), findsOneWidget);
      await tapText(tester, 'By category: Dog');
      await tapText(tester, '📁 Trips');
      expect(find.text('Pet, folder Trips'), findsOneWidget);
      await tapText(tester, 'Save event');
      expect(eventsBox.values.single.folderId, 'Trips');
      await closeApp(tester);
    });

    testWidgets('can take an event out, and make a folder for it',
        (WidgetTester tester) async {
      await add(tester, 'Vet', 9, category: 'Pet');
      await addFolder(tester, 'Dog', categories: <String>['Pet']);
      await show(tester, EventFormPage(existing: eventsBox.get('Vet')));
      await openDetails(tester);
      await tapText(tester, 'By category: Dog');
      await tapText(tester, 'No folder');
      expect(find.text('Pet'), findsWidgets);
      await tapText(tester, 'New folder');
      await tester.enterText(find.byType(TextField).first, 'Bruno');
      await tapText(tester, 'Save folder');
      expect(find.text('Pet, folder Bruno'), findsOneWidget);
      await tapText(tester, '📁 Bruno');
      await tapText(tester, 'No folder');
      await tapText(tester, 'Save');
      expect(folderIdOf('Vet'), EventModel.noFolder);
      await closeApp(tester);
    });

    testWidgets('puts an event into the folder it was opened from',
        (WidgetTester tester) async {
      await addFolder(tester, 'Dog', categories: <String>['Pet']);
      await show(tester, const FolderPage(id: 'Dog'));
      await tapText(tester, 'Event');
      expect(find.text('Pet, folder Dog'), findsOneWidget);
      // Nothing was typed yet.
      await tester.tap(find.byTooltip('Close'));
      await settleApp(tester);
      expect(find.byType(EventFormPage), findsNothing);
      await tapText(tester, 'Event');
      // Another category does not take it out again.
      await tester.enterText(find.byType(TextField).first, "Bruno's birthday");
      await settleApp(tester);
      await tapText(tester, 'Save event');
      final EventModel saved = eventsBox.values.single;
      expect((saved.category, saved.folderId), ('Birthday', 'Dog'));
      expect(find.byType(FolderPage), findsOneWidget);
      expect(find.text("Bruno's birthday"), findsWidgets);
      await closeApp(tester);
    });

    testWidgets('lets a birthday come back, also with only a name',
        (WidgetTester tester) async {
      await addFolder(tester, 'Family', categories: <String>['Birthday']);
      await show(tester, const FolderPage(id: 'Family'));
      await tapText(tester, 'Event');
      await tester.enterText(find.byType(TextField).first, 'Amma');
      await settleApp(tester);
      await tapText(tester, 'Save event');
      expect(eventsBox.values.single.recurrence, EventRecurrence.yearly);
      await closeApp(tester);
    });

    testWidgets('leaves a birthday alone that the user wants once',
        (WidgetTester tester) async {
      await addFolder(tester, 'Family', categories: <String>['Birthday']);
      await show(tester, const FolderPage(id: 'Family'));
      await tapText(tester, 'Event');
      await tapText(tester, 'Once');
      await tester.enterText(find.byType(TextField).first, "Amma's birthday");
      await settleApp(tester);
      await tapText(tester, 'Save event');
      expect(eventsBox.values.single.recurrence, EventRecurrence.once);
      await closeApp(tester);
    });

    testWidgets('treats a folder that is gone as none',
        (WidgetTester tester) async {
      await add(tester, 'Vet', 9, inFolder: 'gone');
      await show(tester, EventFormPage(existing: eventsBox.get('Vet')));
      await openDetails(tester);
      expect(find.text('No folder'), findsOneWidget);
      await tapText(tester, 'Save');
      expect(folderIdOf('Vet'), 'gone');
      await closeApp(tester);
    });
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('the search finds folders first: ${look.name}',
        (WidgetTester tester) async {
      await add(tester, 'Dog food', 3);
      await add(tester, 'Rome', 3);
      await addFolder(tester, 'My dog');
      await addFolder(tester, 'Trips');
      await show(tester, const SearchPage(), look: look);
      expect(find.text('My dog'), findsNothing);
      await tester.enterText(find.byType(TextField), 'dog');
      await settleApp(tester);
      expect(find.text('1 folder and 1 event found'), findsOneWidget);
      expect(tester.getTopLeft(find.text('My dog')).dy,
          lessThan(tester.getTopLeft(find.text('Dog food')).dy));
      await tester.enterText(find.byType(TextField), 'trip');
      await settleApp(tester);
      expect(find.text('1 folder found'), findsOneWidget);
      expect(find.text('Nothing found'), findsNothing);
      await tapText(tester, 'Trips');
      expect(find.byType(FolderPage), findsOneWidget);
      await closeApp(tester);
    });
  }

  for (final AppLook look in AppLook.values) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets(
          'the words on folders can be read: ${look.name} ${brightness.name}',
          (WidgetTester tester) async {
        late BuildContext context;
        await tester.pumpWidget(MaterialApp(
          theme: look.theme(brightness),
          home: Builder(builder: (BuildContext c) {
            context = c;
            return const SizedBox();
          }),
        ));
        for (final int color in <int>[
          0xFF000000, 0xFFFFFFFF, 0xFFFFFF00, 0xFF1E2A78, 0x00FF0000, //
          for (final FolderKind kind in FolderKind.values) kind.color,
        ]) {
          final Color front = folderColor(context, color);
          expect(contrast(Colors.white, front), greaterThanOrEqualTo(4.5));
          expect(contrast(front, LookStyle.of(context).ground),
              greaterThanOrEqualTo(2.9));
        }
      });
    }
  }

  testWidgets('a folder that was deleted is not offered again',
      (WidgetTester tester) async {
    for (final String name in <String>['Mum', 'Dad', 'Priya']) {
      await add(tester, name, 9, category: 'Birthday');
    }
    await show(tester, const LookHome());
    expect(find.text('Put them in a folder?'), findsOneWidget);
    await tester.tap(find.text('Put them in a folder?'));
    await settleApp(tester);
    await tester.tap(find.text('Save folder'));
    await settleApp(tester);
    await tester.tap(find.byTooltip('More'));
    await settleApp(tester);
    await tester.tap(find.text('Delete'));
    await settleApp(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete').last);
    await settleApp(tester);
    expect(foldersBox.isEmpty, isTrue);
    expect(eventsBox.length, 3);
    expect(find.text('Put them in a folder?'), findsNothing);
    await closeApp(tester);
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('the settings stay a tab below another page: ${look.name}',
        (WidgetTester tester) async {
      await show(tester, const LookHome(), look: look);
      await tester.tap(find.text('Settings').last);
      await settleApp(tester);
      final double top = tester.getTopLeft(find.text('Keep your events safe')).dy;
      await tester.tap(find.text('Keep your events safe'));
      await settleApp(tester);
      // Draws the settings again.
      await add(tester, 'Rome', 3);
      await settleApp(tester);
      Navigator.of(tester.element(find.byType(AccountScreen))).pop();
      await settleApp(tester);
      expect(tester.getTopLeft(find.text('Keep your events safe')).dy, top);
      await closeApp(tester);
    });
  }

  testWidgets('30 folders and 500 events build only what is seen',
      (WidgetTester tester) async {
    await tester.runAsync(() => eventsBox.putAll(<String, EventModel>{
          for (int i = 0; i < 500; i++)
            '$i': EventModel.fromMap(<String, dynamic>{
              'id': '$i',
              'title': 'Event $i',
              'date':
                  DateTime(now.year, now.month, now.day + i).toIso8601String(),
              'category': 'Pet',
            }),
        }));
    for (int i = 0; i < 30; i++) {
      await addFolder(tester, 'A long name for the folder number $i',
          id: 'f$i', categories: <String>[if (i == 0) 'Pet']);
    }
    for (final AppLook look in AppLook.values) {
      await show(tester, const LookHome(),
          look: look, size: const Size(400, 800));
      expect(find.byType(FolderRow), findsOneWidget);
      await tester.ensureVisible(find.bySemanticsLabel(
          RegExp(r'^Folder A long name for the folder number 29,')));
      await settleApp(tester);
      await closeApp(tester);
      await show(tester, const FolderPage(id: 'f0'),
          look: look, size: const Size(400, 800));
      expect(find.textContaining('500 events'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Event \d+')).evaluate().length,
          lessThan(40));
      expect(tester.takeException(), isNull);
      await closeApp(tester);
    }
  });
}
