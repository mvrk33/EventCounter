import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/views/event_row.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/main_picture.dart';
import 'package:event_counter/features/looks/views/main_top.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart';

/// What the look "Night" has of its own. The phone is light in all tests.
void main() {
  useClassicApp();
  final DateTime now = DateTime.now();
  final LookStyle style = AppLook.night.views.style(Brightness.light);

  EventModel event(String title, int days, int color) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': 'Travel',
        'emoji': '⭐',
        'color': color,
      });

  // Black, dark blue, dark green, white, yellow and red; one with five digits.
  final List<EventModel> events = <EventModel>[
    event('Star', 3, 0xFF000000),
    event('Navy', 15, 0xFF0A0A40),
    event('Forest', 11, 0xFF0B3010),
    event('Snow', 40, 0xFFFFFFFF),
    event('Sun', 41, 0xFFFFFF00),
    event(
        'The first people on the moon, seen by the family', -20981, 0xFF8B0000),
  ];

  Future<void> show(WidgetTester tester, Widget page,
      {LookLayout layout = LookLayout.list,
      Size size = const Size(412, 2400)}) async {
    await tester.runAsync(() async {
      for (final EventModel event in events) {
        await eventsBox.put(event.id, event);
      }
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      await settings.put(lookSettingKey, AppLook.night.name);
      await settings.put('look_layout_night', layout.name);
    });
    await showScreen(tester, page, size: size);
    expect(tester.takeException(), isNull);
  }

  test('is dark by day too', () {
    final ThemeData theme = AppLook.night.theme(Brightness.light);
    expect(theme.brightness, Brightness.dark);
    expect(theme, same(AppLook.night.theme(Brightness.dark)));
    expect(theme.scaffoldBackgroundColor, style.ground);
  });

  testWidgets('the sky of the picture is the page',
      (WidgetTester tester) async {
    await show(tester, const LookHome());
    for (final TopSkin skin in tester
        .widget<MainPicture>(find.byType(MainPicture))
        .skins) {
      expect(skin.art.night, isTrue);
      expect(skin.ground, style.ground);
      expect(contrast(skin.number!, style.ground), greaterThanOrEqualTo(4.5));
    }
    // Up to the top and to both sides.
    expect(tester.getTopLeft(find.byType(MainTop)), Offset.zero);
    expect(tester.getSize(find.byType(StarReel)).width, 412);
    await closeApp(tester);
  });

  for (final LookLayout layout in LookLayout.values) {
    testWidgets('every number can be read: ${layout.name}',
        (WidgetTester tester) async {
      await show(tester, const LookHome(), layout: layout);
      final Finder numbers = find.descendant(
          of: find.byType(EventTap),
          matching: find.byWidgetPredicate((Widget w) =>
              w is Text &&
              w.style?.fontWeight == FontWeight.w700 &&
              RegExp(r'^\d+$').hasMatch(w.data ?? '')));
      final Color back = layout == LookLayout.cards ? style.card : style.ground;
      final Set<Color> colors = <Color>{
        for (final Text number in tester.widgetList<Text>(numbers))
          number.style!.color!,
      };
      // Each its own, apart from black and white which have none.
      expect(colors.length, greaterThanOrEqualTo(5));
      for (final Color color in colors) {
        expect(contrast(color, back), greaterThanOrEqualTo(4.5),
            reason: '$color');
      }
      await closeApp(tester);
    });
  }

  testWidgets('the names of a list are in one column, whatever the number',
      (WidgetTester tester) async {
    await show(tester, const LookHome());
    final Set<double> lefts = <double>{
      for (final Element e in find.byType(MainRow).evaluate())
        tester
            .getTopLeft(find.descendant(
                of: find.byWidget(e.widget), matching: find.byType(RowName)))
            .dx,
    };
    expect(lefts, hasLength(1));
    await closeApp(tester);
  });

  testWidgets('no dark words on the dark pages', (WidgetTester tester) async {
    for (final Widget page in <Widget>[
      const LookHome(),
      const EventPage(id: 'Star'),
      const EventFormPage(),
    ]) {
      await show(tester, page);
      final Iterable<RenderParagraph> texts =
          tester.renderObjectList<RenderParagraph>(find.byType(RichText));
      expect(texts.length, greaterThan(8));
      for (final RenderParagraph text in texts) {
        final Color? color = text.text.style?.color;
        // Dark words are only on the white buttons and choices.
        if (color == null || color == style.onAccent) continue;
        if (text.text.toPlainText() ==
            String.fromCharCode(Icons.share_outlined.codePoint)) {
          continue;
        }
        expect(contrast(color, style.card), greaterThanOrEqualTo(4.5),
            reason: '${page.runtimeType}: ${text.text.toPlainText()}');
      }
      await closeApp(tester);
    }
  });

  testWidgets('settings and habits are dark on a light phone',
      (WidgetTester tester) async {
    await show(tester, const LookHome());
    for (final String tab in <String>['Habits', 'Settings']) {
      await tapText(tester, tab);
      final BuildContext context = tester.element(find.text(tab).first);
      expect(Theme.of(context).brightness, Brightness.dark);
      expect(tester.takeException(), isNull);
    }
    await closeApp(tester);
  });
}
