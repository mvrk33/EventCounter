import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final AppLook look in AppLook.values) {
    testWidgets('the bar has a picture for each page: ${look.name}',
        (WidgetTester tester) async {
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
        // Always all of them, whatever page is open.
        expect(
            <String>[
              for (final FluentPicture picture in tester
                  .widgetList<FluentPicture>(find.byType(FluentPicture)))
                picture.name,
            ],
            tabPictures.values.toList());
      }

      // Only the word says which page is open.
      int weightOf(String word) =>
          tester.widget<Text>(find.text(word)).style!.fontWeight!.value;

      await show(LookPage.today);
      expect(weightOf('Events'), greaterThan(weightOf('Habits')));
      final Rect word = tester.getRect(find.text('Habits'));
      await tester.tap(find.text('Habits'));
      expect(asked, LookPage.habits);
      await show(LookPage.habits);
      expect(weightOf('Habits'), greaterThan(weightOf('Events')));
      // Only its weight changes, nothing moves.
      expect(tester.getCenter(find.text('Habits')),
          within(distance: 2, from: word.center));

      await show(LookPage.today, accent: const Tint(230, 80));
      await show(LookPage.today, size: const Size(740, 340));
      await show(LookPage.today, size: const Size(320, 640));
    });
  }
}
