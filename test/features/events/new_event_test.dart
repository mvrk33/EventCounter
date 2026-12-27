import 'dart:typed_data';

import 'package:daymark/core/hive_boxes.dart';
import 'package:daymark/features/events/models/event_model.dart';
import 'package:daymark/features/events/models/suggestion_result.dart';
import 'package:daymark/features/events/screens/add_edit_event_screen.dart';
import 'package:daymark/features/events/utils/suggestion_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('suggestions count in days and repeat only what comes back', () {
    final SuggestionResult birthday =
        SuggestionEngine.analyze("Mum's birthday")!;
    expect(birthday.suggestedCountUnit, EventCountUnit.days);
    expect(birthday.suggestedRecurrence, EventRecurrence.yearly);
    expect(SuggestionEngine.analyze('Wedding')!.suggestedRecurrence,
        EventRecurrence.once);
    expect(SuggestionEngine.analyze('Wedding anniversary')!.suggestedRecurrence,
        EventRecurrence.yearly);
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
