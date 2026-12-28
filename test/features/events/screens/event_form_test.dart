import 'dart:async';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/screens/add_edit_event_screen.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/fake_devices.dart' show event;
import '../../classic_app.dart';

void main() {
  useClassicApp();

  final Finder title = find.byType(TextField).first;

  Future<void> openForm(WidgetTester tester, [EventModel? existing]) async {
    await showScreen(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => AddEditEventScreen(existing: existing))),
          child: const Text('open'),
        ),
      ),
    );
    await tapText(tester, 'open');
  }

  testWidgets('two taps on save create one event', (tester) async {
    await openForm(tester);
    await tester.enterText(title, 'Zzz');
    await tester.tap(find.text('Create Event'));
    await tester.tap(find.text('Create Event'));
    await settleApp(tester);
    expect(eventsBox.length, 1);
    expect(find.text('open'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the form cannot be closed or get stuck while saving',
      (tester) async {
    await openForm(tester);
    notifications.asking = Completer<bool>();
    await tester.enterText(title, 'Zzz');
    await tester.tap(find.text('Create Event'));
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await settleApp(tester);
    expect(find.text('Discard'), findsNothing);
    // Something else that opens over the form.
    await tester.tap(find.byIcon(Icons.edit_calendar_rounded));
    await settleApp(tester);
    expect(find.byType(DatePickerDialog), findsOneWidget);

    notifications.asking!.complete(true);
    await settleApp(tester);
    expect(find.text('open'), findsOneWidget);
    expect(eventsBox.length, 1);
    await closeApp(tester);
  });

  testWidgets('a failed save is told and can be repeated', (tester) async {
    await openForm(tester);
    sync.saveError = StateError('No space left on device');
    await tester.enterText(title, 'Zzz');
    await tapText(tester, 'Create Event');
    expect(find.text('Could not save the event. Please try again.'),
        findsOneWidget);
    await tapText(tester, 'Create Event');
    expect(eventsBox.length, 1);
    await closeApp(tester);
  });

  testWidgets('a task that was only typed is not lost', (tester) async {
    final EventModel existing = event('e', title: 'Zzz');
    await eventsBox.put('e', existing);
    await openForm(tester, existing);
    await tester.enterText(
        find.widgetWithText(TextField, 'Add a task...'), 'Buy candles');
    await tester.tap(find.byTooltip('Close'));
    await settleApp(tester);
    await tapText(tester, 'Keep editing');
    await tapText(tester, 'Update Event');
    expect(eventsBox.get('e')!.checklist, <String>['Buy candles']);
    await closeApp(tester);
  });

  testWidgets('a suggestion keeps what was set, and does not come back',
      (tester) async {
    await openForm(tester);
    await tester.enterText(title, 'Dentist tomorrow');
    await settleApp(tester);
    await tapText(tester, 'Weekly');
    await tapText(tester, '30 days before');
    await tapText(tester, 'Apply');
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text('Apply'), findsNothing);

    // Only the cursor moves.
    tester.widget<TextField>(title).controller!.selection =
        const TextSelection.collapsed(offset: 1);
    await settleApp(tester);
    expect(find.text('Apply'), findsNothing);

    await tapText(tester, 'Create Event');
    final EventModel saved = eventsBox.values.single;
    expect(saved.category, 'Health');
    expect(saved.recurrence, EventRecurrence.weekly);
    expect(saved.reminderDays, contains(30));
    await closeApp(tester);
  });

  testWidgets('going back to the old name takes the suggestion away',
      (tester) async {
    await openForm(tester, event('e', title: 'Gym'));
    await tester.enterText(title, 'Gym x');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(title, 'Gym');
    await settleApp(tester);
    expect(find.text('Apply'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a custom reminder can be added', (tester) async {
    await openForm(tester, event('e'));
    await tapText(tester, 'Custom');
    await tester.enterText(find.widgetWithText(TextField, 'e.g. 10'), '10');
    await tapText(tester, 'Add');
    expect(find.text('10 days before'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a custom reminder that would never come is refused',
      (tester) async {
    await openForm(tester, event('e'));
    await tapText(tester, 'Custom');
    final Finder days = find.widgetWithText(TextField, 'e.g. 10');
    for (final String text in <String>['', '0', '-3', 'ten', '367']) {
      await tester.enterText(days, text);
      await tapText(tester, 'Add');
      expect(find.text('Enter a number from 1 to 366.'), findsOneWidget,
          reason: text);
    }
    await tester.enterText(days, '366');
    await tapText(tester, 'Add');
    expect(find.text('366 days before'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an applied suggestion stays away if the title was just changed',
      (tester) async {
    await openForm(tester);
    await tester.enterText(title, 'Dentist tomorro');
    await settleApp(tester);
    await tester.enterText(title, 'Dentist tomorrow');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Apply'));
    await settleApp(tester);
    expect(find.text('Apply'), findsNothing);
    await closeApp(tester);
  });

  Finder textIn(Type parent, String text) =>
      find.descendant(of: find.byType(parent), matching: find.text(text));

  /// Picks a cup and a red colour, and then types [name].
  Future<void> pickAndType(WidgetTester tester, String name) async {
    await openForm(tester);
    await tapText(tester, 'Advanced options');
    await tapText(tester, '🏆');
    await tapText(tester, 'Change');
    await tester.tap(find
        .byWidgetPredicate((Widget w) =>
            w is ColorIndicator && w.color.toARGB32() == Colors.red.toARGB32())
        .first);
    await tapText(tester, 'OK');
    await tester.enterText(title, name);
    await settleApp(tester);
  }

  testWidgets('a suggestion keeps the emoji and colour that were picked',
      (tester) async {
    await pickAndType(tester, 'Dentist tomorrow');
    // The title, the emoji to pick from, and the banner.
    expect(textIn(AnimatedSwitcher, '🏆'), findsOneWidget);
    await tapText(tester, 'Apply');
    await tapText(tester, 'Create Event');
    final EventModel saved = eventsBox.values.single;
    expect(saved.category, 'Health');
    expect(saved.emoji, '🏆');
    expect(saved.color, Colors.red.toARGB32());
    await closeApp(tester);
  });

  testWidgets('an emoji tapped in the suggestion replaces the picked one',
      (tester) async {
    await pickAndType(tester, 'Dentist tomorrow');
    await tester.tap(find.textContaining('Tap Apply'));
    await settleApp(tester);
    final Finder first = find
        .descendant(
            of: find
                .ancestor(
                    of: find.text('SWAP EMOJI'), matching: find.byType(Column))
                .first,
            matching: find.byType(GestureDetector))
        .first;
    final String offered = tester
        .widget<Text>(find.descendant(of: first, matching: find.byType(Text)))
        .data!;
    expect(offered, isNot('🏆'));
    await tester.tap(first);
    await settleApp(tester);
    expect(textIn(AnimatedSwitcher, offered), findsOneWidget);
    await tapText(tester, 'Apply');
    await tapText(tester, 'Create Event');
    expect(eventsBox.values.single.emoji, offered);
    await closeApp(tester);
  });

  testWidgets('cancelling the colour picker is not a choice', (tester) async {
    await openForm(tester);
    await tapText(tester, 'Advanced options');
    await tapText(tester, 'Change');
    await tapText(tester, 'Cancel');
    await tester.enterText(title, 'Dentist tomorrow');
    await settleApp(tester);
    await tapText(tester, 'Apply');
    await tapText(tester, 'Create Event');
    expect(eventsBox.values.single.color,
        SuggestionEngine.analyze('Dentist')!.primaryColor);
    await closeApp(tester);
  });
}
