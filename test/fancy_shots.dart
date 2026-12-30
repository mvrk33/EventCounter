// Writes pictures of the cards of special dates, still and on their way:
//   flutter test test/fancy_shots.dart --dart-define=OUT=C:/some/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/special/fancy.dart';
import 'package:event_counter/features/special/widgets/fancy_card.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'card_shots.dart' show loadCardFonts;
import 'features/special/fancy_events.dart';

const String out = String.fromEnvironment('OUT');

void main() {
  setUpAll(loadCardFonts);

  Future<void> sheet(WidgetTester tester, String name, List<double> steps,
      {bool isStory = false, String? names, bool hasMark = true}) async {
    if (out.isEmpty) return;
    final Size one = ShareCard.sizeOf(isStory: isStory) / 3;
    final List<Widget> cards = <Widget>[
      for (final (Fancy fancy, EventModel event) in fancyCards())
        for (final double step in steps)
          SizedBox.fromSize(
            size: one,
            child: FittedBox(
              child: FancyCard(
                fancy: fancy,
                event: event,
                isStory: isStory,
                hasMark: hasMark,
                names: names,
                today: fancyToday,
                progress: step == 1 ? null : AlwaysStoppedAnimation<double>(step),
              ),
            ),
          ),
    ];
    for (int i = 0; i < cards.length; i += 8) {
      final Size size = Size(one.width * 4 + 30, one.height * 2 + 10);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: key,
          child: DefaultTextStyle.merge(
            style: const TextStyle(
                fontFamilyFallback: <String>['Phone', 'Poppins']),
            child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: cards.skip(i).take(8).toList()),
          ),
        ),
      ));
      await tester.runAsync(() async {
        await loadFluent(<(String, double)>[
          for (final FluentPicture p
              in tester.widgetList<FluentPicture>(find.byType(FluentPicture)))
            (p.name, p.size),
        ], 1);
        await GoogleFonts.pendingFonts();
      });
      await tester.pump();
      await tester.runAsync(() async {
        final ui.Image image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage();
        final ByteData data =
            (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('$out/fancy-$name-${i ~/ 8}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(data.buffer.asUint8List());
      });
    }
  }

  testWidgets('still', (WidgetTester tester) => sheet(tester, 'still', <double>[1]));
  testWidgets('story',
      (WidgetTester tester) => sheet(tester, 'story', <double>[1], isStory: true));
  testWidgets('moving',
      (WidgetTester tester) => sheet(tester, 'moving', <double>[0, 0.2, 0.42, 0.7]));
  testWidgets(
      'names',
      (WidgetTester tester) => sheet(tester, 'names', <double>[1],
          names: 'లక్ష్మీ వెంకటేశ్వరన్ & क्रिस्टोफर मॉन्टगोमरी त्रिपाठी'));
}
