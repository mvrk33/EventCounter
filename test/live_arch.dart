// Writes the couple of a wedding for the live notification: flutter test
//   test/live_arch.dart --dart-define=OUT=C:/some/file.png
// Then make a WebP of it: android/app/src/main/res/drawable-nodpi/live_arch.webp
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/features/looks/views/scenery.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the couple', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(Center(
      child: RepaintBoundary(
        key: key,
        child: const DecorPicture(Decor.arch, width: 300),
      ),
    ));
    await tester.runAsync(() async {
      final ui.Image drawn = await (key.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage();
      File(const String.fromEnvironment('OUT')).writeAsBytesSync(
          (await drawn.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List());
    });
  }, skip: const String.fromEnvironment('OUT').isEmpty);
}
