import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/event_parts.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:event_counter/features/looks/pages/milestone_parts.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/special/widgets/fancy_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart';

void main() {
  useClassicApp();
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  Future<void> show(WidgetTester tester, String title, DateTime date,
      {AppLook look = AppLook.classic,
      Size size = const Size(390, 844),
      Map<String, dynamic> more = const <String, dynamic>{}}) async {
    await tester.runAsync(() async {
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put(lookSettingKey, look.name);
      await eventsBox.put(
          'e',
          EventModel.fromMap(<String, dynamic>{
            'id': 'e',
            'title': title,
            'date': date,
            'recurrence': 'yearly',
            'createdAt': inDays(-1),
            ...more,
          }));
    });
    await showScreen(tester, const EventPage(id: 'e'), size: size);
  }

  for (final AppLook look in AppLook.values) {
    testWidgets('one event is on one screen: ${look.name}',
        (WidgetTester tester) async {
      await show(tester, 'Our wedding', inDays(-997),
          look: look,
          more: <String, dynamic>{
            'mode': 'countup',
            'category': 'Anniversary',
            'checklist': <String>['Order flowers'],
          });
      expect(tester.getRect(find.byType(EventTiles)).bottom, lessThan(844));
      expect(find.byTooltip('Share').hitTestable(), findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('a tap on the number changes the unit of this event',
      (WidgetTester tester) async {
    await show(tester, 'Our wedding', inDays(-997),
        more: <String, dynamic>{'mode': 'countup'});
    await tapText(tester, '997');
    await tapText(tester, 'Months');
    await tester.tapAt(const Offset(200, 20));
    await settleApp(tester);
    expect(find.text('997'), findsNothing);
    expect(find.text('32'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('every point of the line opens its milestone',
      (WidgetTester tester) async {
    await show(tester, "Mum's birthday",
        DateTime(inDays(6).year - 60, inDays(6).month, inDays(6).day));
    expect(find.text('Turns 60'), findsOneWidget);
    await tapText(tester, '60 years');
    expect(tester.widget<MilestonePage>(find.byType(MilestonePage)).label,
        '60 years');
    Navigator.of(tester.element(find.byType(MilestonePage))).pop();
    await settleApp(tester);
    await tapText(tester, '50 years');
    expect(tester.widget<MilestonePage>(find.byType(MilestonePage)).label,
        '50 years');
    await closeApp(tester);
  });

  testWidgets('a death has years only, without a medal and ticks',
      (WidgetTester tester) async {
    await show(tester, 'Dad passed away', inDays(-2100),
        more: <String, dynamic>{'mode': 'countup'});
    final Finder line = find.byType(TimeLine);
    expect(find.descendant(of: line, matching: find.textContaining('years')),
        findsWidgets);
    expect(find.textContaining('000 days'), findsNothing);
    expect(
        find.descendant(
            of: line, matching: find.byIcon(Icons.check_rounded)),
        findsNothing);
    expect(find.textContaining('Today: day'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the user chooses the day of a leap day in other years',
      (WidgetTester tester) async {
    await show(tester, "Ira's birthday", DateTime(2004, 2, 29),
        size: const Size(390, 2000),
        more: <String, dynamic>{'category': 'Birthday'});
    expect(find.text('A leap day birthday'), findsOneWidget);
    expect(find.textContaining('real birthdays.'), findsOneWidget);
    expect(find.textContaining('Real birthday number'), findsOneWidget);
    await tapText(tester, '1 March');
    expect(eventsBox.get('e')!.isLeapDayInMarch, isTrue);
    await tapText(tester, '28 February');
    expect(eventsBox.get('e')!.isLeapDayInMarch, isFalse);
    await closeApp(tester);
  });

  testWidgets('the form offers the same choice', (WidgetTester tester) async {
    await show(tester, "Ira's birthday", DateTime(2004, 2, 29));
    await tester.tap(find.byTooltip('Edit'));
    await settleApp(tester);
    expect(find.byType(EventFormPage), findsOneWidget);
    await tapText(tester, '1 March');
    await tapText(tester, 'Save');
    expect(eventsBox.get('e')!.isLeapDayInMarch, isTrue);
    await closeApp(tester);

    await show(tester, "Tom's birthday", DateTime(2004, 3, 29));
    expect(find.byType(LeapDayChoice), findsNothing);
    await closeApp(tester);
  });

  testWidgets('each milestone has its own reminder',
      (WidgetTester tester) async {
    await show(tester, 'Our wedding', inDays(-997),
        size: const Size(390, 1600),
        more: <String, dynamic>{'mode': 'countup'});
    // Only a milestone, and the event itself is not reminded of.
    await tapText(tester, 'None');
    expect(find.text('with the event'), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, '1000 days'));
    await settleApp(tester);
    expect(find.textContaining('On the day of a milestone, at 9:00'), findsOneWidget);
    expect(eventsBox.get('e')!.reminderDays, isEmpty);
    // Its anniversary goes with the event once that has reminders.
    await tapText(tester, '1 day before');
    expect(find.textContaining('1 day before, at 9:00'), findsOneWidget);
    expect(find.text('with the event'), findsWidgets);
    await tester.tapAt(const Offset(200, 20));
    await settleApp(tester);
    expect(find.text('1 day before'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('what is switched off for the phone says so',
      (WidgetTester tester) async {
    await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
        .put(NotificationService.milestoneRemindersKey, false));
    await show(tester, 'Our wedding', inDays(-997),
        size: const Size(390, 1600),
        more: <String, dynamic>{
          'mode': 'countup',
          'remind:1000 days': true,
        });
    await tapText(tester, 'Off on this phone');
    expect(find.text('Reminders of milestones are off on this phone.'),
        findsOneWidget);
    SwitchListTile thousand() => tester
        .widget(find.widgetWithText(SwitchListTile, '1000 days'));
    expect(thousand().value, isFalse);
    expect(thousand().onChanged, isNull);
    await tapText(tester, 'Turn them on');
    expect(thousand().value, isTrue);
    expect(find.text('Turn them on'), findsNothing);
    await tester.tapAt(const Offset(200, 20));
    await settleApp(tester);
    expect(find.text('Off on this phone'), findsNothing);
    await closeApp(tester);
  });

  test('a real 29 February counts, whichever way the event counts', () {
    for (final String mode in <String>['countup', 'countdown']) {
      final EventModel ira = EventModel.fromMap(<String, dynamic>{
        'id': 'e',
        'title': "Ira's birthday",
        'date': DateTime(2004, 2, 29),
        'recurrence': 'yearly',
        'category': 'Birthday',
        'createdAt': DateTime(2026),
        'mode': mode,
      });
      String on(DateTime today) =>
          LeapDayCards(event: ira, today: today).text;
      expect(on(DateTime(2028, 2, 28)), contains('only 5 real birthdays'));
      expect(on(DateTime(2028, 2, 29)), contains('Ira is 24'));
      expect(on(DateTime(2028, 2, 29)), contains('only 6 real birthdays'));
      expect(on(DateTime(2028, 3, 1)), contains('only 6 real birthdays'));
    }
  });

  test('the tile says what really comes', () {
    EventModel made(Map<String, dynamic> more) =>
        EventModel.fromMap(<String, dynamic>{
          'id': 'e',
          'title': 'Our wedding',
          'date': inDays(-997),
          'recurrence': 'once',
          'createdAt': inDays(-1),
          'mode': 'countup',
          ...more,
        });
    String text(EventModel e, {bool isOver = false}) =>
        EventTiles.remindText(e, now, isOver: isOver);
    expect(text(made(<String, dynamic>{})), 'None');
    final EventModel days = made(<String, dynamic>{
      'reminderDays': <int>[0, 7]
    });
    // Over, but its milestones come.
    expect(text(days), '1000 days');
    expect(text(days, isOver: true), '1000 days');
    // The one that comes next, not one that has passed.
    String ahead(int by, List<int> reminders, {String every = 'once'}) =>
        text(made(<String, dynamic>{
          'date': inDays(by),
          'mode': 'countdown',
          'recurrence': every,
          'reminderDays': reminders,
        }));
    expect(ahead(30, <int>[0, 7]), '7 days before');
    expect(ahead(3, <int>[1, 7]), '1 day before');
    expect(ahead(3, <int>[0, 7]), 'On the day');
    expect(ahead(100, <int>[7, 60, 180]), '60 days before');
    expect(ahead(3, <int>[7]), 'None');
    // Of the next year.
    expect(ahead(3, <int>[7], every: 'yearly'), '7 days before');
    expect(
        text(
            withMilestoneReminder(
                days, milestoneOf(days, '1000 days')!, false),
            isOver: true),
        isNot('1000 days'));
    // Those of events are switched off on this phone.
    final EventModel again = made(<String, dynamic>{
      'recurrence': 'yearly',
      'reminderDays': <int>[0, 7]
    });
    expect(EventTiles.remindText(again, now, isOver: false, eventsOn: false),
        '1000 days');
    expect(
        EventTiles.remindText(again, now,
            isOver: false, eventsOn: false, milestonesOn: false),
        'Off on this phone');
    // One that is far away.
    final EventModel none = made(<String, dynamic>{});
    expect(
        text(withMilestoneReminder(
            none, milestoneOf(none, '5000 days')!, true)),
        '5000 days');
  });

  testWidgets('a tablet has two columns', (WidgetTester tester) async {
    await show(tester, 'Our wedding', inDays(-997),
        size: const Size(1100, 800),
        more: <String, dynamic>{'mode': 'countup'});
    final Rect line = tester.getRect(find.byType(TimeLine));
    final Rect tiles = tester.getRect(find.byType(EventTiles));
    expect(line.right, lessThanOrEqualTo(tiles.left));
    await closeApp(tester);
  });

  test('says numbers as they are written', () {
    expect(milestoneText('22000 days'), '22,000 days');
    expect(milestoneText('1000 days'), '1000 days');
    expect(<int>[1, 2, 3, 4, 11, 21, 113].map(ordinal),
        <String>['1st', '2nd', '3rd', '4th', '11th', '21st', '113th']);
  });

  testWidgets('a double tap ticks one item, and it can be taken back',
      (WidgetTester tester) async {
    await show(tester, 'Our wedding', inDays(-997), more: <String, dynamic>{
      'mode': 'countup',
      'checklist': <String>['Order flowers', 'Pay hall'],
    });
    List<String> done() => eventsBox.get('e')!.checklistDone;
    final Offset place = tester.getCenter(find.text('Order flowers'));
    Future<void> wait(int milliseconds) =>
        tester.pump(Duration(milliseconds: milliseconds));
    await tester.tapAt(place);
    await wait(90);
    await tester.tapAt(place);
    await wait(90);
    expect(done(), <String>['Order flowers']);
    // It is still there, ticked, and another tap takes it back.
    expect(find.text('Pay hall'), findsNothing);
    await wait(400);
    await tester.tapAt(place);
    await wait(400);
    expect(done(), isEmpty);
    await tester.tapAt(place);
    await wait(1600);
    await wait(10);
    expect(done(), <String>['Order flowers']);
    expect(find.text('Order flowers'), findsNothing);
    expect(find.text('Pay hall'), findsOneWidget);
    // The one that has just come cannot be hit by a tap that was meant for the
    // other one.
    await tester.tapAt(place);
    await wait(400);
    expect(done(), <String>['Order flowers']);
    await tester.tapAt(place);
    await wait(1600);
    await wait(10);
    expect(done(), <String>['Order flowers', 'Pay hall']);
    expect(find.text('All done'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a special date leads to its card, the next milestone is easy '
      'to hit', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, 'Our house', DateTime(2012, 12, 12),
        size: const Size(390, 2400),
        more: <String, dynamic>{'recurrence': 'once', 'mode': 'countup'});
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tapText(tester, 'A special date');
    expect(
        find.descendant(
            of: find.byType(SharePage), matching: find.byType(FancyCard)),
        findsWidgets);
    await closeApp(tester);
    semantics.dispose();
  });
}
