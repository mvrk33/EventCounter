import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Lets the user choose a photo in the phone's own picker, which needs no
/// permission. Null if they did not choose one. Nothing of it is kept but the
/// picture in memory.
Future<ui.Image?> pickPhoto() async {
  final PlatformFile? picked = await FilePicker.pickFile(type: FileType.image);
  if (picked == null) return null;
  try {
    return await photoFrom(await picked.readAsBytes());
  } finally {
    // The picker copies the photo into a folder of the app.
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (error) {
      debugPrint('Copy of the photo not removed: $error');
    }
  }
}

/// Only as large as a card shows it: photos of a new phone would need hundreds
/// of megabytes.
@visibleForTesting
Future<ui.Image> photoFrom(Uint8List bytes) async {
  const double width = 1080;
  const double height = 1420;
  final ui.ImmutableBuffer buffer =
      await ui.ImmutableBuffer.fromUint8List(bytes);
  final ui.Codec codec = await ui.instantiateImageCodecWithSize(buffer,
      getTargetSize: (int w, int h) {
    final double scale = math.min(1, math.max(width / w, height / h));
    return ui.TargetImageSize(
        width: math.max(1, (w * scale).round()),
        height: math.max(1, (h * scale).round()));
  });
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
