import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:event_counter/features/settings/screens/notification_times_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show event;
import '../classic_app.dart';

/// States that test/layout_test.dart does not get to: long counts, the dialog
/// for a widget, and reminders that are on. An overflow fails the test.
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
      'event in ${unit.name}': (WidgetTester tester, Size size) async {
        await eventsBox.put('born', born(unit));
        await showScreen(tester, const EventPage(id: 'born'), size: size);
        await scrollThrough(tester);
      },
    for (final LookLayout layout in LookLayout.values)
      'board as ${layout.name}': (WidgetTester tester, Size size) async {
        await Hive.box<dynamic>(HiveBoxes.settings)
            .put('look_layout_classic', layout.name);
        final DateTime now = DateTime.now();
        await eventsBox.putAll(<String, EventModel>{
          'born': born(EventCountUnit.days),
          'later': event('later')
              .copyWith(date: DateTime(now.year, now.month, now.day + 50)),
        });
        await showScreen(tester, const LookHome(), size: size);
        await scrollThrough(tester);
      },
    'widget dialog': (WidgetTester tester, Size size) async {
      await showScreen(
          tester, EventWidgetDialog(event: born(EventCountUnit.days)),
          size: size);
      await scrollThrough(tester);
    },
    'reminders': (WidgetTester tester, Size size) async {
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('habit_reminder_minute', 20 * 60);
      await showScreen(tester, const NotificationsScreen(), size: size);
      await scrollThrough(tester);
    },
    'times of notifications': (WidgetTester tester, Size size) async {
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('habit_reminder_minute', 20 * 60);
      await showScreen(tester, const NotificationTimesScreen(), size: size);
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

  for (final (String name, Widget page) in <(String, Widget)>[
    for (final LookLayout layout in LookLayout.values)
      (layout.name, const LookHome()),
    ('search', const SearchPage()),
  ]) {
    testWidgets('$name fits with large text on Android 14', (tester) async {
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('look_layout_classic', name);
      await eventsBox.putAll(<String, EventModel>{
        'born': born(EventCountUnit.days),
        'later': event('later', title: 'A long summer trip to Copenhagen'),
      });
      await showScreen(
        tester,
        Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const _AndroidText()),
            child: page,
          ),
        ),
        size: const Size(360, 740),
      );
      await scrollThrough(tester);
      await closeApp(tester);
    });
  }
}

/// Android 14 and later at the largest text size: big text grows less.
class _AndroidText extends TextScaler {
  const _AndroidText();

  static const List<(double, double)> _sizes = <(double, double)>[
    (8, 16),
    (10, 20),
    (12, 24),
    (14, 26),
    (18, 30),
    (20, 34),
    (24, 36),
    (30, 38),
    (100, 100),
  ];

  @override
  double scale(double fontSize) {
    if (fontSize <= 8) return fontSize * 2;
    if (fontSize >= 100) return fontSize;
    final int i = _sizes.indexWhere(((double, double) s) => fontSize <= s.$1);
    final (double fromA, double toA) = _sizes[i - 1];
    final (double fromB, double toB) = _sizes[i];
    return toA + (toB - toA) * (fontSize - fromA) / (fromB - fromA);
  }

  @override
  double get textScaleFactor => 2;
}
