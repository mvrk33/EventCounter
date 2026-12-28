import 'package:material_ui/material_ui.dart';

import 'app_icon_art.dart';

export 'app_icon_art.dart' show AppIcon;

/// An app icon as on the home screen of the phone.
class AppIconPicture extends StatelessWidget {
  const AppIconPicture(this.icon,
      {super.key, required this.size, this.isSquare = false});

  final AppIcon icon;
  final double size;

  /// Without round corners, for where something else cuts them.
  final bool isSquare;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: AppIconPainter(icon, isSquare));
}

class AppIconPainter extends CustomPainter {
  const AppIconPainter(this.icon, this.isSquare);

  final AppIcon icon;
  final bool isSquare;

  static final Map<String, Path> _paths = <String, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()..color = Color(icon.ground);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size,
            Radius.circular(isSquare ? 0 : size.width * iconCorner)),
        paint);
    canvas.scale(size.width / iconShown);
    canvas.translate(-iconMargin, -iconMargin);
    for (final (:String path, :int color) in icon.parts) {
      canvas.drawPath(
          _paths[path] ??= pathOf(path), paint..color = Color(color));
    }
  }

  @override
  bool shouldRepaint(AppIconPainter old) =>
      old.icon != icon || old.isSquare != isSquare;
}

/// Reads the kinds of lines there are in app_icon_art.dart.
@visibleForTesting
Path pathOf(String data) {
  final Path path = Path();
  for (final RegExpMatch step in RegExp(r'([A-Z])([^A-Z]*)').allMatches(data)) {
    final List<double> n = <double>[
      for (final String number in step.group(2)!.split(' '))
        if (number.isNotEmpty) double.parse(number),
    ];
    switch (step.group(1)) {
      case 'M':
        path.moveTo(n[0], n[1]);
      case 'L':
        path.lineTo(n[0], n[1]);
      case 'Q':
        path.quadraticBezierTo(n[0], n[1], n[2], n[3]);
      case 'C':
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      case 'Z':
        path.close();
      default:
        throw FormatException('Not known in a path', step.group(0));
    }
  }
  return path;
}
