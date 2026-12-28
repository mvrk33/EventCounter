part of 'scene_art.dart';

/// The things of a scene around a number in the middle of the page. They stand
/// on the page itself, without a sky or hills, and never touch [quiet].
class AroundPainter extends CustomPainter {
  const AroundPainter(this.art, {required this.scale, this.quiet = Rect.zero});

  /// With the colour of the page as its sky.
  final SceneArt art;

  /// The size of a drawing unit.
  final double scale;

  /// Kept free for the words, in the units of the drawing. It is in the middle.
  final Rect quiet;

  /// How wide the arrangement is. A wider canvas has more room at the sides.
  static const double width = 412;

  /// Kept for what stands below the words.
  static const double lowerHeight = 104;

  @override
  void paint(Canvas canvas, Size size) {
    final double side = (size.width / scale - width) / 2;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(scale)
      ..translate(side, 0);
    _Pen(
      canvas,
      art,
      Rect.fromLTWH(-side, 0, size.width / scale, size.height / scale),
      quiet: quiet,
    ).drawAround();
    canvas.restore();
  }

  @override
  bool shouldRepaint(AroundPainter old) =>
      old.art != art || old.scale != scale || old.quiet != quiet;
}

extension _Around on _Pen {
  static const double _middle = AroundPainter.width / 2;

  /// Where everything stands.
  double get _floor => view.bottom - 5;

  /// How large something of this [height] can be below the words.
  double _fit(double height, [double most = 1.2]) => math.min(
      most, (_floor - math.max(quiet.bottom, view.top + 20) - 5) / height);

  /// How wide the space beside the number is.
  double get _beside => quiet.isEmpty ? 120 : quiet.left;

  /// The middle of that space, but not too close to the number.
  double get _left => (_beside / 2).clamp(28, 58);
  double get _right => AroundPainter.width - _left;

  /// How large things beside the number are.
  double get _size => (_beside / 100).clamp(0.58, 1);

  void drawAround() {
    // Without a sky around them, dark things could hardly be seen.
    near(_things, 0.4);
  }

  void _things() {
    // The others have them around their moon.
    if (night &&
        const <Scene>{
          Scene.birthday, Scene.concert, Scene.food, Scene.fireworks, //
        }.contains(art.scene)) {
      stars();
    }
    switch (art.scene) {
      case Scene.balloon:
        _weather();
        tree(84, _floor, 0.7, 0x338866);
        tree(330, _floor, 0.85, 0x338866);
        at(_middle, _floor - 82 * _fit(140), _fit(140),
            () => _envelope(accent, bright(0xFFCC55)));
      case Scene.birthday:
        _garland();
        _balloon(_left, 104, 22, any(0xFFC93C), _floor - 78);
        _balloon(_right + 6 * _size, 92, 25, accent, _floor - 62);
        _balloon(332, quiet.bottom + 22, 17, any(0x1F8A86), _floor - 12);
        at(88, _floor, 0.92, () {
          canvas.translate(-73, -254);
          _gift();
        });
        near(() => at(_middle, _floor, _fit(133), _cake), 0.62);
      case Scene.flight:
        _weather();
        cloudAt(38, _floor - 8, 0.95);
        cloudAt(306, _floor - 2, 0.9);
        line(
            'M112 ${_floor - 14}L142 ${_floor - 24}M96 ${_floor - 30}'
            'L132 ${_floor - 41}',
            cloud,
            4);
        at(_middle + 6, _floor - 48, _fit(120), _plane, turn: -13);
      case Scene.beach:
        _weather();
        _sea();
      case Scene.love:
        _garland(isOnlyByNight: true);
        _weather();
        for (final (double x, double y, double size)
            in <(double, double, double)>[
          (_left - 8, 118, 1.5), (_left + 16, 140, 1), //
          (_right - 14, 112, 1), (_right + 8, 134, 1.6),
        ]) {
          heart(x, y, size * _size, size > 1.2 ? accent : any(0xF59AB0));
        }
        tree(104, _floor, 0.72, 0x74B585);
        tree(62, _floor, 0.5, 0x5FA878);
        tree(316, _floor, 0.8, 0x5FA878);
        at(_middle, _floor, _fit(134), () {
          canvas.translate(-264, -246);
          _arch();
          near(_couple);
        });
      case Scene.home:
        _weather();
        tree(102, _floor, 0.78, 0x4A9468);
        tree(322, _floor, 0.9, 0x3F8A66);
        if (night) glow(56, _floor - 44, 22);
        line('M56 ${_floor}v-40', c(0x51606E), 3.5);
        dot(56, _floor - 44, 6, lit(0xFFCB55));
        at(_middle, _floor, _fit(135), _house);
      case Scene.nature:
        _weather();
        _flowers();
        tree(112, _floor, 0.62, 0x339966);
        at(296, _floor, 1, _bench);
        tree(350, _floor, 0.75, 0x339966);
        at(_middle, _floor, _fit(142), _fruitTree);
      case Scene.school:
        _weather();
        tree(104, _floor, 0.85, 0x448866);
        tree(60, _floor, 0.55, 0x5C9A6E);
        tree(310, _floor, 0.95, 0x448866);
        at(_middle, _floor, _fit(210), _schoolHouse);
      case Scene.work:
        _weather();
        _town();
        near(() => at(_middle, _floor, _fit(72), () {
              canvas
                ..scale(1 / 0.92)
                ..translate(-between(10, 104, 146), -254);
              _walker();
            }));
      case Scene.concert:
        _garland();
        _notes();
        _amp(74);
        _drums(312);
        at(_middle, _floor, _fit(106), _singer);
      case Scene.food:
        _lamps();
        box(36, _floor - 1, 340, 5, c(0xD9A066), 2);
        near(() {
          at(96, _floor, 1, _cakes);
          at(318, _floor, 1.05, _cup);
          at(_middle, _floor, _fit(94), _bowl);
        }, 0.62);
      case Scene.sport:
        _weather(0xFF8844);
        tree(98, _floor, 0.8, 0x338855);
        tree(58, _floor, 0.55, 0x4A9A5E);
        line('M306 ${_floor}v-78', c(0x7A5138), 3.4);
        fill('M307 ${_floor - 78}h40l-9 11 9 11h-40z', accent);
        tree(360, _floor, 0.5, 0x338855);
        near(() => at(_middle, _floor, _fit(84), () {
              canvas
                ..scale(1 / 1.12)
                ..translate(-between(7, 186, 206), -250);
              _runner();
            }));
      case Scene.money:
        _weather();
        _coins(56, 4);
        _coins(92, 7, hasPlant: true);
        _coins(318, 5);
        near(() => at(_middle, _floor, _fit(116), _pig));
      case Scene.dog:
      case Scene.cat:
        _pets(isCat: art.scene == Scene.cat);
      case Scene.winter:
        _weather(0xFFD98A);
        _flakes();
        at(330, _floor, 0.58, () => _fir(false));
        at(362, _floor, 0.42, () => _fir(false));
        at(88, _floor, 1, _snowman);
        at(_middle, _floor, _fit(149), () => _fir(true));
        for (final (double x, double height, Color color)
            in <(double, double, Color)>[
          (144, 22, accent), (252, 26, any(0x3E7CC0)),
          (280, 17, any(0xD9423A)), //
        ]) {
          box(x, _floor - height, 23, height, color, 2);
          box(x + 9, _floor - height, 5, height, c(0xFFE9B8));
        }
      case Scene.fireworks:
        _celebration();
      case Scene.road:
        _weather();
        tree(358, _floor - 4, 0.72, 0x4A9468);
        line('M66 ${_floor - 4}v-50', c(0x6A4A34), 4);
        fill('M44 ${_floor - 58}h38l9 9-9 9h-38z', c(0xE9C48F));
        box(24, _floor - 6, 364, 10, c(0x59636F), 5);
        for (double x = 40; x < 370; x += 34) {
          box(x, _floor - 2, 18, 2.4, lit(0xFFE9A8), 1);
        }
        at(_middle, _floor - 8, _fit(76), _car);
    }
  }

  /// Sun or moon at the right of the number, a cloud at the left.
  void _weather([int sun = 0xFFC93C]) {
    sunOrMoon(_right + 4 * _size, 60, 23 * _size, sun);
    cloudAt(_left - 34 * _size, 92, 0.9 * _size);
  }

  /// Flags on a string over the whole width, or lamps by night.
  void _garland({bool isOnlyByNight = false}) {
    if (isOnlyByNight && !night) return;
    final double half = view.width / 2;
    double sag(double x) => 27 - 27 * math.pow((x - _middle) / half, 2) + 1;
    line(
        'M${view.left - 4} ${sag(view.left - 4)}Q$_middle ${2 * 28 - 1} '
        '${view.right + 4} ${sag(view.right + 4)}',
        byNight(any(0x882255), any(0xC08AA0)),
        1.8);
    final int count = (view.width / 52).round();
    for (int i = 0; i < count; i++) {
      final double x = view.left + (i + 0.5) * view.width / count;
      // In the middle they hang over the number, so they are shorter there.
      final double long =
          quiet.inflate(12).left < x && x < quiet.inflate(12).right ? 13 : 21;
      final double y = sag(x);
      if (night) {
        glow(x, y + 5, 10);
        dot(x, y + 5, 3.4, lit(0xFFE49A));
      } else {
        fill(
            'M${x - long / 2 - 1} ${y - 1}h${long + 2}'
            'l${-long / 2 - 1} ${long * 0.95}z',
            <Color>[
              any(0xFFC93C),
              any(0x1F8A86),
              accent,
              any(0x6A5BC0)
            ][i % 4]);
      }
    }
  }

  /// A balloon on a string that ends at [end].
  void _balloon(double x, double y, double radius, Color color, double end) {
    final double r = radius * (y < quiet.bottom ? _size : 1);
    line(
        'M$x ${y + r}q${r * 0.35} ${(end - y - r) * 0.5} ${-r * 0.2} '
        '${end - y - r}',
        any(0x882255),
        1.8);
    fill('M${x - r * 0.2} ${y + r * 1.24}h${r * 0.4}l${-r * 0.2}-${r * 0.3}z',
        color);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: r * 1.86, height: r * 2.1),
        Paint()..color = color);
    line(
        'M${x - r * 0.52} ${y - r * 0.3}q${r * 0.1}-${r * 0.34} '
        '${r * 0.4}-${r * 0.42}',
        Colors.white.withValues(alpha: 0.6),
        2.8);
  }

  void _sea() {
    final bool hasShore = view.width > AroundPainter.width + 40;
    final double from = hasShore ? 0 : view.left;
    final double to = hasShore ? AroundPainter.width : view.right;
    final double top = _floor - 28;
    canvas.save();
    // On a tablet the sea does not go up to the edge of the screen.
    if (hasShore) {
      canvas.clipRRect(RRect.fromLTRBR(
          from, top - 20, to, view.bottom + 30, const Radius.circular(36)));
    }
    final double wave = (to - from) / 4;
    fill(
        'M$from ${top + 2}q${wave / 2}-12 $wave 0t$wave 0t$wave 0t$wave 0'
        'V${view.bottom + 1}H${from}z',
        byNight(c(0x35B5AC), lit(0x17556F)));
    canvas.restore();
    at(112, top + 8, 1.05, _boat);
    // A high palm if there is room for it beside the number.
    final bool isTall = quiet.right < 296;
    fill('M262 ${top + 14}q62-46 124 0z', c(0xF6D08C));
    near(
        () => _palm(334, top - 4,
            isTall ? 0.92 : (top - quiet.bottom - 9) / 128, isTall ? 4 : 0),
        0.25);
  }

  void _flowers() {
    for (int i = 0; i < 12; i++) {
      final double x = 22 + i * 33 + between(20 + i, -8, 8);
      final double height = between(40 + i, 6, 11);
      line('M$x ${_floor}v-$height', c(0x2A7A55), 1.8);
      dot(x, _floor - height, 3.2,
          <Color>[accent, any(0xF59AB0), any(0xFFC93C)][i % 3]);
    }
  }

  /// Houses at both sides, higher towards the edges.
  void _town() {
    final double high = _fit(1, 98);
    for (final (int i, (double x, double w, double part, int color))
        in const <(double, double, double, int)>[
      (20, 38, 0.98, 0x47678A), (62, 34, 0.62, 0x6C8CA8), //
      (100, 40, 0.8, 0x5B7A99),
      (272, 40, 0.72, 0x5B7A99), (316, 32, 0.95, 0x47678A), //
      (352, 40, 0.6, 0x6C8CA8),
    ].indexed) {
      final double height = high * part;
      box(x, _floor - height, w, height, any(color), 3);
      final int columns = (w - 6) ~/ 11;
      for (int n = 0; n < columns * ((height - 14) ~/ 15); n++) {
        final bool isOn = _chance(art.seed, 400 + i * 60 + n, 5) < 2;
        box(
            x + (w - columns * 11 + 4) / 2 + n % columns * 11,
            _floor - height + 9 + n ~/ columns * 15,
            7,
            9,
            isOn
                ? byNight(c(0xFFE9B8), lit(0xFFD977))
                : byNight(c(0xCFE3F2), c(0x24384F)),
            1.5);
      }
    }
  }

  void _notes() {
    for (final (int i, (double x, double y)) in <(double, double)>[
      (_left - 12, 96), (_left + 12, 140), //
      (_right - 10, 104), (_right + 12, 146),
    ].indexed) {
      at(x, y, 1.7 * _size, () {
        final Color color = i.isEven ? accent : any(0x6A5BC0);
        line('M3 0v-15l9-3v14', color, 2.2);
        dot(0, 0, 3.6, color);
        dot(9, -3, 3.6, color);
      });
    }
  }

  void _amp(double x) {
    box(x, _floor - 66, 54, 66, c(0x3A3F5C), 6);
    dot(x + 27, _floor - 50, 8, any(0x8A8FC0));
    dot(x + 27, _floor - 23, 16, any(0x8A8FC0));
    dot(x + 27, _floor - 23, 6, c(0x3A3F5C));
  }

  void _drums(double x) {
    line(
        'M${x - 42} ${_floor - 54}h30M${x - 27} ${_floor - 54}v54'
        'M${x + 16} ${_floor - 62}h32M${x + 32} ${_floor - 62}v62',
        any(0xD99A2B),
        3);
    dot(x, _floor - 24, 24, accent);
    dot(x, _floor - 24, 17, c(0xFFEEDD));
  }

  /// Hanging at both sides of the number.
  void _lamps() {
    for (final (int i, double x) in <double>[_left, _right].indexed) {
      final double y = i == 0 ? 72 : 88;
      final double r = 26 * _size;
      line('M$x 0V$y', c(0x5C3A2E), 2.4);
      if (night) glow(x, y + r, r * 1.3);
      dot(x, y + r, r * 0.32, lit(0xFFD977));
      fill('M${x - r} ${y + r}a$r ${r * 0.9} 0 0 1 ${2 * r} 0z',
          i == 0 ? any(0x3E7C78) : any(0xE3A02E));
    }
  }

  void _coins(double x, int count, {bool hasPlant = false}) {
    for (int i = 0; i < count; i++) {
      box(
          x + (i.isOdd ? 1.5 : 0),
          _floor - 8.0 * (i + 1),
          32,
          8,
          byNight(lit(i.isOdd ? 0xE9A92E : 0xFFC93C),
              lit(i.isOdd ? 0xA8772A : 0xC9983A)),
          3);
    }
    if (!hasPlant) return;
    final double top = _floor - 8.0 * count;
    line('M${x + 16} ${top}v-14', c(0x2F8A4E), 3);
    at(x + 16, top - 12, 1, () {
      fill('M0 0q-2-14-16-14 1 14 16 14z', c(0x3FAE63));
      fill('M0-3q2-14 16-14-1 14-16 14z', c(0x2F9A55));
    });
  }

  void _pets({required bool isCat}) {
    _weather();
    tree(76, _floor, 0.85, 0x5E9E5A);
    at(322, _floor, isCat ? 1 : 0.86, () {
      canvas.translate(isCat ? -295.0 : -301.0, -254);
      isCat ? _basket() : _kennel();
    });
    dot(134, _floor - 9, 9, isCat ? accent : any(0xD9423A));
    line('M126 ${_floor - 11}q9 5 16-1', c(0xFFFFFF), 1.8);
    near(() => at(_middle, _floor, _fit(110), () {
          canvas
            ..scale(1 / 1.02)
            ..translate(-between(7, 208, 226), -255);
          _animal(isCat: isCat);
        }));
  }

  void _flakes() {
    final Color color =
        night ? Colors.white.withValues(alpha: 0.6) : _rgb(0xBCD6E6);
    for (int i = 0; i < view.width / 9; i++) {
      final Offset place = Offset(view.left + between(500 + i, 0, view.width),
          between(600 + i, 0, _floor - 20));
      if (quiet.inflate(6).contains(place)) continue;
      dot(place.dx, place.dy, between(700 + i, 1.4, 3), color);
    }
  }

  void _celebration() {
    // With the glow around it.
    final double radius = math.min(36, (_beside - _left - 3) / 1.15);
    _burst(_left, 78, radius, art.accent, 12);
    _burst(_right, 70, radius, byNight(bright(0x6A5BC0), bright(0x9BB8FF)), 12);
    _burst(
        84, _floor - 52, 34, byNight(bright(0xE08A1E), bright(0xFFCC55)), 12);
    _burst(
        324, _floor - 50, 38, byNight(bright(0x1F8A86), bright(0x7FE0D0)), 14);
    // Little lamps, the largest one in the middle.
    for (final (double x, double size) in const <(double, double)>[
      (146, 1.3), (266, 1.3), (_middle, 2.6), //
    ]) {
      at(x, _floor, size, () {
        if (night) glow(0, -16, 14);
        fill('M0-24c6 7 5 14 0 14s-6-7 0-14z', lit(0xFF8A2A));
        fill('M-13-10h26q-4 10-12 10h-2q-8 0-12-10z', lit(0xC9683A));
      });
    }
  }
}
