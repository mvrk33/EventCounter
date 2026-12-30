import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/fluent_picture.dart';
import '../events/models/event_model.dart';
import '../looks/views/scene_art.dart';
import '../looks/views/scenery.dart';
import 'collage.dart';
import 'share_words.dart';

/// The styles to choose from. The first is the one made for the event.
enum ShareStyle {
  own,
  photo,

  /// Up to six photos.
  collage,
  days,
  simple,

  /// Where there are no days to show: the scenery, by night.
  night;

  /// Those for [words], always five.
  static List<ShareStyle> of(ShareWords words) => <ShareStyle>[
        own,
        photo,
        collage,
        if (words.dots == null || words.kind == CardKind.dots) night else days,
        simple,
      ];

  String label(ShareWords words) => switch (this) {
        own => words.kind.label,
        photo => 'Photo',
        collage => 'Collage',
        days => 'Dots',
        simple => 'Simple',
        night => 'Night',
      };
}

/// For the zeros of "1000" as rings: "1" and 3. Null if there are none at the
/// end.
(String, int)? ringsIn(String number) {
  final RegExpMatch? match = RegExp(r'^([1-9]{1,2})(0+)$').firstMatch(number);
  return match == null ? null : (match[1]!, match[2]!.length);
}

/// A card to share, in its own units: always [width] wide. It says nothing of
/// the size of text on this phone, as it is looked at on others.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.words,
    required this.event,
    this.style = ShareStyle.own,
    this.isStory = false,
    this.hasMark = true,
    this.photos = const <ui.Image>[],
  });

  final ShareWords words;

  /// For its pictures and colours.
  final EventModel event;
  final ShareStyle style;
  final bool isStory;
  final bool hasMark;

  /// Without any, scenery stands in their places.
  final List<ui.Image> photos;

  static const double width = 1080;
  static Size sizeOf({required bool isStory}) =>
      Size(width, isStory ? 1920 : 1350);

  /// Without the accent of the user: others will see it.
  SceneArt artAt(Brightness brightness) => SceneArt.of(event, brightness);

  /// What screen readers say.
  String get label {
    final CardWords said =
        style == ShareStyle.days && words.dots != null || isDots
            ? words.dots!.words
            : words.words;
    return 'Card: ${said.sentence}';
  }

  bool get isDots =>
      style == ShareStyle.own &&
      words.kind == CardKind.dots &&
      words.dots != null;

  @override
  Widget build(BuildContext context) {
    final Size size = sizeOf(isStory: isStory);
    final _Sheet sheet = _Sheet(this, size);
    return Semantics(
      image: true,
      label: label,
      excludeSemantics: true,
      child: MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(
          size: size,
          child: ClipRect(
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                  decoration: TextDecoration.none, letterSpacing: 0),
              child: ColoredBox(
                color: sheet.ground,
                // The size of the words is worked out from the letters, so again once
                // the font is there.
                child: ListenableBuilder(
                  listenable: PaintingBinding.instance.systemFonts,
                  builder: (_, __) => Stack(children: sheet.build()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Letters that are higher than Latin ones, and need more room between lines.
final RegExp _high = RegExp('[\u{0600}-\u{0EFF}\u{1780}-\u{17FF}]');

/// [text] in a box, as large as [size] or smaller, so that all of it is seen.
class FittingText extends StatelessWidget {
  const FittingText(this.text,
      {super.key,
      required this.box,
      required this.style,
      this.maxLines = 1,
      this.align = TextAlign.start,
      this.alignment});

  final String text;
  final Size box;
  final TextStyle style;
  final int maxLines;
  final TextAlign align;

  /// Of the text in the box, if not at the top.
  final Alignment? alignment;

  /// Smaller than this it could not be read on a phone; the rest is cut off.
  static const double smallest = 30;

  TextStyle _at(TextStyle style, double size) => style.copyWith(
      fontSize: size,
      height: _high.hasMatch(text)
          ? math.max(style.height ?? 1.2, 1.45)
          : style.height);

  /// The largest size at which it fits.
  double fit(TextStyle style) {
    double size = style.fontSize!;
    final TextPainter painter = TextPainter(
        textDirection: TextDirection.ltr, maxLines: maxLines, textAlign: align);
    while (size > smallest) {
      painter
        ..text = TextSpan(text: text, style: _at(style, size))
        ..layout();
      final double word = painter.minIntrinsicWidth;
      painter.layout(maxWidth: box.width);
      // A word is not broken as long as it can be smaller.
      if (!painter.didExceedMaxLines &&
          painter.height <= box.height + 0.5 &&
          word <= box.width) {
        break;
      }
      size *= 0.95;
    }
    painter.dispose();
    return math.max(size, math.min(smallest, style.fontSize!));
  }

  @override
  Widget build(BuildContext context) {
    final TextStyle whole = DefaultTextStyle.of(context).style.merge(style);
    return SizedBox.fromSize(
      size: box,
      child: Align(
        alignment: alignment ??
            switch (align) {
              TextAlign.center => Alignment.topCenter,
              TextAlign.end => Alignment.topRight,
              _ => Alignment.topLeft,
            },
        child: Text(text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: _at(whole, fit(whole))),
      ),
    );
  }
}

/// Puts one card together. The places are those of the design, for a height of
/// 1350; on a story the upper part moves down by [_o] and the lower by [_g].
class _Sheet {
  _Sheet(this.card, this.size) : art = card.artAt(Brightness.light);

  final ShareCard card;
  final Size size;
  final SceneArt art;

  ShareWords get _words => card.words;
  bool get _isStory => card.isStory;
  double get _g => size.height - 1350;

  static const Color _wine = Color(0xFF7A1230);
  static const Color _gold = Color(0xFFF0BF55);
  static const Color _berry = Color(0xFF8E1547);
  static const Color _pink = Color(0xFFD42A6B);
  static const Color _teal = Color(0xFF1F8A86);
  static const Color _violet = Color(0xFF6A5BC0);
  static const Color _navy = Color(0xFF17233F);
  static const Color _blue = Color(0xFF1F5F8B);

  Color get ground => switch (card.style) {
        ShareStyle.photo || ShareStyle.collage => Colors.white,
        ShareStyle.simple => const Color(0xFFF8F3EC),
        ShareStyle.days => _dotsGround,
        ShareStyle.night => art.cardColour,
        ShareStyle.own => switch (_words.kind) {
            CardKind.rings => _wine,
            CardKind.cake => const Color(0xFFFFD24A),
            CardKind.ticket => const Color(0xFF2F68CE),
            CardKind.windows => const Color(0xFFCDEAF7),
            CardKind.dots => _dotsGround,
            CardKind.scene || CardKind.calm => art.cardColour,
          },
      };

  List<Widget> build() => switch (card.style) {
        ShareStyle.photo => _photo(),
        ShareStyle.collage => _collage(),
        ShareStyle.simple => _simple(),
        ShareStyle.days => _dots(),
        ShareStyle.night => _scene(Brightness.dark),
        ShareStyle.own => switch (_words.kind) {
            CardKind.rings => _rings(),
            CardKind.cake => _cake(),
            CardKind.ticket => _ticket(),
            CardKind.windows => _windows(),
            CardKind.dots when _words.dots != null => _dots(),
            CardKind.dots ||
            CardKind.scene ||
            CardKind.calm =>
              _scene(Brightness.light),
          },
      };

  // Letters.

  static TextStyle _sans(double size, FontWeight weight, Color color,
          {double height = 1.2, double spacing = 0}) =>
      GoogleFonts.poppins(
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: height,
          letterSpacing: spacing * size);

  static TextStyle _serif(double size, Color color, {bool isItalic = false}) =>
      TextStyle(
          fontFamily: 'CardSerif',
          fontWeight: FontWeight.w500,
          fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
          fontSize: size,
          color: color,
          height: 1.15);

  static TextStyle _round(double size, Color color, [double height = 1.1]) =>
      TextStyle(
          fontFamily: 'CardRound',
          fontWeight: FontWeight.w800,
          fontSize: size,
          color: color,
          height: height);

  static TextStyle _narrow(double size, Color color,
          {bool isBold = false, double height = 1.05}) =>
      TextStyle(
          fontFamily: 'CardNarrow',
          fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
          fontSize: size,
          color: color,
          height: height);

  // Parts.

  Widget _text(
          double x, double y, double w, double h, String text, TextStyle style,
          {int lines = 1,
          TextAlign align = TextAlign.start,
          Alignment? alignment}) =>
      Positioned(
        left: x,
        top: y,
        child: FittingText(text,
            box: Size(w, h),
            style: style,
            maxLines: lines,
            align: align,
            alignment: alignment),
      );

  Widget _decor(Decor decor, double x, double y, double width,
          {Color? color, bool isNight = false}) =>
      Positioned(
          left: x,
          top: y,
          child: DecorPicture(decor,
              width: width, color: color, seed: art.seed, isNight: isNight));

  Widget _picture(String name, double x, double y, double width,
          {double turn = 0, bool flip = false}) =>
      Positioned(
        left: x,
        top: y,
        child: Transform.rotate(
          angle: turn * math.pi / 180,
          child: Transform.flip(flipX: flip, child: FluentPicture(name, width)),
        ),
      );

  Widget _paint(void Function(Canvas) paint) => Positioned.fill(
      child: CustomPaint(painter: _Drawn(paint, (_words, size, art))));

  void _path(Canvas canvas, Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);

  /// A hill over the whole width, through its two curves.
  Path _hill(double y0, double x1, double y1, double x2, double y2, double x3,
          double y3, double y4) =>
      Path()
        ..moveTo(0, y0 + _g)
        ..quadraticBezierTo(x1, y1 + _g, x2, y2 + _g)
        ..quadraticBezierTo(x3, y3 + _g, 1080, y4 + _g)
        ..lineTo(1080, size.height)
        ..lineTo(0, size.height)
        ..close();

  Widget _garland(bool hasLamps, {bool isOnYellow = false}) => Positioned(
        left: 0,
        top: 0,
        child: CustomPaint(
            size: const Size(1080, 150),
            painter:
                GarlandPainter(hasLamps: hasLamps, isOnYellow: isOnYellow)),
      );

  List<Widget> _mark(Color color, {double y = 1294, bool isCentred = false}) =>
      <Widget>[
        if (card.hasMark)
          _text(72, y + _g, 936, 36, 'Event Counter',
              _sans(26, FontWeight.w400, color),
              align: isCentred ? TextAlign.center : TextAlign.start),
      ];

  // The cards.

  List<Widget> _rings() {
    final double o = _isStory ? 230 : 0;
    final CardWords words = _words.words;
    final (String, int)? rings = ringsIn(words.number);
    const TextAlign middle = TextAlign.center;
    // What is not there makes room for the rest.
    final double line = words.line.isEmpty ? 40 : 0;
    final double name = words.name.isEmpty ? -96 : 0;
    return <Widget>[
      _paint((Canvas canvas) {
        _path(canvas, _hill(1090, 270, 1000, 560, 1070, 850, 1140, 1030),
            const Color(0xFF93284A));
        _path(canvas, _hill(1225, 360, 1170, 700, 1220, 1040, 1270, 1200),
            const Color(0xFF5C0C23));
      }),
      _garland(true),
      if (rings case (final String lead, final int zeros))
        Positioned(
          left: 72,
          top: 172 + o,
          child: CustomPaint(
            size: const Size(936, 330),
            painter: RingsPainter(lead, zeros, color: _gold, ground: _wine),
          ),
        )
      else
        Positioned(
          left: 72,
          top: 172 + o,
          child: BigNumber(words.number,
              box: const Size(936, 330),
              height: 310,
              digits: 0.7,
              style: _serif(100, _gold, isItalic: words.isToday),
              isCentred: true),
        ),
      if (words.line.isNotEmpty)
        _text(
            72, 516 + o, 936, 92, words.line, _serif(70, _gold, isItalic: true),
            align: middle, alignment: Alignment.center),
      if (words.name.isNotEmpty)
        _text(
            60, 612 + o - line, 960, 128, words.name, _serif(104, Colors.white),
            lines: 2, align: middle, alignment: Alignment.center),
      _text(72, 752 + o + name - line, 936, 50, words.date,
          _sans(34, FontWeight.w400, Colors.white),
          align: middle),
      _decor(Decor.tree, 92, 995 + _g, 145, color: const Color(0xFF3F8A66)),
      _decor(Decor.tree, 849, 1011 + _g, 136, color: const Color(0xFF5FA878)),
      _decor(Decor.arch, 346, 851 + _g, 387),
      _picture('two_hearts', 232, 870 + _g, 96, turn: -10),
      _picture('two_hearts', 752, 850 + _g, 80, turn: 12),
      _picture('bouquet', 735, 1078 + _g, 205),
      _picture('bouquet', 140, 1078 + _g, 205, flip: true),
      ..._mark(Colors.white, isCentred: true),
    ];
  }

  List<Widget> _cake() {
    final double top = _isStory ? 190 : 0;
    final double o = _isStory ? 400 : 0;
    final CardWords words = _words.words;
    const TextAlign middle = TextAlign.center;
    return <Widget>[
      _paint((Canvas canvas) {
        _path(
            canvas,
            Path()
              ..moveTo(0, 1215 + _g)
              ..quadraticBezierTo(540, 1165 + _g, 1080, 1215 + _g)
              ..lineTo(1080, size.height)
              ..lineTo(0, size.height)
              ..close(),
            const Color(0xFFF4B62C));
        for (final (double x, double y, double r, Color color)
            in const <(double, double, double, Color)>[
          (262, 330, 10, _pink),
          (822, 316, 9, _teal),
          (258, 700, 9, _violet),
          (800, 610, 11, Colors.white),
          (60, 300, 10, Colors.white),
          (1010, 270, 9, _pink),
          (150, 900, 10, Colors.white),
          (1000, 1010, 9, _violet),
        ]) {
          canvas.drawCircle(Offset(x, y + o), r, Paint()..color = color);
        }
      }),
      _garland(false, isOnYellow: true),
      _text(72, 140 + top, 936, 108, _words.head, _round(88, _berry),
          lines: 2, align: middle, alignment: Alignment.center),
      _text(72, 254 + top, 936, 54, words.date,
          _sans(38, FontWeight.w500, _berry),
          align: middle),
      _decor(Decor.balloon, 27, 352 + o, 183, color: _pink),
      _decor(Decor.balloon, 871, 342 + o, 183, color: _teal),
      _decor(Decor.balloon, 836, 690 + o, 132, color: _violet),
      Positioned(
        left: 225,
        top: 318 + o,
        child: BigNumber(words.number,
            stack: _words.stack,
            box: const Size(630, 356),
            height: 340,
            digits: 0.62,
            style: _round(100, _pink, 1),
            stackStyle: _round(84, _berry, 0.98),
            isCentred: true),
      ),
      _picture('birthday_cake', 222, 672 + _g, 636),
      _decor(Decor.gift, 54, 1044 + _g, 203, color: _teal),
      _picture('wrapped_gift', 812, 1040 + _g, 232),
      ..._mark(_berry, y: 1300, isCentred: true),
    ];
  }

  List<Widget> _ticket() {
    final double o = _isStory ? 250 : 0;
    final CardWords words = _words.words;
    final bool hasCompany = _words.company.isNotEmpty;
    const Color dim = Color(0xFF53617F);
    return <Widget>[
      _decor(Decor.cloud, 825, 601 + o, 330),
      _decor(Decor.cloud, -141, 737 + o, 300),
      if (_isStory) _decor(Decor.cloud, 90, 1290, 250),
      _paint((Canvas canvas) {
        Path sea(double y, double high) {
          final Path path = Path()..moveTo(0, y + _g);
          for (int i = 0; i < 8; i++) {
            path.relativeQuadraticBezierTo(
                67.5, i.isEven ? -high : high, 135, 0);
          }
          return path
            ..lineTo(1080, size.height)
            ..lineTo(0, size.height)
            ..close();
        }

        _path(canvas, sea(1130, 30), const Color(0xFF35B5AC));
        _path(canvas, sea(1240, 24), const Color(0xFF1E7C79));
        final Path ticket = Path.combine(
          PathOperation.difference,
          Path()
            ..addRRect(RRect.fromRectAndRadius(
                Rect.fromLTWH(72, 184 + o, 936, 830),
                const Radius.circular(44))),
          Path()
            ..addOval(Rect.fromLTWH(42, 694 + o, 60, 60))
            ..addOval(Rect.fromLTWH(978, 694 + o, 60, 60)),
        );
        _path(canvas, ticket, Colors.white);
        for (double x = 134; x < 950; x += 14) {
          canvas.drawCircle(
              Offset(x, 724 + o), 3, Paint()..color = const Color(0xFFB9C3D8));
        }
      }),
      _text(72, 66 + o, 520, 100, _words.head, _narrow(84, Colors.white),
          alignment: Alignment.centerLeft),
      // Beside the plane.
      _text(130, 222 + o, 470, 300, _words.place,
          _narrow(300, const Color(0xFF1C3F86), isBold: true, height: 0.95),
          lines: 3, alignment: Alignment.centerLeft),
      _picture('airplane', 590, 60 + o, 430),
      _text(
          130, 536 + o, 400, 44, _words.when, _sans(32, FontWeight.w400, dim)),
      _text(130, 580 + o, hasCompany ? 480 : 820, 104, words.date,
          _narrow(62, _navy, height: 1),
          lines: hasCompany ? 1 : 2),
      if (hasCompany) ...<Widget>[
        _text(640, 536 + o, 320, 44, 'With', _sans(32, FontWeight.w400, dim)),
        _text(640, 580 + o, 320, 104, _words.company,
            _narrow(62, _navy, height: 1),
            lines: 2),
      ],
      Positioned(
        left: 130,
        top: 752 + o,
        child: BigNumber(words.number,
            stack: _words.stack,
            box: const Size(550, 236),
            height: 196,
            digits: 0.7,
            style: _narrow(100, const Color(0xFFCB4520), isBold: true),
            stackStyle: _narrow(82, _navy, height: 0.98)),
      ),
      _picture('luggage', 710, 748 + o, 226),
      _decor(Decor.boat, 124, 1021 + _g, 185),
      _decor(
          Decor.palm, 674, (_isStory ? 964 : 985) + _g, _isStory ? 341 : 310),
      ..._mark(Colors.white),
    ];
  }

  Color get _dotsGround => _isGarden
      ? const Color(0xFF0C5640)
      : Color.lerp(_card, Colors.black, 0.3)!;
  bool get _isCalm => _words.kind == CardKind.calm;
  bool get _isGarden => art.scene == Scene.nature;

  /// Of the event, also at night.
  Color get _card => art.cardColour;

  List<Widget> _dots() {
    final double o = _isStory ? 170 : 0;
    final CardDots dots = _words.dots!;
    final CardWords words = dots.words;
    final Color light =
        Color.lerp(_card, Colors.white, _isGarden ? 0.6 : 0.62)!;
    final bool hasLine = words.line.isNotEmpty;
    final bool hasName = words.name.isNotEmpty;
    double y = 408 + o;
    final List<Widget> lines = <Widget>[];
    void add(String text, double height, TextStyle style, {int lineCount = 1}) {
      lines.add(_text(72, y, 936, height, text, style, lines: lineCount));
      y += height + 6;
    }

    if (hasLine) {
      add(words.line, 88,
          _sans(68, FontWeight.w600, Colors.white, height: 1.2));
    }
    if (hasName) {
      add(words.name, hasLine ? 74 : 150,
          _sans(hasLine ? 54 : 68, FontWeight.w600, Colors.white, height: 1.25),
          lineCount: 2);
    }
    add(words.date, 48,
        _sans(35, FontWeight.w400, Color.lerp(light, Colors.white, 0.3)!));
    final Rect field = Rect.fromLTRB(72, y + 22, 1008, 1046 + _g);
    return <Widget>[
      _paint((Canvas canvas) {
        paintDots(canvas, field, dots.count,
            color: light,
            last: _isCalm ? Colors.white : const Color(0xFFFFD24A));
        _path(
            canvas,
            _hill(1190, 300, 1100, 620, 1170, 940, 1240, 1140),
            _isGarden
                ? const Color(0xFF2F8A5B)
                : Color.lerp(_card, Colors.black, 0.08)!);
        _path(
            canvas,
            _hill(1270, 420, 1215, 750, 1235, 920, 1245, 1262),
            _isGarden
                ? const Color(0xFF1F7049)
                : Color.lerp(_card, Colors.black, 0.2)!);
        // No flowers for a hard time.
        for (int i = 0; i < 12 && !_isCalm; i++) {
          canvas.drawCircle(
              Offset(58 + i * 88.0, 1238 + _g + (i.isEven ? 0 : 12)),
              8,
              Paint()
                ..color = const <Color>[
                  Color(0xFFF2708F),
                  Color(0xFFF59AB0),
                  Color(0xFFFFC93C),
                ][i % 3]);
        }
      }),
      Positioned(
        left: 66,
        top: 64 + o,
        child: BigNumber(words.number,
            box: const Size(690, 310),
            height: 275,
            digits: 0.7,
            style: _sans(100, FontWeight.w700, Colors.white, spacing: -0.05)),
      ),
      _picture(
          words.line.endsWith('to go') ||
                  words.line.endsWith('left') ||
                  words.line.contains('until') ||
                  _isCalm
              ? art.pictures.large
              : 'sports_medal',
          790,
          80 + o,
          230,
          turn: 8),
      ...lines,
      _decor(Decor.tree, 185, 1090 + _g, 98, color: const Color(0xFF5FA878)),
      if (!_isCalm) _decor(Decor.fruitTree, 775, 1078 + _g, 178),
      _decor(Decor.tree, 61, 1116 + _g, 87, color: const Color(0xFF3F8A66)),
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _windows() {
    final double o = _isStory ? 240 : 0;
    final CardWords words = _words.words;
    final (String, int)? zeros = ringsIn(words.number);
    // As many of them as there are pictures.
    final WindowsPainter? painter = zeros == null || zeros.$2 > 4
        ? null
        : WindowsPainter(zeros.$1, zeros.$2, _blue);
    return <Widget>[
      _garland(false),
      _decor(Decor.cloud, 43, 178 + (_isStory ? 120 : 0), 230),
      _decor(Decor.cloud, 686, 213 + (_isStory ? 120 : 0), 190),
      if (_isStory) _decor(Decor.cloud, 90, 1430, 200),
      _paint((Canvas canvas) {
        _path(canvas, _hill(1180, 300, 1080, 640, 1160, 980, 1240, 1130),
            const Color(0xFF8FC98A));
        _path(canvas, _hill(1262, 500, 1200, 780, 1225, 960, 1240, 1250),
            const Color(0xFF6CB274));
      }),
      if (painter != null) ...<Widget>[
        Positioned(
            left: 72,
            top: 320 + o,
            child: CustomPaint(size: WindowsPainter.box, painter: painter)),
        for (final (int i, Rect place) in painter.inside.indexed)
          _picture(
              const <String>[
                'baby', 'baby_bottle', 'hatching_chick', 'balloon' //
              ][i],
              72 + place.left,
              320 + o + place.top,
              place.width,
              turn: i == 1 ? 12 : 0),
      ] else ...<Widget>[
        Positioned(
          left: 72,
          top: 330 + o,
          child: BigNumber(words.number,
              box: const Size(540, 380),
              height: 360,
              digits: 0.62,
              style: _round(100, _blue),
              isCentred: true),
        ),
        _paint((Canvas canvas) => canvas
          ..drawCircle(Offset(820, 520 + o), 170, Paint()..color = Colors.white)
          ..drawCircle(
              Offset(820, 520 + o),
              170,
              Paint()
                ..color = const Color(0xFFF0774A)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 38)),
        _picture('baby', 696, 396 + o, 248),
      ],
      _text(72, 752 + o, 750, 284, _words.head, _round(132, _blue, 1.02),
          lines: 3, alignment: Alignment.centerLeft),
      _text(72, 1046 + o, 936, 48, words.date,
          _sans(36, FontWeight.w500, const Color(0xFF1A527A))),
      _decor(Decor.hotAirBalloon, 850, 757 + o, 168,
          color: const Color(0xFFD42A6B)),
      _decor(Decor.tree, 101, 1126 + _g, 87, color: const Color(0xFF3F8A66)),
      _decor(Decor.house, 685, 1098 + _g, 210),
      _decor(Decor.tree, 931, 1136 + _g, 87, color: const Color(0xFF3F8A66)),
      ..._mark(const Color(0xFF123A22), y: 1300),
    ];
  }

  List<Widget> _scene(Brightness brightness) {
    final double o = _isStory ? 200 : 0;
    final CardWords words = _words.words;
    const TextAlign middle = TextAlign.center;
    final bool hasGarland = const <Scene>{
      Scene.birthday, Scene.love, Scene.romance, Scene.concert, //
    }.contains(art.scene);
    double y = (hasGarland ? 128 : 92) + o;
    final double top = y;
    final List<Widget> lines = <Widget>[];
    void add(String text, double height, TextStyle style, {int lineCount = 1}) {
      if (text.isEmpty) return;
      lines.add(_text(72, y, 936, height, text, style,
          lines: lineCount, align: middle, alignment: Alignment.center));
      y += height + 8;
    }

    lines.add(Positioned(
      left: 72,
      top: y,
      child: BigNumber(words.number,
          box: Size(936, words.isToday ? 230 : 280),
          height: 240,
          digits: 0.7,
          style: _sans(100, FontWeight.w700, Colors.white, spacing: -0.04),
          isCentred: true),
    ));
    y += words.isToday ? 246 : 294;
    add(words.line, 78, _sans(58, FontWeight.w600, Colors.white));
    add(words.name, words.line.isEmpty ? 200 : 142,
        _sans(78, FontWeight.w700, Colors.white, height: 1.15),
        lineCount: 2);
    add(words.date, 52, _sans(36, FontWeight.w400, Colors.white));
    final Scenery scenery = Scenery(
      card.artAt(brightness),
      size,
      words: <Rect>[
        Rect.fromLTRB(60, top, 1020, y - 8),
        if (card.hasMark) Rect.fromLTWH(380, 1290 + _g, 320, 36),
      ],
      isCentred: true,
      unit: _isStory ? 3.9 : 3.6,
    );
    return <Widget>[
      SceneryBackdrop(scenery),
      ...lines,
      ..._mark(Colors.white, isCentred: true),
    ];
  }

  /// "days married, Meera & Arjun", below or between photos.
  String get _about {
    final CardWords words = _words.words;
    return <String>[words.line, words.name]
        .where((String s) => s.isNotEmpty)
        .join(words.line.endsWith('since') || words.line.endsWith('until')
            ? ' '
            : ', ');
  }

  List<Widget> _photo() {
    final double below = size.height - 500;
    final CardWords words = _words.words;
    return <Widget>[
      Positioned(
        left: 0,
        top: 0,
        width: 1080,
        height: below,
        child: card.photos.isEmpty
            ? ScenePhoto(card, 0)
            : CardPhoto(card.photos.first),
      ),
      Positioned(
        left: 66,
        top: below + 26,
        child: BigNumber(words.number,
            box: const Size(940, 240),
            height: 220,
            digits: 0.7,
            style: _sans(100, FontWeight.w700, _card, spacing: -0.045)),
      ),
      _text(72, below + 272, 936, 118, _about,
          _sans(54, FontWeight.w600, const Color(0xFF1F1A17), height: 1.2),
          lines: 2, alignment: Alignment.centerLeft),
      _text(72, below + 394, 936, 42, words.date,
          _sans(30, FontWeight.w400, const Color(0xFF5A524C))),
      ..._mark(const Color(0xFF665D57), y: 1300),
    ];
  }

  List<Widget> _collage() {
    final CardWords words = _words.words;
    final int count =
        card.photos.isEmpty ? ScenePhoto.count : card.photos.length;
    final (photos: List<Rect> places, words: Rect band) =
        collageOf(count,
            isStory: _isStory,
            hasMark: card.hasMark,
            areWide: card.photos.every((ui.Image p) => p.width > p.height));
    const TextAlign middle = TextAlign.center;
    final double high = band.height - 156;
    final double y = band.top + 12;
    return <Widget>[
      for (final (int i, Rect place) in places.indexed)
        Positioned.fromRect(
          rect: place,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(40),
            child: card.photos.isEmpty
                ? ScenePhoto(card, i)
                : CardPhoto(card.photos[i]),
          ),
        ),
      Positioned(
        left: band.left,
        top: y,
        child: BigNumber(words.number,
            box: Size(band.width, high),
            height: high - 30,
            digits: 0.7,
            style: _sans(100, FontWeight.w700, _card, spacing: -0.045),
            isCentred: true),
      ),
      _text(band.left + 20, y + high, band.width - 40, 86, _about,
          _sans(50, FontWeight.w600, const Color(0xFF1F1A17), height: 1.2),
          lines: 2, align: middle, alignment: Alignment.center),
      _text(band.left + 20, y + high + 95, band.width - 40, 44, words.date,
          _sans(31, FontWeight.w400, const Color(0xFF5A524C)),
          align: middle, alignment: Alignment.topCenter),
      ..._mark(const Color(0xFF665D57), y: 1301, isCentred: true),
    ];
  }

  List<Widget> _simple() {
    final double o = _g / 2;
    final CardWords words = _words.words;
    const TextAlign middle = TextAlign.center;
    const Color ink = Color(0xFF1F1A17);
    return <Widget>[
      Positioned(
        left: 60,
        top: 290 + o,
        child: BigNumber(words.number,
            box: const Size(960, 380),
            height: 330,
            digits: 0.7,
            style: _sans(100, FontWeight.w700, _card, spacing: -0.05),
            isCentred: true),
      ),
      if (words.line.isNotEmpty)
        _text(
            72, 706 + o, 936, 104, words.line, _sans(80, FontWeight.w600, ink),
            align: middle, alignment: Alignment.center),
      if (words.name.isNotEmpty)
        _text(72, 822 + o - (words.line.isEmpty ? 100 : 0), 936, 190,
            words.name, _sans(64, FontWeight.w500, ink, height: 1.25),
            lines: 2, align: middle),
      _text(72, 1190 + _g, 936, 48, words.date,
          _sans(34, FontWeight.w400, const Color(0xFF5A524C)),
          align: middle),
      ..._mark(const Color(0xFF665D57), isCentred: true),
    ];
  }
}

/// A large number in the middle of the height of its box, as large as [height]
/// and the width allow, with short lines beside it.
class BigNumber extends StatelessWidget {
  const BigNumber(this.number,
      {super.key,
      required this.box,
      required this.height,
      required this.style,
      required this.digits,
      this.stack = '',
      this.stackStyle,
      this.isCentred = false});

  final String number;
  final Size box;

  /// Of the digits themselves.
  final double height;
  final TextStyle style;

  /// How high the digits of the font are for a size of 1.
  final double digits;
  final String stack;
  final TextStyle? stackStyle;
  final bool isCentred;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: box,
      painter: _NumberPainter(
          this, DefaultTextStyle.of(context).style.fontFamilyFallback));
}

class _NumberPainter extends CustomPainter {
  const _NumberPainter(this.of, this.fallback);

  final BigNumber of;
  final List<String>? fallback;

  static const double _space = 30;

  @override
  void paint(Canvas canvas, Size size) {
    // "Today" has a letter that goes below the line.
    final bool isWord = of.number.contains(RegExp('[a-z]'));
    final TextStyle style = of.style.copyWith(
        fontSize: of.height * (isWord ? 0.72 : 1) / of.digits, height: 1);
    final double number = _widthOf(of.number, style);
    final TextPainter? stack = of.stack.isEmpty
        ? null
        : (TextPainter(
            text: TextSpan(text: of.stack, style: of.stackStyle),
            textDirection: TextDirection.ltr)
          ..layout());
    final double beside = stack == null ? 0 : stack.width + _space;
    // The lines stay readable beside a long number, and all of them are seen:
    // "years, 8 months, 23 days, to go".
    final double small = math.min(
        1,
        math.min(
            size.width *
                (of.stack.split('\n').length > 2 ? 0.42 : 0.34) /
                math.max(beside, 1),
            stack == null ? 1 : size.height / stack.height));
    final double scale = math.min(1, (size.width - beside * small) / number);
    final double all = number * scale + beside * small;
    canvas
      ..save()
      ..translate(of.isCentred ? (size.width - all) / 2 : 0, size.height / 2)
      ..save()
      ..scale(scale);
    _digits(canvas, of.number, style, Offset.zero, of.digits / 2);
    canvas
      ..restore()
      ..translate(number * scale + _space * small, 0)
      ..scale(small);
    stack
      ?..paint(canvas, Offset(0, -stack.height / 2))
      ..dispose();
    canvas.restore();
  }

  @override
  // Also once the font is there.
  bool shouldRepaint(_NumberPainter old) => true;
}

class _Drawn extends CustomPainter {
  const _Drawn(this.draw, this.of);

  final void Function(Canvas) draw;

  /// What it is drawn from.
  final Object of;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas);

  @override
  bool shouldRepaint(_Drawn old) => old.of != of;
}

/// As many dots as [count], as large as they can be in [field]. The last one
/// has another colour.
void paintDots(Canvas canvas, Rect field, int count,
    {required Color color, required Color last}) {
  final (int columns, double cell) = dotGrid(field.size, count);
  final double r = math.min(cell * 0.34, 44);
  final Paint paint = Paint()..color = color;
  for (int i = 0; i < count; i++) {
    final bool isLast = i == count - 1;
    canvas.drawCircle(
        Offset(field.left + (i % columns + 0.5) * cell,
            field.top + (i ~/ columns + 0.5) * cell),
        isLast ? math.min(r * 1.5, cell * 0.42) : r,
        isLast ? (Paint()..color = last) : paint);
  }
}

/// How many dots are in a row, and how far they are apart.
(int, double) dotGrid(Size field, int count) {
  for (int columns = (field.width / 136).ceil();; columns++) {
    final double cell = field.width / columns;
    if ((count / columns).ceil() * cell <= field.height) return (columns, cell);
  }
}

void _digits(Canvas canvas, String text, TextStyle style, Offset leftMiddle,
    double capMiddle) {
  final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr)
    ..layout();
  final double base =
      painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  painter
    ..paint(
        canvas,
        Offset(
            leftMiddle.dx, leftMiddle.dy + capMiddle * style.fontSize! - base))
    ..dispose();
}

double _widthOf(String text, TextStyle style) {
  final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr)
    ..layout();
  final double width = painter.width;
  painter.dispose();
  return width;
}

/// A round number with its zeros as rings that are linked like a chain.
class RingsPainter extends CustomPainter {
  const RingsPainter(this.lead, this.zeros,
      {required this.color, required this.ground});

  final String lead;
  final int zeros;
  final Color color;

  /// Behind it, for the small gap where one ring goes over another.
  final Color ground;

  static const double _r = 146;
  static const double _line = 34;
  static const double _gap = 192;

  TextStyle get _style => GoogleFonts.poppins(
      fontSize: 462, fontWeight: FontWeight.w400, color: color, height: 1);

  @override
  void paint(Canvas canvas, Size size) {
    final bool isOne = lead == '1';
    // From the left edge to the first ring.
    final double before = isOne ? 156 : _widthOf(lead, _style) + 14;
    final double all = before + 2 * _r + _line + (zeros - 1) * _gap;
    final double scale =
        math.min(size.width / all, size.height / (2 * _r + _line));
    canvas
      ..save()
      ..translate((size.width - all * scale) / 2, size.height / 2)
      ..scale(scale);
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    if (isOne) {
      canvas.drawPath(
          Path()
            ..moveTo(12, -_r + 62)
            ..lineTo(90, -_r - 2)
            ..lineTo(90, _r + _line / 2),
          stroke(color, _line));
    } else {
      _digits(canvas, lead, _style, Offset.zero, 0.347);
    }
    final List<Offset> middles = <Offset>[
      for (int i = 0; i < zeros; i++)
        Offset(before + _r + _line / 2 + i * _gap, 0),
    ];
    for (final Offset middle in middles) {
      canvas
        ..drawCircle(middle, _r, stroke(ground, _line + 18))
        ..drawCircle(middle, _r, stroke(color, _line));
    }
    // The earlier ring goes over the later one at the lower crossing.
    final double half = math.acos(_gap / 2 / _r);
    for (final Offset middle in middles.take(zeros - 1)) {
      final Rect ring = Rect.fromCircle(center: middle, radius: _r);
      void arc(double degrees, Paint paint) {
        final double part = degrees * math.pi / 180;
        canvas.drawArc(ring, half - part, 2 * part, false, paint);
      }

      arc(17, stroke(ground, _line + 18));
      arc(20, stroke(color, _line));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RingsPainter old) => true;
}

/// A round number with its zeros as round windows.
class WindowsPainter extends CustomPainter {
  WindowsPainter(this.lead, this.zeros, this.color);

  final String lead;
  final int zeros;
  final Color color;

  static const Size box = Size(936, 392);
  static const double _r = 170;
  static const double _line = 38;
  static const double _gap = 388;

  TextStyle get _style => TextStyle(
      fontFamily: 'CardRound',
      fontWeight: FontWeight.w800,
      fontSize: 590,
      color: color,
      height: 1);

  late final double _before = lead == '1' ? 172 : _widthOf(lead, _style) + 24;
  late final double _all = _before + 2 * _r + _line + (zeros - 1) * _gap;
  late final double _scale = math.min(box.width / _all, 1);
  double _x(int i) => _before + _r + _line / 2 + i * _gap;

  /// The places for the pictures.
  List<Rect> get inside => <Rect>[
        for (int i = 0; i < zeros; i++)
          Rect.fromCircle(
              center: Offset(_x(i) * _scale, box.height / 2),
              radius: 122 * _scale),
      ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(0, box.height / 2)
      ..scale(_scale);
    if (lead == '1') {
      canvas.drawPath(
          Path()
            ..moveTo(24, -118)
            ..lineTo(118, -190)
            ..lineTo(118, 189),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 62);
    } else {
      _digits(canvas, lead, _style, Offset.zero, 0.31);
    }
    for (int i = 0; i < zeros; i++) {
      final Offset middle = Offset(_x(i), 0);
      canvas
        ..drawCircle(middle, _r, Paint()..color = Colors.white)
        ..drawCircle(
            middle,
            _r,
            Paint()
              ..color = const <Color>[
                Color(0xFFF0774A),
                Color(0xFFF3B52F),
                Color(0xFF2A9D99),
                Color(0xFFD42A6B),
              ][i % 4]
              ..style = PaintingStyle.stroke
              ..strokeWidth = _line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WindowsPainter old) => true;
}
