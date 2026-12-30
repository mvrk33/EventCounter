import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/fluent_picture.dart';
import 'scene_art.dart';

/// The single drawings. They are backgrounds: a picture of assets/fluent or a
/// number stands in front of them.
enum Decor {
  hotAirBalloon(Rect.fromLTRB(-50, -58, 50, 77)),

  /// On a string.
  balloon(Rect.fromLTRB(-33, -36, 33, 141)),
  gift(Rect.fromLTRB(37, 166, 109, 254)),

  /// With flowers and a couple below it.
  arch(Rect.fromLTRB(202, 114, 328, 247)),
  tree(Rect.fromLTRB(-29, -92, 29, 0)),
  fruitTree(Rect.fromLTRB(-57, -141, 59, 2)),

  /// On a heap of sand.
  palm(Rect.fromLTRB(10, 14, 150, 168)),
  boat(Rect.fromLTRB(-26, -54, 27, 13)),
  house(Rect.fromLTRB(-70, -134, 70, 2)),
  school(Rect.fromLTRB(-92, -209, 92, 1)),
  bench(Rect.fromLTRB(-22, -30, 22, 2)),
  snowman(Rect.fromLTRB(-34, -83, 34, 5)),

  /// With lamps and a star.
  christmasTree(Rect.fromLTRB(-46, -146, 46, 4)),
  fir(Rect.fromLTRB(-46, -130, 46, 4)),
  basket(Rect.fromLTRB(257, 215, 333, 255)),
  kennel(Rect.fromLTRB(255, 165, 347, 255)),
  cloud(Rect.fromLTRB(-13, -50, 83, 0)),
  firework(Rect.fromLTRB(-38, -38, 38, 38)),

  /// A small oil lamp.
  lamp(Rect.fromLTRB(-13, -25, 13, 0)),
  coins(Rect.fromLTRB(-17, -92, 18, 0)),
  tower(Rect.fromLTRB(-20, -110, 20, 0)),
  loudspeaker(Rect.fromLTRB(-27, -66, 27, 0)),
  drums(Rect.fromLTRB(-44, -64, 50, 2)),
  notes(Rect.fromLTRB(-5, -21, 14, 5)),
  signpost(Rect.fromLTRB(-23, -60, 27, 0)),
  flag(Rect.fromLTRB(-2, -80, 42, 0));

  const Decor(this.box);

  /// Where the drawing is, in its own units.
  final Rect box;

  /// How wide it is for a height of 1.
  double get shape => box.width / box.height;
}

/// One of the drawings by itself, as wide as [width]. Screen readers hear
/// nothing of it.
class DecorPicture extends StatelessWidget {
  const DecorPicture(
    this.decor, {
    super.key,
    required this.width,
    this.color,
    this.seed = 4,
    this.isNight = false,
  });

  final Decor decor;
  final double width;

  /// Of a balloon, a present, a tree or a firework.
  final Color? color;

  /// The same number always gives the same drawing.
  final int seed;
  final bool isNight;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size(width, width / decor.shape),
      painter: _DecorPainter(decor, color, seed, isNight));
}

class _DecorPainter extends CustomPainter {
  const _DecorPainter(this.decor, this.color, this.seed, this.isNight);

  final Decor decor;
  final Color? color;
  final int seed;
  final bool isNight;

  @override
  void paint(Canvas canvas, Size size) =>
      _Pen(canvas, seed: seed, night: isNight, sky: const Color(0xFF14284F))
          .draw(decor, Offset.zero & size, color: color);

  @override
  bool shouldRepaint(_DecorPainter old) =>
      old.decor != decor ||
      old.color != color ||
      old.seed != seed ||
      old.isNight != isNight;
}

/// Flags on a string over the whole width of [size], or lamps. Those that would
/// be over [words] are left out.
class GarlandPainter extends CustomPainter {
  const GarlandPainter(
      {this.hasLamps = false,
      this.words = const <Rect>[],
      this.isOnYellow = false});

  final bool hasLamps;
  final List<Rect> words;

  /// Then the yellow flags are white.
  final bool isOnYellow;

  /// How far they hang down for a width of 1.
  static const double depth = 0.125;

  @override
  void paint(Canvas canvas, Size size) =>
      _Pen(canvas, seed: 4, night: false, sky: Colors.black).garland(
          size.width, hasLamps, (Rect r) => !words.any(r.overlaps),
          isOnYellow: isOnYellow);

  @override
  bool shouldRepaint(GarlandPainter old) =>
      old.hasLamps != hasLamps ||
      old.words != words ||
      old.isOnYellow != isOnYellow;
}

/// A picture of assets/fluent and its place.
typedef SceneryPicture = ({String name, Rect place, double turn});

/// The scenery of an event for the background of a card of [size]: hills or the
/// sea, the sky, and what stands there. [words] is what has to stay free, as
/// places on the card; whatever would be over one of them is made smaller or
/// left out. Only the ground, which is darker than the card, goes on below
/// them. All words on it can be white.
///
/// Paint it with a [SceneryPainter] and put [pictures] in front, or let a
/// [SceneryBackdrop] do both.
class Scenery {
  Scenery(
    this.art,
    this.size, {
    this.words = const <Rect>[],
    this.buttons = const <Rect>[],
    this.isCentred = false,
    this.isOnGround = false,
    this.isPlain = false,
    this.margin = 0,
    double? unit,
    Color? color,
  })  : color = color ?? art.cardColour,
        unit = unit ?? math.min(size.width / 360, 1.5) {
    _place();
    _compose();
  }

  final SceneArt art;
  final Size size;
  final List<Rect> words;

  /// Where buttons stand on the card. Lamps and stars can shine behind them, but
  /// nothing that would be half hidden.
  final List<Rect> buttons;

  /// Whether the picture stands in the middle, for a card with its words above,
  /// and not at the right.
  final bool isCentred;

  /// Whether something else draws the colour and the hills behind it.
  final bool isOnGround;

  /// Whether there are only pictures, and no drawings around them.
  final bool isPlain;

  /// What stays free at the right side.
  final double margin;

  /// Of the card.
  final Color color;

  /// The most a unit can be. The large picture is [_large] of them high.
  final double unit;

  /// What stands in front of the drawings.
  final List<SceneryPicture> pictures = <SceneryPicture>[];

  static const double _large = 137;

  final List<void Function(_Pen)> _drawings = <void Function(_Pen)>[];

  /// The point below the middle of the large picture, and its unit.
  late final Offset _foot;
  late final double _u;

  Scene get _scene => art.scene;
  bool get _night => art.night;

  /// Lamps or flags, and so the pictures have to stay below them.
  bool get _hasGarland =>
      !isPlain &&
      switch (_scene) {
        Scene.birthday ||
        Scene.love ||
        Scene.romance ||
        Scene.concert =>
          true,
        _ => false,
      };

  /// Darker than the card, so that white words can go on over it.
  Color _ground(double part) => isOnGround
      ? Colors.black.withValues(alpha: part)
      : Color.lerp(color, Colors.black, part)!;

  bool _isFree(Rect place) =>
      _hasNoWords(place) &&
      !buttons.any((Rect b) => b.overlaps(place.inflate(1)));

  bool _hasNoWords(Rect place) =>
      !words.any((Rect w) => w.overlaps(place.inflate(size.width / 90)));

  /// Finds the largest place for the picture that no words are in, as low as
  /// possible.
  void _place() {
    final double top = _hasGarland ? size.width * 0.1 : size.height * 0.03;
    for (double part = 1; part > 0.38; part -= 0.06) {
      final double u = unit * part;
      final double side = _large * u;
      final double usual = isCentred
          ? size.width / 2
          : size.width -
              margin -
              side / 2 -
              math.max(12 * u, size.width / 40);
      final double lowest =
          size.height - (isCentred ? 0.075 : 0.13) * size.height;
      for (final double x in <double>[
        usual,
        // Left of the buttons it can be higher than below them.
        if (buttons.isNotEmpty)
          buttons.map((Rect b) => b.left).reduce(math.min) -
              2 -
              _main.height * _main.shape * u / 2,
      ]) {
        for (double y = lowest; y > top; y -= size.height / 60) {
          // Exactly where it will be drawn.
          final Rect place = _boxAt(Offset(x, y), u, 0, _main.y,
              _main.height * _main.shape, _main.height);
          if (place.top < top) break;
          if (place.bottom <= size.height &&
              place.right <= size.width &&
              _isFree(place)) {
            _foot = Offset(x, y);
            _u = u;
            _hasRoom = true;
            return;
          }
        }
      }
    }
    // No room at all: only what is small, and the ground.
    _u = unit * 0.38;
    _foot = Offset(size.width - _large * _u / 2, size.height * 0.87);
  }

  bool _hasRoom = false;

  /// Whether the large picture is there. Without it the words need the card.
  bool get hasMain => _hasMain;
  bool _hasMain = false;

  /// The large picture: how far its foot is below [_foot], its height and how
  /// wide it is for a height of 1.
  ({double y, double height, double shape}) get _main => isPlain
      ? (y: 0, height: 128, shape: 1)
      : switch (_scene) {
        Scene.love => (y: 0, height: _large, shape: Decor.arch.shape),
        Scene.home => (y: 2, height: 134, shape: Decor.house.shape),
        Scene.school => (y: 2, height: 142, shape: Decor.school.shape),
        Scene.flight => (y: -18, height: _large, shape: 1),
        Scene.beach => (y: 6, height: _large, shape: 1),
        Scene.road => (y: 12, height: _large, shape: 1),
        Scene.work => (y: 0, height: 124, shape: 1),
        Scene.money || Scene.dog || Scene.cat => (y: 0, height: 126, shape: 1),
        Scene.food => (y: 0, height: 128, shape: 1),
        _ => (y: 0, height: _large, shape: 1),
      };

  /// A box in units from the foot, on the card.
  Rect _at(double x, double y, double width, double height) =>
      _boxAt(_foot, _u, x, y, width, height);

  static Rect _boxAt(Offset foot, double u, double x, double y, double width,
          double height) =>
      Rect.fromLTWH(foot.dx + (x - width / 2) * u, foot.dy + (y - height) * u,
          width * u, height * u);

  /// A drawing with its foot at [x] and [y] units from that of the large
  /// picture.
  bool _decor(
    Decor decor,
    double x,
    double y,
    double height, {
    Color? color,
    bool flip = false,
    bool isLoose = false,
  }) {
    final Rect place = _at(x, y, height * decor.shape, height);
    // A tree or a cloud can go on beyond the edge, but not most of it.
    final Rect card = Offset.zero & size;
    final Rect seen = place.intersect(card);
    if (seen.width < place.width * (isLoose ? 0.5 : 0.97) ||
        place.top < 0 ||
        place.bottom > size.height + 1 ||
        !_isFree(place)) {
      return false;
    }
    _drawings.add((_Pen p) => p.draw(decor, place, color: color, flip: flip));
    return true;
  }

  bool _picture(
    String name,
    double x,
    double y,
    double size, {
    double turn = 0,
  }) {
    final Rect place = _at(x, y, size, size);
    if (!(Offset.zero & this.size).contains(place.topLeft) ||
        !(Offset.zero & this.size)
            .contains(place.bottomRight - const Offset(1, 1)) ||
        !_isFree(place)) {
      return false;
    }
    pictures.add((name: name, place: place, turn: turn));
    return true;
  }

  void _star(String name) {
    if (_hasRoom) _hasMain = _picture(name, 0, _main.y, _main.height);
  }

  /// The same for one that is drawn.
  void _drawnStar(Decor decor) {
    if (_hasRoom) _hasMain = _decor(decor, 0, _main.y, _main.height);
  }

  /// The sun and clouds, or the moon and stars.
  void _sky({double x = 78, double y = -150, bool hasClouds = true}) {
    if (_night) {
      _drawings.add((_Pen p) => p.stars(size, _hasNoWords));
    }
    final double r = (_night ? 13 : 17) * _u;
    final Offset at = _foot + Offset(x, y) * _u;
    // On a low card there is no room for it above the picture.
    final Offset sun =
        Offset(math.min(at.dx, size.width - r * 1.3), math.max(at.dy, r * 1.4));
    if (_isFree(Rect.fromCircle(center: sun, radius: r))) {
      _drawings.add((_Pen p) => p.sunOrMoon(sun.dx, sun.dy, r));
    }
    if (!hasClouds) return;
    _decor(Decor.cloud, -72, -134, 25, isLoose: true);
    _decor(Decor.cloud, 24, -152, 18, isLoose: true);
    if (isCentred) _decor(Decor.cloud, 128, -96, 27, isLoose: true);
  }

  /// Two hills, the first of them behind what stands there.
  void _hills({double back = 0.2, double front = 0.34}) {
    if (isOnGround) return;
    final double w = size.width;
    final double h = size.height;
    final double y = _foot.dy;
    final double wave = 13 * _u;
    _drawings.add((_Pen p) {
      p.canvas.drawPath(
          Path()
            ..moveTo(0, y - wave * 0.6)
            ..quadraticBezierTo(
                w * 0.28, y - wave * 2.6, w * 0.56, y - wave * 1.7)
            ..quadraticBezierTo(w * 0.8, y - wave * 0.9, w, y - wave * 1.5)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          Paint()..color = _ground(back));
      if (!isCentred) return;
      p.canvas.drawPath(
          Path()
            ..moveTo(0, y + wave * 0.7)
            ..quadraticBezierTo(
                w * 0.36, y - wave * 0.6, w * 0.65, y + wave * 0.5)
            ..quadraticBezierTo(w * 0.85, y + wave * 1.2, w, y + wave * 0.2)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          Paint()..color = _ground(front));
    });
  }

  /// A flat ground, as a floor, a table or a road.
  void _floor(double above, double part) =>
      _drawings.add((_Pen p) => p.canvas.drawRect(
          Rect.fromLTRB(0, _foot.dy - above * _u, size.width, size.height),
          Paint()..color = _ground(part)));

  /// Like the sea, but not going below a phone's rows of words with a light
  /// colour.
  void _sea() => _drawings.add((_Pen p) {
        for (final (double above, double part) in <(double, double)>[
          (26, 0.2),
          if (isCentred) (-4, 0.34),
        ]) {
          final double wave = size.width / 8;
          final Path path = Path()..moveTo(0, _foot.dy - above * _u);
          for (int i = 0; i < 8; i++) {
            path.relativeQuadraticBezierTo(
                wave / 2, (i.isEven ? -6.5 : 6.5) * _u, wave, 0);
          }
          path
            ..lineTo(size.width, size.height)
            ..lineTo(0, size.height)
            ..close();
          p.canvas.drawPath(path, Paint()..color = _ground(part));
        }
      });

  void _garland(bool hasLamps) =>
      _drawings.add((_Pen p) => p.garland(size.width, hasLamps, _hasNoWords));

  /// One of the smaller pictures that belong to the scene.
  String get _small => art.pictures.small1;

  void _compose() {
    final ScenePictures of = art.pictures;
    final String? own = art.own;
    // By event, so that not all of one kind look the same.
    final _Chance chance = _Chance(art.seed);
    final bool flip = chance.some(1) < 0.5;
    final double lean = chance.between(2, -6, 6);
    // On the edge of the hill, beside a low card's words.
    final double onHill = isCentred ? 2 : -24;
    const Color leaf = Color(0xFF3F8A66);
    const Color light = Color(0xFF5FA878);
    if (isPlain) {
      _star(of.large);
      if (art.isMemorial) return;
      _picture(_small, -84, -6, 42);
      _picture(of.small2, -66, -96, 34);
      return;
    }
    switch (_scene) {
      case Scene.balloon:
        _sky();
        _hills();
        _decor(Decor.tree, -86, onHill, 56, color: leaf, isLoose: true);
        _decor(Decor.hotAirBalloon, -94, -62, 62);
        if (isCentred) {
          _decor(Decor.tree, 112, 4, 72, color: light, isLoose: true);
          _decor(Decor.tree, -128, 6, 78, color: light, isLoose: true);
          _picture(_small, 96, 20, 42);
        }
        _star(of.large);
      case Scene.birthday:
        if (_night) _drawings.add((_Pen p) => p.stars(size, _hasNoWords));
        _garland(_night);
        _hills();
        _decor(Decor.balloon, -74, -36, 112,
            color: _colours[chance.of(3, 4)], isLoose: false);
        _decor(Decor.balloon, isCentred ? 84 : 66, -44, 108,
            color: _colours[chance.of(3, 4) + 1]);
        if (isCentred) {
          _decor(Decor.balloon, 122, -14, 90,
              color: _colours[chance.of(3, 4) + 2]);
          _decor(Decor.gift, -96, 12, 60, color: _colours[chance.of(4, 4)]);
          _picture('wrapped_gift', 98, 14, 60);
        } else {
          _decor(Decor.gift, 62, 14, 46, color: _colours[chance.of(4, 4)]);
        }
        _star(of.large);
      case Scene.flight:
        _sky(x: -72, y: -128, hasClouds: false);
        _hills();
        _decor(Decor.cloud, 52, -6, 26, isLoose: true);
        _decor(Decor.cloud, -70, -26 + lean, 21, isLoose: true);
        _decor(Decor.cloud, -8, -150, 17, isLoose: true);
        if (isCentred) {
          _decor(Decor.hotAirBalloon, 112, -56, 66);
          _decor(Decor.tree, -126, 4, 62, color: leaf, isLoose: true);
          _decor(Decor.tree, 126, 4, 50, color: light, isLoose: true);
        }
        _star(of.large);
        _picture(
            own == null
                ? of.small3 == 'luggage'
                    ? 'luggage'
                    : of.small2
                : 'airplane',
            isCentred ? -84 : -76,
            14,
            46);
      case Scene.beach:
        _sky(x: -56, y: -126);
        _sea();
        _decor(Decor.boat, -92 + lean, 0, 56, flip: flip);
        if (isCentred) {
          _decor(Decor.palm, 112, 26, 116, isLoose: true);
        }
        _star(of.large);
      case Scene.concert:
        if (_night) _drawings.add((_Pen p) => p.stars(size, _hasNoWords));
        _garland(true);
        _floor(18, 0.28);
        _decor(Decor.loudspeaker, isCentred ? -128 : -94, 0, 62, isLoose: true);
        _decor(Decor.notes, -76, -84, 30, color: _colours[1]);
        _decor(Decor.notes, 70, -118, 26, color: _colours[0]);
        if (isCentred) {
          _decor(Decor.notes, -102, -118, 24, color: _colours[2]);
          _decor(Decor.drums, 112, 4, 66);
        }
        _star(of.large);
        if (of.large != 'microphone') {
          _picture('microphone', -74, 12, 44);
        }
      case Scene.school:
        _sky(x: -76, y: -126);
        _hills();
        _decor(Decor.tree, -86, onHill, 64, color: leaf, isLoose: true);
        if (isCentred) {
          _decor(Decor.tree, 122, 4, 84, color: light, isLoose: true);
          _decor(Decor.tree, -124, 6, 84, color: light, isLoose: true);
        }
        _drawnStar(Decor.school);
        _picture(own ?? 'books', 55, 20, 44);
      case Scene.sport:
        _sky();
        _hills();
        _decor(Decor.tree, isCentred ? -98 : -86, onHill, 54,
            color: leaf, isLoose: true);
        _decor(Decor.flag, isCentred ? -80 : -82, isCentred ? 0 : -17,
            isCentred ? 74 : 58,
            color: _colours[0]);
        if (isCentred) {
          _decor(Decor.tree, 118, 4, 80, color: light, isLoose: true);
          _decor(Decor.tree, -130, 6, 82, color: light, isLoose: true);
          _picture(
              of.large == 'trophy' ? 'sports_medal' : 'trophy', 86, 20, 46);
        }
        _star(of.large);
      case Scene.nature:
        _sky();
        _hills();
        _decor(Decor.fruitTree, -90, onHill, isCentred ? 86 : 60,
            isLoose: true);
        if (isCentred) {
          _decor(Decor.bench, 92, 12, 34);
          _decor(Decor.tree, 126, 6, 92, color: light, isLoose: true);
          _decor(Decor.tree, -136, 8, 60, color: leaf, isLoose: true);
        }
        _flowers();
        _star(of.large);
        if (!_night) {
          _picture(
              'butterfly', isCentred ? 68 : -48, isCentred ? -88 : -110, 28);
        }
      case Scene.home:
        _sky(x: 70);
        _hills();
        _decor(Decor.tree, -86, onHill, 62, color: leaf, isLoose: true);
        if (isCentred) {
          _decor(Decor.tree, 118, 4, 84, color: light, isLoose: true);
          _decor(Decor.tree, -126, 6, 84, color: light, isLoose: true);
        }
        _drawnStar(Decor.house);
        _picture(own ?? 'key', 56, 20, 46);
      case Scene.love:
        if (_night) _drawings.add((_Pen p) => p.stars(size, _hasNoWords));
        _garland(true);
        _hills();
        _decor(Decor.tree, -86, onHill, 58, color: light, isLoose: true);
        _decor(Decor.tree, isCentred ? 104 : 66, 0, 72,
            color: leaf, isLoose: true);
        _drawnStar(Decor.arch);
        // A ring would float beside the couple.
        final String flowers = own == null || own == 'ring' ? 'bouquet' : own;
        _picture('two_hearts', -74, -94, 31, turn: -10);
        if (isCentred) {
          _picture('two_hearts', 80, -100, 27, turn: 12);
          _picture(flowers, -88, 20, 62);
        }
        _picture(flowers, isCentred ? 90 : 66, 22, isCentred ? 62 : 52);
      case Scene.romance:
        if (_night) _drawings.add((_Pen p) => p.stars(size, _hasNoWords));
        _garland(true);
        _hills();
        _decor(Decor.fruitTree, isCentred ? 112 : 68, 0, isCentred ? 118 : 88,
            isLoose: true);
        // Below the tree.
        _decor(Decor.bench, isCentred ? 100 : 66, isCentred ? 14 : 8,
            isCentred ? 44 : 34);
        if (isCentred) {
          _decor(Decor.tree, -138, 4, 78, color: leaf, isLoose: true);
        }
        _flowers();
        _star(of.large);
        _picture('sparkling_heart', -78, -98, 28, turn: -10);
        if (isCentred) {
          _picture(own == 'rose' ? 'bouquet' : 'rose', -92, 20, 58);
        }
      case Scene.work:
        _sky(x: -78, y: -140);
        for (int i = 0; i < 12; i++) {
          final double x = -172.0 + i * 31;
          _decor(Decor.tower, x, isCentred ? 0 : -17,
              62 + chance.between(20 + i, 0, 74),
              color: _town[i % 3], isLoose: true);
        }
        _hills();
        if (isCentred) {
          _decor(Decor.tree, -122, 6, 54, color: light, isLoose: true);
          _decor(Decor.tree, 120, 6, 60, color: light, isLoose: true);
        }
        _star(of.large);
        _picture(of.large == 'laptop' ? 'briefcase' : 'laptop', -86, 14, 44);
      case Scene.money:
        _sky();
        _hills();
        _decor(Decor.coins, -80, isCentred ? 6 : -14, isCentred ? 78 : 62);
        if (isCentred) {
          _decor(Decor.coins, -116, 10, 56);
          _decor(Decor.coins, 92, 10, 66);
          _decor(Decor.tree, 130, 4, 84, color: light, isLoose: true);
        }
        _star(of.large);
        if (of.large != 'coin') {
          _picture('coin', isCentred ? -78 : 0, isCentred ? -84 : -126, 32);
        }
      case Scene.dog:
      case Scene.cat:
        final bool isCat = _scene == Scene.cat;
        _sky(x: -78, y: -140);
        _hills();
        _decor(Decor.tree, isCentred ? -128 : -86, onHill, isCentred ? 72 : 58,
            color: light, isLoose: true);
        if (isCentred) {
          _decor(isCat ? Decor.basket : Decor.kennel, 104, 10, isCat ? 44 : 84);
          _picture(isCat ? 'fish' : 'red_heart', 72, -104, 28);
        }
        _star(of.large);
        _picture(isCat ? 'yarn' : 'bone', -82, 16, 42);
      case Scene.food:
        _lamps();
        _floor(12, 0.26);
        _star(of.large);
        _picture(of.large == 'hot_beverage' ? 'cupcake' : 'hot_beverage', -86,
            8, 48);
        if (isCentred) {
          _picture(of.large == 'cupcake' ? 'shortcake' : 'cupcake', 92, 8, 48);
        }
      case Scene.winter:
        _sky(hasClouds: false);
        _hills();
        _decor(Decor.fir, -86, onHill, isCentred ? 84 : 66, isLoose: true);
        if (isCentred) {
          _decor(Decor.fir, -132, 6, 104, isLoose: true);
          _decor(Decor.christmasTree, 108, 6, 124);
          _picture('wrapped_gift', 72, 18, 38);
        }
        _snow();
        _star(of.large);
      case Scene.fireworks:
        _drawings.add((_Pen p) => p.stars(size, _hasNoWords));
        _decor(Decor.firework, -84, -76, 62, color: _colours[1]);
        _decor(Decor.firework, 66, -118, 48, color: _colours[0]);
        if (isCentred) {
          _decor(Decor.firework, 112, -54, 66, color: _colours[3]);
          _decor(Decor.firework, -126, -26, 44, color: _colours[2]);
        }
        _hills();
        for (final double x in <double>[
          -92,
          if (isCentred) ...<double>[-122, 92, 122],
        ]) {
          _decor(Decor.lamp, x, x.abs() > 100 ? 4 : 12, 24);
        }
        _star(of.large);
        if (of.large != 'sparkles' && !isCentred) {
          _picture('sparkles', -56, -114, 30);
        }
      case Scene.road:
        _sky(x: -60);
        _mountains();
        _hills();
        _decor(Decor.tree, isCentred ? 112 : 72, -14, 60,
            color: light, isLoose: true);
        _decor(Decor.signpost, -92, isCentred ? -6 : -20, isCentred ? 60 : 50);
        if (isCentred) {
          _decor(Decor.tree, -134, -10, 72, color: leaf, isLoose: true);
        }
        _road();
        _star(of.large);
      case Scene.memorial:
        if (_night) {
          _sky(hasClouds: false);
        } else {
          _decor(Decor.cloud, isCentred ? -104 : -74, -128, 22, isLoose: true);
          if (isCentred) _decor(Decor.cloud, 96, -146, 19, isLoose: true);
        }
        _light();
        _hills(back: 0.16, front: 0.28);
        _star(of.large);
      case Scene.hard:
        _sky(hasClouds: false);
        _decor(Decor.cloud, -78, -128, 24, isLoose: true);
        _hills(back: 0.16, front: 0.28);
        _decor(Decor.tree, isCentred ? -112 : -86, onHill, 62,
            color: light, isLoose: true);
        if (isCentred) {
          _decor(Decor.tree, 116, 4, 76, color: leaf, isLoose: true);
        }
        _star(of.large);
    }
  }

  static const List<Color> _colours = <Color>[
    Color(0xFFFFC93C),
    Color(0xFF2FA8A0),
    Color(0xFFF2708F),
    Color(0xFF8A7BE0),
    Color(0xFFFFC93C),
    Color(0xFF2FA8A0),
    Color(0xFFF2708F),
  ];

  /// Of the candle.
  void _light() {
    if (art.pictures.large != 'candle' || !_hasRoom) return;
    final Rect place = Rect.fromCircle(
        center: _foot + const Offset(0, -104) * _u, radius: 52 * _u);
    if (!_isFree(place)) return;
    _drawings.add((_Pen p) =>
        p.glow(place.center.dx, place.center.dy, place.width / 2, 0xF3E3C3));
  }

  static const List<Color> _town = <Color>[
    Color(0xFF6C8CA8),
    Color(0xFF47678A),
    Color(0xFF5B7A99),
  ];

  void _flowers() {
    // They would be spread over the whole hill.
    if (isOnGround) return;
    for (int i = 0; i < 14; i++) {
      final double x = size.width * (i + 0.5) / 14;
      final Offset at = Offset(x, _foot.dy + (i.isEven ? 7 : 13) * _u);
      final double r = 2.6 * _u;
      if (at.dy > size.height - r ||
          !_isFree(Rect.fromCircle(center: at, radius: r * 2))) {
        continue;
      }
      _drawings
          .add((_Pen p) => p.dot(at.dx, at.dy, r, p.shade(_colours[i % 3])));
    }
  }

  void _snow() {
    for (int i = 0; i < 46; i++) {
      final _Chance chance = _Chance(art.seed + i);
      final Offset at = Offset(
          chance.some(5) * size.width, chance.some(6) * (_foot.dy - 14 * _u));
      final double r = chance.between(7, 1.1, 2.6) * _u;
      if (!_isFree(Rect.fromCircle(center: at, radius: r))) continue;
      _drawings.add((_Pen p) =>
          p.dot(at.dx, at.dy, r, Colors.white.withValues(alpha: 0.8)));
    }
    // A heap of it below the picture.
    final Rect heap = _at(0, 12, 176, 24);
    if (!_isFree(heap)) return;
    _drawings.add((_Pen p) => p.canvas
        .drawOval(heap, Paint()..color = p.shade(const Color(0xFFE9F4FA))));
  }

  void _lamps() {
    for (final (int i, double x) in <double>[
      -70,
      62,
      if (isCentred) 0,
    ].indexed) {
      final double r = 20 * _u;
      final double y = math.max(r * 1.5, _foot.dy - (i == 1 ? 154 : 128) * _u);
      final double at = _foot.dx + x * _u;
      if (i == 2 || !_isFree(Rect.fromLTRB(at - r, 0, at + r, y + r * 0.4))) {
        continue;
      }
      _drawings.add((_Pen p) {
        p.box(at - 1, 0, 2, y, const Color(0x99FFFFFF));
        if (_night) p.glow(at, y, r * 1.5);
        p.dot(at, y, r * 0.34, p.lit(0xFFE49A));
        p.canvas.drawArc(
            Rect.fromCenter(
                center: Offset(at, y), width: r * 2, height: r * 1.8),
            math.pi,
            math.pi,
            true,
            Paint()..color = p.shade(_colours[i]));
      });
    }
  }

  void _mountains() {
    for (final (double x, double w, double h) in <(double, double, double)>[
      (26, 170, 104),
      (-70, 120, 70),
      if (isCentred) (124, 130, 76),
    ]) {
      final Rect place = _at(x, -8, w, h);
      if (!_isFree(place)) continue;
      _drawings.add((_Pen p) {
        final Offset top = place.topCenter;
        p.canvas.drawPath(
            Path()
              ..addPolygon(<Offset>[
                place.bottomLeft,
                top,
                place.bottomRight,
              ], true),
            Paint()..color = Color.lerp(color, p.shade(Colors.white), 0.3)!);
        final double s = h * _u * 0.24;
        final double side = s * place.width / place.height / 2;
        p.canvas.drawPath(
            Path()
              ..addPolygon(<Offset>[
                top,
                top + Offset(side, s),
                top + Offset(side * 0.4, s * 0.8),
                top + Offset(0, s * 1.2),
                top + Offset(-side * 0.45, s * 0.8),
                top + Offset(-side, s),
              ], true),
            Paint()..color = p.shade(Colors.white));
      });
    }
  }

  void _road() {
    final double top = _foot.dy - 8 * _u;
    final double height = 26 * _u;
    _drawings.add((_Pen p) {
      p.box(0, top, size.width, height, _rgb(0x2B323C));
      for (double x = 6 * _u; x < size.width; x += 40 * _u) {
        final Rect mark =
            Rect.fromLTWH(x, top + height / 2 - _u, 22 * _u, 2.4 * _u);
        if (!_isFree(mark)) continue;
        p.box(mark.left, mark.top, mark.width, mark.height, _rgb(0xFFE9A8));
      }
    });
  }
}

/// The drawings of a [Scenery] on the colour of its card.
class SceneryPainter extends CustomPainter {
  SceneryPainter(this.scenery);

  final Scenery scenery;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    if (!scenery.isOnGround) {
      canvas.drawRect(Offset.zero & size, Paint()..color = scenery.color);
    }
    final _Pen pen = _Pen(canvas,
        seed: scenery.art.seed, night: scenery.art.night, sky: scenery.color);
    for (final void Function(_Pen) draw in scenery._drawings) {
      draw(pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SceneryPainter old) =>
      old.scenery.art != scenery.art ||
      old.scenery.size != scenery.size ||
      old.scenery.color != scenery.color ||
      old.scenery.isCentred != scenery.isCentred ||
      old.scenery.isOnGround != scenery.isOnGround ||
      old.scenery.isPlain != scenery.isPlain ||
      old.scenery.margin != scenery.margin ||
      old.scenery.unit != scenery.unit ||
      !_sameRects(old.scenery.words, scenery.words) ||
      !_sameRects(old.scenery.buttons, scenery.buttons);

  static bool _sameRects(List<Rect> a, List<Rect> b) =>
      a.length == b.length &&
      <int>[for (int i = 0; i < a.length; i++) i]
          .every((int i) => a[i] == b[i]);
}

/// A [Scenery] with its pictures in front, as large as the scenery.
class SceneryBackdrop extends StatelessWidget {
  const SceneryBackdrop(this.scenery, {super.key});

  final Scenery scenery;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
      size: scenery.size,
      child: RepaintBoundary(
          child: CustomPaint(
              painter: SceneryPainter(scenery),
              child: Stack(children: <Widget>[
                for (final SceneryPicture picture in scenery.pictures)
                  Positioned.fromRect(
                      rect: picture.place,
                      child: Transform.rotate(
                          angle: picture.turn * math.pi / 180,
                          child: FluentPicture(
                              picture.name, picture.place.width))),
              ]))));
}

Color _rgb(int rgb) => Color(0xFF000000 | rgb);

/// Numbers that only depend on [seed], so that an event keeps its picture.
class _Chance {
  const _Chance(this.seed);

  final int seed;

  int of(int index, int count) {
    // Random gives nearly the same first numbers for seeds that are close.
    int bits = (seed ^ index * 0x9E3779B1) & 0xFFFFFFFF;
    bits = (bits ^ bits >> 15) * 0x85EBCA6B & 0xFFFFFFFF;
    bits = (bits ^ bits >> 13) * 0xC2B2AE35 & 0xFFFFFFFF;
    return (bits ^ bits >> 16) % count;
  }

  double some(int index) => of(index, 1000) / 1000;
  double between(int index, double a, double b) => a + (b - a) * some(index);
}

final RegExp _pathToken = RegExp(r'-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?|[a-zA-Z]');
final Map<String, Path> _paths = <String, Path>{};

/// Reads the path of an SVG drawing, which is shorter than the calls it stands
/// for and can be opened in a drawing program. Knows M L H V C S Q T A Z.
Path _path(String data) {
  // Some are worked out for one event, so there is no end to them.
  if (_paths.length > 600) _paths.clear();
  return _paths[data] ??= _readPath(data);
}

Path _readPath(String data) {
  final List<String> tokens = <String>[
    for (final Match m in _pathToken.allMatches(data)) m[0]!,
  ];
  final Path path = Path();
  int i = 0;
  double number() => double.parse(tokens[i++]);
  String command = '';
  Offset at = Offset.zero;
  Offset start = Offset.zero;
  Offset control = Offset.zero;
  while (i < tokens.length) {
    if (RegExp('[a-zA-Z]').hasMatch(tokens[i])) command = tokens[i++];
    final bool relative = command == command.toLowerCase();
    final Offset from = relative ? at : Offset.zero;
    Offset point() => from + Offset(number(), number());
    Offset? bend;
    switch (command.toUpperCase()) {
      case 'M':
        start = at = point();
        path.moveTo(at.dx, at.dy);
        command = relative ? 'l' : 'L';
      case 'L':
        at = point();
        path.lineTo(at.dx, at.dy);
      case 'H':
        at = Offset(from.dx + number(), at.dy);
        path.lineTo(at.dx, at.dy);
      case 'V':
        at = Offset(at.dx, from.dy + number());
        path.lineTo(at.dx, at.dy);
      case 'C':
        final Offset a = point();
        bend = point();
        at = point();
        path.cubicTo(a.dx, a.dy, bend.dx, bend.dy, at.dx, at.dy);
      case 'S':
        final Offset a = at * 2 - control;
        bend = point();
        at = point();
        path.cubicTo(a.dx, a.dy, bend.dx, bend.dy, at.dx, at.dy);
      case 'Q':
        bend = point();
        at = point();
        path.quadraticBezierTo(bend.dx, bend.dy, at.dx, at.dy);
      case 'T':
        bend = at * 2 - control;
        at = point();
        path.quadraticBezierTo(bend.dx, bend.dy, at.dx, at.dy);
      case 'A':
        final Radius radius = Radius.elliptical(number(), number());
        final double rotation = number();
        final bool large = number() == 1;
        final bool clockwise = number() == 1;
        at = point();
        path.arcToPoint(at,
            radius: radius,
            rotation: rotation,
            largeArc: large,
            clockwise: clockwise);
      case 'Z':
        path.close();
        at = start;
      default:
        throw FormatException('Cannot draw this', data, i);
    }
    control = bend ?? at;
  }
  return path;
}

class _Pen {
  _Pen(this.canvas, {required int seed, required this.night, required this.sky})
      : _chance = _Chance(seed);

  final Canvas canvas;
  final bool night;

  /// Behind everything, for a moon that is not full.
  final Color sky;
  final _Chance _chance;

  /// Clothes, a sail or a door.
  static const Color _accent = Color(0xFFE65C7C);

  /// How a thing of this colour looks here: at night a little dark and bluish.
  Color shade(Color color) => night
      ? Color.lerp(
          Color.from(
              alpha: color.a,
              red: color.r * 0.46 + 0.02,
              green: color.g * 0.49 + 0.03,
              blue: color.b * 0.63 + 0.09),
          color,
          0.5)!
      : color;

  Color c(int rgb) => shade(_rgb(rgb));

  /// Something that shines by itself.
  Color lit(int rgb) => _rgb(rgb);
  Color byNight(Color day, Color night) => this.night ? night : day;
  Color get accent => shade(_accent);
  Color get cloud => night
      ? Color.lerp(sky, Colors.white, 0.22)!
      : _rgb(0xE3E9EF).withValues(alpha: 0.95);
  Color get pale => shade(_rgb(0xE3E9EF));

  /// The same for this event every time: from 0 to 1, and one of a few.
  double some(int index) => _chance.some(index);
  double between(int index, double a, double b) => _chance.between(index, a, b);
  T one<T>(int index, List<T> of) => of[_chance.of(index, of.length)];

  /// [decor] so that its box is [place].
  void draw(Decor decor, Rect place, {Color? color, bool flip = false}) {
    canvas
      ..save()
      ..translate(place.left, place.top)
      ..scale(place.width / decor.box.width, place.height / decor.box.height);
    if (flip) {
      canvas
        ..translate(decor.box.width, 0)
        ..scale(-1, 1);
    }
    canvas.translate(-decor.box.left, -decor.box.top);
    final Color own = shade(color ?? _accent);
    switch (decor) {
      case Decor.hotAirBalloon:
        _envelope(own, c(0xFFCC55));
      case Decor.balloon:
        _balloon(own);
      case Decor.gift:
        _gift(own);
      case Decor.arch:
        _arch();
        _couple();
      case Decor.tree:
        tree(0, 0, 1, color == null ? c(0x3F8A66) : own);
      case Decor.fruitTree:
        _fruitTree();
      case Decor.palm:
        fill('M10 168q70-46 140 0z', c(0xF6D08C));
        _palm(82, 146, 0.92, 4);
      case Decor.boat:
        _boat();
      case Decor.house:
        _house();
      case Decor.school:
        _schoolHouse();
      case Decor.bench:
        _bench();
      case Decor.snowman:
        _snowman();
      case Decor.christmasTree:
        _fir(true);
      case Decor.fir:
        _fir(false);
      case Decor.basket:
        _basket();
      case Decor.kennel:
        _kennel();
      case Decor.cloud:
        cloudAt(0, 0, 1);
      case Decor.firework:
        _burst(0, 0, 34, color ?? _accent, 12);
      case Decor.lamp:
        if (night) glow(0, -16, 12);
        fill('M0-24c6 7 5 14 0 14s-6-7 0-14z', lit(0xFF8A2A));
        fill('M0-18c3 4 3 8 0 8s-3-4 0-8z', lit(0xFFE28A));
        fill('M-13-10h26q-4 10-12 10h-2q-8 0-12-10z', lit(0xC9683A));
      case Decor.coins:
        _coins();
      case Decor.tower:
        _tower(own);
      case Decor.loudspeaker:
        box(-27, -66, 54, 66, c(0x3A3F5C), 6);
        dot(0, -50, 8, c(0x8A8FC0));
        dot(0, -23, 16, c(0x8A8FC0));
        dot(0, -23, 6, c(0x3A3F5C));
      case Decor.drums:
        line('M-42-54h30M-27-54V0M16-62h32M32-62V0', c(0xFFC93C), 3);
        dot(0, -24, 24, accent);
        dot(0, -24, 17, c(0xFFEEDD));
      case Decor.notes:
        line('M3 0v-15l9-3v14', own, 2.2);
        dot(0, 0, 3.6, own);
        dot(9, -3, 3.6, own);
      case Decor.signpost:
        line('M0-2v-46', c(0x6A4A34), 4);
        fill('M-22-58h38l9 9-9 9h-38z', c(0xFFF3DC));
        line('M-14-49h22', c(0x6A4A34), 2.4);
      case Decor.flag:
        line('M0-1v-77', c(0x7A5138), 3.4);
        fill('M1-78h40l-9 11 9 11H1z', own);
    }
    canvas.restore();
  }

  /// See [GarlandPainter].
  void garland(double width, bool hasLamps, bool Function(Rect) isFree,
      {bool isOnYellow = false}) {
    final double u = width / 412;
    double sag(double x) => (28 - 27 * math.pow(2 * x / width - 1, 2)) * u;
    canvas.drawPath(
        Path()
          ..moveTo(0, sag(0))
          ..quadraticBezierTo(width / 2, 55 * u, width, sag(width)),
        Paint()
          ..color = hasLamps ? _rgb(0xC08AA0) : _rgb(0x882255)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8 * u);
    const int count = 8;
    for (int i = 0; i < count; i++) {
      final double x = (i + 0.5) * width / count;
      final double y = sag(x);
      if (hasLamps) {
        if (!isFree(
            Rect.fromCircle(center: Offset(x, y + 5 * u), radius: 9 * u))) {
          continue;
        }
        glow(x, y + 5 * u, 10 * u);
        dot(x, y + 5 * u, 3.4 * u, lit(0xFFE49A));
      } else {
        if (!isFree(Rect.fromLTWH(x - 11 * u, y, 22 * u, 20 * u))) continue;
        canvas.drawPath(
            Path()
              ..moveTo(x - 11.5 * u, y - u)
              ..relativeLineTo(23 * u, 0)
              ..relativeLineTo(-11.5 * u, 20 * u)
              ..close(),
            Paint()
              ..color = shade(<Color>[
                isOnYellow ? Colors.white : _rgb(0xFFC93C),
                _rgb(0x1F8A86),
                _accent,
                _rgb(0x6A5BC0),
              ][i % 4]));
      }
    }
  }

  void sunOrMoon(double x, double y, double radius) {
    if (!night) {
      dot(x, y, radius, lit(0xFFC93C));
      return;
    }
    dot(x, y, radius, lit(0xFFEFC2));
    if (some(90) < 0.6) {
      dot(x - radius * 0.42, y - radius * 0.22, radius * 0.86, sky);
    } else {
      dot(x - radius * 0.3, y - radius * 0.2, radius * 0.2, lit(0xEBD69C));
      dot(x + radius * 0.3, y + radius * 0.35, radius * 0.15, lit(0xEBD69C));
    }
  }

  void stars(Size size, bool Function(Rect) isFree) {
    final double u = size.width / 360;
    for (int i = 0; i < 26; i++) {
      final Offset at =
          Offset(some(200 + i) * size.width, some(300 + i) * size.height * 0.6);
      if (!isFree(Rect.fromCircle(center: at, radius: 2 * u))) continue;
      dot(at.dx, at.dy, (i % 4 == 0 ? 1.7 : 1) * u,
          Colors.white.withValues(alpha: i % 3 == 0 ? 0.8 : 0.5));
    }
  }

  void _balloon(Color color) {
    line('M0 34q12 53-7 105', c(0x882255), 1.8);
    fill('M-7 42h14l-7-10z', color);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 63, height: 71),
        Paint()..color = color);
    line('M-18-10q3-12 14-14', Colors.white.withValues(alpha: 0.6), 2.8);
  }

  void _coins() {
    final int count = one(20, <int>[5, 6, 7]);
    for (int i = 0; i < count; i++) {
      box(-16 + (i.isOdd ? 1.5 : 0), -8.0 * (i + 1), 32, 8,
          lit(i.isOdd ? 0xE9A92E : 0xFFC93C), 3);
    }
    final double top = -8.0 * count;
    line('M0 ${top}v-14', c(0x7ED9A0), 3);
    at(0, top - 12, 1, () {
      fill('M0 0q-2-14-16-14 1 14 16 14z', c(0x7ED9A0));
      fill('M0-3q2-14 16-14-1 14-16 14z', c(0x5FC78A));
    });
  }

  void _tower(Color color) {
    box(-15, -110, 30, 110, color, 3);
    for (int n = 0; n < 12; n++) {
      final bool isOn = _chance.of(400 + n, 5) < 2;
      box(-10.0 + n % 2 * 12, -101 + n ~/ 2 * 16, 7, 9,
          isOn ? lit(0xFFE9B8) : c(0xA9C4DA), 1.5);
    }
  }

  void fill(String path, Color color) =>
      canvas.drawPath(_path(path), Paint()..color = color);

  void line(String path, Color color, [double width = 3]) => canvas.drawPath(
      _path(path),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);

  void box(
    double x,
    double y,
    double w,
    double h,
    Color color, [
    double radius = 0,
  ]) =>
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, w, h), Radius.circular(radius)),
          Paint()..color = color);

  void dot(double x, double y, double radius, Color color) =>
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);

  void at(
    double x,
    double y,
    double scale,
    VoidCallback draw, {
    double turn = 0,
    bool flip = false,
  }) {
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(turn * math.pi / 180)
      ..scale(flip ? -scale : scale, scale);
    draw();
    canvas.restore();
  }

  /// Rings instead of a blur, which would be slow.
  void glow(double x, double y, double radius, [int rgb = 0xFFD98A]) {
    for (final double part in <double>[1, 0.7, 0.45]) {
      dot(x, y, radius * part, _rgb(rgb).withValues(alpha: 0.13));
    }
  }

  void cloudAt(double x, double y, double scale) => at(
      x,
      y,
      scale,
      () => fill(
          'M0 0a14 14 0 0 1 4-27 22 22 0 0 1 41-6 18 18 0 0 1 27 14A10 10 0 0 1 '
          '72 0z',
          cloud));

  void tree(double x, double y, double scale, Color crown) =>
      at(x, y, scale, () {
        box(-4, -30, 8, 30, c(0x5B3A3A));
        fill('M0-92c22 0 32 26 28 44s-14 24-28 24-24-6-28-24 6-44 28-44z',
            crown);
        fill('M0-92c22 0 32 26 28 44s-14 24-28 24c14-10 20-40 0-68z',
            Colors.black.withValues(alpha: 0.07));
      });

  void heart(double x, double y, double size, Color color) =>
      at(x, y, size, () => fill('M0 6C-12-3-7-12 0-6 7-12 12-3 0 6z', color));

  void _envelope(Color color, Color stripe) {
    fill(
        'M0-58c34 0 50 26 50 48S26 30 12 46h-24C-26 30-50 12-50-10s16-48 '
        '50-48z',
        color);
    fill(
        'M0-58c18 0 26 26 26 48S14 30 6 46H-6C-14 30-26 12-26-10S-18-58 0'
        '-58z',
        stripe);
    fill('M0-58c6 0 8 26 8 48S5 30 2 46h-4C-5 30-8 12-8-10S-6-58 0-58z', color);
    line('M-11 46l3 16M11 46L8 62', c(0x113355), 2);
    if (night) fill('M0 62q-7-8 0-16 7 8 0 16z', lit(0xFFE28A));
    box(-11, 60, 22, 17, c(0x884433), 4);
  }

  void _palm(double x, double y, double scale, double lean) =>
      at(x, y, scale, () {
        line('M0 0C-2-30 4-62 14-92', c(0x8A4B32), 8);
        canvas.translate(14, -92);
        for (final (int i, int angle) in <int>[
          -8,
          28,
          62,
          150,
          186,
          222,
        ].indexed) {
          canvas
            ..save()
            ..rotate((20 - angle) * math.pi / 180);
          if (angle > 90) canvas.scale(1, -1);
          fill('M0 0c12-20 34-22 48-6-18-4-32 0-48 6z',
              c(i.isOdd ? 0x1F8A5F : 0x136B4C));
          canvas.restore();
        }
        dot(-2, 5, 5, c(0x5B2D22));
        dot(6, 5, 5, c(0x7A3F2C));
      }, turn: lean);

  Color _skin() => lit(one(80, <int>[0x884433, 0xC68642, 0xF1C27D, 0x5C3A21]));

  void _couple() {
    final Color skin = shade(_skin());
    // The veil first, then the two of them.
    fill('M244 190q-22 26-20 54h20z', pale.withValues(alpha: 0.7));
    fill('M249 199q8 0 9 10l3 12 9 25h-42l12-25 1-12q1-10 8-10z', pale);
    dot(250, 190, 8.4, skin);
    fill('M240 192a10 10 0 0 1 19-7c-7-1-12 1-19 7z', c(0x5A3020));
    fill('M269 246v-36q0-12 10-12t10 12v36h-8v-20h-4v20z', c(0x2F3557));
    fill('M276 198h6l-3 14z', c(0xFFFFFF));
    dot(279, 188, 8.4, skin);
    fill('M270 187a9.500 9.500 0 0 1 18-2c-6-3-11-3-18 2z', c(0x221133));
    line('M257 211l8 5M272 208l-6 8', skin, 3.4);
    dot(263, 214, 4, accent);
    dot(268, 216, 4, c(0xF7B6C6));
    dot(265, 219, 3.4, c(0xFFFFFF));
  }

  void _boat() {
    fill('M-26 0h52l-8 13h-36z', c(0xBB3344));
    fill('M-2-48v44h-22z', pale);
    fill('M3-54V-4h24z', accent);
    if (night) {
      glow(20, -4, 14);
      dot(20, -4, 2.8, lit(0xFFE49A));
    }
  }

  void _gift(Color gift) {
    final double lid = between(4, 192, 206);

    box(42, lid + 6, 62, 254 - lid - 6, gift, 4);
    box(38, lid - 3, 70, 14, Color.lerp(gift, Colors.black, 0.2)!, 4);
    box(67, lid - 3, 12, 257 - lid, c(0xFFE9A8));
    at(73, lid - 3, 0.85, () {
      fill(
          'M0 0c-28-4-26-26-10-20 8 3 10 12 10 20 0-8 2-17 10-20 16-6 18 16'
          '-10 20z',
          c(0xFFE9A8));
    });
  }

  void _schoolHouse() {
    final Color window = byNight(c(0x113355), lit(0xFFD977));
    final int brick = one(6, <int>[0xDD6655, 0xC9795A, 0xB65A6A]);

    line('M0-184v-24', c(0x113355), 2);
    fill('M1-208h20l-5 6 5 6H1z', accent);
    box(-19, -150, 38, 70, c(brick));
    fill('M-25-150l25-34 25 34z', c(0x113355));
    if (night) glow(0, -128, 22);
    dot(0, -128, 12, byNight(Colors.white, lit(0xFFE9A8)));
    line('M0-135v7h5', _rgb(0x113355), 2);
    box(-91, -78, 182, 78, c(brick));
    box(-91, -84, 182, 9, c(0xFFEEDD));
    fill('M-45-82l45-26 45 26z', c(0xFFEEDD));
    box(-41, -80, 82, 80, c(0xEEDDBB));
    for (final double x in <double>[-35, -14, 7, 28]) {
      box(x, -76, 8, 68, c(0xFFFFFF));
    }
    box(-7, -48, 14, 42, window, 7);
    for (final (int i, double x) in <double>[-81, -61, 51, 71].indexed) {
      // Somebody always works late, but not everybody.
      final bool dark = night && some(20 + i) < 0.35;
      box(x, -64, 11, 19, dark ? c(0x113355) : window, 5);
      box(x, -34, 11, 19, window, 5);
    }
    box(-53, -6, 106, 7, c(0xFFFFFF));
  }

  void _fruitTree() {
    box(-7, -64, 15, 66, c(0x774433), 4);
    line('M1-40l16-14', c(0x774433), 6);
    dot(-28, -72, 28, c(0x339966));
    dot(28, -74, 30, c(0x339966));
    dot(0, -104, 36, c(0x33AA77));
    final Color fruit =
        byNight(one(8, <Color>[_rgb(0xFFDD88), _rgb(0xF2788A)]), lit(0xFFDD88));
    for (final (double a, double b) in <(double, double)>[
      (-14, -112), (38, -66), (14, -90), (-34, -68), (20, -120), //
    ]) {
      dot(a, b, 4.6, fruit);
    }
  }

  void _bench() {
    line('M-16 0v-14M16 0v-14', c(0x5B3A3A), 3);
    box(-21, -17, 42, 5, accent, 2);
    box(-21, -29, 42, 5, accent, 2);
    line('M-16-14v-14M16-14v-14', c(0x5B3A3A), 3);
  }

  void _house() {
    final int wall = one(2, <int>[0xEEBB88, 0xE8D2B0, 0xD9A7A0]);

    box(24, -134, 16, 42, c(0xAA4444));
    box(-56, -78, 112, 80, c(wall));
    fill('M-70-74L0-128l70 54z', c(0xDD5555));
    if (night) {
      glow(-34, -45, 30);
      glow(38, -45, 30);
    }
    dot(0, -94, 9, lit(0xFFDD88));
    line('M0-103v18M-9-94h18', c(0xDD5555), 2);
    box(-12, -44, 24, 46, night ? shade(_accent) : _accent, 3);
    dot(6, -20, 2, lit(0xFFDD88));
    for (final double x in <double>[-46, 26]) {
      box(x, -58, 24, 26, lit(0xFFDD88), 3);
      line('M${x + 12}-58v26M$x-45h24', c(0xDD5555), 2);
    }
  }

  /// With flowers, around 264 x 176.
  void _arch() {
    line('M212 240V176a52 52 0 0 1 104 0V240', c(0xE6D9C6), 7);
    final int side = one(8, <int>[0xFFFFFF, 0xFFD98A, 0xF59AB0]);
    for (int i = 0; i <= 12; i++) {
      final double angle = math.pi * (1 + i / 12);
      final double x = 264 + math.cos(angle) * 52;
      final double y = 176 + math.sin(angle) * 52;
      dot(x + 4, y + 5, 6, c(0x5FA878));
      dot(x, y, 6.0 + _chance.of(20 + i, 4),
          i % 3 == 0 ? c(side) : (i % 3 == 1 ? accent : c(0xF7B6C6)));
    }
  }

  /// With a cushion.
  void _basket() {
    box(258, 224, 74, 30, c(0xB67A45), 10);
    line('M264 234h62M264 243h62', c(0x8F5A2E), 2.4);
    box(263, 216, 64, 13, accent, 6);
  }

  void _kennel() {
    if (night) glow(300, 212, 40);
    box(266, 200, 70, 54, c(0xD9A066));
    line('M266 218h70M266 236h70', c(0xB98048), 2);
    fill('M256 204l45-38 45 38z', accent);
    fill('M286 254v-24a15 15 0 0 1 30 0v24z',
        byNight(c(0x4A2A1A), lit(0xFFC96B)));
  }

  void _snowman() {
    line('M-14-32l-18-12M14-32l18-10', c(0x5B3A2A), 2.6);
    dot(0, -14, 19, _snowColour);
    dot(0, -40, 14, _snowColour);
    dot(0, -60, 10.5, _snowColour);
    if (!night) {
      line('M-13-28q13 9 26 0M-9-50q9 6 18 0', _rgb(0xBFD5E4), 2);
    }
    line('M-10-51q10 6 20 0l5 13', accent, 5);
    dot(-3, -62, 1.6, _rgb(0x1C2A3A));
    dot(4, -62, 1.6, _rgb(0x1C2A3A));
    fill('M1-59l13 2-13 2z', c(0xF08A2E));
    box(-8, -82, 16, 14, c(0x2A2F45), 1);
    box(-13, -70, 26, 4, c(0x2A2F45), 2);
  }

  void _fir(bool decorated) {
    box(-7, -16, 14, 20, c(0x6A4030));
    fill('M0-78l46 66q-46 12-92 0z', c(0x1F6E4E));
    fill('M0-104l37 56q-37 11-74 0z', c(0x27805B));
    fill('M0-130l27 44q-27 9-54 0z', c(0x2F9168));
    if (!decorated) return;
    const List<(double, double)> places = <(double, double)>[
      (-30, -18), (-10, -14), (12, -14), (32, -19), (-20, -36), (2, -32), //
      (22, -38), (-20, -54), (0, -50), (18, -56), (-10, -72), (9, -70),
      (-9, -90), (10, -92), (0, -106),
    ];
    for (final (int i, (double x, double y)) in places.indexed) {
      final Color bulb = _rgb(<int>[0xFFCC4D, 0xF2566A, 0xF7F2E2][i % 3]);
      if (night) glow(x, y, 7);
      dot(x, y, 3.2, i % 3 == 1 ? _accent : bulb);
    }
    if (night) glow(0, -133, 18);
    fill(
        'M0-145l3.500 8 8.500 1-6.500 6 2 8.500-7.500-4.500-7.500 4.500 2-8.500'
        '-6.500-6 8.500-1z',
        lit(0xFFD35A));
  }

  void _burst(double x, double y, double radius, Color color, int rays) {
    if (night) dot(x, y, radius * 1.15, color.withValues(alpha: 0.08));
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = radius / 15
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < rays; i++) {
      final Offset way = Offset.fromDirection(i * 2 * math.pi / rays + 0.2);
      final Offset middle = Offset(x, y);
      canvas.drawLine(
          middle + way * radius * 0.34, middle + way * radius * 0.8, paint);
      canvas.drawCircle(middle + way * radius, radius / 13, paint);
      final Offset between =
          Offset.fromDirection((i + 0.5) * 2 * math.pi / rays + 0.2);
      canvas.drawCircle(middle + between * radius * 0.6, radius / 22,
          Paint()..color = lit(0xFFF3C8));
    }
  }

  Color get _snowColour => byNight(_rgb(0xE3E9EF), _rgb(0xAFC0E6));
}
