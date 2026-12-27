import 'dart:io';

import 'package:daymark/core/hive_boxes.dart';
import 'package:daymark/features/events/models/event_model.dart';
import 'package:daymark/features/events/screens/home_screen.dart';
import 'package:daymark/features/habits/models/habit_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() {
  testWidgets('empty board renders the header and empty state',
      (WidgetTester tester) async {
    late Directory dir;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('daymark_test');
      Hive.init(dir.path);
      Hive.registerAdapter(EventModelAdapter());
      Hive.registerAdapter(HabitModelAdapter());
      await Hive.openBox<EventModel>(HiveBoxes.events);
      await Hive.openBox<HabitModel>(HiveBoxes.habits);
      await Hive.openBox<dynamic>(HiveBoxes.settings);
      await Hive.openBox<dynamic>(HiveBoxes.syncMeta);
    });
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: HomeScreen())),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(find.text('No events yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    // Fonts load in the background and must not finish after the test.
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
  });
}
