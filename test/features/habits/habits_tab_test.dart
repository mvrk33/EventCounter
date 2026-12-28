import 'dart:async';

import 'package:event_counter/features/habits/models/habit_model.dart';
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
    await tester.tap(find.byTooltip('Options for Bbb'));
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
    await tapText(tester, 'Add a habit');
    sync.saveError = StateError('No space left on device');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Walk');
    await tapText(tester, 'Create habit');
    expect(find.text('Could not save the habit. Please try again.'),
        findsOneWidget);
    await tapText(tester, 'Create habit');
    expect(habitsBox.values.single.title, 'Walk');
    await closeApp(tester);
  });

  testWidgets('closing the sheet while it saves leaves the page below open',
      (tester) async {
    await showHabits(tester);
    await tapText(tester, 'Add a habit');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Walk');
    sync.saving = Completer<void>();
    await tester.tap(find.text('Create habit'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    sync.saving!.complete();
    await settleApp(tester);
    expect(find.text('Create habit'), findsNothing);
    expect(find.text('0 of 1 done today'), findsOneWidget);
    expect(habitsBox.values.single.title, 'Walk');
    await closeApp(tester);
  });
}
