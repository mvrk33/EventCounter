import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The pictures of Classic, which stand around the number.
void main() {
  const List<(Scene, String)> titles = <(Scene, String)>[
    (Scene.birthday, 'Birthday'), (Scene.flight, 'Flight'), //
    (Scene.beach, 'Beach'), (Scene.love, 'Wedding'), (Scene.home, 'Home'), //
    (Scene.nature, 'Dentist'), (Scene.school, 'Exam'), (Scene.work, 'Office'),
    (Scene.concert, 'Concert'), (Scene.food, 'Dinner'), //
    (Scene.sport, 'Marathon'), (Scene.money, 'Rent'), (Scene.dog, 'Dog'), //
    (Scene.cat, 'Cat'), (Scene.winter, 'Christmas'), //
    (Scene.fireworks, 'New year'), (Scene.road, 'New car'),
  ];

  test('nothing touches the number, and each picture shows something',
      () async {
    expect(<Scene>{for (final (Scene scene, _) in titles) scene, Scene.balloon},
        Scene.values.toSet());
    for (final (Scene scene, String title) in titles) {
      for (final Brightness brightness in Brightness.values) {
        // Of one digit and of six, on a phone and on a tablet.
        for (final (double half, double bottom, double width)
            in <(double, double, double)>[
          (60, 178, 412), (142, 178, 412), (142, 192, 412), (60, 178, 640), //
        ]) {
          for (int seed = 0; seed < 6; seed++) {
            final SceneArt art = SceneArt.of(
                EventModel.fromMap(<String, dynamic>{
                  'id': '$seed',
                  'title': title,
                  'category': 'Other',
                  'date': DateTime(2026).toIso8601String(),
                }),
                brightness);
            expect(art.scene, scene);
            final Rect quiet =
                Rect.fromLTRB(206 - half, 44, 206 + half, bottom);
            final Size size = Size(width, bottom + AroundPainter.lowerHeight);
            final ui.PictureRecorder recorder = ui.PictureRecorder();
            AroundPainter(art, scale: 1, quiet: quiet)
                .paint(Canvas(recorder), size);
            final ui.Image image = await recorder
                .endRecording()
                .toImage(size.width.toInt(), size.height.toInt());
            final ByteData pixels = (await image.toByteData())!;
            int inside = 0;
            int outside = 0;
            final Rect words = quiet.shift(Offset((width - 412) / 2, 0));
            for (int y = 0; y < image.height; y++) {
              for (int x = 0; x < image.width; x++) {
                if (pixels.getUint8((y * image.width + x) * 4 + 3) == 0) {
                  continue;
                }
                words.contains(Offset(x + 0.5, y + 0.5)) ? inside++ : outside++;
              }
            }
            image.dispose();
            expect(inside, 0,
                reason: '$scene ${brightness.name} $half $bottom $width $seed');
            expect(outside, greaterThan(5000), reason: '$scene');
          }
        }
      }
    }
  });
}
