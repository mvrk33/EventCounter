import 'dart:ui' show CheckedState;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/widgets/habit_form.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/pages/look_fields.dart';
import 'package:event_counter/features/settings/screens/notification_times_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';
import 'classic_app.dart';

void main() {
  useClassicApp();

  final DateTime now = DateTime.now();
  final DateTime yesterday = DateTime(now.year, now.month, now.day - 1);

  HabitModel saved() => habitsBox.get('h')!;

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      await habitsBox.put(
          'h', habit('h', checkIns: <DateTime>[yesterday, now]));
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put(lookSettingKey, AppLook.classic.name);
    });
    await showApp(
      tester,
      MaterialApp(
        theme: AppLook.classic.theme(Brightness.light),
        home: const Scaffold(body: Text('home')),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const HabitPage(id: 'h')))
        .ignore();
    await settleApp(tester);
  }

  Future<void> tapYesterday(WidgetTester tester) async {
    await tester.ensureVisible(find.text('${yesterday.day}').last);
    await tester.pump();
    await tester.tap(find.text('${yesterday.day}').last);
    await settleApp(tester);
  }

  testWidgets('a check-in that was taken back can be restored',
      (WidgetTester tester) async {
    await open(tester);
    await tapYesterday(tester);
    expect(saved().isCheckedOn(yesterday), isFalse);
    expect(find.textContaining('removed'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settleApp(tester);
    expect(saved().isCheckedOn(yesterday), isTrue);
    expect(saved().currentStreak, 2);
  });

  testWidgets('an edit keeps the name that a sync has just brought',
      (WidgetTester tester) async {
    final HabitModel before = habit('h');
    await tester.runAsync(() => habitsBox.put('h', before));
    await showScreen(tester, HabitForm(existing: before));
    await tester.runAsync(
        () => habitsBox.put('h', before.copyWith(title: 'Read 20 pages')));
    await tester.tap(find.byTooltip('All colours'));
    await settleApp(tester);
    await tester.tap(find.bySemanticsLabel('Colour 5'));
    await tapText(tester, 'Save');
    expect((saved().title, saved().color), ('Read 20 pages', lookColors[4]));
    await closeApp(tester);
  });

  testWidgets('also after the page was closed', (WidgetTester tester) async {
    await open(tester);
    await tapYesterday(tester);
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    expect(find.byType(HabitPage), findsNothing);
    await tester.tap(find.text('Undo'));
    await settleApp(tester);
    expect(saved().isCheckedOn(yesterday), isTrue);
  });

  testWidgets('the message goes by itself, and does not come for a check-in',
      (WidgetTester tester) async {
    // The message must not lie over the days.
    tester.view
      ..physicalSize = const Size(400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    await tapYesterday(tester);
    await tapYesterday(tester);
    expect(saved().isCheckedOn(yesterday), isTrue);
    expect(find.text('Undo'), findsNothing);
    await tapYesterday(tester);
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settleApp(tester);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('does not bring back a habit deleted meanwhile',
      (WidgetTester tester) async {
    await open(tester);
    await tapYesterday(tester);
    await tester.runAsync(() => habitsBox.delete('h'));
    await settleApp(tester);
    await tester.tap(find.text('Undo'));
    await settleApp(tester);
    expect(habitsBox, isEmpty);
  });

  testWidgets('the reminders can be reached from a habit',
      (WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Options for Read'));
    await settleApp(tester);
    await tester.tap(find.text('Reminders'));
    await settleApp(tester);
    expect(find.byType(NotificationTimesScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    expect(find.byType(HabitPage), findsOneWidget);
  });

  testWidgets('a habit stays clear of the camera at the side',
      (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(900, 400)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(left: 60, right: 40);
    addTearDown(tester.view.reset);
    await open(tester);
    final Rect section = tester.getRect(find.byType(LookSection).first);
    expect(section.left, greaterThanOrEqualTo(60));
    expect(section.right, lessThanOrEqualTo(860));
  });

  testWidgets('only the days of the last week can be changed',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    SemanticsData day(String label) =>
        tester.getSemantics(find.bySemanticsLabel(label)).getSemanticsData();
    expect(day('Today').flagsCollection.isChecked, CheckedState.isTrue);
    expect(day('Today').hasAction(SemanticsAction.tap), isTrue);
    for (final (int ago, bool canChange) in <(int, bool)>[
      (6, true),
      (7, false),
      (34, false),
    ]) {
      final SemanticsData data =
          day(longDate(DateTime(now.year, now.month, now.day - ago)));
      expect(data.flagsCollection.isChecked, CheckedState.isFalse);
      expect(data.hasAction(SemanticsAction.tap), canChange, reason: '$ago');
    }
    semantics.dispose();
  });

  testWidgets('the message goes with the habit', (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    await tapYesterday(tester);
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.byTooltip('Options for Read'));
    await settleApp(tester);
    await tester.tap(find.text('Delete'));
    await settleApp(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settleApp(tester);
    expect(habitsBox, isEmpty);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('a second tap before the next frame leaves no message',
      (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    await tester.tap(find.text('${yesterday.day}').last);
    await tester.idle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.tap(find.text('${yesterday.day}').last);
    await settleApp(tester);
    expect(saved().isCheckedOn(yesterday), isTrue);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('the message fits on a small phone with large text',
      (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(320, 900)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await settleApp(tester);
    await tapYesterday(tester);
    expect(tester.takeException(), isNull);
    for (final RenderParagraph text in tester.renderObjectList<RenderParagraph>(
        find.descendant(
            of: find.byType(SnackBar), matching: find.byType(RichText)))) {
      expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
          lessThanOrEqualTo(text.size.height + 1));
    }
    await tester.tap(find.text('Undo'));
    await settleApp(tester);
    expect(saved().isCheckedOn(yesterday), isTrue);
  });
}
