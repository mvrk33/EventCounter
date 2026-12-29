import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_tools.dart';
import 'package:event_counter/features/looks/row_words.dart';
import 'package:event_counter/features/looks/views/event_row.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart' show contrast;

/// The rows of the lists: a tile with the picture, the words and the number.
void main() {
  final DateTime now = DateTime.now();

  EventModel event(String title, int days,
          [Map<String, dynamic> more = const <String, dynamic>{}]) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'emoji': '🎂',
        'color': 0xFFA8327D,
        'mode': days < 0 ? 'countup' : 'countdown',
        'date':
            DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'createdAt': now.toIso8601String(),
        ...more,
      });

  /// [birthday] of somebody who was born [years] ago, in [days].
  EventModel birthday(int years, int days) =>
      event("Mum's birthday", days, <String, dynamic>{
        'category': 'Birthday',
        'recurrence': 'yearly',
        'date': DateTime(now.year - years, now.month, now.day + days)
            .toIso8601String(),
      });

  Future<void> show(WidgetTester tester, EventModel event,
      {AppLook look = AppLook.classic,
      Brightness brightness = Brightness.light,
      double width = 390,
      double textSize = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: look.theme(brightness, const LookColours()),
      home: MediaQuery(
        data: MediaQueryData(
            size: Size(width, 800), textScaler: TextScaler.linear(textSize)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (BuildContext context) =>
                  (look.views as QuietViews).eventRow(context, event, () {}),
            ),
          ),
        ),
      ),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  test('the words say what an event is, and keep its name plain', () {
    final int next = birthday(60, 6).nextOccurrenceDate.year;
    expect(rowWords(birthday(60, 6)),
        (title: "Mum's birthday", about: 'turns ${next - birthday(60, 6).date.year}'));
    // The year is that of when it was written down.
    expect(rowWords(birthday(0, 6)).about, isNull);
    // Only a birthday has an age, and not one that counts the days since.
    expect(
        ageLabel(birthday(60, 6).copyWith(
            title: 'Our wedding', category: 'Anniversary')),
        isNull);
    expect(ageLabel(birthday(60, 6).copyWith(mode: EventMode.countup)), isNull);
    final EventModel own = event('Our wedding', -990);
    expect(rowWords(nextMilestones(<EventModel>[own], now).single),
        (title: 'Our wedding', about: '1000 days'));
    expect(rowWords(event('Goa trip', 9)), (title: 'Goa trip', about: null));
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('a milestone has its medal and its date: ${look.name}',
        (WidgetTester tester) async {
      final EventModel own = event('Our wedding', -990);
      final EventModel next = nextMilestones(<EventModel>[own], now).single;
      await show(tester, next, look: look);
      expect(find.text('Our wedding'), findsOneWidget);
      expect(find.text('1000 days, ${quietDate(next, 'EEE d MMM')}'),
          findsOneWidget);
      expect(
          find.byWidgetPredicate(
              (Widget w) => w is FluentPicture && w.name == SceneArt.medal),
          findsOneWidget);
      // Screen readers hear all of it as one sentence.
      final SemanticsHandle semantics = tester.ensureSemantics();
      expect(
          find.bySemanticsLabel(RegExp('^1000 days: Our wedding, 10 days to go')),
          findsOneWidget);
      semantics.dispose();
    });

    for (final Brightness brightness in Brightness.values) {
      testWidgets('every number can be read: ${look.name} ${brightness.name}',
          (WidgetTester tester) async {
        for (final int color in <int>[
          0xFF000000, 0xFFFFFFFF, 0xFFFFFF00, 0xFF1E2A78, 0xFFA8327D, //
        ]) {
          for (final int days in <int>[0, 12]) {
            await show(tester, event('A', days, <String, dynamic>{'color': color}),
                look: look, brightness: brightness);
            final String number = days == 0 ? 'Today' : '12';
            final Element text = find.text(number).evaluate().single;
            final Color ink = (text.widget as Text).style!.color!;
            Color? behind;
            text.visitAncestorElements((Element e) {
              behind = switch (e.widget) {
                Container(decoration: ShapeDecoration(:final Color? color)) =>
                  color,
                Container(decoration: BoxDecoration(:final Color? color)) =>
                  color,
                Material(
                  type: != MaterialType.transparency,
                  :final Color? color
                ) =>
                  color,
                _ => null,
              };
              return behind == null;
            });
            // On the card of the list, which is not here.
            if (find.ancestor(
                        of: find.text(number), matching: find.byType(RowLabel))
                    .evaluate()
                    .isEmpty &&
                look != AppLook.tiles &&
                look != AppLook.blocks) {
              behind = LookStyle.of(text).card;
            }
            expect(contrast(ink, behind!), greaterThanOrEqualTo(4.5),
                reason: '${look.name} $color $days');
          }
        }
      });
    }
  }

  testWidgets('a long name takes two lines, a little too long only dots',
      (WidgetTester tester) async {
    int linesOf(String name) {
      final RenderParagraph text =
          tester.renderObject<RenderParagraph>(find.descendant(
              of: find.text(name), matching: find.byType(RichText)));
      return (text.size.height / 19).round();
    }

    const String short = "Mum's birthday";
    const String long =
        'A long summer weekend in Copenhagen with the whole family';
    await show(tester, event(short, 12));
    expect(linesOf(short), 1);
    await show(tester, event(long, 12));
    expect(linesOf(long), 2);
    // With large text all of it is there, and the pin too.
    await show(tester, event(long, 12, <String, dynamic>{'isPinned': true}),
        width: 320, textSize: 2);
    expect(tester.widget<Text>(find.text(long)).maxLines, isNull);
    for (final double textSize in <double>[1, 1.3, 2]) {
      await show(tester, event(long, 12, <String, dynamic>{'isPinned': true}),
          width: 320, textSize: textSize);
      final Rect pin = tester.getRect(find.byIcon(Icons.push_pin_rounded));
      expect(pin.right, lessThan(320));
      expect(pin.overlaps(tester.getRect(find.text(long))), isFalse);
    }
  });

  testWidgets('the switch shows which half is chosen',
      (WidgetTester tester) async {
    bool inMonths = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppLook.classic.theme(Brightness.light, const LookColours()),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, StateSetter setState) => CountUnitSwitch(
              inMonths: inMonths,
              onChanged: (bool on) => setState(() => inMonths = on)),
        ),
      ),
    ));
    final SemanticsHandle semantics = tester.ensureSemantics();
    expect(tester.getSemantics(find.bySemanticsLabel('Count in days')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true));
    await tester.tap(find.text('Months'));
    await tester.pump();
    expect(inMonths, isTrue);
    expect(
        tester.getSemantics(find.bySemanticsLabel('Count in months and years')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
  });
}
