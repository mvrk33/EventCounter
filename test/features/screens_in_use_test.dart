import 'dart:io';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_form_page.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/look_parts.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';
import 'classic_app.dart';

/// What was found by looking at the screens as someone who uses them.
void main() {
  useClassicApp();
  final DateTime now = DateTime.now();

  EventModel event(String id, String title, int days,
          [Map<String, dynamic> more = const <String, dynamic>{}]) =>
      EventModel.fromMap(<String, dynamic>{
        'id': id,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': 'Travel',
        'reminderDays': <int>[0, 1],
        ...more,
      });

  Future<void> show(WidgetTester tester, Widget page, List<EventModel> events,
      {AppLook look = AppLook.classic,
      LookLayout? layout,
      Size size = const Size(400, 2800)}) async {
    await tester.runAsync(() async {
      await eventsBox.clear();
      for (final EventModel event in events) {
        await eventsBox.put(event.id, event);
      }
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      await settings.put(lookSettingKey, look.name);
      if (layout != null) {
        await settings.put('look_layout_${look.name}', layout.name);
      }
    });
    await showScreen(tester, page, size: size);
  }

  for (final AppLook look in AppLook.values) {
    testWidgets('a long name leaves no empty space in the others: ${look.name}',
        (WidgetTester tester) async {
      Future<double> heightWith(String name) async {
        await show(tester, const LookHome(),
            <EventModel>[event('a', 'Goa', 1), event('b', name, 2)],
            look: look);
        final double height = tester.getSize(find.byType(StarReel)).height;
        await closeApp(tester);
        return height;
      }

      const String long = 'Our summer holiday with the whole family ';
      expect(await heightWith(long * 5), await heightWith(long * 2));
      // Its own page shows all of it.
      await show(tester, const EventPage(id: 'b'),
          <EventModel>[event('b', long * 5, 2)],
          look: look);
      expect(
          tester
              .widget<QuietName>(find.byWidgetPredicate(
                  (Widget w) => w is QuietName && w.name == long * 5))
              .maxLines,
          isNull);
      await closeApp(tester);
    });
  }

  testWidgets('a block says days, and the words beside it since when',
      (WidgetTester tester) async {
    await show(tester, const LookHome(),
        <EventModel>[
          // Planned, so that it has no milestones.
          event('old', 'Dentist', -400).copyWith(createdAt: DateTime(2020)),
        ],
        look: AppLook.blocks, layout: LookLayout.list);
    expect(find.text('since'), findsNothing);
    expect(find.text('days'), findsOneWidget);
    expect(find.textContaining('since '), findsWidgets);
    await closeApp(tester);
  });

  for (final (String name, Widget page, String save)
      in const <(String, Widget, String)>[
    ('event', EventFormPage(), 'Save event'),
    ('folder', FolderFormPage(), 'Save folder'),
    ('reminder', CareFormPage(), 'Save reminder'),
  ]) {
    for (final (Size size, double text) in const <(Size, double)>[
      (Size(320, 568), 2),
      (Size(740, 360), 1),
    ]) {
      testWidgets('the missing name of a new $name is seen: $size x $text',
          (WidgetTester tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await show(tester, page, const <EventModel>[], size: size);
        await tester.tap(find.text(save));
        await settleApp(tester);
        final Finder message = find.textContaining('Give it a name first');
        expect(message.hitTestable(), findsOneWidget);
        expect(tester.getRect(message).bottom,
            lessThan(tester.getRect(find.text(save)).top));
        await closeApp(tester);
      });
    }
  }

  testWidgets('a wrong number of a reminder is seen from the end of the form',
      (WidgetTester tester) async {
    await show(tester, const CareFormPage(), const <EventModel>[]);
    await tester.enterText(find.byType(TextField).first, 'Pills');
    await tapText(tester, 'Other');
    await tester.enterText(find.widgetWithText(TextField, '2'), '0');
    // The phone is turned.
    tester.view.physicalSize = const Size(740, 360);
    await settleApp(tester);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await settleApp(tester);
    final Finder message = find.text('Choose a number of 1 or more.');
    expect(message.hitTestable(), findsNothing);
    await tester.tap(find.text('Save reminder'));
    await settleApp(tester);
    expect(message.hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the keyboard does not come back after a day was chosen',
      (WidgetTester tester) async {
    await show(tester, const CareFormPage(), const <EventModel>[]);
    final Finder name = find.byType(TextField).first;
    await tester.enterText(name, 'Pills');
    await tapText(tester, 'Start, end and history');
    for (final String choice in <String>['Pick a date', 'Last day']) {
      await tester.showKeyboard(name);
      expect(tester.testTextInput.isVisible, isTrue);
      await tapText(tester, choice);
      await tapText(tester, 'OK');
      expect(tester.testTextInput.isVisible, isFalse, reason: choice);
    }
    await closeApp(tester);

    await show(tester, const EventFormPage(), const <EventModel>[]);
    await tester.enterText(find.byType(TextField).first, 'Paris');
    await tapText(tester, 'Reminders');
    await tapText(tester, 'Other');
    await tapText(tester, 'Cancel');
    expect(tester.testTextInput.isVisible, isFalse);
    await closeApp(tester);
  });

  testWidgets('no reminders are promised for a day that is over',
      (WidgetTester tester) async {
    const String usual = 'On the day and 1 day before, at 9:00';
    for (final (int days, String repeat, bool isOver)
        in const <(int, String, bool)>[
      (-400, 'once', true),
      (-400, 'yearly', false),
      (0, 'once', false),
      (3, 'once', false),
    ]) {
      await show(tester, const EventPage(id: 'a'), <EventModel>[
        event('a', 'Goa', days, <String, dynamic>{
          'recurrence': repeat,
          // Planned, not written down afterwards.
          'createdAt': DateTime(2020).toIso8601String(),
        }),
      ]);
      await tapText(tester, 'Remind');
      expect(find.textContaining(usual), isOver ? findsNothing : findsOneWidget,
          reason: '$days $repeat');
      expect(find.text('None, as the day is over'),
          isOver ? findsOneWidget : findsNothing);
      await closeApp(tester);
    }
  });

  testWidgets('an event that counts up names its next milestones',
      (WidgetTester tester) async {
    final EventModel run = event('a', 'No sugar', -90);
    await show(tester, const EventPage(id: 'a'), <EventModel>[run]);
    expect(find.text('Milestones'), findsOneWidget);
    expect(find.text('Today: day 90'), findsOneWidget);
    // On the line, on the card below it with its date, and what is reminded of.
    expect(find.text('100 days'), findsNWidgets(3));
    expect(
        find.text(DateFormat('EEEE d MMMM').format(DateTime(
            run.date.year, run.date.month, run.date.day + 100))),
        findsOneWidget);
    expect(find.text('10 days'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    await tapText(tester, 'Remind');
    expect(find.text('On the day of a milestone, at 9:00'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('milestones that were reached are ticked, today is said',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, const EventPage(id: 'a'),
        <EventModel>[event('a', 'No sugar', -500)]);
    // 500 days today, and before it 1 year and 100 days.
    expect(find.text('Today'), findsWidgets);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    for (final String label in <String>['1 year', '100 days']) {
      expect(find.bySemanticsLabel(RegExp('^$label, .*, reached\$')),
          findsOneWidget);
    }
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('the events for a folder say when they come next, as elsewhere',
      (WidgetTester tester) async {
    await tester.runAsync(() => foldersBox.put('f', folder('f')));
    final EventModel wedding = event('w', 'Our wedding', -4000,
        <String, dynamic>{'recurrence': 'yearly'});
    await show(tester, const FolderPage(id: 'f'), <EventModel>[wedding]);
    await tapText(tester, 'Add or remove events');
    expect(find.text('${shortDate(wedding.nextOccurrenceDate)} · Travel'),
        findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('screen readers hear each part of an event with its heading',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, const EventPage(id: 'a'), <EventModel>[
      event('a', 'Goa', 3, <String, dynamic>{
        'checklist': <String>['Tickets'],
      }),
    ]);
    expect(find.bySemanticsLabel(RegExp('Checklist')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('0 of 1 done')), findsWidgets);
    expect(find.bySemanticsLabel('Remind, 1 day before'), findsOneWidget);
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('what is side by side is measured again with the font of the look',
      (WidgetTester tester) async {
    const Key words = Key('words');
    await tester.pumpWidget(const MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 200,
          child: EvenHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Text('A wedding anniversary',
                          key: words,
                          style: TextStyle(fontFamily: 'Late', fontSize: 16)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    double empty() =>
        tester.getSize(find.byType(EvenHeight)).height -
        tester.getSize(find.byKey(words)).height;
    expect(empty(), 0);
    final double before = tester.getSize(find.byKey(words)).height;
    await tester.runAsync(() async {
      final Uint8List font =
          File('test/fonts/Nunito-Black.ttf').readAsBytesSync();
      await (FontLoader('Late')
            ..addFont(Future<ByteData>.value(font.buffer.asByteData())))
          .load();
    });
    await tester.pump();
    await tester.pump();
    // The letters for tests are much wider.
    expect(tester.getSize(find.byKey(words)).height, lessThan(before));
    expect(empty(), 0);
  });
}
