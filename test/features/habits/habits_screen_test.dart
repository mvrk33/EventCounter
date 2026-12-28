import 'dart:async';

import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/screens/habits_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show habit;
import '../classic_app.dart';

void main() {
  useClassicApp();

  testWidgets('a habit can be deleted although a sync removes another one',
      (tester) async {
    await habitsBox.putAll(<String, HabitModel>{
      'a': habit('a').copyWith(title: 'Aaa'),
      'b': habit('b').copyWith(title: 'Bbb'),
    });
    await showScreen(tester, const HabitsScreen());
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
    await showScreen(tester, const HabitsScreen());
    await tapText(tester, 'New habit');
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
    await showScreen(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const HabitsScreen())),
          child: const Text('open'),
        ),
      ),
    );
    await tapText(tester, 'open');
    await tapText(tester, 'New habit');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Walk');
    sync.saving = Completer<void>();
    await tester.tap(find.text('Create habit'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    sync.saving!.complete();
    await settleApp(tester);
    expect(find.text('Create habit'), findsNothing);
    expect(find.byType(HabitsScreen), findsOneWidget);
    expect(habitsBox.values.single.title, 'Walk');
    await closeApp(tester);
  });
}
