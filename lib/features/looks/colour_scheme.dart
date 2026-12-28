/// The colours of events, folders, habits and pictures that belong to an
/// accent. What is stored is never changed: it only says which of them to use.
library;

import 'dart:math' as math;
import 'dart:ui' show Color;

import 'colour_math.dart';

/// The colours of the forms, which work in every look with white text on them.
const List<int> lookColors = <int>[
  0xFFC42F45, 0xFFB24A00, 0xFF8A5A00, 0xFF2F7A36, //
  0xFF0A6F6A, 0xFF0B6078, 0xFF1C5FB8, 0xFF1E2A78,
  0xFF6A45B0, 0xFFA8327D, 0xFF6B4A3F, 0xFF4A5468,
];

/// The one of [lookColors] that comes closest to [color].
int nearestLookColor(int color) {
  final Color wanted = Color(color);
  double distance(int other) {
    final Color c = Color(other);
    double square(double x) => x * x;
    return square(c.r - wanted.r) +
        square(c.g - wanted.g) +
        square(c.b - wanted.b);
  }

  return lookColors
      .reduce((int a, int b) => distance(a) <= distance(b) ? a : b);
}

/// A place in the set, as seen from the accent: how far around the colour
/// circle, how light, and how much of its colour.
typedef _Place = ({double turn, double l, double strength});

class ColourScheme {
  ColourScheme._(this.hue, this._strength);

  /// [strength] is in percent.
  factory ColourScheme.of(int hue, int strength) {
    if (_made.length > 40) _made.clear();
    return _made[(hue, strength)] ??=
        ColourScheme._(hue.toDouble(), strength / 100);
  }

  static final Map<(int, int), ColourScheme> _made =
      <(int, int), ColourScheme>{};

  /// That of the accent.
  final double hue;
  final double _strength;

  /// One for each of [lookColors]: the accent with its neighbours, so that every
  /// accent is a world of its own, and a few from the other side.
  static const List<_Place> _places = <_Place>[
    (turn: 0, l: 0.50, strength: 1),
    (turn: 54, l: 0.53, strength: 1),
    (turn: 27, l: 0.43, strength: 1),
    (turn: 180, l: 0.50, strength: 1),
    (turn: 210, l: 0.44, strength: 1),
    (turn: 150, l: 0.54, strength: 1),
    (turn: -54, l: 0.52, strength: 1),
    (turn: -27, l: 0.42, strength: 1),
    (turn: -82, l: 0.46, strength: 1),
    (turn: 82, l: 0.47, strength: 1),
    (turn: 116, l: 0.42, strength: 0.45),
    (turn: 0, l: 0.45, strength: 0.12),
  ];

  /// In the order of [lookColors].
  late final List<Color> colours = <Color>[
    for (final _Place place in _places)
      _onWhite(place.l, _chroma(place.strength), _turned(place.turn)),
  ];

  /// A weak accent still needs colours that can be told apart.
  double _chroma(double strength) => 0.17 * strength * _least(0.5);

  double _least(double least) => least + (1 - least) * _strength;

  /// Between these hues, a colour that is dark enough for white text is the one
  /// of mud. Turns go around them.
  static const double _mudFrom = 64;
  static const double _mudTo = 138;
  static const double _mud = _mudTo - _mudFrom;

  double _turned(double turn) {
    if (turn == 0) return hue;
    final double clean = hue <= _mudFrom ? hue : math.max(_mudFrom, hue - _mud);
    const double circle = 360 - _mud;
    final double to = (clean + turn * circle / 360) % circle;
    return to <= _mudFrom ? to : to + _mud;
  }

  static Color _onWhite(double l, double c, double h) =>
      readable(l, (_) => c, h,
          const <Floor>[(against: Color(0xFFFFFFFF), least: 4.5)],
          isDark: false) ??
      const Color(0xFF000000);

  final Map<int, Color> _known = <int, Color>{};

  /// What an event, folder or habit with the [stored] colour is drawn in. Two
  /// colours that are not the same do not become the same.
  Color colourOf(int stored) {
    if (_known.length > 200) _known.clear();
    return _known[stored | 0xFF000000] ??= _colourOf(stored | 0xFF000000);
  }

  Color _colourOf(int stored) {
    final int nearest = nearestLookColor(stored);
    final Color colour = colours[lookColors.indexOf(nearest)];
    if (nearest == stored) return colour;
    // As far from the one in the set as it is from the one in the form.
    final Oklch from = toOklch(Color(nearest));
    final Oklch own = toOklch(Color(stored));
    final Oklch to = toOklch(colour);
    final double turn = (own.h - from.h + 540) % 360 - 180;
    final double lighter = own.l - from.l;
    // Less and less instead of up to a limit, where two could meet.
    double soft(double value, double most) =>
        most * value / (value.abs() + most);
    return _onWhite(
        to.l + soft(lighter, lighter > 0 ? 0.56 - to.l : to.l - 0.32),
        to.c * (1 + soft(own.c / math.max(from.c, 0.03) - 1, 0.35)),
        to.h + soft(turn, 18));
  }

  /// A colour of a picture, for things that can have any: balloons, flags,
  /// presents. As light as it was, and still another one than the next.
  Color decor(Color color) {
    final Oklch own = toOklch(color);
    if (own.c < 0.03) return color;
    return _turnedTo(
        color,
        switch (own.h) {
          // Red, yellow, green, blue and violet.
          >= 330 || < 50 => 12,
          < 115 => 48,
          < 215 => 180,
          < 275 => -46,
          _ => 150,
        });
  }

  /// Large parts of a picture: as light and as strong as [color], near the
  /// accent. [turn] keeps them apart.
  Color backdrop(Color color, double turn) {
    // The other way around rather than through the mud: a green night would
    // become a brown one.
    final double to = (hue + turn) % 360;
    final bool isMud = to > _mudFrom && to < _mudTo;
    return _turnedTo(color, isMud ? -turn : turn);
  }

  Color _turnedTo(Color color, double turn) {
    final Oklch own = toOklch(color);
    final bool canBeMud = own.l < 0.7;
    return fromOklch(own.l, own.c * _least(0.4),
            canBeMud ? _turned(turn) : (hue + turn) % 360)
        .withValues(alpha: color.a);
  }
}
