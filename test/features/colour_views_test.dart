import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/views/colour_views.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart';

/// What only Full colour does. The rest is in quiet_views_test.dart.
void main() {
  useClassicApp();
  const ColourViews views = ColourViews();
  final DateTime now = DateTime.now();

  EventModel event(String title, int days) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': 'Other',
        'emoji': '',
      });

  Future<void> show(WidgetTester tester, List<EventModel> events) async {
    await tester.runAsync(() async {
      for (final EventModel event in events) {
        await eventsBox.put(event.id, event);
      }
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put(lookSettingKey, AppLook.colour.name);
    });
    await showScreen(tester, const LookHome(), size: const Size(412, 892));
    expect(tester.takeException(), isNull);
  }

  Color? plus(WidgetTester tester) => tester
      .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add_rounded))
      .style
      ?.backgroundColor
      ?.resolve(<WidgetState>{});

  /// Behind the name of the shown event.
  Color band(WidgetTester tester, String title) => tester
      .widget<ColoredBox>(find
          .ancestor(
              of: find.descendant(
                  of: find.byType(StarReel), matching: find.text(title)),
              matching: find.byType(ColoredBox))
          .first)
      .color;

  testWidgets('the picture fills the top, and its colour is that of the button',
      (WidgetTester tester) async {
    await show(tester, <EventModel>[
      event('Birthday', 3),
      event('Wedding', 5),
      event('Exam', 9),
    ]);
    expect(tester.getRect(find.byType(StarReel)).topLeft, Offset.zero);
    expect(tester.getSize(find.byType(StarReel)).width, 412);
    expect(plus(tester), band(tester, 'Birthday'));
    final Color first = plus(tester)!;
    await tester.fling(find.byType(StarReel), const Offset(-200, 0), 1200);
    await settleApp(tester);
    expect(plus(tester), band(tester, 'Wedding'));
    expect(plus(tester), isNot(first));
    await closeApp(tester);
  });

  testWidgets('the day stands in the sky, and on it over the list',
      (WidgetTester tester) async {
    await show(tester, <EventModel>[
      for (int i = 1; i < 20; i++) event('Birthday $i', i),
    ]);
    final Finder day = find.text(DateFormat('EEEE d MMMM').format(now));
    Color behind() => tester
        .widget<Material>(
            find.ancestor(of: day, matching: find.byType(Material)).first)
        .color!;
    final Color sky =
        SceneArt.of(event('Birthday 1', 1), Brightness.light).colors.sky;
    expect(behind().a, 0);
    await tester.dragFrom(const Offset(200, 700), const Offset(0, -600));
    await settleApp(tester);
    expect(behind(), sky);
    await closeApp(tester);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('white can be read on every band: ${brightness.name}',
        (WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        theme: AppLook.colour.theme(brightness),
        home: Builder(builder: (BuildContext c) {
          context = c;
          return const SizedBox();
        }),
      ));
      final LookStyle style = views.style(brightness);
      const List<String> titles = <String>[
        'Something', 'Birthday', 'Flight', 'Beach', 'Concert', 'Exam', //
        'Football', 'Garden', 'New house', 'Wedding', 'Office', 'Salary', //
        'Dog', 'Cat', 'Dinner', 'Christmas', 'Fireworks', 'Car', //
      ];
      for (final EventModel? e in <EventModel?>[
        null,
        for (final String title in titles) event(title, 3),
      ]) {
        final Color band = (views.star(
          context,
          QuietStar(art: views.art(context, e), title: '', scale: 1),
        ) as ColoredBox)
            .color;
        expect(contrast(Colors.white, band), greaterThanOrEqualTo(4.5),
            reason: e?.title);
        final QuietMarks marks = views.marks(context, e);
        expect(contrast(marks.chosen, style.card), greaterThanOrEqualTo(4.5),
            reason: e?.title);
        expect(contrast(marks.plus, style.card), greaterThanOrEqualTo(3),
            reason: e?.title);
        expect(contrast(marks.onPlus, marks.plus), greaterThanOrEqualTo(3),
            reason: e?.title);
      }
      await settleApp(tester);
    });
  }
}
