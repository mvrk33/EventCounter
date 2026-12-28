import 'dart:typed_data';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/models/suggestion_result.dart';
import 'package:event_counter/features/events/screens/add_edit_event_screen.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('suggestions count in days and repeat only what comes back', () {
    final SuggestionResult birthday =
        SuggestionEngine.analyze("Mum's birthday")!;
    expect(birthday.suggestedRecurrence, EventRecurrence.yearly);
    expect(SuggestionEngine.analyze('Wedding')!.suggestedRecurrence,
        EventRecurrence.once);
    expect(SuggestionEngine.analyze('Wedding anniversary')!.suggestedRecurrence,
        EventRecurrence.yearly);
    expect(SuggestionEngine.analyze("Anna's marriage")!.suggestedRecurrence,
        EventRecurrence.once);
    expect(
        SuggestionEngine.analyze('Marriage anniversary')!.suggestedRecurrence,
        EventRecurrence.yearly);
  });

  test('the length of a trip is not taken for its date', () {
    expect(SuggestionEngine.analyze('Trip to Berlin 3 days')!.suggestedDate,
        isNull);
    expect(
        SuggestionEngine.analyze('Trip in 3 days')!.suggestedDate, isNotNull);
  });

  test('saving a form keeps what a sync brought in', () {
    final EventModel opened = EventModel.fromMap(<String, dynamic>{
      'id': 'e',
      'title': 'Trip',
      'date': '2027-01-01',
      'checklist': <String>['Passport', 'Tickets'],
      'reminderDays': <int>[0, 1],
    });
    final EventModel synced = opened.copyWith(
        isPinned: true, checklistDone: <String>['Passport', 'Tickets']);
    final EventModel saved = synced.withEdits(
      opened,
      opened.copyWith(
          title: 'Paris',
          checklist: <String>['Passport'],
          reminderDays: <int>[1, 0]),
    );
    expect(saved.title, 'Paris');
    expect(saved.isPinned, isTrue);
    expect(saved.checklistDone, <String>['Passport']);
    expect(saved.reminderDays, <int>[0, 1]);
  });

  test('lists changed on two devices are combined', () {
    final EventModel opened = EventModel.fromMap(<String, dynamic>{
      'id': 'e',
      'title': 'Trip',
      'date': '2027-01-01',
      'checklist': <String>['Passport', 'Tickets', 'Map'],
    });
    final EventModel saved = opened.copyWith(
        checklist: <String>['Passport', 'Tickets', 'Adapter']).withEdits(
      opened,
      opened.copyWith(checklist: <String>['Tickets', 'Map', 'Sunscreen']),
    );
    expect(saved.checklist, <String>['Tickets', 'Adapter', 'Sunscreen']);
  });

  test('the direction follows the date that is saved', () {
    final DateTime now = DateTime.now();
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    final EventModel opened = EventModel.fromMap(<String, dynamic>{
      'id': 'e',
      'title': 'Trip',
      'date': inDays(10).toIso8601String(),
      'checklist': <String>['Socks', 'Socks', 'Soap'],
    });
    // Moved to the past on another device while the form was open.
    final EventModel synced =
        opened.copyWith(date: inDays(-5), mode: EventMode.countup);
    final EventModel saved = synced.withEdits(
        opened,
        opened.copyWith(
            date: inDays(20), checklist: <String>['Socks', 'Soap']));
    expect(saved.mode, EventMode.countdown);
    expect(saved.checklist, <String>['Socks', 'Soap']);
  });

  test('a repeating event keeps the direction that was chosen', () {
    final DateTime now = DateTime.now();
    final EventModel passed = EventModel.fromMap(<String, dynamic>{
      'id': 'e',
      'title': 'Trip',
      'date': DateTime(now.year, now.month, now.day - 10).toIso8601String(),
      'mode': 'countdown',
    });
    final EventModel yearly = passed.copyWith(
        recurrence: EventRecurrence.yearly, mode: EventMode.countdown);

    // Made yearly on another device while only the title was changed here.
    expect(
        yearly
            .withEdits(passed,
                passed.copyWith(title: 'Paris', mode: EventMode.countup))
            .mode,
        EventMode.countdown);
    // Made yearly here while the notes were changed on another device.
    final EventModel saved = passed
        .copyWith(notes: 'Tickets', mode: EventMode.countup)
        .withEdits(passed, yearly);
    expect((saved.mode, saved.notes), (EventMode.countdown, 'Tickets'));
    // Chosen here: up from the first.
    expect(
        passed
            .withEdits(passed, yearly.copyWith(mode: EventMode.countup))
            .mode,
        EventMode.countup);
  });

  testWidgets('leaving a started event asks first',
      (WidgetTester tester) async {
    final Uint8List none = Uint8List(0);
    Hive.registerAdapter(EventModelAdapter());
    await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
    addTearDown(Hive.close);

    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const AddEditEventScreen())),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    Future<void> settle() async {
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    // Nothing typed yet: just close.
    await tester.tap(find.text('open'));
    await settle();
    await tester.tap(find.byTooltip('Close'));
    await settle();
    expect(find.text('open'), findsOneWidget);

    await tester.tap(find.text('open'));
    await settle();
    await tester.enterText(find.byType(TextField).first, 'Copenhagen');
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await settle();
    await tester.tap(find.text('Keep editing'));
    await settle();
    expect(find.text('Copenhagen'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await settle();
    await tester.tap(find.text('Discard'));
    await settle();
    expect(find.text('open'), findsOneWidget);
    expect(find.text('Copenhagen'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
