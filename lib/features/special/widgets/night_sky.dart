import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../day_facts.dart';

/// The night behind the Moon.
const LinearGradient nightGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: <Color>[Color(0xFF0C1233), Color(0xFF1F1A52), Color(0xFF3A1F5C)],
  stops: <double>[0, 0.6, 1],
);

/// Small stars, always in the same places for the same [seed].
class StarsPainter extends CustomPainter {
  const StarsPainter({this.seed = 7, this.count = 70, this.size = 1});

  final int seed;
  final int count;

  /// How large one is beside the usual.
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    final math.Random random = math.Random(seed);
    final Paint paint = Paint();
    for (int i = 0; i < count; i++) {
      final Offset at = Offset(
          random.nextDouble() * box.width, random.nextDouble() * box.height);
      paint.color =
          Colors.white.withValues(alpha: 0.35 + random.nextDouble() * 0.5);
      canvas.drawCircle(at, (0.5 + random.nextDouble() * 0.9) * size, paint);
    }
  }

  @override
  bool shouldRepaint(StarsPainter old) =>
      old.seed != seed || old.count != count || old.size != size;
}

/// The Moon of a night. While it grows its right side is lit, as seen from
/// India.
class MoonPicture extends StatelessWidget {
  const MoonPicture(this.moon, this.size, {super.key});

  final MoonNight moon;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: MoonPainter(lit: moon.lit, isWaxing: moon.isWaxing),
      );
}

class MoonPainter extends CustomPainter {
  const MoonPainter({required this.lit, required this.isWaxing});

  final double lit;
  final bool isWaxing;

  /// The lit part of a Moon that grows, in a square of [side].
  static Path litPath(double lit, double side) {
    final double r = side / 2;
    final double width = (1 - 2 * lit).abs() * r;
    final Rect edge =
        Rect.fromCenter(center: Offset(r, r), width: 2 * width, height: side);
    return Path()
      ..addArc(Offset.zero & Size.square(side), -math.pi / 2, math.pi)
      ..arcTo(edge, math.pi / 2, lit < 0.5 ? -math.pi : math.pi, false)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double side = size.shortestSide;
    final double unit = side / 100;
    canvas.drawCircle(Offset(side / 2, side / 2), side / 2,
        Paint()..color = const Color(0xFF2B3563));
    canvas.save();
    if (!isWaxing) {
      canvas
        ..translate(side, 0)
        ..scale(-1, 1);
    }
    canvas
      ..drawPath(litPath(lit.clamp(0.0, 1.0), side),
          Paint()..color = const Color(0xFFFFF3CF))
      ..restore();
    final Paint shade = Paint()..color = const Color(0x22000000);
    for (final (double x, double y, double r)
        in const <(double, double, double)>[
      (34, 38, 8),
      (62, 64, 11),
      (60, 28, 5),
    ]) {
      canvas.drawCircle(Offset(x * unit, y * unit), r * unit, shade);
    }
  }

  @override
  bool shouldRepaint(MoonPainter old) =>
      old.lit != lit || old.isWaxing != isWaxing;
}

/// Two wide orbits with a planet on each, around the middle.
class OrbitsPainter extends CustomPainter {
  OrbitsPainter(this.turn) : super(repaint: turn);

  /// 0 to 1, and again.
  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset middle = size.center(Offset.zero);
    final double unit = size.width / 358;
    final Paint line = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit;
    // Whole turns, so that it goes on without a jump.
    for (final (double rx, double ry, double r, Color color, int turns)
        in const <(double, double, double, Color, int)>[
      (150, 46, 7, Color(0xFF5FB7FF), 1),
      (104, 31, 4, Color(0xFFFFB27A), 2),
    ]) {
      canvas.drawOval(
          Rect.fromCenter(
              center: middle, width: 2 * rx * unit, height: 2 * ry * unit),
          line);
      final double angle = turn.value * turns * 2 * math.pi;
      canvas.drawCircle(
          middle + Offset(math.cos(angle) * rx, math.sin(angle) * ry) * unit,
          r * unit,
          Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(OrbitsPainter old) => old.turn != turn;
}

/// Mango leaves and marigolds on a string, as over the door at a festival.
class ToranPainter extends CustomPainter {
  const ToranPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const double y = 2;
    // As in the drawing, 27 apart.
    final int n = math.max(4, (size.width / 27).round());
    final double step = size.width / n;
    final Paint fill = Paint();
    final Paint rib = Paint()
      ..color = const Color(0xFF1D5C2C)
      ..strokeWidth = 1.2;
    for (int i = 0; i < n; i++) {
      final double x = (i + 0.5) * step;
      fill.color = i.isEven ? const Color(0xFF3F9B4B) : const Color(0xFF2F8240);
      canvas
        ..drawPath(
            Path()
              ..moveTo(x, y)
              ..quadraticBezierTo(x - 16, y + 18, x, y + 43)
              ..quadraticBezierTo(x + 16, y + 18, x, y),
            fill)
        ..drawLine(Offset(x, y), Offset(x, y + 34), rib);
    }
    canvas.drawLine(
        const Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = const Color(0xFFC79A3A)
          ..strokeWidth = 2.5);
    for (int i = 0; i <= n; i++) {
      fill.color = i.isOdd ? const Color(0xFFFFB52E) : const Color(0xFFF26A2E);
      canvas.drawCircle(Offset(i * step, y + 3), 6, fill);
    }
  }

  @override
  bool shouldRepaint(ToranPainter old) => false;
}

/// Waves over the lower part of a card.
class WaterPainter extends CustomPainter {
  const WaterPainter(this.colors, {this.top = 0.61});

  /// One for each line of waves, the upper one first.
  final List<Color> colors;

  /// Where the first begins, as a part of the height.
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (int i, Color color) in colors.indexed) {
      final double y = size.height * (top + i * 0.17);
      final Path path = Path()..moveTo(-i * 20, y);
      bool isUp = true;
      for (double x = -i * 20; x < size.width; x += 45) {
        path.quadraticBezierTo(x + 22.5, y + (isUp ? -12 : 12), x + 45, y);
        isUp = !isUp;
      }
      canvas.drawPath(
          path
            ..lineTo(size.width, size.height)
            ..lineTo(0, size.height)
            ..close(),
          Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(WaterPainter old) =>
      old.colors != colors || old.top != top;
}

/// The Sun behind the Moon.
class EclipsePainter extends CustomPainter {
  const EclipsePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset middle = size.center(Offset.zero);
    final double r = size.shortestSide / 2;
    const Color sun = Color(0xFFFFD45E);
    canvas
      ..drawCircle(middle, r, Paint()..color = sun.withValues(alpha: 0.35))
      ..drawCircle(middle, r * 0.85, Paint()..color = sun)
      ..drawCircle(middle, r * 0.76, Paint()..color = const Color(0xFF141A3C));
  }

  @override
  bool shouldRepaint(EclipsePainter old) => false;
}
