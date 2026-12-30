import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/looks/views/scenery.dart';
import 'package:event_counter/features/looks/views/star_tools.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// The large card of Classic: the words on it, and the scenery behind them.
void main() {
  final DateTime now = DateTime.now();

  EventModel event(String title, int days, {bool isPinned = false}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'category': 'Other',
        'isPinned': isPinned,
        'date':
            DateTime(now.year, now.month, now.day + days).toIso8601String(),
      });

  Future<void> show(WidgetTester tester, EventModel? event,
      {required double width,
      required double textSize,
      Brightness brightness = Brightness.light,
      bool hasDots = false,
      bool hasTools = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
      theme: AppLook.classic.theme(brightness, const LookColours()),
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 892), textScaler: TextScaler.linear(textSize)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (BuildContext context) =>
                  (AppLook.classic.views as QuietViews).star(
                context,
                QuietStar(
                  art: event == null
                      ? SceneArt.empty(brightness)
                      : SceneArt.of(event, brightness),
                  event: event,
                  title: event?.title ?? 'What are you looking forward to?',
                  text: event == null
                      ? 'A birthday, a trip, or days since something that '
                          'matters.'
                      : 'Wednesday 30 September\n2 years 2 months 5 days',
                  scale: starScale(context, sides: 32),
                  onCount: hasTools && event != null ? () {} : null,
                  corner: hasTools && event != null
                      ? cornerOf(context, event)
                      : const <Widget>[],
                ),
              ),
            ),
          ),
        ),
      ),
    )));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
  }

  Scenery sceneryOf(WidgetTester tester) =>
      tester.widget<SceneryBackdrop>(find.byType(SceneryBackdrop)).scenery;

  /// That the scenery knows where the words are, and keeps away from them.
  void check(WidgetTester tester, String why) {
    expect(tester.takeException(), isNull, reason: why);
    final Scenery scenery = sceneryOf(tester);
    final Rect card = tester.getRect(find.byType(SceneryBackdrop));
    expect(scenery.size, card.size, reason: why);
    for (final Element e in find.byType(RichText).evaluate()) {
      final Rect words = tester.getRect(find.byWidget(e.widget));
      if (find
          .ancestor(
              of: find.byWidget(e.widget), matching: find.byType(ShareButton))
          .evaluate()
          .isNotEmpty) {
        // The sign of the button for sharing: nothing is behind it.
        for (final SceneryPicture picture in scenery.pictures) {
          expect(picture.place.shift(card.topLeft).overlaps(words), isFalse,
              reason: '$why: ${picture.name}');
        }
        continue;
      }
      expect(card.contains(words.topLeft) && card.contains(words.bottomRight),
          isTrue,
          reason: why);
      expect(
          scenery.words.any((Rect known) {
            final Rect place = known.shift(card.topLeft).inflate(2.5);
            return place.contains(words.topLeft) &&
                place.contains(words.bottomRight);
          }),
          isTrue,
          reason: '$why: ${words.shift(-card.topLeft)} is not in one of '
              '${scenery.words}');
      for (final SceneryPicture picture in scenery.pictures) {
        expect(picture.place.shift(card.topLeft).overlaps(words), isFalse,
            reason: '$why: ${picture.name}');
      }
    }
  }

  testWidgets('the scenery never touches the words',
      (WidgetTester tester) async {
    for (final (double width, bool hasTools) in const <(double, bool)>[
      (320, false), (412, false), (640, false), //
      (320, true), (390, true), (640, true),
    ]) {
      // Of one digit up to six.
      for (final int days in <int>[0, 7, 44, 365, 4000, 145000]) {
        for (final double textSize in <double>[1, 1.3, 2]) {
          for (final String title in <String>[
            'Wedding',
            "Mum's birthday",
            'A long summer weekend in Copenhagen with the whole family',
          ]) {
            await show(tester, event(title, days, isPinned: days == 44),
                width: width,
                textSize: textSize,
                hasDots: days == 7,
                hasTools: hasTools,
                brightness: days == 365 ? Brightness.dark : Brightness.light);
            final String why = '$title $width $days $textSize $hasTools';
            check(tester, why);
            // With text of the usual size there is always room for a birthday
            // cake.
            if (textSize == 1 && title.contains('birthday')) {
              expect(
                  sceneryOf(tester)
                      .pictures
                      .any((SceneryPicture p) => p.name == 'birthday_cake'),
                  isTrue,
                  reason: why);
            }
          }
        }
      }
    }
  });

  testWidgets('without an event all of the words are there, and a picture',
      (WidgetTester tester) async {
    for (final double width in <double>[320, 412, 640]) {
      for (final double textSize in <double>[1, 1.3, 2]) {
        await show(tester, null, width: width, textSize: textSize);
        check(tester, '$width $textSize');
        expect(
            tester
                .widget<QuietName>(find.byType(QuietName))
                .maxLines,
            isNull);
        expect(sceneryOf(tester).pictures, isNotEmpty,
            reason: '$width $textSize');
      }
    }
  });

  testWidgets('a milestone has a medal beside its number',
      (WidgetTester tester) async {
    final EventModel own = event('Our wedding', -990);
    final Finder medal = find.byWidgetPredicate(
        (Widget w) => w is FluentPicture && w.name == SceneArt.medal);
    for (final double textSize in <double>[1, 2]) {
      await show(tester, own, width: 360, textSize: textSize);
      expect(medal, findsNothing);
      await show(tester, milestoneEvent(own, milestonesOf(own, now).first),
          width: 360, textSize: textSize);
      check(tester, 'medal $textSize');
      expect(medal, findsOneWidget);
      final Rect place = tester.getRect(medal);
      final Offset card = tester.getTopLeft(find.byType(SceneryBackdrop));
      for (final SceneryPicture picture in sceneryOf(tester).pictures) {
        expect(picture.place.shift(card).overlaps(place), isFalse);
      }
    }
  });
}
