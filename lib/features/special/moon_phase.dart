import 'dart:math' as math;

import 'day_facts.dart';

/// The Moon of an evening in India, after Meeus, "Astronomical Algorithms",
/// chapter 48: right to better than one percent of its light.
MoonNight moonOfNight(DateTime day) {
  final double now = _phase(_evening(day));
  final double phase = now % 360;
  final double lit = (1 - math.cos(phase * _radian)) / 2;
  final bool isWaxing = phase < 180;
  // From halfway to the evening before to halfway to the next one, so that
  // exactly one evening is the nearest to the full Moon.
  final double from =
      (_phase(_evening(DateTime(day.year, day.month, day.day - 1))) + now) / 2;
  final double to =
      (_phase(_evening(DateTime(day.year, day.month, day.day + 1))) + now) / 2;
  bool isNearest(double degrees) =>
      ((from - degrees) / 360).floor() < ((to - degrees) / 360).floor();
  return (
    lit: lit,
    isWaxing: isWaxing,
    name: isNearest(180)
        ? 'Full Moon'
        : isNearest(0)
            ? 'New Moon'
            : lit < 0.12
                ? 'A thin crescent'
                : lit < 0.4
                    ? 'A crescent Moon'
                    : lit < 0.55
                        ? 'Half a Moon'
                        : lit < 0.7
                            ? 'A bit more than half a Moon'
                            : lit < 0.95
                                ? 'A bright Moon'
                                : 'An almost full Moon',
  );
}

/// How often the Moon was full from the evening of [from] to that of [to].
int fullMoonsBetween(DateTime from, DateTime to) =>
    ((_phase(_evening(to)) - 180) / 360).floor() -
    ((_phase(_evening(from)) - 180) / 360).floor();

const double _radian = math.pi / 180;

/// Nine in the evening in India, in centuries since the year 2000.
double _evening(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day, 15, 30)
        .difference(DateTime.utc(2000, 1, 1, 12))
        .inSeconds /
    (86400 * 36525);

/// How far the Moon is on its way from new (0) over full (180) to new, in
/// degrees. One round follows on the other, so it is not cut off at 360.
double _phase(double t) {
  // From the Sun, on an even way.
  final double d = 297.8501921 + 445267.1114034 * t - 0.0018819 * t * t;
  // The places of the Sun and of the Moon on their ovals.
  final double m = (357.5291092 + 35999.0502909 * t) * _radian;
  final double n =
      (134.9633964 + 477198.8675055 * t + 0.0087414 * t * t) * _radian;
  final double r = d * _radian;
  return d +
      6.289 * math.sin(n) -
      2.100 * math.sin(m) +
      1.274 * math.sin(2 * r - n) +
      0.658 * math.sin(2 * r) +
      0.214 * math.sin(2 * n) +
      0.110 * math.sin(r);
}
