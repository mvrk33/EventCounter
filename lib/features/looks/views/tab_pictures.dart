import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../look_views.dart';

/// The small picture of a page in the bar: in colour if the page is open, or
/// else in grey. The colours follow the accent, as in the large pictures.
class TabPicture extends StatelessWidget {
  const TabPicture(this.page, {super.key, required this.isOpen, this.size = 34});

  final LookPage page;
  final bool isOpen;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: TabPainter(
            page, TabColors.of(LookStyle.of(context), isOpen: isOpen)),
      );
}

/// What a picture of the bar is drawn in.
@immutable
class TabColors {
  const TabColors({
    required this.main,
    required this.second,
    required this.third,
    required this.paper,
    required this.rings,
    required this.bar,
  });

  factory TabColors.of(LookStyle style, {required bool isOpen}) {
    final Color bar = style.card;
    if (!isOpen) {
      return TabColors(
        main: style.dim,
        second: Color.lerp(bar, style.dim, 0.55)!,
        third: style.dim,
        paper: Color.lerp(bar, style.dim, 0.1)!,
        rings: style.dim,
        bar: bar,
      );
    }
    Color own(int color) =>
        style.scheme?.decor(Color(color)) ?? Color(color);
    return TabColors(
      main: own(0xFFE5562E),
      second: own(0xFFFFC93C),
      third: own(0xFF13A080),
      paper: Colors.white,
      rings: style.ink,
      bar: bar,
    );
  }

  final Color main;
  final Color second;
  final Color third;

  /// Of the calendar.
  final Color paper;
  final Color rings;

  /// Behind the picture.
  final Color bar;

  List<Color> get _all => <Color>[main, second, third, paper, rings, bar];

  @override
  bool operator ==(Object other) =>
      other is TabColors && listEquals(other._all, _all);

  @override
  int get hashCode => Object.hashAll(_all);
}

/// Draws in a square of 36.
class TabPainter extends CustomPainter {
  const TabPainter(this.page, this.colors);

  final LookPage page;
  final TabColors colors;

  static const double _side = 36;

  static Paint _line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _side, size.height / _side);
    switch (page) {
      case LookPage.habits:
        _flame(canvas);
      case LookPage.reminders:
        _bell(canvas);
      case LookPage.settings:
        _sliders(canvas);
      default:
        _calendar(canvas);
    }
    canvas.restore();
  }

  /// The one of the app icon, with a day that is circled by hand.
  void _calendar(Canvas canvas) {
    final RRect page = RRect.fromLTRBR(4, 6, 32, 32, const Radius.circular(6));
    canvas
      ..drawRRect(page, Paint()..color = colors.paper)
      ..save()
      ..clipRRect(page)
      ..drawRect(
          const Rect.fromLTRB(4, 6, 32, 14), Paint()..color = colors.main)
      ..restore()
      ..drawRRect(page, _line(colors.main, 2));
    for (final double x in const <double>[11, 25]) {
      canvas
        ..drawLine(Offset(x, 4), Offset(x, 8.5), _line(colors.bar, 5.4))
        ..drawLine(Offset(x, 4), Offset(x, 8.5), _line(colors.rings, 3));
    }
    canvas.drawPath(
        Path()
          ..moveTo(22, 18.5)
          ..cubicTo(17, 16, 11.5, 18, 11.5, 22.5)
          ..cubicTo(11.5, 27, 16, 28.7, 19.5, 27.8)
          ..cubicTo(24, 26.5, 25, 20, 19, 18.2),
        _line(colors.third, 2.4));
  }

  /// For a streak that goes on.
  void _flame(Canvas canvas) => canvas
    ..drawPath(
        Path()
          ..moveTo(19, 3)
          ..cubicTo(20.5, 9, 29, 12.5, 29, 21)
          ..cubicTo(29, 28, 24, 33, 18, 33)
          ..cubicTo(12, 33, 7, 28.5, 7, 22)
          ..cubicTo(7, 17.5, 10, 15.5, 11.2, 12)
          ..cubicTo(13, 13.2, 13.8, 14.8, 14.2, 16.5)
          ..cubicTo(17, 14, 19.3, 9, 19, 3)
          ..close(),
        Paint()..color = colors.main)
    ..drawPath(
        Path()
          ..moveTo(18, 33)
          ..cubicTo(13.5, 33, 11, 30, 11, 26.5)
          ..cubicTo(11, 22.5, 15, 21.5, 18, 17.5)
          ..cubicTo(20, 21.5, 25, 22.5, 25, 26.5)
          ..cubicTo(25, 30, 22.5, 33, 18, 33)
          ..close(),
        Paint()..color = colors.second);

  void _bell(Canvas canvas) => canvas
    ..drawCircle(const Offset(18, 5.5), 2.8, Paint()..color = colors.main)
    ..drawArc(const Rect.fromLTRB(13.5, 26.5, 22.5, 34.5), 0, 3.1416, true,
        Paint()..color = colors.main)
    ..drawPath(
        Path()
          ..moveTo(18, 5)
          ..cubicTo(24.5, 5, 27.5, 9.5, 27.5, 15.5)
          ..cubicTo(27.5, 21.5, 29, 24, 31, 26)
          ..quadraticBezierTo(32.5, 29, 29.5, 29)
          ..lineTo(6.5, 29)
          ..quadraticBezierTo(3.5, 29, 5, 26)
          ..cubicTo(7, 24, 8.5, 21.5, 8.5, 15.5)
          ..cubicTo(8.5, 9.5, 11.5, 5, 18, 5)
          ..close(),
        Paint()..color = colors.second);

  void _sliders(Canvas canvas) {
    for (final (double y, double x, Color knob) in <(double, double, Color)>[
      (11, 23, colors.second),
      (25, 13, colors.main),
    ]) {
      canvas
        ..drawLine(Offset(5, y), Offset(31, y), _line(colors.third, 4))
        ..drawCircle(Offset(x, y), 7, Paint()..color = colors.bar)
        ..drawCircle(Offset(x, y), 5.4, Paint()..color = knob);
    }
  }

  @override
  bool shouldRepaint(TabPainter old) =>
      old.page != page || old.colors != colors;
}
