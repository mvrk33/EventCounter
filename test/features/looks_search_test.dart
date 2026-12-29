import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart' show habit;
import 'classic_app.dart';

void main() {
  useClassicApp();

  final DateTime now = DateTime.now();

  /// Changed later than those added before.
  Future<void> add(WidgetTester tester, String title, int days,
          {String category = 'Other'}) =>
      tester.runAsync(() => eventsBox.put(
            title,
            EventModel.fromMap(<String, dynamic>{
              'id': title,
              'title': title,
              'date': DateTime(now.year, now.month, now.day + days)
                  .toIso8601String(),
              'mode': days < 0 ? 'countup' : 'countdown',
              'category': category,
              'updatedAt': now
                  .add(Duration(minutes: eventsBox.length))
                  .toIso8601String(),
            }),
          ));

  Future<void> show(WidgetTester tester,
      {AppLook look = AppLook.classic}) async {
    await tester.runAsync(() =>
        Hive.box<dynamic>(HiveBoxes.settings).put(lookSettingKey, look.name));
    await showApp(
      tester,
      MaterialApp(
        theme: look.theme(Brightness.light),
        home: const SearchPage(),
      ),
    );
  }

  List<String> titles(WidgetTester tester) => <String>[
        for (final QuietName name
            in tester.widgetList<QuietName>(find.byType(QuietName)))
          name.name,
      ];

  List<String> chips(WidgetTester tester) => <String>[
        for (final LookChoice chip
            in tester.widgetList<LookChoice>(find.byType(LookChoice)))
          chip.label,
      ];

  Finder option(String label) =>
      find.widgetWithText(CheckedPopupMenuItem<EventSort>, label);

  testWidgets('shows the events of one category and says how many',
      (WidgetTester tester) async {
    await add(tester, 'Rome', 3, category: 'Travel');
    await add(tester, 'Exam', 5, category: 'My own');
    await add(tester, 'Oslo', 40, category: 'Travel');
    await add(tester, 'Paint', 50);
    await show(tester);
    expect(chips(tester), <String>['All', 'Travel', 'Other', 'My own']);
    expect(titles(tester), hasLength(4));
    expect(find.textContaining('found'), findsNothing);

    await tester.tap(find.widgetWithText(LookChoice, 'Travel'));
    await settleApp(tester);
    expect(titles(tester), <String>['Rome', 'Oslo']);
    expect(find.text('2 events found'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'OSL');
    await settleApp(tester);
    expect(find.text('1 event found'), findsOneWidget);

    // Without its last events the category is gone, and so is the filter.
    await tester.tap(find.byTooltip('Clear'));
    await tester.runAsync(() => eventsBox.deleteAll(<String>['Rome', 'Oslo']));
    await settleApp(tester);
    expect(chips(tester), <String>['All', 'Other', 'My own']);
    expect(titles(tester), <String>['Exam', 'Paint']);
    expect(find.textContaining('found'), findsNothing);
  });

  testWidgets('needs two categories for a choice, and names all but Other',
      (WidgetTester tester) async {
    await add(tester, 'Rome', 3, category: 'Travel');
    await show(tester);
    expect(find.byType(LookChoice), findsNothing);
    // What it is about below the name, and the number beside it.
    expect(find.textContaining(RegExp(r'\w · Travel$')), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await add(tester, 'Paint', 50);
    await settleApp(tester);
    expect(find.byType(LookChoice), findsNWidgets(3));
    expect(find.text('50'), findsOneWidget);
    expect(find.textContaining('Other'), findsOneWidget);
  });

  testWidgets('lists a repeating event that counts up once, with both counts',
      (WidgetTester tester) async {
    await add(tester, 'Gym', -73);
    await tester.runAsync(() => eventsBox.put('Gym',
        eventsBox.get('Gym')!.copyWith(recurrence: EventRecurrence.weekly)));
    await add(tester, 'Rome', 3);
    await add(tester, 'Oslo', 5);
    await show(tester);
    expect(titles(tester), <String>['Rome', 'Gym', 'Oslo']);
    expect(find.textContaining('· 73 days since'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);

    // By the day it comes again, not by the one it began.
    await tester.tap(find.byTooltip('Sort'));
    await settleApp(tester);
    await tester.tap(option('Farthest'));
    await settleApp(tester);
    expect(titles(tester), <String>['Oslo', 'Gym', 'Rome']);
  });

  testWidgets('all filters can be cleared at once if nothing is found',
      (WidgetTester tester) async {
    await show(tester);
    expect(find.text('No events yet'), findsOneWidget);
    // There is nothing to clear yet.
    expect(find.text('Clear'), findsNothing);
    await add(tester, 'Rome', 3, category: 'Travel');
    await add(tester, 'Exam', 5);
    await settleApp(tester);
    await tester.tap(find.widgetWithText(LookChoice, 'Travel'));
    await tester.tap(find.byTooltip('Sort'));
    await settleApp(tester);
    await tester.tap(option('Farthest'));
    await settleApp(tester);
    await tester.enterText(find.byType(TextField), 'exam');
    await settleApp(tester);
    expect(titles(tester), isEmpty);

    await tester.tap(find.text('Clear'));
    await settleApp(tester);
    expect(titles(tester), <String>['Rome', 'Exam']);
    expect(find.textContaining('found'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
  });

  testWidgets('finds habits by their name, and opens them',
      (WidgetTester tester) async {
    await add(tester, 'Walking boots', 3);
    await tester.runAsync(() async {
      await habitsBox.put('w', habit('w').copyWith(title: 'Morning walk'));
      await habitsBox.put('r', habit('r').copyWith(title: 'Read'));
    });
    await show(tester);
    // All habits have a tab of their own.
    expect(titles(tester), <String>['Walking boots']);
    await tester.enterText(find.byType(TextField), 'WALK');
    await settleApp(tester);
    expect(find.text('1 habit and 1 event found'), findsOneWidget);
    expect(titles(tester), <String>['Morning walk', 'Walking boots']);
    await tester.enterText(find.byType(TextField), 'read');
    await settleApp(tester);
    expect(find.text('1 habit found'), findsOneWidget);
    expect(find.text('Start today'), findsOneWidget);
    await tester.tap(find.text('Read'));
    await settleApp(tester);
    expect(find.byType(HabitPage), findsOneWidget);
  });

  testWidgets('can be sorted', (WidgetTester tester) async {
    await add(tester, 'bath', 9);
    await add(tester, 'Past', -3);
    await add(tester, 'Attic', 60);
    await add(tester, 'Long ago', -900);
    await add(tester, 'Cinema', 2);
    await show(tester);
    Future<List<String>> by(String label) async {
      await tester.tap(find.byTooltip('Sort'));
      await settleApp(tester);
      await tester.tap(option(label));
      await settleApp(tester);
      return titles(tester);
    }

    const List<String> nearest = <String>[
      'Cinema', 'bath', 'Attic', 'Past', 'Long ago', //
    ];
    expect(titles(tester), nearest);
    expect(await by('Farthest'),
        <String>['Attic', 'bath', 'Cinema', 'Past', 'Long ago']);
    expect(await by('Recently updated'),
        <String>['Cinema', 'Long ago', 'Attic', 'Past', 'bath']);
    expect(await by('Name A–Z'),
        <String>['Attic', 'bath', 'Cinema', 'Long ago', 'Past']);
    expect(await by('Nearest'), nearest);
  });

  testWidgets('lists the nearest first, whatever is pinned',
      (WidgetTester tester) async {
    await add(tester, 'Cinema', 2);
    await add(tester, 'Attic', 5);
    await add(tester, 'Rome', 90);
    await add(tester, 'Oslo', 200);
    await add(tester, 'Past', -3);
    await add(tester, 'Long ago', -900);
    await tester.runAsync(() async {
      for (final String id in <String>['Oslo', 'Long ago']) {
        await eventsBox.put(id, eventsBox.get(id)!.copyWith(isPinned: true));
      }
    });
    await show(tester);
    expect(titles(tester),
        <String>['Cinema', 'Attic', 'Rome', 'Oslo', 'Past', 'Long ago']);
  });

  testWidgets('clears the text and starts at the top again',
      (WidgetTester tester) async {
    for (int i = 0; i < 40; i++) {
      await add(tester, 'Event $i', i + 1);
    }
    await show(tester);
    expect(find.byTooltip('Clear'), findsNothing);
    await tester.enterText(find.byType(TextField), 'event');
    await settleApp(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await settleApp(tester);
    expect(find.text('Event 0'), findsNothing);
    await tester.tap(find.byTooltip('Clear'));
    await settleApp(tester);
    expect(find.text('Event 0'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
    expect(find.byTooltip('Clear'), findsNothing);
  });

  for (final AppLook look in AppLook.values) {
    for (final (Size size, double scale, double keyboard)
        in const <(Size, double, double)>[
      (Size(320, 600), 1, 0),
      (Size(320, 600), 2, 260),
      (Size(640, 320), 1, 180),
      (Size(640, 320), 2, 0),
    ]) {
      testWidgets(
          'everything fits: ${look.name}, $size, text $scale, '
          'keyboard $keyboard', (WidgetTester tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1
          ..viewInsets = FakeViewPadding(bottom: keyboard);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await add(tester, 'A summer trip to Copenhagen with the family', 400,
            category: 'Anniversary');
        await add(tester, 'Moved to Hyderabad', -1890,
            category: 'Something of my own with a long name');
        await show(tester, look: look);
        void check() {
          expect(tester.takeException(), isNull);
          // Text in too small a space is cut off without an error.
          for (final RenderParagraph text in tester
              .renderObjectList<RenderParagraph>(find.byType(RichText))) {
            expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
                lessThanOrEqualTo(text.size.height + 1),
                reason: text.text.toPlainText());
          }
        }

        check();
        await tester.enterText(find.byType(TextField), 'o');
        await settleApp(tester);
        expect(
            find.text('2 events found', skipOffstage: false), findsOneWidget);
        check();
        await tester.tap(find.byTooltip('Sort'));
        await settleApp(tester);
        check();
        await tester.tap(option('Farthest'));
        await settleApp(tester);
        await tester.enterText(find.byType(TextField), 'nothing like this');
        await settleApp(tester);
        expect(
            find.text('Nothing found', skipOffstage: false), findsOneWidget);
        check();
      });
    }
  }
}
