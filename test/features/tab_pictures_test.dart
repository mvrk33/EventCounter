import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/tab_pictures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  double contrast(Color a, Color b) {
    final double x = a.computeLuminance() + 0.05;
    final double y = b.computeLuminance() + 0.05;
    return x > y ? x / y : y / x;
  }

  for (final AppLook look in AppLook.values) {
    testWidgets('the bar has a picture for each page, one in colour: '
        '${look.name}', (WidgetTester tester) async {
      LookPage? asked;
      Future<void> show(LookPage page, {Tint? accent, Size? size}) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size ?? const Size(360, 740);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: look.theme(Brightness.light, LookColours(accent: accent)),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              bottomNavigationBar: MediaQuery.withClampedTextScaling(
                minScaleFactor: 1.3,
                child: look.views.navBar(context,
                    page: page,
                    onPage: (LookPage page) => asked = page,
                    onAdd: () {}),
              ),
            ),
          ),
        ));
        await tester.runAsync(GoogleFonts.pendingFonts);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      TabColors colorsOf(LookPage page) => (tester
              .widget<CustomPaint>(find.descendant(
                  of: find.byWidgetPredicate(
                      (Widget w) => w is TabPicture && w.page == page),
                  matching: find.byType(CustomPaint)))
              .painter! as TabPainter)
          .colors;

      await show(LookPage.today);
      expect(find.byType(TabPicture), findsNWidgets(4));
      final TabColors open = colorsOf(LookPage.today);
      final TabColors closed = colorsOf(LookPage.habits);
      expect(open.main, const Color(0xFFE5562E));
      expect(closed, colorsOf(LookPage.settings));
      expect(closed.main, isNot(open.main));
      // Seen as well as the words.
      expect(contrast(closed.main, closed.bar), greaterThan(3));
      expect(contrast(open.main, open.bar), greaterThan(3));

      final Rect word = tester.getRect(find.text('Habits'));
      await tester.tap(find.text('Habits'));
      expect(asked, LookPage.habits);
      await show(LookPage.habits);
      expect(colorsOf(LookPage.habits).main, open.main);
      expect(colorsOf(LookPage.today).main, closed.main);
      // Only its weight changes, nothing moves.
      expect(tester.getCenter(find.text('Habits')),
          within(distance: 2, from: word.center));

      await show(LookPage.today, accent: const Tint(230, 80));
      expect(colorsOf(LookPage.today).main, isNot(open.main));
      expect(contrast(colorsOf(LookPage.today).main, open.bar), greaterThan(2.5));

      await show(LookPage.today, size: const Size(740, 340));
      expect(find.byType(TabPicture), findsNWidgets(4));
      await show(LookPage.today, size: const Size(320, 640));
    });
  }
}
