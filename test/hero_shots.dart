// Writes the large card of Classic for every scene: flutter test
//   test/hero_shots.dart --dart-define=OUT=C:/some/folder
// Narrow and with large text: --dart-define=WIDTH=320 --dart-define=TEXT=200
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const String out = String.fromEnvironment('OUT');
  const int width = int.fromEnvironment('WIDTH', defaultValue: 390);
  const int text = int.fromEnvironment('TEXT', defaultValue: 100);
  const int columns = 5;

  testWidgets('the large card of every scene', (WidgetTester tester) async {
    PaintingBinding.instance.imageCache.maximumSize = 5000;
    await tester.runAsync(() async {
      final FontLoader icons = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(File(
                '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter'}/bin/'
                'cache/artifacts/material_fonts/materialicons-regular.otf')
            .readAsBytesSync()
            .buffer
            .asByteData()));
      await icons.load();
    });
    final DateTime now = DateTime.now();
    int n = 0;
    EventModel event(String title, int days, [String emoji = '📌']) =>
        EventModel.fromMap(<String, dynamic>{
          'id': '${n++}',
          'title': title,
          'emoji': emoji,
          'mode': days < 0 ? 'countup' : 'countdown',
          'date':
              DateTime(now.year, now.month, now.day + days).toIso8601String(),
        });
    final EventModel wedding = event('Our wedding', -996);
    final List<EventModel?> events = <EventModel?>[
      null,
      event('Something nice', 7), event("Mum's birthday", 7),
      event('Flight to Paris', 23), event('Beach trip', 7),
      event('Concert in the park', 120), event('Exam', 3),
      event('Marathon', 44), event('Dentist', 12, '🦷'),
      event('Our new home', 44), event('Our wedding', 3),
      event('Office party of the year', 1), event('Rent', 5),
      event('Bruno the dog', 19), event('A new cat', 0),
      event('Dinner with Anu and Ravi', 8), event('Winter holidays', 200),
      event('Diwali', 310, '🪔'), event('New car', 1234),
      event('Quit smoking', -145734),
      milestoneEvent(wedding, milestonesOf(wedding, now).first),
      event('A long summer weekend in Copenhagen with the whole family', 65),
    ];
    for (final Brightness brightness in Brightness.values) {
      final GlobalKey key = GlobalKey();
      const Size size = Size(columns * width * 1.0,
          5 * (width == 320 ? 620.0 : 360.0) * (text > 100 ? 1 : 1));
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppLook.classic.theme(brightness, const LookColours()),
          home: MediaQuery(
            data: const MediaQueryData(
                size: Size(width * 1.0, 844),
                devicePixelRatio: 2,
                textScaler: TextScaler.linear(text / 100)),
            child: Material(
              child: Wrap(
                children: <Widget>[
                  for (final EventModel? e in events)
                    SizedBox(
                      width: width * 1.0,
                      child: Builder(
                        builder: (BuildContext context) =>
                            (AppLook.classic.views as QuietViews).star(
                          context,
                          QuietStar(
                            art: e == null
                                ? SceneArt.empty(brightness)
                                : SceneArt.of(e, brightness),
                            event: e,
                            title: e?.title ?? 'What are you looking forward to?',
                            text: e == null
                                ? 'A birthday, a trip, or days since something '
                                    'that matters.'
                                : DateFormat('EEEE d MMMM').format(e.date),
                            scale: starScale(context, sides: 32),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ));
      await tester.runAsync(() async {
        await GoogleFonts.pendingFonts();
        await loadFluent(<(String, double)>[
          for (final String name in fluentNames.values)
            for (final double size in <double>[30, 45, 60, 90, 128]) (name, size),
        ], 2);
      });
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final ui.Image image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage();
        final ByteData? png =
            await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/hero-$width-$text-${brightness.name}.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}
