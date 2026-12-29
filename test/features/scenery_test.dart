import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/looks/views/scenery.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The colours of what [paint] draws, four bytes for each point.
Future<ByteData> _pixels(Size size, void Function(Canvas) paint) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final ui.Image image = await recorder
      .endRecording()
      .toImage(size.width.round(), size.height.round());
  return (await image.toByteData())!;
}

void main() {
  testWidgets('no drawing goes beyond its box', (WidgetTester tester) async {
    for (final Decor decor in Decor.values) {
      for (final bool night in <bool>[false, true]) {
        for (final int seed in <int>[4, 91, 5077]) {
          await tester.pumpWidget(Center(
            child: DecorPicture(decor,
                width: decor.box.width, seed: seed, isNight: night),
          ));
          final CustomPaint picture =
              tester.widget(find.byType(CustomPaint).first);
          await tester.runAsync(() async {
            const double margin = 40;
            final Size size = decor.box.size;
            final int width = (size.width + 2 * margin).round();
            final int height = (size.height + 2 * margin).round();
            final ByteData data = await _pixels(
                Size(width.toDouble(), height.toDouble()), (Canvas canvas) {
              canvas.translate(margin, margin);
              picture.painter!.paint(canvas, size);
            });
            final Rect box = (const Offset(margin, margin) & size).inflate(1.5);
            for (int y = 0; y < height; y++) {
              for (int x = 0; x < width; x++) {
                // The light of a lamp may go beyond it.
                if (data.getUint8((y * width + x) * 4 + 3) > 90 &&
                    !box.contains(Offset(x + 0.5, y + 0.5))) {
                  fail('$decor at $x, $y, seed $seed');
                }
              }
            }
          });
        }
      }
    }
  });

  group('a scenery', () {
    const Size app = Size(358, 254);
    const List<Rect> words = <Rect>[
      Rect.fromLTWH(21, 34, 120, 125),
      Rect.fromLTWH(21, 196, 190, 46),
    ];

    test('keeps the words free of pictures', () {
      for (final Scene scene in Scene.values) {
        for (final bool night in <bool>[false, true]) {
          final SceneArt art = SceneArt.empty(
              night ? Brightness.dark : Brightness.light,
              scene: scene);
          for (final (Size size, List<Rect> free, bool centred)
              in <(Size, List<Rect>, bool)>[
            (app, words, false),
            (
              const Size(290, 420),
              const <Rect>[
                Rect.fromLTWH(20, 30, 130, 190),
                Rect.fromLTWH(20, 240, 250, 170),
              ],
              false
            ),
            (
              const Size(1080, 1350),
              const <Rect>[
                Rect.fromLTWH(60, 100, 960, 560),
              ],
              true
            ),
          ]) {
            final Scenery scenery =
                Scenery(art, size, words: free, isCentred: centred);
            expect(scenery.pictures.length, lessThanOrEqualTo(4));
            for (final SceneryPicture picture in scenery.pictures) {
              expect(free.any(picture.place.overlaps), isFalse,
                  reason: '$scene ${picture.name}');
              expect(
                  (Offset.zero & size)
                      .inflate(1)
                      .contains(picture.place.topLeft),
                  isTrue);
              expect(fluentNames.containsValue(picture.name), isTrue,
                  reason: picture.name);
            }
          }
        }
      }
    });

    testWidgets('draws nothing light behind the words',
        (WidgetTester tester) async {
      await tester.runAsync(() async {
        for (final Scene scene in Scene.values) {
          for (final Brightness brightness in Brightness.values) {
            final Scenery scenery = Scenery(
                SceneArt.empty(brightness, scene: scene), app,
                words: words);
            final ByteData data = await _pixels(app,
                (Canvas canvas) => SceneryPainter(scenery).paint(canvas, app));
            for (final Rect r in words) {
              for (double y = r.top; y < r.bottom; y += 2) {
                for (double x = r.left; x < r.right; x += 2) {
                  final int at =
                      (y.round() * app.width.round() + x.round()) * 4;
                  final Color color = Color.fromARGB(255, data.getUint8(at),
                      data.getUint8(at + 1), data.getUint8(at + 2));
                  final double contrast =
                      1.05 / (color.computeLuminance() + 0.05);
                  expect(contrast, greaterThanOrEqualTo(4.5),
                      reason: '$scene $brightness at $x, $y');
                }
              }
            }
          }
        }
      });
    });

    test('has its large picture wherever there is room for it', () {
      // The name right below, as on a small phone with large text.
      for (final (Size size, List<Rect> free) in <(Size, List<Rect>)>[
        (
          const Size(290, 420),
          const <Rect>[
            Rect.fromLTWH(20, 30, 90, 190),
            Rect.fromLTWH(20, 240, 250, 170),
          ]
        ),
        (
          const Size(290, 330),
          const <Rect>[
            Rect.fromLTWH(20, 30, 90, 130),
            Rect.fromLTWH(20, 180, 250, 140),
          ]
        ),
        (app, words),
        // A name over the whole width.
        (
          app,
          const <Rect>[
            Rect.fromLTWH(21, 34, 120, 125),
            Rect.fromLTWH(21, 180, 316, 62),
          ]
        ),
      ]) {
        for (final Scene scene in Scene.values) {
          final Scenery scenery = Scenery(
              SceneArt.empty(Brightness.light, scene: scene), size,
              words: free);
          expect(scenery.hasMain, isTrue, reason: '$scene $size');
        }
      }
    });

    test('does without its picture where there is no room', () {
      final Scenery scenery = Scenery(
          const SceneArt.empty(Brightness.light, scene: Scene.birthday),
          const Size(280, 300),
          words: const <Rect>[Rect.fromLTWH(10, 10, 260, 280)]);
      expect(scenery.pictures, isEmpty);
    });
  });
}
