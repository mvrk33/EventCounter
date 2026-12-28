// Draws the app icon for everything but Android:
//   flutter test test/app_logo.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:event_counter/features/looks/app_icon_picture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the pictures in assets/branding', () async {
    Future<void> draw(String name, double size,
        {required bool isSquare}) async {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      AppIconPainter(AppIcon.classic, isSquare)
          .paint(ui.Canvas(recorder), ui.Size.square(size));
      final ui.Image image =
          await recorder.endRecording().toImage(size.round(), size.round());
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      File('assets/branding/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    await draw('app_logo', 1024, isSquare: true);
    // Four times the size it has on the start screen.
    await draw('app_logo_round', 512, isSquare: false);
  });
}
