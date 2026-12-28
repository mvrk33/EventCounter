import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/screens/add_edit_event_screen.dart';
import 'package:event_counter/features/events/screens/home_screen.dart';
import 'package:event_counter/features/events/widgets/event_detail_modal.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/fake_devices.dart' show event;
import '../../classic_app.dart';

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

void main() {
  useClassicApp();

  setUp(() => eventsBox.putAll(<String, EventModel>{
        'a': event('a', title: 'Alpha'),
        'b': event('b', title: 'Beta'),
      }));

  final Finder search = find.byType(TextField);

  testWidgets('a search is still shown after changing the look and back',
      (tester) async {
    await showScreen(tester, const LookHome());
    await tester.enterText(search, 'alp');
    await settleApp(tester);
    await tapText(tester, 'Settings');
    await tapText(tester, 'Sticker fun');
    expect(find.byType(HomeScreen), findsNothing);
    await tapText(tester, 'Classic');
    await tapText(tester, 'Board');
    expect(find.text('Beta'), findsNothing);
    expect(tester.widget<TextField>(search).controller!.text, 'alp');

    await tester.tap(find.byIcon(Icons.close_rounded));
    await settleApp(tester);
    expect(find.text('Beta'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('clearing the search right after typing clears it',
      (tester) async {
    await showScreen(tester, const HomeScreen());
    await tester.enterText(search, 'alp');
    await settleApp(tester);
    await tester.enterText(search, 'alph');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.close_rounded));
    await settleApp(tester);
    expect(find.text('Beta'), findsOneWidget);
    await closeApp(tester);
  });

  EventModel inDays(int days, EventModel event) {
    final DateTime now = DateTime.now();
    return event.copyWith(date: DateTime(now.year, now.month, now.day + days));
  }

  for (final (String label, Type opened) in <(String, Type)>[
    ('Edit', AddEditEventScreen),
    ('Delete event', AlertDialog),
    ('Widget', EventWidgetDialog),
  ]) {
    testWidgets('$label works after unpinning the only pinned event',
        (tester) async {
      await eventsBox.put(
          'a', event('a', title: 'Alpha').copyWith(isPinned: true));
      await showScreen(tester, const HomeScreen());
      await tapText(tester, 'Alpha');
      await tester.tap(find.byTooltip('Unpin'));
      await settleApp(tester);
      expect(find.text('📌 PINNED'), findsNothing);
      await tester.tap(find.descendant(
          of: find.byType(EventDetailModal),
          matching: find.textContaining(label)));
      await settleApp(tester);
      expect(find.byType(EventDetailModal), findsNothing);
      expect(find.byType(opened), findsOneWidget);
      await closeApp(tester);
    });
  }

  RenderParagraph paragraph(WidgetTester tester, Finder text) =>
      tester.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)));

  /// Nothing of the text is cut off or on another line.
  void expectOneFullLine(WidgetTester tester, Finder text) {
    final RenderParagraph p = paragraph(tester, text);
    expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(1000)));
  }

  testWidgets('the title of a pinned event can be read on a small phone',
      (tester) async {
    await eventsBox.clear();
    await eventsBox.put(
        'p',
        inDays(20, event('p', title: 'Our wedding'))
            .copyWith(category: 'Anniversary', isPinned: true));
    await showScreen(tester, const HomeScreen(), size: const Size(320, 1600));
    // Also on the card with the next event.
    expectOneFullLine(tester, find.text('Our wedding').last);
    expect(find.text('Anniversary'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the day and the date are not broken', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await showScreen(tester, const HomeScreen(), size: const Size(320, 1600));
    final DateTime now = DateTime.now();
    expectOneFullLine(tester, find.text(DateFormat('EEEE').format(now)));
    expectOneFullLine(
        tester, find.text(DateFormat('MMMM d').format(now).toUpperCase()));
    await closeApp(tester);
  });

  for (final (String name, TextScaler scaler) in <(String, TextScaler)>[
    ('large text', const TextScaler.linear(2)),
    ('large text on Android 14', const _AndroidText()),
  ]) {
    testWidgets('search, insights and grid have room for $name',
        (tester) async {
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('board_view_mode_v1', BoardViewMode.grid.name);
      const String long = 'A long summer trip to Copenhagen with everybody';
      await eventsBox.clear();
      await eventsBox.put(
          'a', inDays(3, event('a', title: long)).copyWith(isPinned: true));
      await showScreen(
        tester,
        Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: scaler),
            child: const HomeScreen(),
          ),
        ),
        // An overflow of the card in the grid fails the test.
        size: const Size(360, 1800),
      );
      // Two lines on the card with the next event.
      final RenderParagraph title = paragraph(tester, find.text(long).first);
      expect(title.size.height,
          greaterThanOrEqualTo(title.getMinIntrinsicHeight(title.size.width)));

      await tester.enterText(search, 'trip');
      await tester.pump();
      final RenderEditable field = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      expect(
          field.size.height, greaterThanOrEqualTo(field.preferredLineHeight));
      await closeApp(tester);
    });
  }

  testWidgets('the icon and the milestones follow the count', (tester) async {
    await eventsBox.clear();
    await eventsBox.putAll(<String, EventModel>{
      'past': inDays(-3, event('past', title: 'Past')),
      'ahead': inDays(100, event('ahead', title: 'Ahead'))
          .copyWith(mode: EventMode.countup),
    });
    await showScreen(tester, const HomeScreen());
    for (final (String count, IconData icon) in <(String, IconData)>[
      ('3 days since', Icons.trending_up_rounded),
      ('100 days left', Icons.schedule_rounded),
    ]) {
      // Next to the count.
      final Finder row =
          find.ancestor(of: find.text(count), matching: find.byType(Row)).first;
      expect(
          find.descendant(of: row, matching: find.byIcon(icon)), findsOneWidget,
          reason: count);
    }
    expect(find.text('MILESTONE'), findsNothing);

    await eventsBox.put('past', inDays(-100, eventsBox.get('past')!));
    await settleApp(tester);
    expect(find.text('100 Days Since'), findsOneWidget);
    await closeApp(tester);
  });
}
