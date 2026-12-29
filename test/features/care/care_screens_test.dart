import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_reminders_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/providers/folder_summaries_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_form_page.dart';
import 'package:event_counter/features/looks/pages/care_list_page.dart';
import 'package:event_counter/features/looks/pages/care_page.dart';
import 'package:event_counter/features/looks/pages/care_parts.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show careTask, folder;
import '../classic_app.dart';

void main() {
  useClassicApp();

  final DateTime now = DateTime.now();
  DateTime day(int by) => DateTime(now.year, now.month, now.day + by);

  /// Something to do every [weeks] weeks from the last time, first due in [days]
  /// days.
  CareTask made(String title, int days, {String inFolder = '', int weeks = 3}) =>
      careTask(title,
              title: title,
              folderId: inFolder,
              every: weeks,
              unit: CareUnit.weeks,
              from: CareFrom.done)
          .copyWith(start: day(days));

  Future<void> add(WidgetTester tester, CareTask task) =>
      tester.runAsync(() => careBox.put(task.id, task));

  Future<void> addEvent(WidgetTester tester, String title, int days,
          {String? inFolder}) =>
      tester.runAsync(() => eventsBox.put(
            title,
            EventModel.fromMap(<String, dynamic>{
              'id': title,
              'title': title,
              'date': day(days).toIso8601String(),
              'category': 'Other',
              if (inFolder != null) 'folderId': inFolder,
            }),
          ));

  Future<void> addFolder(WidgetTester tester, String name,
          {List<String> categories = const <String>[]}) =>
      tester.runAsync(() => foldersBox.put(
          name, folder(name, name: name, categories: categories)));

  Future<void> show(WidgetTester tester, Widget page,
      {AppLook look = AppLook.classic,
      Size size = const Size(400, 2800)}) async {
    await tester.runAsync(() =>
        Hive.box<dynamic>(HiveBoxes.settings).put(lookSettingKey, look.name));
    await showScreen(tester, page, size: size);
  }

  /// The "Done" of the reminder with this name.
  Finder done(String name) => find.bySemanticsLabel('Done: $name');

  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(CareRow));

  CareTask saved(String id) => careBox.get(id)!;

  ProviderContainer containerOf(WidgetTester tester, Type page) =>
      ProviderScope.containerOf(tester.element(find.byType(page)));

  test('a folder says how much is due before anything else', () {
    FolderSummary of(int events, int care, int due, int? days) => FolderSummary(
        folder('f'),
        count: events,
        careCount: care,
        due: due,
        daysToNext: days);
    expect(<String>[
      for (final FolderSummary f in <FolderSummary>[
        of(0, 1, 0, null), of(0, 3, 0, 5), of(1, 3, 2, 0), of(4, 1, 0, null), //
      ])
        '${f.status} | ${f.details}',
    ], <String>[
      '1 reminder | 1 reminder',
      'in 5 days | 3 reminders, next in 5 days',
      '2 due | 2 due, 3 reminders, 1 event',
      '4 events | 1 reminder, 4 events',
    ]);
  });

  for (final AppLook look in AppLook.values) {
    group(look.name, () {
      testWidgets('the folder shows reminders first, and what is open on top',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await addFolder(tester, 'Dog');
        await addEvent(tester, 'Vet', 9, inFolder: 'Dog');
        await add(tester, made('Fleas', 12, inFolder: 'Dog'));
        await add(tester, made('Nails', -3, inFolder: 'Dog'));
        await add(tester, made('Coat', 0, inFolder: 'Dog', weeks: 1)
            .copyWith(paused: true));
        await add(tester, made('Plants', 0));
        await show(tester, const FolderPage(id: 'Dog'), look: look);
        expect(find.text('1 due, 3 reminders, 1 event'), findsOneWidget);
        expect(find.bySemanticsLabel('Reminders, 3 reminders'), findsOneWidget);
        expect(find.text('Plants'), findsNothing);
        final List<double> tops = <double>[
          for (final String name in <String>['Nails', 'Fleas', 'Coat'])
            tester.getTopLeft(find.text(name)).dy,
          tester.getTopLeft(find.bySemanticsLabel('Coming up, 1 event')).dy,
        ];
        expect(tops, orderedEquals(tops.toList()..sort()));
        for (final String text in <String>[
          '3 days late · every 3 weeks',
          'in 12 days · every 3 weeks',
          'Paused · every week',
        ]) {
          expect(find.text(text, findRichText: true), findsOneWidget);
        }
        // What is paused cannot be ticked, and nor can the one for another day,
        // which would soon happen by mistake.
        expect(done('Coat'), findsNothing);
        expect(done('Fleas'), findsNothing);
        expect(
            tester
                .getSize(find
                    .descendant(
                        of: row('Nails'), matching: find.byType(FilledButton))
                    .first)
                .height,
            greaterThanOrEqualTo(48));

        await tester.tap(done('Nails'));
        await settleApp(tester);
        expect(saved('Nails').handled, hasLength(1));
        expect(find.text('Done: Nails. Next: in 21 days.'), findsOneWidget);
        expect(find.text('3 reminders, 1 event, next in 9 days'),
            findsOneWidget);
        // It stays in the folder, and moves down to its next time.
        expect(tester.getTopLeft(find.text('Nails')).dy,
            greaterThan(tester.getTopLeft(find.text('Fleas')).dy));
        await tester.tap(find.text('Undo'));
        await settleApp(tester);
        expect(saved('Nails').handled, isEmpty);
        expect(find.text('1 due, 3 reminders, 1 event'), findsOneWidget);

        await tester.tap(find.text('Nails'));
        await settleApp(tester);
        expect(find.byType(CarePage), findsOneWidget);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('the main screen shows three that are due, and the others',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await addEvent(tester, 'Rome', 3);
        await addFolder(tester, 'Dog');
        await add(tester, made('Fleas', 2, inFolder: 'Dog'));
        await show(tester, const LookHome(), look: look);
        // Nothing is due yet.
        expect(find.byType(DueToday), findsNothing);
        expect(find.bySemanticsLabel('Folder Dog, in 2 days'), findsOneWidget);

        for (int i = 0; i < 5; i++) {
          await add(tester,
              made('Task $i', -i, inFolder: i == 4 ? 'Dog' : ''));
        }
        await settleApp(tester);
        expect(
            find.bySemanticsLabel('Due today, 5 reminders'), findsOneWidget);
        expect(find.byType(CareRow), findsNWidgets(3));
        expect(find.text('4 days late · Dog', findRichText: true),
            findsOneWidget);
        expect(find.text('3 days late', findRichText: true), findsOneWidget);
        expect(find.bySemanticsLabel('Folder Dog, 1 due'), findsOneWidget);
        // The large event is seen first.
        expect(tester.getTopLeft(find.byType(DueToday)).dy,
            greaterThan(tester.getBottomLeft(find.byType(StarReel)).dy - 1));

        await tapText(tester, 'and 2 more');
        expect(find.byType(CareListPage), findsOneWidget);
        expect(find.byType(CareRow), findsNWidgets(6));
        expect(find.bySemanticsLabel('Due, 5 reminders'), findsOneWidget);
        expect(find.bySemanticsLabel('Coming up, 1 reminder'), findsOneWidget);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('what is due is shown without any event',
          (WidgetTester tester) async {
        await add(tester, made('Nails', 0));
        await show(tester, const LookHome(), look: look);
        expect(find.byType(DueToday), findsOneWidget);
        expect(find.text('Add an event'), findsOneWidget);
        // To find reminders, too.
        expect(find.byTooltip('Search'), findsOneWidget);
        await tester.tap(find.text('Nails'));
        await settleApp(tester);
        expect(find.byType(CarePage), findsOneWidget);
        await closeApp(tester);
      });

      testWidgets('the search finds reminders', (WidgetTester tester) async {
        await addEvent(tester, 'Nail studio', 3);
        await addFolder(tester, 'Nail care');
        await add(tester, made('Cut nails', 0));
        await add(tester, made('Fleas', 0).copyWith(notes: 'after the nails'));
        await add(tester, made('Plants', 0));
        await show(tester, const SearchPage(), look: look);
        expect(find.byType(CareRow), findsNothing);
        await tester.enterText(find.byType(TextField), 'nail');
        await settleApp(tester);
        expect(find.text('1 folder, 2 reminders and 1 event found'),
            findsOneWidget);
        await tester.enterText(find.byType(TextField), 'plan');
        await settleApp(tester);
        expect(find.text('1 reminder found'), findsOneWidget);
        await tapText(tester, 'Plants');
        expect(find.byType(CarePage), findsOneWidget);
        await closeApp(tester);
      });
    });
  }

  for (final AppLook look in AppLook.values) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets(
          'the words of a reminder can be read: ${look.name} '
          '${brightness.name}', (WidgetTester tester) async {
        for (final LookColours colours in <LookColours>[
          const LookColours(),
          const LookColours(accent: Tint(60, 90), trueBlack: true),
          const LookColours(accent: Tint(295, 75), background: Tint(85, 75)),
        ]) {
          late BuildContext context;
          await tester.pumpWidget(MaterialApp(
            theme: look.theme(brightness, colours),
            themeAnimationStyle: AnimationStyle.noAnimation,
            home: Builder(builder: (BuildContext c) {
              context = c;
              return Material(
                child: Row(children: <Widget>[
                  for (final bool isOpen in <bool>[true, false])
                    CareDoneButton(
                        name: '', isOpen: isOpen, onPressed: () {}),
                ]),
              );
            }),
          ));
          await tester.pump();
          final LookStyle style = LookStyle.of(context);
          expect(contrast(lateColour(context), style.ground),
              greaterThanOrEqualTo(4.5));
          expect(contrast(style.dim, style.ground), greaterThanOrEqualTo(4.5));
          for (final Element button in find
              .descendant(
                  of: find.byType(CareDoneButton),
                  matching: find.byType(RichText))
              .evaluate()) {
            final Color text = (button.widget as RichText).text.style!.color!;
            final Color? behind = tester
                .widget<Material>(find
                    .ancestor(
                        of: find.byWidget(button.widget),
                        matching: find.byType(Material))
                    .first)
                .color;
            expect(
                contrast(text,
                    behind == null || behind.a == 0 ? style.ground : behind),
                greaterThanOrEqualTo(4.5));
          }
        }
        await tester.runAsync(() async {});
      });
    }
  }

  testWidgets('a second tap at once does not tick the next time',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await add(tester,
        careTask('Pills', title: 'Pills').copyWith(times: <int>[0, 1439]));
    await show(tester, const CareListPage());
    await tester.tap(done('Pills'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(done('Pills'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(done('Pills'));
    await settleApp(tester);
    expect(saved('Pills').entries, hasLength(1));
    // Later it can be ticked, also before its time.
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(done('Pills'));
    await settleApp(tester);
    expect(saved('Pills').entries, hasLength(2));
    expect(saved('Pills').handled, hasLength(2));
    await closeApp(tester);
    semantics.dispose();
  });

  group('the page of a reminder', () {
    testWidgets('says when it is due, and can tick, skip and take back',
        (WidgetTester tester) async {
      await addFolder(tester, 'Dog');
      await add(tester, made('Nails', -3, inFolder: 'Dog'));
      await show(tester, const CarePage(id: 'Nails'));
      expect(find.text('3'), findsOneWidget);
      expect(find.text('days late'), findsOneWidget);
      expect(find.textContaining('Every 3 weeks, counted from the last time'),
          findsOneWidget);
      expect(find.text('Not done yet'), findsOneWidget);
      await tapText(tester, 'Skip');
      expect(find.text('21'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
      expect(saved('Nails').handled.values.single.action, CareAction.skipped);
      await tester.tap(find.byIcon(Icons.undo_rounded));
      await settleApp(tester);
      expect(find.text('days late'), findsOneWidget);
      expect(find.text('Taken back: Nails, skipped.'), findsOneWidget);
      // Taken back by mistake.
      await tapText(tester, 'Undo');
      expect(saved('Nails').handled.values.single.action, CareAction.skipped);
      await tester.tap(find.byIcon(Icons.undo_rounded));
      await settleApp(tester);
      await tapText(tester, 'Done');
      expect(find.textContaining('Today, '), findsOneWidget);
      expect(saved('Nails').handled.values.single.action, CareAction.done);
      await closeApp(tester);
    });

    testWidgets('can pause and resume', (WidgetTester tester) async {
      await add(tester, made('Nails', -3));
      await show(tester, const CarePage(id: 'Nails'));
      await tapText(tester, 'Pause');
      expect(saved('Nails').paused, isTrue);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Done'), findsNothing);
      await tapText(tester, 'Resume');
      expect(saved('Nails').paused, isFalse);
      expect(find.text('Done'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('warns of what was ticked twice, with both times',
        (WidgetTester tester) async {
      final String slot = '${now.year}${'${now.month}'.padLeft(2, '0')}'
          '${'${now.day}'.padLeft(2, '0')}';
      CareTask pills = careTask('Pills', title: 'Pills');
      for (final int minute in <int>[2, 20]) {
        pills = pills.withEntry(CareAction.done, slot,
            now: DateTime(now.year, now.month, now.day, 0, minute));
      }
      await add(tester, pills);
      await show(tester, const CarePage(id: 'Pills'));
      // Next to the next time, and in the history.
      expect(find.text('Ticked twice: 12:02 AM and 12:20 AM'),
          findsNWidgets(2));
      await tester.tap(find.byIcon(Icons.undo_rounded));
      await settleApp(tester);
      expect(find.textContaining('Ticked twice'), findsNothing);
      await tapText(tester, 'Undo');
      expect(find.textContaining('Ticked twice'), findsNWidgets(2));
      await closeApp(tester);
    });

    testWidgets('shows a long history bit by bit', (WidgetTester tester) async {
      CareTask pills = careTask('Pills', title: 'Pills');
      for (int i = 30; i > 0; i--) {
        final DateTime at = day(-i);
        pills = pills.withEntry(
            CareAction.done,
            '${at.year}${'${at.month}'.padLeft(2, '0')}'
            '${'${at.day}'.padLeft(2, '0')}',
            now: at);
      }
      await add(tester, pills);
      await show(tester, const CarePage(id: 'Pills'));
      expect(find.byIcon(Icons.undo_rounded), findsNWidgets(5));
      await tapText(tester, 'Show more');
      expect(find.byIcon(Icons.undo_rounded), findsNWidgets(25));
      await closeApp(tester);
    });

    testWidgets('deletes it after a question', (WidgetTester tester) async {
      await add(tester, made('Nails', 0));
      await show(tester, const CareListPage());
      await tapText(tester, 'Nails');
      await tester.tap(find.byTooltip('More'));
      await settleApp(tester);
      await tapText(tester, 'Delete');
      expect(find.text('Delete reminder?'), findsOneWidget);
      await tapText(tester, 'Delete');
      expect(careBox, isEmpty);
      expect(find.text('Nothing here yet'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('says that it is gone', (WidgetTester tester) async {
      await show(tester, const CarePage(id: 'x'));
      expect(find.text('This reminder is no longer here.'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('of a newer version can be ticked, but not edited',
        (WidgetTester tester) async {
      await add(
          tester,
          CareTask.fromMap(<String, dynamic>{
            ...made('Nails', 0).toJson(),
            'needs': CareTask.format + 1,
          }));
      await show(tester, const CarePage(id: 'Nails'));
      expect(find.textContaining('Update the app to edit it.'), findsOneWidget);
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.text('Pause'), findsNothing);
      await tapText(tester, 'Done');
      expect(saved('Nails').handled, hasLength(1));
      await closeApp(tester);
    });

    testWidgets('with a rhythm that is not known can only be looked at',
        (WidgetTester tester) async {
      await add(
          tester,
          CareTask.fromMap(<String, dynamic>{
            ...made('Nails', 0).toJson(),
            'unit': 'moons',
          }));
      await show(tester, const CareListPage());
      expect(find.text('Update the app to use this', findRichText: true),
          findsOneWidget);
      expect(find.text('Done'), findsNothing);
      await tapText(tester, 'Nails');
      expect(find.textContaining('Update the app to use it.'), findsOneWidget);
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.text('Done'), findsNothing);
      expect(find.text('Resume'), findsNothing);
      await closeApp(tester);
    });
  });

  group('the form', () {
    testWidgets('fills in what is suggested for the folder',
        (WidgetTester tester) async {
      await addFolder(tester, 'Dog', categories: <String>['Pet']);
      await show(tester, const FolderPage(id: 'Dog'));
      await tapText(tester, 'Reminder');
      expect(find.byType(CareFormPage), findsOneWidget);
      expect(find.textContaining('Do not rely on this alone'), findsNothing);
      await tapText(tester, '✂️ Cut nails');
      expect(find.text('First time: today'), findsOneWidget);
      expect(find.text('Starts today, next time 3 weeks after it was done'),
          findsOneWidget);
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect(
          (task.title, task.emoji, task.folderId, task.every, task.unit),
          ('Cut nails', '✂️', 'Dog', 3, CareUnit.weeks));
      expect((task.from, '${task.times}', task.again),
          (CareFrom.done, '[]', CareAgain.daily));
      expect(find.byType(FolderPage), findsOneWidget);
      expect(find.text('Cut nails: today'), findsOneWidget);
      expect(find.text('Today · every 3 weeks', findRichText: true),
          findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('gives a medicine a time, and does not promise too much',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tapText(tester, '💊 Medicine');
      expect(find.text('8:00 AM'), findsOneWidget);
      expect(find.text(healthCaution), findsOneWidget);
      expect(find.text('At the time, and again after 30 minutes'),
          findsOneWidget);
      // A second time of day.
      await tapText(tester, 'Another time');
      await tapText(tester, 'OK');
      expect(find.text('8:00 PM'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove 8:00 AM'));
      await settleApp(tester);
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect((task.from, '${task.times}', task.again),
          (CareFrom.plan, '[1200]', CareAgain.halfHour));
      await closeApp(tester);
    });

    testWidgets('does not replace what the user chose',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tapText(tester, 'Every month');
      await tapText(tester, '✂️ Cut nails');
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect((task.title, task.every, task.unit),
          ('Cut nails', 1, CareUnit.months));
      await closeApp(tester);
    });

    testWidgets('takes any number of hours, days, weeks and so on',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tester.enterText(find.byType(TextField).first, 'Drops');
      await tapText(tester, 'Every …');
      expect(find.widgetWithText(TextField, '2'), findsOneWidget);
      await tester.tap(find.byTooltip('More').first);
      await settleApp(tester);
      expect(find.widgetWithText(TextField, '3'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '');
      await settleApp(tester);
      expect(find.text('Choose a number of 1 or more.'), findsOneWidget);
      await tapText(tester, 'Save reminder');
      expect(careBox, isEmpty);
      await tester.enterText(find.byType(TextField).at(1), '8');
      await tapText(tester, 'hours');
      // Hours count from the last time, so there is no time of day.
      expect(find.text('At what time'), findsNothing);
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect((task.every, task.unit, task.from),
          (8, CareUnit.hours, CareFrom.done));
      expect(careStatus(task, DateTime.now()).isOpen, isTrue);
      await closeApp(tester);
    });

    testWidgets('explains what the next time is counted from',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tester.enterText(find.byType(TextField).first, 'Plants');
      await tapText(tester, 'Every week');
      await tapText(tester, 'Start and end');
      expect(find.text('If you do it late, the next time is later too.'),
          findsOneWidget);
      await tapText(tester, '1 week after it was done');
      // Just done, so the first time is a week from now.
      await tapText(tester, 'In 1 week');
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect(task.from, CareFrom.done);
      expect(careStatus(task, now).slot!.at, day(7));
      await closeApp(tester);
    });

    testWidgets('keeps the times that were chosen when a name is suggested',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tapText(tester, 'Every day');
      await tapText(tester, 'Choose a time');
      await tapText(tester, 'OK');
      await tapText(tester, 'Another time');
      await tapText(tester, 'OK');
      await tapText(tester, '✂️ Cut nails');
      expect(find.text('8:00 PM'), findsOneWidget);
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect((task.title, task.unit, task.from, '${task.times}'),
          ('Cut nails', CareUnit.days, CareFrom.plan, '[480, 1200]'));
      await closeApp(tester);
    });

    testWidgets('forgets nothing when another rhythm is only tried',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tester.enterText(find.byType(TextField).first, 'Drops');
      await tapText(tester, 'Every day');
      await tapText(tester, 'Choose a time');
      await tapText(tester, 'OK');
      await tapText(tester, 'Another time');
      await tapText(tester, 'OK');
      await tapText(tester, 'Start and end');
      await tapText(tester, 'Today');
      await tapText(tester, 'Every …');
      await tapText(tester, '2 days after it was done');
      // Counted from the last time, there is only one time.
      expect(find.text('8:00 PM'), findsNothing);
      await tapText(tester, 'hours');
      // Not since midnight.
      expect(find.textContaining('late since'), findsNothing);
      await tapText(tester, 'Every day');
      expect(find.text('8:00 PM'), findsOneWidget);
      expect(find.text('Another time'), findsOneWidget);
      await tapText(tester, 'Save reminder');
      final CareTask task = careBox.values.single;
      expect((task.from, '${task.times}'), (CareFrom.plan, '[480, 1200]'));
      await closeApp(tester);
    });

    testWidgets('trying hours does not change what the days count from',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tester.enterText(find.byType(TextField).first, 'Drops');
      await tapText(tester, 'Every …');
      await tapText(tester, 'hours');
      await tapText(tester, 'Every week');
      await tapText(tester, 'Save reminder');
      expect(careBox.values.single.from, CareFrom.plan);
      await closeApp(tester);
    });

    for (final CareAgain again in CareAgain.values) {
      testWidgets('keeps "${again.name}" when the times change',
          (WidgetTester tester) async {
        final CareTask pill = careTask('Pill')
            .copyWith(times: <int>[480], again: again, start: day(-5));
        await add(tester, pill);
        await show(tester, CareFormPage(existing: pill));
        await tapText(tester, 'Another time');
        await tapText(tester, 'OK');
        await tapText(tester, 'Save');
        expect(('${saved('Pill').times}', saved('Pill').again),
            ('[480, 1200]', again));
        await closeApp(tester);
      });
    }

    testWidgets('a next time can be chosen after it was ticked',
        (WidgetTester tester) async {
      final CareTask nails = made('Nails', 1)
          .withEntry(CareAction.done, careStatus(made('Nails', 1), now).slot!.name,
              now: now);
      await add(tester, nails);
      expect(careStatus(nails, now).slot!.at, day(21));
      await show(tester, CareFormPage(existing: nails));
      await tapText(tester, 'Start and end');
      await tapText(tester, 'Today');
      expect(find.text('Next time: today'), findsOneWidget);
      await tapText(tester, 'Save');
      expect(careStatus(saved('Nails'), now).slot!.at, day(0));
      await closeApp(tester);
    });

    testWidgets('says that a paused one stays paused',
        (WidgetTester tester) async {
      final CareTask nails = made('Nails', -3).copyWith(paused: true);
      await add(tester, nails);
      await show(tester, CareFormPage(existing: nails));
      expect(find.text('Paused. Nothing is due until you resume it.'),
          findsOneWidget);
      expect(find.textContaining('Next time'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('stays open if the reminder was deleted meanwhile',
        (WidgetTester tester) async {
      final CareTask nails = made('Nails', -3);
      await add(tester, nails);
      await show(tester, CareFormPage(existing: nails));
      await tester.enterText(find.byType(TextField).first, 'Cut nails');
      await tester.runAsync(() => careBox.delete('Nails'));
      await tapText(tester, 'Save');
      expect(find.text('Not saved: this reminder was deleted meanwhile.'),
          findsOneWidget);
      expect(find.widgetWithText(TextField, 'Cut nails'), findsOneWidget);
      expect(careBox, isEmpty);
      // It can be tried again and closed.
      await tester.tap(find.byTooltip('Close'));
      await settleApp(tester);
      expect(find.text('Discard your changes?'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('ends a course after seven days', (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tapText(tester, '💊 Medicine');
      await tapText(tester, 'Start and end');
      await tapText(tester, 'After 7 days');
      await tapText(tester, 'Save reminder');
      expect(careBox.values.single.until, day(6));
      await closeApp(tester);
    });

    testWidgets('says when it ends, also after another rhythm was chosen',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tapText(tester, 'Start and end');
      await tapText(tester, 'After 7 days');
      await tapText(tester, 'Every week');
      final Finder end = find.widgetWithText(LookChoice, shortDate(day(6)));
      expect(tester.widget<LookChoice>(end).selected, isTrue);
      await closeApp(tester);
    });

    testWidgets('something every few hours can be due now',
        (WidgetTester tester) async {
      final CareTask drops = careTask('Drops',
              title: 'Drops',
              every: 8,
              unit: CareUnit.hours,
              from: CareFrom.done)
          .copyWith(start: now.add(const Duration(hours: 5)));
      await add(tester, drops);
      await show(tester, CareFormPage(existing: drops));
      await tapText(tester, 'Start and end');
      final Finder choice = find.widgetWithText(LookChoice, 'Now');
      expect(tester.widget<LookChoice>(choice).selected, isFalse);
      await tapText(tester, 'Now');
      expect(tester.widget<LookChoice>(choice).selected, isTrue);
      await tapText(tester, 'Save');
      expect(careStatus(saved('Drops'), DateTime.now()).isOpen, isTrue);
      await closeApp(tester);
    });

    testWidgets('asks for a name, and before what was typed is lost',
        (WidgetTester tester) async {
      await show(tester, const CareFormPage());
      await tapText(tester, 'Save reminder');
      expect(find.textContaining('Give it a name first'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Plants');
      await tester.tap(find.byTooltip('Close'));
      await settleApp(tester);
      expect(find.text('Discard this reminder?'), findsOneWidget);
      await tapText(tester, 'Keep editing');
      expect(find.widgetWithText(TextField, 'Plants'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('changes only what was touched', (WidgetTester tester) async {
      await addFolder(tester, 'Dog');
      await add(tester, made('Nails', -3, inFolder: 'Dog'));
      await show(tester, const CareListPage());
      await tapText(tester, 'Nails');
      await tester.tap(find.byTooltip('Edit'));
      await settleApp(tester);
      expect(find.text('Edit reminder'), findsOneWidget);
      // Nothing was changed yet.
      await tester.tap(find.byTooltip('Close'));
      await settleApp(tester);
      expect(find.byType(CareFormPage), findsNothing);
      await tester.tap(find.byTooltip('Edit'));
      await settleApp(tester);
      // A sync brings notes meanwhile.
      await add(tester, saved('Nails').copyWith(notes: 'Not too short'));
      await tester.enterText(find.byType(TextField).first, 'Cut nails');
      await tapText(tester, 'Save');
      final CareTask task = saved('Nails');
      expect((task.title, task.notes, task.every, task.folderId),
          ('Cut nails', 'Not too short', 3, 'Dog'));
      // Another name does not change when it is due.
      expect(careStatus(task, now).slot!.at, day(-3));
      expect(find.text('days late'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('moves the next time, and the folder',
        (WidgetTester tester) async {
      await addFolder(tester, 'Dog');
      await add(tester, made('Nails', -3));
      await show(tester, CareFormPage(existing: saved('Nails')));
      await tapText(tester, 'Start and end');
      expect(find.text('Next time'), findsOneWidget);
      await tapText(tester, 'Today');
      await tapText(tester, 'Folder, look and notes');
      await tapText(tester, 'No folder');
      await tapText(tester, '📁 Dog');
      await tapText(tester, 'Save');
      expect(careStatus(saved('Nails'), now).slot!.at, day(0));
      expect(saved('Nails').folderId, 'Dog');
      await closeApp(tester);
    });
  });

  group('deleting a folder', () {
    Future<void> ask(WidgetTester tester, {bool withEvent = true}) async {
      await addFolder(tester, 'Dog');
      if (withEvent) await addEvent(tester, 'Vet', 9, inFolder: 'Dog');
      await add(tester, made('Nails', 0, inFolder: 'Dog'));
      await add(tester, made('Fleas', 0, inFolder: 'Dog'));
      await add(tester, made('Plants', 0));
      await show(tester, const LookHome());
      await tapText(tester, 'Dog');
      await tester.tap(find.byTooltip('More'));
      await settleApp(tester);
      await tapText(tester, 'Delete');
    }

    testWidgets('counts the reminders and deletes them too',
        (WidgetTester tester) async {
      await ask(tester);
      expect(
          find.text('Only the folder. What is in it stays.'), findsOneWidget);
      await tapText(tester, 'The folder and its 2 reminders and 1 event');
      await tapText(tester, 'Delete');
      expect(careBox.keys, <String>['Plants']);
      expect(eventsBox, isEmpty);
      expect(
          find.text('The folder Dog and 2 reminders and 1 event were '
              'deleted.'),
          findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('keeps them, and they can still be found',
        (WidgetTester tester) async {
      await ask(tester, withEvent: false);
      expect(
          find.text('Only the folder. Its reminders stay.'), findsOneWidget);
      await tapText(tester, 'Delete');
      expect(careBox.length, 3);
      expect(
          find.text('The folder Dog was deleted. Its 2 reminders are still '
              'there.'),
          findsOneWidget);
      expect(find.text('Nails'), findsOneWidget);
      await closeApp(tester);
    });
  });

  group('on this phone', () {
    testWidgets('a tapped notification opens its reminder, if it is there',
        (WidgetTester tester) async {
      await add(tester, made('Nails', 0));
      await show(tester, const LookHome());
      final ProviderContainer container = containerOf(tester, LookShell);
      container.read(openedCareTaskProvider.notifier).open('gone');
      await settleApp(tester);
      expect(find.byType(CarePage), findsNothing);
      expect(container.read(openedCareTaskProvider), isNull);
      container.read(openedCareTaskProvider.notifier).open('Nails');
      await settleApp(tester);
      expect(find.byType(CarePage), findsOneWidget);
      expect(container.read(openedCareTaskProvider), isNull);
      // The same one once more, later.
      Navigator.of(tester.element(find.byType(CarePage))).pop();
      await settleApp(tester);
      container.read(openedCareTaskProvider.notifier).open('Nails');
      await settleApp(tester);
      expect(find.byType(CarePage), findsOneWidget);
      // While it is open, one step still leads back.
      container.read(openedCareTaskProvider.notifier).open('Nails');
      await settleApp(tester);
      Navigator.of(tester.element(find.byType(CarePage))).pop();
      await settleApp(tester);
      expect(find.byType(CarePage, skipOffstage: false), findsNothing);
      await closeApp(tester);
    });

    testWidgets('a tapped widget opens its event, if it is there',
        (WidgetTester tester) async {
      await addEvent(tester, 'Trip', 9);
      await show(tester, const LookHome());
      final OpenedItem opened = containerOf(tester, LookShell)
          .read(openedEventProvider.notifier);
      opened.open('gone');
      await settleApp(tester);
      expect(find.byType(EventPage), findsNothing);
      // Twice, but one step leads back.
      for (int i = 0; i < 2; i++) {
        opened.open('Trip');
        await settleApp(tester);
        expect(find.byType(EventPage), findsOneWidget);
      }
      Navigator.of(tester.element(find.byType(EventPage))).pop();
      await settleApp(tester);
      expect(find.byType(EventPage, skipOffstage: false), findsNothing);
      await closeApp(tester);
    });

    testWidgets('hundreds that are due do not all have to be drawn',
        (WidgetTester tester) async {
      for (int i = 0; i < 40; i++) {
        await add(tester, made('Nails $i', 0));
      }
      await show(tester, const NotificationsScreen());
      expect(find.byType(CareRow, skipOffstage: false), findsNWidgets(30));
      expect(find.text('All 40 reminders', skipOffstage: false),
          findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('a tap that started the app opens the reminder',
        (WidgetTester tester) async {
      await add(tester, made('Nails', 0));
      await show(
          tester,
          Consumer(
            builder: (BuildContext context, WidgetRef ref, _) => TextButton(
              onPressed: () {
                ref.read(openedCareTaskProvider.notifier).open('Nails');
                Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                    builder: (_) => const LookHome()));
              },
              child: const Text('Start'),
            ),
          ));
      await tapText(tester, 'Start');
      expect(find.byType(CarePage), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('reminders can be switched off, and exact times allowed',
        (WidgetTester tester) async {
      final List<String> calls = <String>[];
      const MethodChannel channel = MethodChannel('event_counter/app');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (MethodCall call) async {
        calls.add(call.method);
        return call.method == 'canSetExactAlarms' ? false : true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
      for (int i = 0; i < 7; i++) {
        await add(tester, made('Nails $i', i));
      }
      await show(tester, const NotificationsScreen());
      // The reminders themselves, what is due first.
      expect(find.byType(CareRow), findsNWidgets(5));
      expect(find.text('Nails 0'), findsOneWidget);
      expect(find.text('Reminders in folders'), findsOneWidget);
      await tapText(tester, 'Allow exact times');
      expect(calls, contains('openExactAlarmSettings'));
      await tester.tap(find.byType(Switch).first);
      await settleApp(tester);
      expect(
          containerOf(tester, NotificationsScreen)
              .read(careRemindersOnProvider),
          isFalse);
      // Nothing comes late if nothing comes.
      expect(find.text('Allow exact times'), findsNothing);
      await tapText(tester, 'All 7 reminders');
      expect(find.byType(CareListPage), findsOneWidget);
      await tapText(tester, 'Reminder');
      // The form says it too, before it is saved.
      expect(find.text('Off on this phone'), findsOneWidget);
      await closeApp(tester);
    });
  });

  testWidgets('the keyboard does not cover the button after a time was chosen',
      (WidgetTester tester) async {
    await show(tester, const CareFormPage());
    await tester.enterText(find.byType(TextField).first, 'Pills');
    expect(tester.testTextInput.isVisible, isTrue);
    await tapText(tester, 'Choose a time');
    await tapText(tester, 'OK');
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('Pills'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a folder still offers an event', (WidgetTester tester) async {
    await addFolder(tester, 'Trips');
    await show(tester, const FolderPage(id: 'Trips'));
    await tapText(tester, 'Event');
    expect(find.byType(EventFormPage), findsOneWidget);
    await closeApp(tester);
  });
}
