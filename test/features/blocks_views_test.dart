import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/views/blocks_views.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart';

/// The look "Number blocks", and the bar below all looks.
void main() {
  useClassicApp();
  final DateTime now = DateTime.now();

  EventModel event(String title, int days) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': 'Birthday',
        'emoji': '🎂',
      });

  Future<void> show(
          WidgetTester tester, AppLook look, List<EventModel> events) =>
      tester.runAsync(() async {
        for (final EventModel event in events) {
          await eventsBox.put(event.id, event);
        }
        await Hive.box<dynamic>(HiveBoxes.settings)
            .put(lookSettingKey, look.name);
      });

  double contrast(Color a, Color b) {
    final double x = a.computeLuminance() + 0.05;
    final double y = b.computeLuminance() + 0.05;
    return x > y ? x / y : y / x;
  }

  for (final (Size size, double textScale) in const <(Size, double)>[
    (Size(412, 892), 1),
    (Size(320, 600), 1),
    (Size(320, 600), 2),
    (Size(640, 320), 2),
    (Size(1280, 800), 1),
  ]) {
    testWidgets('the plus is in the middle: $size, text $textScale',
        (WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // A cut-out at one side, as on a phone that lies on its side.
      tester.view.padding = const FakeViewPadding(left: 24);
      addTearDown(tester.view.resetPadding);
      for (final AppLook look in AppLook.values) {
        await show(tester, look, <EventModel>[event('Star', 3)]);
        await showScreen(tester, const LookHome(), size: size);
        expect(tester.getCenter(find.byTooltip('Add')).dx,
            moreOrLessEquals(size.width / 2, epsilon: 0.01),
            reason: look.name);
        for (final String label in <String>[
          'Events', 'Habits', 'Reminders', 'Settings', //
        ]) {
          // With what the bar makes of it if it is too wide for its place.
          expect(tester.getRect(find.text(label).last).height, greaterThan(13),
              reason: '${look.name}: $label');
        }
        expect(tester.takeException(), isNull);
        await closeApp(tester);
      }
    });
  }

  testWidgets('numbers of any length stay in their block',
      (WidgetTester tester) async {
    for (final int days in <int>[0, 7, 44, 400, 12345]) {
      await show(tester, AppLook.blocks,
          <EventModel>[
            event('Star', days),
            // Over, so that it has no milestones.
            event('Past', -12345).copyWith(createdAt: DateTime(1980)),
          ]);
      await showScreen(tester, const LookHome(), size: const Size(320, 1200));
      final Rect picture = tester.getRect(find.byType(StarReel));
      final Rect number = tester.getRect(find
          .descendant(
              of: find.byType(StarReel),
              matching: find.text(days == 0 ? 'Today' : '$days'))
          .first);
      expect(number.left, greaterThan(picture.left + 16));
      expect(number.right, lessThan(picture.width * 0.6), reason: '$days');
      expect(number.height, greaterThan(24), reason: '$days');
      expect(tester.getSize(find.text('days').last).width, lessThan(76));
      expect(tester.takeException(), isNull);
      await closeApp(tester);
    }
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('numbers can be read on every colour: ${brightness.name}',
        (WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        theme: AppLook.blocks.theme(brightness),
        home: Builder(builder: (BuildContext c) {
          context = c;
          return const SizedBox();
        }),
      ));
      for (int r = 0; r < 256; r += 51) {
        for (int g = 0; g < 256; g += 51) {
          for (int b = 0; b < 256; b += 51) {
            final Color block =
                BlocksViews.blockColor(context, r << 16 | g << 8 | b);
            expect(contrast(LookStyle.of(context).ink, block),
                greaterThanOrEqualTo(4.5),
                reason: '$r $g $b');
          }
        }
      }
      await settleApp(tester);
    });
  }

  testWidgets('what an exact count has besides does not join a milestone',
      (WidgetTester tester) async {
    final EventModel wedding = event('Our wedding', -600)
        .copyWith(category: 'Anniversary', createdAt: now, emoji: '💍');
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppLook.blocks.theme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => const BlocksViews().eventRow(
                context,
                milestoneEvent(wedding, milestoneOf(wedding, '1000 days')!),
                () {}),
          ),
        ),
      ),
    ));
    DateHelpers.countIn = CountIn.exact;
    addTearDown(() => DateHelpers.countIn = CountIn.days);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppLook.blocks.theme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => const BlocksViews().eventRow(
                context,
                milestoneEvent(wedding, milestoneOf(wedding, '1000 days')!),
                () {}),
          ),
        ),
      ),
    ));
    expect(
        find.textContaining(RegExp(r'1000 days, \w{3} \d'), findRichText: true),
        findsOneWidget);
    expect(
        find.textContaining(RegExp(r', in 1 year 1 month'), findRichText: true),
        findsOneWidget);
    await closeApp(tester);
  });
}
