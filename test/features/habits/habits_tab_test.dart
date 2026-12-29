import 'dart:async';

import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/widgets/habit_form.dart';
import 'package:event_counter/features/looks/colour_scheme.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show habit;
import '../classic_app.dart';

void main() {
  useClassicApp();

  Future<void> showHabits(WidgetTester tester) async {
    await showScreen(tester, const LookHome());
    await tapText(tester, 'Habits');
  }

  testWidgets('a habit can be deleted although a sync removes another one',
      (tester) async {
    await habitsBox.putAll(<String, HabitModel>{
      'a': habit('a').copyWith(title: 'Aaa'),
      'b': habit('b').copyWith(title: 'Bbb'),
    });
    await showHabits(tester);
    await tester.longPress(find.text('Bbb'));
    await settleApp(tester);
    await tapText(tester, 'Delete');
    await habitsBox.delete('a');
    await settleApp(tester);

    final Finder delete = find.widgetWithText(FilledButton, 'Delete');
    final ButtonStyle style = tester.widget<FilledButton>(delete).style!;
    expect(
        contrast(style.foregroundColor!.resolve(<WidgetState>{})!,
            style.backgroundColor!.resolve(<WidgetState>{})!),
        greaterThan(4.5));
    await tester.tap(delete);
    await settleApp(tester);
    expect(habitsBox.values, isEmpty);
    await closeApp(tester);
  });

  testWidgets('a failed save is told and can be repeated', (tester) async {
    await showHabits(tester);
    await tapText(tester, 'New habit');
    sync.saveError = StateError('No space left on device');
    await tester.enterText(find.byType(TextField), 'Walk');
    await settleApp(tester);
    await tapText(tester, 'Start');
    expect(find.text('Could not save the habit. Please try again.'),
        findsOneWidget);
    await tapText(tester, 'Start');
    expect(habitsBox.values.single.title, 'Walk');
    await closeApp(tester);
  });

  testWidgets('closing the form while it saves leaves the page below open',
      (tester) async {
    await showHabits(tester);
    await tapText(tester, 'New habit');
    await tester.enterText(find.byType(TextField), 'Walk');
    await settleApp(tester);
    sync.saving = Completer<void>();
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    sync.saving!.complete();
    await settleApp(tester);
    expect(find.text('Start'), findsNothing);
    expect(find.text('0 of 1'), findsOneWidget);
    expect(habitsBox.values.single.title, 'Walk');
    await closeApp(tester);
  });

  HabitModel only() => habitsBox.values.single;

  testWidgets('a tap on the card ticks a habit, and another takes it back',
      (tester) async {
    await habitsBox.put('a', habit('a').copyWith(title: 'Walk'));
    await showHabits(tester);
    await tapText(tester, 'Walk');
    expect(only().isCheckedOn(DateTime.now()), isTrue);
    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.byType(HabitPage), findsNothing);
    await tapText(tester, 'Walk');
    expect(only().isCheckedOn(DateTime.now()), isFalse);
    expect(find.text('Undo'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the arrow on the card opens the habit, where it can be ticked',
      (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await habitsBox.put('a', habit('a').copyWith(title: 'Walk'));
    await showHabits(tester);
    await tester.tap(find.bySemanticsLabel('Open Walk'));
    await settleApp(tester);
    expect(find.byType(HabitPage), findsOneWidget);
    expect(habitsBox.values.single.checkIns, isEmpty);
    await tapText(tester, 'Mark as done');
    expect(only().isCheckedOn(DateTime.now()), isTrue);
    await tapText(tester, 'Done today');
    expect(only().isCheckedOn(DateTime.now()), isFalse);
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('a long press offers all that can be done', (tester) async {
    await habitsBox.put('a', habit('a').copyWith(title: 'Walk'));
    await showHabits(tester);
    await tester.longPress(find.text('Walk'));
    await settleApp(tester);
    for (final HabitChoice choice in HabitChoice.values) {
      expect(find.text(choice.label), findsAtLeast(1));
    }
    expect(only().checkIns, isEmpty);
    await tapText(tester, 'Edit');
    expect(find.byType(HabitForm), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a ready habit starts with one tap, and can be undone',
      (tester) async {
    await showHabits(tester);
    // Also without any habit yet.
    expect(find.text('Meditate'), findsOneWidget);
    await tapText(tester, 'New habit');
    final Offset water = tester.getCenter(find.text('Drink water').last);
    await tester.tapAt(water);
    await tester.tapAt(water);
    await settleApp(tester);
    expect(find.byType(HabitForm), findsNothing);
    expect((only().title, only().emoji, only().color),
        ('Drink water', '💧', lookColors[6]));
    await tapText(tester, 'New habit');
    // It is there already.
    expect(
        find.descendant(
            of: find.byType(HabitForm), matching: find.text('Drink water')),
        findsNothing);
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    await closeApp(tester);
  });

  testWidgets('a ready habit that was started by mistake is undone',
      (tester) async {
    await showHabits(tester);
    await tapText(tester, 'Read');
    expect(only().title, 'Read');
    await tapText(tester, 'Undo');
    expect(habitsBox.values, isEmpty);
    await closeApp(tester);
  });

  testWidgets('the name decides on the look until the user does',
      (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showScreen(tester, const HabitForm(), size: const Size(400, 900));
    expect(find.text('Start'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Morning yoga');
    await settleApp(tester);
    expect(find.text('Picture and colour chosen from the name'),
        findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Morning walk');
    await settleApp(tester);
    await tester.tap(find.bySemanticsLabel('Colour 7'));
    await settleApp(tester);
    // The picture still follows, the colour does not.
    await tester.enterText(find.byType(TextField), 'Drink milk');
    await settleApp(tester);
    await tester.tap(find.bySemanticsLabel('Colour 2'));
    await tester.enterText(find.byType(TextField), 'Read');
    await settleApp(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleApp(tester);
    expect((only().title, only().emoji, only().color),
        ('Read', '📚', lookColors[1]));
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('a new name does not change the look of a habit',
      (tester) async {
    final HabitModel before =
        habit('a').copyWith(title: 'Walk', emoji: '🌵', color: 0xFF123456);
    await habitsBox.put('a', before);
    await showScreen(tester, HabitForm(existing: before));
    await tester.enterText(find.byType(TextField), 'Read');
    await tapText(tester, 'Save');
    expect((only().title, only().emoji, only().color),
        ('Read', '🌵', 0xFF123456));
    await closeApp(tester);
  });

  testWidgets('any emoji and all colours can still be chosen',
      (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showScreen(tester, const HabitForm());
    await tester.enterText(find.byType(TextField), 'Something');
    await settleApp(tester);
    await tester.tap(find.bySemanticsLabel('All pictures'));
    await tester.tap(find.byTooltip('All colours'));
    await settleApp(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Emoji'), '🌵');
    await tester.tap(find.bySemanticsLabel('Colour 12'));
    expect(find.text('Other colour'), findsOneWidget);
    await tapText(tester, 'Start');
    expect((only().emoji, only().color), ('🌵', lookColors[11]));
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('the button that starts a habit is above the keyboard',
      (tester) async {
    await showScreen(tester, const HabitForm(), size: const Size(390, 844));
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    await tester.enterText(find.byType(TextField), 'Morning yoga');
    await settleApp(tester);
    expect(tester.getRect(find.widgetWithText(FilledButton, 'Start')).bottom,
        lessThanOrEqualTo(844 - 290));
    // The field stays the same one when the card appears.
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.getRect(find.byType(TextField)).bottom, lessThan(844 - 370));
    await closeApp(tester);
  });
}
