import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/screens/add_edit_event_screen.dart';
import 'package:event_counter/features/events/screens/home_screen.dart';
import 'package:event_counter/features/events/widgets/event_detail_modal.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show event;
import '../classic_app.dart';

/// States that test/layout_test.dart does not get to: long counts, an opened
/// suggestion and opened panels. An overflow fails the test.
void main() {
  useClassicApp();

  EventModel born(EventCountUnit unit) =>
      event('born', title: 'I was born').copyWith(
          date: DateTime(1990, 5, 14),
          mode: EventMode.countup,
          countUnit: unit,
          category: 'Family gatherings and reunions',
          isPinned: true);

  Future<void> scrollThrough(WidgetTester tester) async {
    final ScrollPosition position =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo((position.pixels + 250)
          .clamp(0, position.maxScrollExtent)
          .toDouble());
      await settleApp(tester);
    }
  }

  final Map<String, Future<void> Function(WidgetTester, Size)> screens =
      <String, Future<void> Function(WidgetTester, Size)>{
    for (final EventCountUnit unit in EventCountUnit.values)
      'details in ${unit.name}': (WidgetTester tester, Size size) async {
        await showScreen(
            tester, Material(child: EventDetailModal(event: born(unit))),
            size: size);
        await scrollThrough(tester);
      },
    for (final BoardViewMode view in BoardViewMode.values)
      'board as ${view.name}': (WidgetTester tester, Size size) async {
        await Hive.box<dynamic>(HiveBoxes.settings)
            .put('board_view_mode_v1', view.name);
        final DateTime now = DateTime.now();
        await eventsBox.putAll(<String, EventModel>{
          'born': born(EventCountUnit.days),
          'later': event('later')
              .copyWith(date: DateTime(now.year, now.month, now.day + 50)),
        });
        await showScreen(tester, const HomeScreen(), size: size);
        await tester.drag(
            find.byType(CustomScrollView).first, const Offset(0, -500));
        await settleApp(tester);
        await tester.tap(find.byIcon(Icons.tune_rounded));
        await settleApp(tester);
        await scrollThrough(tester);
      },
    'suggestion and advanced options': (WidgetTester tester, Size size) async {
      await showScreen(tester, const AddEditEventScreen(), size: size);
      await tester.enterText(
          find.byType(TextField).first, 'Birthday dinner party tomorrow');
      await settleApp(tester);
      await tapText(tester, 'Tap Apply to auto-fill · Every year · Tomorrow');
      expect(find.text('SWAP EMOJI'), findsOneWidget);
      await tapText(tester, 'Apply');
      final ScrollPosition position =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      while (find.text('Advanced options').evaluate().isEmpty) {
        position.jumpTo(position.pixels + 200);
        await tester.pump();
      }
      await tapText(tester, 'Advanced options');
      await scrollThrough(tester);
    },
    'widget dialog': (WidgetTester tester, Size size) async {
      await showScreen(
          tester, EventWidgetDialog(event: born(EventCountUnit.days)),
          size: size);
      await scrollThrough(tester);
    },
    'alerts': (WidgetTester tester, Size size) async {
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('habit_reminder_minute', 20 * 60);
      await showScreen(tester, const NotificationsScreen(), size: size);
      await scrollThrough(tester);
    },
  };

  for (final (Size size, double textScale) in <(Size, double)>[
    (const Size(320, 568), 1),
    (const Size(320, 568), 2),
    (const Size(360, 640), 1),
    (const Size(360, 640), 1.3),
    (const Size(360, 740), 2),
  ]) {
    for (final MapEntry<String,
        Future<void> Function(WidgetTester, Size)> screen in screens.entries) {
      testWidgets(
          '${screen.key} fits: ${size.width.round()} wide, text $textScale',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await screen.value(tester, size);
        await closeApp(tester);
      });
    }
  }
}
