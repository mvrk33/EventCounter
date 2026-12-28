import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../look.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';

/// The two halves of a flap, and what is written on them.
typedef FlapColors = ({Color upper, Color lower, Color ink});

const Color _deskInk = Color(0xFF1F2528);

/// For what is still to come.
const FlapColors darkFlap =
    (upper: Color(0xFF3A4246), lower: Color(0xFF2C3337), ink: Colors.white);

/// For what counts up.
const FlapColors creamFlap =
    (upper: Color(0xFFFBF9F1), lower: Color(0xFFEFEBDD), ink: _deskInk);

/// For today, and for the button that adds something.
const FlapColors yellowFlap =
    (upper: Color(0xFFF6C63C), lower: Color(0xFFEDB923), ink: _deskInk);

/// The colours of the desk that [LookStyle] has no place for.
@immutable
class DeskColors {
  const DeskColors._({
    required this.wall,
    required this.wood,
    required this.woodEdge,
    required this.woodHandle,
    required this.tabMark,
    required this.recess,
    required this.emptyFlap,
    required this.eyes,
    required this.creamBorder,
  });

  static const DeskColors light = DeskColors._(
    wall: Color(0xFFD8E5E1),
    wood: Color(0xFFB98A5E),
    woodEdge: Color(0xFF8C6440),
    woodHandle: Color(0xFF50351F),
    tabMark: Color(0xFF8C6440),
    recess: Color(0xFF14181A),
    emptyFlap: (
      upper: Color(0xFFFFFFFF),
      lower: Color(0xFFEDF1EF),
      ink: Color(0xFFA3AFAE)
    ),
    eyes: ClockColors._(
      body: Color(0xFFF6C63C),
      lower: Color(0xFFEDB923),
      frame: Color(0xFF14181A),
      trim: Color(0xFF8E6508),
      gap: Color(0xFFF6C63C),
    ),
    creamBorder: Color(0xFF6F7E80),
  );

  static const DeskColors dark = DeskColors._(
    wall: Color(0xFF1F2829),
    wood: Color(0xFF7B5B40),
    woodEdge: Color(0xFF5A412D),
    woodHandle: Color(0xFFD9AE84),
    tabMark: Color(0xFFC79A6E),
    recess: Color(0xFF0C0F10),
    emptyFlap: (
      upper: Color(0xFF2E383A),
      lower: Color(0xFF252E30),
      ink: Color(0xFF718082)
    ),
    eyes: ClockColors._(
      body: Color(0xFFF6C63C),
      lower: Color(0xFFEDB923),
      frame: Color(0xFF0C0F10),
      trim: Color(0xFFC2932A),
      gap: Color(0xFFF6C63C),
    ),
    creamBorder: null,
  );

  static DeskColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// Behind the clocks at the top of a page.
  final Color wall;
  final Color wood;
  final Color woodEdge;

  /// Of a drawer.
  final Color woodHandle;

  /// The small shelf below the open tab.
  final Color tabMark;

  /// The window that the flaps lie in.
  final Color recess;

  /// A day or habit that is not done, with its pale tick.
  final FlapColors emptyFlap;

  /// The clock with eyes.
  final ClockColors eyes;

  /// Cream flaps that lie on the page itself, which is as light as they are.
  final Color? creamBorder;
}

/// What a clock is painted with, from the colour the user chose.
@immutable
class ClockColors {
  const ClockColors._({
    required this.body,
    required this.lower,
    required this.frame,
    required this.trim,
    required this.gap,
  });

  /// Keeps hue and saturation of [stored], and changes the lightness only as
  /// far as needed: white can be read on the body, and the body can be told
  /// from the wall.
  factory ClockColors.of(int stored, Brightness brightness) =>
      _known[(stored & 0xFFFFFF, brightness)] ??=
          ClockColors._from(Color(stored | 0xFF000000), brightness);

  factory ClockColors._from(Color stored, Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    // Just below the limit of inkOn(), so that text on it is always white.
    const double lightest = 0.178;
    final double darkest = dark ? 0.16 : 0.04;
    HSLColor hsl = HSLColor.fromColor(stored);
    Color body = stored;
    void lighten(double by) {
      hsl = hsl.withLightness((hsl.lightness + by).clamp(0.0, 1.0));
      body = hsl.toColor();
    }

    while (body.computeLuminance() < darkest) {
      lighten(0.005);
    }
    while (body.computeLuminance() > lightest) {
      lighten(-0.005);
    }
    final Color shade = Color.lerp(body, Colors.black, 0.38)!;
    return ClockColors._(
      body: body,
      lower: Color.lerp(body, Colors.black, 0.1)!,
      frame: shade,
      // Nickel: a darker shade could not be told from a dark wall.
      trim: dark ? const Color(0xFFAEB8B5) : shade,
      gap: dark ? shade : body,
    );
  }

  static final Map<(int, Brightness), ClockColors> _known =
      <(int, Brightness), ClockColors>{};

  final Color body;

  /// The lower half of flaps in the colour of the body.
  final Color lower;

  /// Around the window of the large clock.
  final Color frame;

  /// Handle, feet and wheel.
  final Color trim;

  /// Between the ribs of the wheel.
  final Color gap;

  FlapColors get flap => (upper: body, lower: lower, ink: Colors.white);
}

/// What a clock shows.
@immutable
class ClockFace {
  const ClockFace({
    required this.number,
    required this.words,
    required this.color,
    this.flap = darkFlap,
  });

  factory ClockFace.of(EventModel event) {
    final EventCount count = EventCount.of(event);
    return ClockFace(
      number: count.numberText,
      words: count.phrase,
      color: event.color,
      flap: count.isToday
          ? yellowFlap
          : count.isPast
              ? creamFlap
              : darkFlap,
    );
  }

  /// The [days] of a habit without a gap.
  factory ClockFace.streak(int days, int color) => ClockFace(
        number: '$days',
        words: days == 1 ? 'day in a row' : 'in a row',
        color: color,
        flap: creamFlap,
      );

  /// Digits, or "Today".
  final String number;

  /// "days to go"; empty today.
  final String words;

  /// As it is stored.
  final int color;
  final FlapColors flap;

  bool get isToday => words.isEmpty;
}

/// What screen readers say for an event, wherever it is shown. [withExact] if
/// the exact count is shown too.
String spokenEvent(EventModel event, {bool withExact = false}) => <String>[
      event.title,
      EventCount.of(event).sentence,
      if (withExact)
        if (EventCount.exactly(event) case final String exact) exact,
      longDate(eventDate(event)),
      if (event.category != 'Other') event.category,
      if (event.isPinned) 'pinned',
    ].join(', ');

/// Text that is part of a picture: exactly as high as its size, so that it can
/// be centred on a flap.
TextStyle _digitStyle(BuildContext context, double size, Color color) =>
    LookStyle.of(context).heading(
        textStyle: TextStyle(
            fontSize: size,
            height: 1,
            letterSpacing: 0,
            leadingDistribution: TextLeadingDistribution.even,
            color: color));

TextStyle _wordStyle(BuildContext context, double size, Color color) =>
    LookStyle.of(context).body(
        textStyle: TextStyle(
            fontSize: size,
            height: 1,
            leadingDistribution: TextLeadingDistribution.even,
            letterSpacing: 0,
            fontWeight: FontWeight.w500,
            color: color));

/// Text or an emoji in the middle of a flap. It may be a little higher than the
/// flap, as the letters themselves are not.
class _Glyph extends StatelessWidget {
  const _Glyph(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => OverflowBox(
        minWidth: 0,
        minHeight: 0,
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: Text(text,
            softWrap: false, textScaler: TextScaler.noScaling, style: style),
      );
}

/// Words that become smaller rather than wrap.
class _Words extends StatelessWidget {
  const _Words(this.text, this.style, {this.alignment = Alignment.center});

  final String text;
  final TextStyle style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(text,
            softWrap: false, textScaler: TextScaler.noScaling, style: style),
      );
}

// ---------------------------------------------------------------------------
// Painting
// ---------------------------------------------------------------------------

/// A flap in a window, whose upper left corner is the origin.
typedef _Flap = ({Rect rect, FlapColors colors, bool isFolded});

void _paintFlap(Canvas canvas, Rect rect, double radius, FlapColors colors) {
  final Radius corner = Radius.circular(radius);
  final double middle = rect.center.dy;
  // The upper half goes on below the lower one: no gap can shine through.
  canvas.drawRRect(
      RRect.fromLTRBAndCorners(rect.left, rect.top, rect.right, middle + 0.5,
          topLeft: corner, topRight: corner),
      Paint()..color = colors.upper);
  canvas.drawRRect(
      RRect.fromLTRBAndCorners(rect.left, middle, rect.right, rect.bottom,
          bottomLeft: corner, bottomRight: corner),
      Paint()..color = colors.lower);
}

void _paintFolds(Canvas canvas, List<_Flap> flaps, double width, Color color) {
  final Paint paint = Paint()..color = color;
  for (final _Flap flap in flaps) {
    if (!flap.isFolded) continue;
    canvas.drawRect(
        Rect.fromLTRB(flap.rect.left, flap.rect.center.dy - width / 2,
            flap.rect.right, flap.rect.center.dy + width / 2),
        paint);
  }
}

/// The measures of a clock without its text: handle, body, wheel, feet, window
/// and flaps. The body fills the height between handle and feet.
@immutable
class _Case {
  const _Case({
    required this.lift,
    required this.bodyRadius,
    required this.handle,
    required this.handleStroke,
    required this.handleRadius,
    required this.wheel,
    required this.wheelRadius,
    this.hasRibs = false,
    required this.foot,
    required this.footInset,
    required this.window,
    required this.windowRadius,
    this.isWindowCentred = false,
    this.frame = 0,
    required this.flaps,
    required this.flapRadius,
  });

  /// How far the handle rises above the body.
  final double lift;
  final double bodyRadius;
  final Size handle;
  final double handleStroke;
  final double handleRadius;

  /// Below the top of the body, and from its right edge.
  final Rect wheel;
  final double wheelRadius;
  final bool hasRibs;
  final Size foot;

  /// Between the edge of the body and a foot.
  final double footInset;

  /// Below the top of the body, unless it is centred there.
  final Rect window;
  final double windowRadius;
  final bool isWindowCentred;
  final double frame;
  final List<_Flap> flaps;
  final double flapRadius;

  void paint(Canvas canvas, Size size, ClockColors colors, Color recess) {
    final Rect body =
        Rect.fromLTRB(0, lift, size.width, size.height - foot.height);
    final Paint trim = Paint()..color = colors.trim;

    final Rect grip = Rect.fromLTWH(
        (size.width - handle.width) / 2, 0, handle.width, handle.height);
    final Radius outer = Radius.circular(handleRadius);
    final Radius inner = Radius.circular(handleRadius - handleStroke);
    canvas.drawDRRect(
        RRect.fromRectAndCorners(grip, topLeft: outer, topRight: outer),
        RRect.fromLTRBAndCorners(grip.left + handleStroke, handleStroke,
            grip.right - handleStroke, grip.bottom,
            topLeft: inner, topRight: inner),
        trim);

    final Rect knob = wheel.shift(body.topRight);
    final Radius round = Radius.circular(wheelRadius);
    canvas.drawRRect(
        RRect.fromRectAndCorners(knob, topRight: round, bottomRight: round),
        !hasRibs
            ? trim
            // Ribs of 4 and gaps of 2.
            : (Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  colors.trim,
                  colors.trim,
                  colors.gap,
                  colors.gap
                ],
                stops: const <double>[0, 2 / 3, 2 / 3, 1],
                tileMode: TileMode.repeated,
              ).createShader(knob.topLeft & Size(knob.width, 6))));

    // Begins inside the body, so that nothing shines through between them.
    final double taper = foot.width * 0.18;
    for (final double left in <double>[
      footInset,
      size.width - footInset - foot.width,
    ]) {
      canvas.drawPath(
          Path()
            ..moveTo(left, body.bottom)
            ..relativeLineTo(0, -1)
            ..relativeLineTo(foot.width, 0)
            ..relativeLineTo(0, 1)
            ..lineTo(left + foot.width - taper, size.height)
            ..lineTo(left + taper, size.height)
            ..close(),
          trim);
    }

    canvas.drawRRect(RRect.fromRectAndRadius(body, Radius.circular(bodyRadius)),
        Paint()..color = colors.body);

    final Rect opening = window.shift(Offset(
        0, isWindowCentred ? body.center.dy - window.center.dy : body.top));
    if (frame > 0) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              opening.inflate(frame), Radius.circular(windowRadius + frame)),
          Paint()..color = colors.frame);
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(opening, Radius.circular(windowRadius)),
        Paint()..color = recess);
    for (final _Flap flap in flaps) {
      _paintFlap(
          canvas, flap.rect.shift(opening.topLeft), flapRadius, flap.colors);
    }
  }

  /// Everything else follows from these.
  bool looksLike(_Case other) =>
      window == other.window &&
      foot == other.foot &&
      lift == other.lift &&
      isWindowCentred == other.isWindowCentred &&
      listEquals(flaps, other.flaps);
}

class _CasePainter extends CustomPainter {
  const _CasePainter(this.shape, this.colors, this.recess);

  final _Case shape;
  final ClockColors colors;
  final Color recess;

  @override
  void paint(Canvas canvas, Size size) =>
      shape.paint(canvas, size, colors, recess);

  @override
  bool shouldRepaint(_CasePainter old) =>
      colors != old.colors ||
      recess != old.recess ||
      !shape.looksLike(old.shape);
}

/// The lines between the halves, above the digits.
class _FoldPainter extends CustomPainter {
  const _FoldPainter(this.flaps, this.color);

  final List<_Flap> flaps;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => _paintFolds(canvas, flaps, 2, color);

  @override
  bool shouldRepaint(_FoldPainter old) =>
      color != old.color || !listEquals(flaps, old.flaps);
}

/// A flap on its own, with a border inside its edge if it needs one.
class _FlapPainter extends CustomPainter {
  const _FlapPainter(this.colors, this.radius, {this.border, this.width = 0});

  final FlapColors colors;
  final double radius;
  final Color? border;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    if (border == null) return _paintFlap(canvas, rect, radius, colors);
    final double inset = width / 2;
    _paintFlap(canvas, rect.deflate(inset), radius - inset, colors);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            rect.deflate(inset), Radius.circular(radius - inset)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = border!);
  }

  @override
  bool shouldRepaint(_FlapPainter old) =>
      colors != old.colors ||
      radius != old.radius ||
      border != old.border ||
      width != old.width;
}

// ---------------------------------------------------------------------------
// Taps
// ---------------------------------------------------------------------------

/// Shows that [child] is pressed or has the focus: flat, without a ripple.
class DeskTap extends StatefulWidget {
  const DeskTap({
    super.key,
    required this.onTap,
    required this.radius,
    this.isOnClock = false,
    this.isBehind = false,
    this.inset = EdgeInsets.zero,
    required this.child,
  });

  final VoidCallback? onTap;
  final double radius;

  /// A clock becomes lighter, the page darker.
  final bool isOnClock;

  /// Whether [child] stands on the page and may have buttons of its own. Then
  /// the page behind it is marked.
  final bool isBehind;

  /// Of the part of [child] that is marked, such as a clock without its handle.
  final EdgeInsets inset;
  final Widget child;

  @override
  State<DeskTap> createState() => _DeskTapState();
}

class _DeskTapState extends State<DeskTap> {
  bool _isFocused = false;

  /// Not after a tap: only those who use keys need to see it.
  void _focus(bool isFocused) => setState(() => _isFocused = isFocused &&
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional);

  @override
  Widget build(BuildContext context) {
    final Color ink = LookStyle.of(context).ink;
    final EdgeInsets inset = widget.inset;
    final Widget button = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: _focus,
        borderRadius: BorderRadius.circular(widget.radius),
        splashFactory: NoSplash.splashFactory,
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        highlightColor: widget.isOnClock
            ? Colors.white.withValues(alpha: 0.12)
            : ink.withValues(alpha: 0.08),
        child: widget.isBehind ? widget.child : null,
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: <Widget>[
        if (widget.isBehind)
          button
        else ...<Widget>[
          widget.child,
          Positioned.fill(
            left: inset.left,
            top: inset.top,
            right: inset.right,
            bottom: inset.bottom,
            child: button,
          ),
        ],
        if (_isFocused)
          Positioned.fill(
            left: inset.left - 4,
            top: inset.top - 4,
            right: inset.right - 4,
            bottom: inset.bottom - 4,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: ink, width: 2),
                  borderRadius: BorderRadius.circular(widget.radius + 4),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Small clocks
// ---------------------------------------------------------------------------

/// The flaps of a number in a list, before they are scaled.
typedef _SmallFlaps = ({List<Rect> rects, double fontSize, Size size});

_SmallFlaps _smallFlaps(ClockFace face, double maxWidth, {Size? today}) {
  if (face.isToday) {
    final Size size = today ?? const Size(66, 30);
    return (
      rects: <Rect>[Offset.zero & size],
      fontSize: today == null ? 17 : 20,
      size: size,
    );
  }
  final int count = face.number.length;
  final (double width, double gap, double fontSize) = switch (count) {
    < 4 => (21, 3, 24),
    4 => (17, 3, 20),
    _ => (13, 2, 16),
  };
  final double total = count * (width + gap) - gap;
  // Six digits and more: all of it a little smaller.
  final double fit = math.min(1, maxWidth / total);
  return (
    rects: <Rect>[
      for (int i = 0; i < count; i++)
        Rect.fromLTWH(i * (width + gap) * fit, 0, width * fit, 30 * fit),
    ],
    fontSize: fontSize * fit,
    size: Size(total * fit, 30 * fit),
  );
}

Rect _scaled(Rect rect, double by) => Rect.fromLTWH(
    rect.left * by, rect.top * by, rect.width * by, rect.height * by);

/// What is written on each of [rects]: one digit, or "Today".
List<Widget> _onFlaps(
        BuildContext context, ClockFace face, List<Rect> rects, double size) =>
    <Widget>[
      for (final (int i, Rect rect) in rects.indexed)
        Positioned.fromRect(
          rect: rect,
          child: _Glyph(face.isToday ? face.number : face.number[i],
              _digitStyle(context, size, face.flap.ink)),
        ),
    ];

/// The clock of an event or habit in a list, 90 x 75 at a [scale] of 1. Only a
/// picture: the row it stands in says what it shows. The wheel is outside.
class SmallClock extends StatelessWidget {
  const SmallClock(this.face, {super.key, this.scale = 1});

  final ClockFace face;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final double k = scale;
    // Without words below it, the window takes their place.
    final Rect window = Rect.fromLTWH(4, 4, 82, face.isToday ? 53 : 37);
    final _SmallFlaps flaps = _smallFlaps(face, 78, today: const Size(71, 43));
    final Offset start = Offset((window.width - flaps.size.width) / 2,
        (window.height - flaps.size.height) / 2);
    final List<Rect> rects = <Rect>[
      for (final Rect rect in flaps.rects) _scaled(rect.shift(start), k),
    ];
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: 90 * k,
          height: 75 * k,
          child: CustomPaint(
            painter: _CasePainter(
              _Case(
                lift: 8 * k,
                bodyRadius: 14 * k,
                handle: Size(42, 13) * k,
                handleStroke: 4 * k,
                handleRadius: 9 * k,
                wheel: _scaled(const Rect.fromLTWH(-0.5, 12, 4, 16), k),
                wheelRadius: 2.5 * k,
                foot: Size(12, 6) * k,
                footInset: 11.7 * k,
                window: _scaled(window, k),
                windowRadius: 10 * k,
                flaps: <_Flap>[
                  for (final Rect rect in rects)
                    (rect: rect, colors: face.flap, isFolded: false),
                ],
                flapRadius: (face.isToday ? 5 : 4.5) * k,
              ),
              ClockColors.of(face.color, Theme.of(context).brightness),
              DeskColors.of(context).recess,
            ),
            child: Stack(
              children: <Widget>[
                Positioned.fromRect(
                  rect: _scaled(window.translate(0, 8), k),
                  child: Stack(
                      children:
                          _onFlaps(context, face, rects, flaps.fontSize * k)),
                ),
                if (!face.isToday)
                  Positioned.fromRect(
                    rect: _scaled(const Rect.fromLTWH(6, 50, 78, 16), k),
                    child: _Words(
                        face.words, _wordStyle(context, 12 * k, Colors.white)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small clock with the emoji beside it, to stand on a [DeskShelf].
class ClockPair extends StatelessWidget {
  const ClockPair(this.face, this.emoji, {super.key, this.scale = 1});

  final ClockFace face;
  final String emoji;
  final double scale;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            SmallClock(face, scale: scale),
            SizedBox(width: 7 * scale),
            // Always as wide, so that the names in a list have one edge. An
            // emoji has air below it, and would float above the shelf.
            Transform.translate(
              offset: Offset(0, 2 * scale),
              child: SizedBox(
                width: 42 * scale,
                height: 30 * scale,
                child: _Words(
                  emoji,
                  TextStyle(
                      fontSize: 30 * scale,
                      height: 1,
                      leadingDistribution: TextLeadingDistribution.even),
                ),
              ),
            ),
          ],
        ),
      );
}

/// The flaps of an event in the compact list, on a base in its colour. As wide
/// for every number, so that the names have one edge.
class CompactFlaps extends StatelessWidget {
  const CompactFlaps(this.face, {super.key, this.scale = 0.9});

  final ClockFace face;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final _SmallFlaps flaps = _smallFlaps(face, 80);
    final Color? border =
        face.flap == creamFlap ? DeskColors.of(context).creamBorder : null;
    final List<Rect> rects = <Rect>[
      for (final Rect rect in flaps.rects) _scaled(rect, scale),
    ];
    return ExcludeSemantics(
      child: SizedBox(
        width: 80 * scale,
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: RepaintBoundary(
            child: SizedBox(
              width: flaps.size.width * scale,
              height: flaps.size.height * scale + 6,
              child: Stack(
                children: <Widget>[
                  for (final Rect rect in rects)
                    Positioned.fromRect(
                      rect: rect,
                      child: CustomPaint(
                        painter: _FlapPainter(face.flap, 4.5 * scale,
                            border: border, width: 1.5),
                      ),
                    ),
                  ..._onFlaps(context, face, rects, flaps.fontSize * scale),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 4,
                    child: ColoredBox(
                        color: ClockColors.of(
                                face.color, Theme.of(context).brightness)
                            .body),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Flipping
// ---------------------------------------------------------------------------

/// A digit on a flap that is painted behind it. When it changes, the upper half
/// falls down and shows the new one. Never when it is drawn first.
class _FlipDigit extends StatefulWidget {
  const _FlipDigit({
    required this.digit,
    required this.style,
    required this.colors,
    required this.radius,
    this.delay = 0,
  });

  final String digit;
  final TextStyle style;
  final FlapColors colors;
  final double radius;

  /// In milliseconds, so that the digits of a number fall one after the other.
  final int delay;

  @override
  State<_FlipDigit> createState() => _FlipDigitState();
}

class _FlipDigitState extends State<_FlipDigit>
    with SingleTickerProviderStateMixin {
  static const int _half = 140;

  /// Only made for a digit that changes: most never do.
  AnimationController? _fall;
  String _old = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _fall?.stop();
  }

  @override
  void didUpdateWidget(_FlipDigit old) {
    super.didUpdateWidget(old);
    if (widget.digit == old.digit || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _old = old.digit;
    (_fall ??= AnimationController(vsync: this))
      ..duration = Duration(milliseconds: widget.delay + 2 * _half)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _fall?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget digit = _Glyph(widget.digit, widget.style);
    final AnimationController? fall = _fall;
    if (fall == null) return digit;
    return AnimatedBuilder(
      animation: fall,
      builder: (_, __) {
        if (!fall.isAnimating) return digit;
        final double time =
            (fall.value * (widget.delay + 2 * _half) - widget.delay) / _half;
        final bool isUpper = time < 1;
        final double angle = isUpper
            ? Curves.easeIn.transform(time.clamp(0, 1))
            : Curves.easeOut.transform((time - 1).clamp(0, 1)) - 1;
        final Widget old = _Glyph(_old, widget.style);
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            ClipRect(clipper: const _Half(isUpper: true), child: digit),
            ClipRect(clipper: const _Half(isUpper: false), child: old),
            Transform(
              alignment: Alignment.center,
              // The third entry makes the edge that comes closer larger.
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..rotateX(angle * math.pi / 2),
              child: ClipRect(
                clipper: _Half(isUpper: isUpper),
                child: CustomPaint(
                  painter: _FlapPainter(widget.colors, widget.radius),
                  child: isUpper ? old : digit,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Half extends CustomClipper<Rect> {
  const _Half({required this.isUpper});

  final bool isUpper;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
      0, isUpper ? 0 : size.height / 2, size.width, size.height / 2);

  @override
  bool shouldReclip(_Half old) => isUpper != old.isUpper;
}

/// Builds again as each minute starts, and when the app returns to the front:
/// the timer stands still while the phone sleeps.
class EveryMinute extends StatefulWidget {
  const EveryMinute({
    super.key,
    @visibleForTesting this.now = DateTime.now,
    required this.builder,
  });

  final DateTime Function() now;
  final Widget Function(BuildContext context, DateTime time) builder;

  @override
  State<EveryMinute> createState() => _EveryMinuteState();
}

class _EveryMinuteState extends State<EveryMinute> {
  Timer? _timer;
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _tick);
    _wait();
  }

  void _wait() {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: 60 - widget.now().second), _tick);
  }

  void _tick() {
    setState(() {});
    _wait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.now());
}

/// The time on flaps, 24 hours. Only this widget changes every minute.
class LiveClock extends StatelessWidget {
  const LiveClock({
    super.key,
    this.scale = 1,
    @visibleForTesting this.now = DateTime.now,
  });

  final double scale;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => EveryMinute(now: now, builder: _clock);

  Widget _clock(BuildContext context, DateTime now) {
    final double k = scale;
    final String time = DateFormat('HH:mm').format(now);
    final TextStyle digits = _digitStyle(context, 24 * k, darkFlap.ink);
    return Semantics(
      label: time,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3 * k,
          children: <Widget>[
            for (int i = 0; i < time.length; i++)
              time[i] == ':'
                  ? Text(':',
                      textScaler: TextScaler.noScaling,
                      style: _digitStyle(
                          context, 19 * k, LookStyle.of(context).ink))
                  : SizedBox(
                      width: 21 * k,
                      height: 30 * k,
                      child: CustomPaint(
                        painter: _FlapPainter(darkFlap, 4.5 * k),
                        child: _FlipDigit(
                          digit: time[i],
                          style: digits,
                          colors: darkFlap,
                          radius: 4.5 * k,
                          delay: 40 * (time.length - 1 - i),
                        ),
                      ),
                    ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The large clock
// ---------------------------------------------------------------------------

/// Where the flaps of the large clock are, and how large what is on them.
@immutable
class _LargeWindow {
  const _LargeWindow._({
    required this.size,
    required this.digits,
    required this.fontSize,
    required this.words,
    required this.isUnder,
    required this.wordSize,
    required this.wordInset,
    required this.picture,
    required this.emojiSize,
  });

  static const double _padding = 6;
  static const double _gap = 4;

  /// Of flaps 112 high for one to five digits, then for more.
  static const List<double> _usual = <double>[120, 82, 68, 58, 48, 44];
  static const List<double> _wide = <double>[120, 98, 78, 62, 52, 48];

  /// A window [width] wide with flaps [height] high. [isUnder] puts the words
  /// below the digits; they also go there if the digits would get too small.
  factory _LargeWindow(
    ClockFace face, {
    required double width,
    required double height,
    required bool isWide,
    required bool isUnder,
    required bool hasEmoji,
  }) {
    final double inner = width - 2 * _padding;
    final double scale = height / 112;
    final bool isLow = height < 60;
    Rect flap(double left, double width) =>
        Rect.fromLTWH(_padding + left, _padding, width, height);

    if (face.isToday) {
      final double picture = hasEmoji ? math.min(86, inner * 0.26) : 0;
      final double today = inner - (hasEmoji ? picture + _gap : 0);
      return _LargeWindow._(
        size: Size(width, height + 2 * _padding),
        digits: <Rect>[flap(0, today)],
        fontSize: math.min(height * 0.6, today / 3.75),
        words: null,
        isUnder: false,
        wordSize: 0,
        wordInset: 0,
        picture: hasEmoji ? flap(today + _gap, picture) : null,
        emojiSize: _emoji(picture, height),
      );
    }

    final int count = face.number.length;
    final bool isMonths = face.words.startsWith('month');
    double word = isLow
        ? (isMonths ? 92 : 74)
        : isMonths
            ? 112
            : count == 1
                ? 122
                : 92;
    double digit = math.min(
        (isWide ? _wide : _usual)[math.min(count, 6) - 1] * scale,
        (inner - word - _gap * count) / count);
    final bool under = isUnder || digit < 42 * scale;
    if (under) {
      digit =
          math.min(count == 1 ? 120 : 88, (inner - _gap * (count - 1)) / count);
    }
    final double rest =
        inner - count * (digit + _gap) - (under ? 0 : word + _gap);
    final bool hasPicture = hasEmoji && rest >= 58;
    if (!hasPicture) {
      if (under) {
        digit = (inner - _gap * (count - 1)) / count;
      } else {
        word = inner - count * (digit + _gap);
      }
    }
    final double afterDigits = count * (digit + _gap);
    final double below = isUnder ? 56 : 48;
    return _LargeWindow._(
      size: Size(width, height + 2 * _padding + (under ? _gap + below : 0)),
      digits: <Rect>[
        for (int i = 0; i < count; i++) flap(i * (digit + _gap), digit),
      ],
      fontSize: math.min(height * 1.02, digit * (count > 2 ? 1.12 : 1.2)),
      words: under
          ? Rect.fromLTWH(_padding, _padding + height + _gap, inner, below)
          : flap(afterDigits, word),
      isUnder: under,
      wordSize: under
          ? (isUnder ? 36 : 26)
          : isLow
              ? 20
              : count == 1
                  ? 27
                  : 24,
      wordInset: under
          ? 12
          : count == 1 && !isLow
              ? 15
              : 9,
      picture: hasPicture
          ? flap(afterDigits + (under ? 0 : word + _gap), rest)
          : null,
      emojiSize: _emoji(rest, height),
    );
  }

  static double _emoji(double width, double height) => math.min(
      56, math.min(width * 0.78, height * (height < 60 ? 0.66 : 0.55)));

  final Size size;

  /// One for each digit, or one for "Today".
  final List<Rect> digits;
  final double fontSize;

  /// Null today.
  final Rect? words;

  /// Whether [words] is one line below the digits.
  final bool isUnder;
  final double wordSize;
  final double wordInset;

  /// For the emoji, if there is room for it.
  final Rect? picture;
  final double emojiSize;

  List<_Flap> flaps(FlapColors colors) {
    // Without a fold, a flap has one colour.
    final Color plain = colors == darkFlap ? darkFlap.lower : creamFlap.upper;
    return <_Flap>[
      for (final Rect rect in digits)
        (rect: rect, colors: colors, isFolded: true),
      if (words case final Rect words)
        (
          rect: words,
          colors:
              isUnder ? (upper: plain, lower: plain, ink: colors.ink) : colors,
          isFolded: !isUnder
        ),
      if (picture case final Rect picture)
        (
          rect: picture,
          colors: (
            upper: creamFlap.upper,
            lower: creamFlap.upper,
            ink: creamFlap.ink
          ),
          isFolded: false
        ),
    ];
  }
}

/// The event a page is about, or the next one on the board. Its wheel is 7
/// outside at the right. At most 365 wide, unless there is room for the name
/// beside the window.
class LargeClock extends StatelessWidget {
  const LargeClock(
    this.event, {
    super.key,
    this.showExact = false,
    this.onTap,
  });

  final EventModel event;

  /// Adds the count to the day, if the number is rounded to months or years.
  final bool showExact;

  /// Makes the whole clock a button.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final double textScale = textScaleOf(context);
    return Semantics(
      container: true,
      header: onTap == null,
      button: onTap != null,
      label: spokenEvent(event, withExact: showExact),
      excludeSemantics: true,
      onTap: onTap,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double available = constraints.maxWidth;
          final bool isLow = screen.height < 480;
          // Two fifths are left for the name, less some 40 for the edges. If
          // that is too little for large text, it goes below as usual.
          final bool isWide = (isLow || available >= 560) &&
              available * 0.4 - 40 >= 90 * textScale;
          return Align(
            heightFactor: 1,
            child: _clock(
              context,
              width: math.min(
                  available,
                  !isWide
                      ? 365
                      : isLow
                          ? 480
                          : double.infinity),
              isLow: isLow,
              isWide: isWide,
              isTight: !isLow && screen.width < 250 * textScale,
            ),
          );
        },
      ),
    );
  }

  Widget _clock(
    BuildContext context, {
    required double width,
    required bool isLow,
    required bool isWide,
    required bool isTight,
  }) {
    final ClockFace face = ClockFace.of(event);
    final DeskColors desk = DeskColors.of(context);
    final double padding = isLow ? 8 : 12;
    final double lift = isLow ? 14 : 19;
    final Size foot = isLow ? const Size(26, 8) : const Size(32, 11);
    final double radius = isLow ? 20 : 28;
    final _LargeWindow window = _LargeWindow(
      face,
      width: isWide ? (width - 2 * padding) * 0.6 : width - 2 * padding,
      height: isLow
          ? 52
          : isTight
              ? 96
              : 112,
      isWide: isWide,
      isUnder: isTight,
      hasEmoji: event.emoji.isNotEmpty,
    );
    final List<_Flap> flaps = window.flaps(face.flap);
    final Widget glass = SizedBox.fromSize(
      size: window.size,
      child: CustomPaint(
        foregroundPainter: _FoldPainter(flaps, desk.recess),
        child: Stack(
          children: _content(context, face, window, isLow: isLow),
        ),
      ),
    );
    final Widget plate = Padding(
      padding: isWide
          ? EdgeInsets.only(left: isLow ? 14 : 18, right: 8)
          : const EdgeInsets.fromLTRB(6, 11, 6, 1),
      child: _Plate(
        event: event,
        hasEmoji: window.picture == null && event.emoji.isNotEmpty,
        showExact: showExact,
        isLow: isLow,
        isTight: isTight,
      ),
    );
    return DeskTap(
      onTap: onTap,
      radius: radius,
      isOnClock: true,
      inset: EdgeInsets.only(top: lift, bottom: foot.height),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _CasePainter(
            _Case(
              lift: lift,
              bodyRadius: radius,
              handle: isLow ? const Size(104, 20) : const Size(128, 27),
              handleStroke: isLow ? 7 : 9,
              handleRadius: isLow ? 14 : 18,
              wheel: isLow
                  ? const Rect.fromLTWH(0, 26, 7, 30)
                  : const Rect.fromLTWH(0, 46, 7, 44),
              wheelRadius: 5,
              hasRibs: true,
              foot: foot,
              footInset: width * 0.11,
              window: Offset(padding, padding) & window.size,
              windowRadius: isLow ? 13 : 17,
              isWindowCentred: isWide,
              frame: isLow ? 2 : 3,
              flaps: flaps,
              flapRadius: isLow ? 8 : 11,
            ),
            ClockColors.of(event.color, Theme.of(context).brightness),
            desk.recess,
          ),
          child: SizedBox(
            width: width,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  padding, lift + padding, padding, foot.height + padding),
              child: isWide
                  ? Row(children: <Widget>[glass, Expanded(child: plate)])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[glass, plate],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(
      BuildContext context, ClockFace face, _LargeWindow window,
      {required bool isLow}) {
    final TextStyle digits =
        _digitStyle(context, window.fontSize, face.flap.ink);
    final TextStyle words = _wordStyle(context, window.wordSize, face.flap.ink);
    final int space = face.words.indexOf(' ');
    return <Widget>[
      if (face.isToday)
        Positioned.fromRect(
            rect: window.digits.single, child: _Glyph(face.number, digits))
      else
        for (final (int i, Rect rect) in window.digits.indexed)
          Positioned.fromRect(
            // From the right, where the ones are. Another event does not flip.
            key: ValueKey<(String, int)>(
                (event.id, window.digits.length - 1 - i)),
            rect: rect,
            child: _FlipDigit(
              digit: face.number[i],
              style: digits,
              colors: face.flap,
              radius: isLow ? 8 : 11,
              delay: 40 * (window.digits.length - 1 - i),
            ),
          ),
      if (window.words case final Rect rect)
        Positioned.fromRect(
          rect: rect,
          child: Padding(
            padding: EdgeInsets.only(left: window.wordInset, right: 6),
            child: window.isUnder
                ? _Words(face.words, words, alignment: Alignment.centerLeft)
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final String word in <String>[
                        face.words.substring(0, space),
                        face.words.substring(space + 1),
                      ])
                        SizedBox(
                          height: rect.height * 0.42,
                          child: _Words(word, words,
                              alignment: Alignment.centerLeft),
                        ),
                    ],
                  ),
          ),
        ),
      if (window.picture case final Rect rect)
        Positioned.fromRect(
          rect: rect,
          child: _Glyph(
              event.emoji,
              TextStyle(
                  fontSize: window.emojiSize,
                  height: 1,
                  leadingDistribution: TextLeadingDistribution.even)),
        ),
    ];
  }
}

/// Name and date on the large clock.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.event,
    required this.hasEmoji,
    required this.showExact,
    required this.isLow,
    required this.isTight,
  });

  final EventModel event;
  final bool hasEmoji;
  final bool showExact;
  final bool isLow;
  final bool isTight;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final double nameSize = isLow ? 18 : 21;
    final TextStyle small = style.body(
        textStyle: TextStyle(
            fontSize: isLow ? 14 : 15,
            height: 1.3,
            letterSpacing: 0,
            color: Colors.white));
    final DateTime date = eventDate(event);
    final String? exact = showExact ? EventCount.exactly(event) : null;
    final Widget name = Text.rich(
      TextSpan(
        text: event.title,
        children: <InlineSpan>[
          if (isTight && event.isPinned)
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(left: 6),
                // Grows with the text around it.
                child:
                    Icon(Icons.push_pin_rounded, size: 14, color: Colors.white),
              ),
            ),
        ],
      ),
      // Large enough to read at 36; more would only break the words.
      textScaler:
          MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 36 / nameSize),
      style: style.heading(
          textStyle: TextStyle(
              fontSize: nameSize,
              height: 1.2,
              letterSpacing: 0,
              color: Colors.white)),
    );
    final Widget emoji = Text(event.emoji,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontSize: 36, height: 1.1));
    final Widget text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (hasEmoji && isTight) emoji,
        name,
        Text(isLow ? shortDate(date) : longDate(date), style: small),
        if (exact != null) Text(exact, style: small),
      ],
    );
    if (isTight) return text;
    return Row(
      spacing: 11,
      children: <Widget>[
        if (hasEmoji) emoji,
        Expanded(child: text),
        if (event.isPinned)
          const Icon(Icons.push_pin_rounded, size: 20, color: Colors.white),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Shelves
// ---------------------------------------------------------------------------

/// Wood for clocks to stand on, as wide as it may be.
class DeskShelf extends StatelessWidget {
  /// Under the header of a page, from edge to edge.
  const DeskShelf.wide({super.key, this.child})
      : _wood = 10,
        _edge = 4;

  /// The same on a screen that is not high.
  const DeskShelf.low({super.key, this.child})
      : _wood = 7,
        _edge = 3;

  /// Under a row of a list.
  const DeskShelf.row({super.key, this.child})
      : _wood = 4,
        _edge = 1.5;

  final double _wood;
  final double _edge;

  /// What stands on it. Drawn in front of the wood, as an emoji may reach a
  /// little lower.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final DeskColors desk = DeskColors.of(context);
    final double height = _wood + _edge;
    // The edge goes on behind the wood: no gap can shine through.
    final Widget shelf = Container(
      height: height,
      color: desk.woodEdge,
      alignment: Alignment.topCenter,
      child: Container(height: _wood, color: desk.wood),
    );
    if (child == null) return shelf;
    return SizedBox(
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned(left: 0, right: 0, bottom: 0, child: shelf),
          Padding(padding: EdgeInsets.only(bottom: height), child: child),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Drawers
// ---------------------------------------------------------------------------

/// What a drawer is pulled out with: a bar that hangs on two small plates.
class DrawerHandle extends StatelessWidget {
  /// On the wood of the desk.
  const DrawerHandle.small({super.key})
      : color = null,
        size = const Size(34, 17);

  /// On the front of an open drawer.
  const DrawerHandle.large(Color this.color, {super.key})
      : size = const Size(112, 31);

  /// Null for a colour that can be seen on wood.
  final Color? color;
  final Size size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: size,
        painter: _HandlePainter(color ?? DeskColors.of(context).woodHandle),
      );
}

class _HandlePainter extends CustomPainter {
  const _HandlePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double height = size.height;
    final double stroke = height * 0.29;
    final Size plate = Size(height * 0.5, height * 0.36);
    // The bar goes through the middle of the plates.
    final double inset = plate.width / 2;
    final double bottom = height - stroke / 2;
    final double radius = height * 0.5;
    final Paint fill = Paint()..color = color;
    canvas.drawPath(
        Path()
          ..moveTo(inset, plate.height / 2)
          ..lineTo(inset, bottom - radius)
          ..arcToPoint(Offset(inset + radius, bottom),
              radius: Radius.circular(radius), clockwise: false)
          ..lineTo(size.width - inset - radius, bottom)
          ..arcToPoint(Offset(size.width - inset, bottom - radius),
              radius: Radius.circular(radius), clockwise: false)
          ..lineTo(size.width - inset, plate.height / 2),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke);
    for (final double left in <double>[0, size.width - plate.width]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Offset(left, 0) & plate, Radius.circular(plate.height / 2)),
          fill);
    }
  }

  @override
  bool shouldRepaint(_HandlePainter old) => old.color != color;
}

/// The front of a drawer in the colour of a folder, to stand on a [DeskShelf].
class SmallDrawer extends StatelessWidget {
  const SmallDrawer(this.emoji, this.color, {super.key});

  final String emoji;

  /// As it is stored.
  final int color;

  @override
  Widget build(BuildContext context) {
    final ClockColors colors =
        ClockColors.of(color, Theme.of(context).brightness);
    return ExcludeSemantics(
      child: Container(
        width: 104,
        height: 72,
        decoration: BoxDecoration(
          color: colors.body,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          border: Border(
              top: BorderSide(color: DeskColors.of(context).recess, width: 5)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            Container(
              width: 46,
              height: 34,
              decoration: BoxDecoration(
                color: creamFlap.upper,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.frame, width: 2.5),
              ),
              child: _Glyph(
                  emoji,
                  const TextStyle(
                      fontSize: 20,
                      height: 1,
                      leadingDistribution: TextLeadingDistribution.even)),
            ),
            CustomPaint(
                size: const Size(44, 14), painter: _HandlePainter(colors.trim)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The clock with eyes
// ---------------------------------------------------------------------------

/// Where the clock with eyes looks. In units of a flap of 100 x 100.
enum DeskEyes {
  /// At what stands below it, or at the button to begin with.
  down(oval: 64, pupil: Offset(50, 74)),

  /// From the end of a list, back to its start.
  up(oval: 46, pupil: Offset(50, 34)),
  straight(oval: 50, pupil: Offset(50, 52)),
  sideways(oval: 50, pupil: Offset(62, 52)),

  /// All habits are done.
  smiling(),

  /// Notifications are off.
  closed();

  const DeskEyes({this.oval = 0, this.pupil});

  /// The middle of the white.
  final double oval;

  /// Null for eyes that are only a line.
  final Offset? pupil;
}

/// The app itself, not an event: never shown for one, as some are sad. Its
/// height is 0.775 of its [width]. Blinks once.
class ClockWithEyes extends StatefulWidget {
  const ClockWithEyes(this.eyes, {super.key, required this.width});

  final DeskEyes eyes;
  final double width;

  @override
  State<ClockWithEyes> createState() => _ClockWithEyesState();
}

class _ClockWithEyesState extends State<ClockWithEyes>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 160));
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 4), () => _blink.forward());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // At its end the eyes are open, and it does not start again.
    if (MediaQuery.disableAnimationsOf(context)) _blink.value = 1;
  }

  @override
  void dispose() {
    _timer.cancel();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DeskColors desk = DeskColors.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.width, widget.width * 0.775),
          painter: _EyesPainter(widget.eyes, desk.eyes, desk.recess, _blink),
        ),
      ),
    );
  }
}

class _EyesPainter extends CustomPainter {
  _EyesPainter(this.eyes, this.colors, this.recess, this.blink)
      : super(repaint: blink);

  final DeskEyes eyes;
  final ClockColors colors;
  final Color recess;
  final Animation<double> blink;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final List<_Flap> flaps = <_Flap>[
      for (final double left in <double>[0.04, 0.445])
        (
          rect: Rect.fromLTWH(left * w, 0.04 * w, 0.375 * w, 0.4 * w),
          colors: darkFlap,
          isFolded: true
        ),
    ];
    _Case(
      lift: 0.1 * w,
      bodyRadius: 0.17 * w,
      handle: Size(0.38 * w, 0.16 * w),
      handleStroke: 0.046 * w,
      handleRadius: 0.1 * w,
      wheel: _scaled(const Rect.fromLTWH(-0.002, 0.195, 0.04, 0.155), w),
      wheelRadius: 0.0255 * w,
      foot: Size(0.104 * w, 0.055 * w),
      footInset: 0.13 * w,
      window: _scaled(const Rect.fromLTWH(0.07, 0.07, 0.86, 0.48), w),
      windowRadius: 0.11 * w,
      flaps: flaps,
      flapRadius: 0.07 * w,
    ).paint(canvas, size, colors, recess);

    canvas.translate(0.07 * w, 0.17 * w);
    _paintFolds(canvas, flaps, 1.5, recess);
    for (final _Flap flap in flaps) {
      canvas.save();
      canvas.translate(flap.rect.center.dx, flap.rect.center.dy);
      canvas.scale(flap.rect.width / 100);
      canvas.translate(-50, -50);
      _paintEye(canvas);
      canvas.restore();
    }
  }

  void _paintEye(Canvas canvas) {
    final Paint white = Paint()..color = Colors.white;
    final Offset? pupil = eyes.pupil;
    if (pupil == null) {
      final bool isSmile = eyes == DeskEyes.smiling;
      final double ends = isSmile ? 60 : 56;
      canvas.drawPath(
          Path()
            ..moveTo(24, ends)
            ..quadraticBezierTo(50, isSmile ? 24 : 82, 76, ends),
          white
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = isSmile ? 11 : 10);
      return;
    }
    // Shut in the middle of the time, and open again at its end.
    final double open = 1 - 0.9 * math.sin(blink.value * math.pi);
    canvas.translate(0, eyes.oval * (1 - open));
    canvas.scale(1, open);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(50, eyes.oval), width: 50, height: 54),
        white);
    canvas.drawCircle(pupil, 13, Paint()..color = _deskInk);
    canvas.drawCircle(pupil + const Offset(5, -5), 4, white);
  }

  @override
  bool shouldRepaint(_EyesPainter old) =>
      eyes != old.eyes || colors != old.colors || recess != old.recess;
}

// ---------------------------------------------------------------------------
// Habits and the button to add
// ---------------------------------------------------------------------------

/// A habit on the board: its emoji on a flap of 52, to check it in for today.
class HabitFlap extends StatelessWidget {
  const HabitFlap({
    super.key,
    required this.title,
    required this.emoji,
    required this.isDone,
    required this.onTap,
  });

  final String title;
  final String emoji;
  final bool isDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final DeskColors desk = DeskColors.of(context);
    return Semantics(
      container: true,
      checked: isDone,
      label: '$title, done today',
      excludeSemantics: true,
      onTap: onTap,
      child: DeskTap(
        onTap: onTap,
        radius: 10,
        child: SizedBox.square(
          dimension: 52,
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: <Widget>[
              CustomPaint(
                painter: _FlapPainter(
                  isDone
                      ? (
                          upper: style.doneSoft,
                          lower: style.doneSoft,
                          ink: style.ink
                        )
                      : desk.emptyFlap,
                  10,
                  border: isDone
                      ? style.done
                      : LookStyle.of(context).fieldEdge.color,
                  width: isDone ? 2 : 1.5,
                ),
                child: _Glyph(
                    emoji,
                    const TextStyle(
                        fontSize: 25,
                        height: 1,
                        leadingDistribution: TextLeadingDistribution.even)),
              ),
              if (isDone)
                Positioned(
                  right: -6,
                  bottom: -6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                        color: style.done,
                        borderRadius: BorderRadius.circular(7)),
                    child: Icon(Icons.check_rounded,
                        size: 17, color: style.onDone),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Checks a habit in for today, 52 x 52. In its own colour once it is done.
class HabitTick extends StatelessWidget {
  const HabitTick({
    super.key,
    required this.title,
    required this.color,
    required this.isDone,
    required this.onTap,
  });

  final String title;

  /// As it is stored.
  final int color;
  final bool isDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final DeskColors desk = DeskColors.of(context);
    final ClockColors colors =
        ClockColors.of(color, Theme.of(context).brightness);
    final FlapColors flap = isDone ? colors.flap : desk.emptyFlap;
    return Semantics(
      container: true,
      checked: isDone,
      label: '$title, done today',
      excludeSemantics: true,
      onTap: onTap,
      child: DeskTap(
        onTap: onTap,
        radius: 11,
        isOnClock: isDone,
        child: SizedBox.square(
          dimension: 52,
          child: CustomPaint(
            painter: _FlapPainter(flap, 11,
                border: isDone
                    ? colors.body
                    : LookStyle.of(context).fieldEdge.color,
                width: 2),
            child: Icon(Icons.check_rounded, size: 30, color: flap.ink),
          ),
        ),
      ),
    );
  }
}

/// The last seven days of a habit. Only a picture: the tick and the streak say
/// what matters.
class HabitDays extends StatelessWidget {
  const HabitDays({
    super.key,
    required this.color,
    required this.today,
    required this.done,
  }) : assert(done.length == 7);

  /// As it is stored.
  final int color;
  final DateTime today;

  /// Whether each day was done, the oldest first and [today] last.
  final List<bool> done;

  static const double _gap = 5;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextScaler scaler =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: LayoutBuilder(
            builder: (_, BoxConstraints constraints) {
              // "Today" needs the most room. Without it, two letters do.
              final bool isShort =
                  (constraints.maxWidth - 6 * _gap) / 7 < scaler.scale(13) * 3;
              return Row(
                spacing: _gap,
                children: <Widget>[
                  for (int i = 0; i < 7; i++)
                    Expanded(
                      child: _day(context, style, i, scaler, isShort: isShort),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _day(BuildContext context, LookStyle style, int i, TextScaler scaler,
      {required bool isShort}) {
    final DeskColors desk = DeskColors.of(context);
    final ClockColors colors =
        ClockColors.of(color, Theme.of(context).brightness);
    final bool isToday = i == 6;
    final String weekday = DateFormat('EEE')
        .format(DateTime(today.year, today.month, today.day - 6 + i));
    return Column(
      spacing: 4,
      children: <Widget>[
        SizedBox(
          height: 28,
          width: double.infinity,
          child: CustomPaint(
            painter: _FlapPainter(
              done[i] ? colors.flap : desk.emptyFlap,
              7,
              border: isToday
                  ? style.ink
                  : done[i]
                      ? colors.body
                      : LookStyle.of(context).fieldEdge.color,
              width: isToday ? 2.5 : 1.5,
            ),
            child: done[i]
                ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                : null,
          ),
        ),
        Text(
          isShort
              ? weekday.substring(0, 2)
              : isToday
                  ? 'Today'
                  : weekday,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          textScaler: scaler,
          style: style.body(
            textStyle: TextStyle(
                fontSize: 13,
                height: 1.2,
                letterSpacing: 0,
                color: isToday ? style.ink : style.dim,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w400),
          ),
        ),
      ],
    );
  }
}

/// The button in the bottom bar that adds something: a yellow flap in its own
/// window.
class PlusFlap extends StatelessWidget {
  const PlusFlap({
    super.key,
    required this.label,
    required this.onTap,
    this.size = const Size(62, 54),
    this.margin = EdgeInsets.zero,
  });

  /// "Add an event" or "Add a habit".
  final String label;
  final VoidCallback onTap;
  final Size size;

  /// Around it, but a part of the button, where it is too low to be hit.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final DeskColors desk = DeskColors.of(context);
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: DeskTap(
        onTap: onTap,
        radius: 14,
        child: Container(
          width: size.width,
          height: size.height,
          margin: margin,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: desk.recess,
            borderRadius: BorderRadius.circular(14),
            // The window is almost as dark as a dark bar.
            border: Theme.of(context).brightness == Brightness.dark
                ? Border.all(
                    color: LookStyle.of(context).fieldEdge.color,
                    width: 1.5,
                    strokeAlign: BorderSide.strokeAlignOutside)
                : null,
          ),
          child: CustomPaint(
            painter: const _FlapPainter(yellowFlap, 10),
            child: Icon(Icons.add_rounded, size: 30, color: yellowFlap.ink),
          ),
        ),
      ),
    );
  }
}

/// The picture of this look for the settings, 110 x 180. Always in light
/// colours, and without a theme: it is shown in the other looks as well.
class DeskThumbnail extends StatelessWidget {
  const DeskThumbnail({super.key});

  static const Color _ground = Color(0xFFF6F8F6);
  static const Color _text = Color(0xFF98A4A9);

  static Widget _line(double width, double height, Color color) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(height / 2)));

  static Widget _number(String number, double size) => _Glyph(
        number,
        lookFont(
          LookFontFamily.rubik,
          TextStyle(
              fontSize: size,
              height: 1,
              leadingDistribution: TextLeadingDistribution.even,
              color: Colors.white),
          weight: FontWeight.w700,
        ),
      );

  @override
  Widget build(BuildContext context) {
    const DeskColors desk = DeskColors.light;
    const Rect digit = Rect.fromLTWH(3, 3, 30, 35);
    const Rect words = Rect.fromLTWH(35, 3, 23, 35);
    const Rect picture = Rect.fromLTWH(60, 3, 20, 35);
    return SizedBox(
      width: 110,
      height: 180,
      child: ColoredBox(
        color: _ground,
        child: Column(
          children: <Widget>[
            Container(
              height: 86,
              color: desk.wall,
              padding: const EdgeInsets.fromLTRB(8, 10, 9, 0),
              child: CustomPaint(
                painter: _CasePainter(
                  const _Case(
                    lift: 10,
                    bodyRadius: 13,
                    handle: Size(34, 15),
                    handleStroke: 4.5,
                    handleRadius: 9,
                    wheel: Rect.fromLTWH(0, 13, 4, 14),
                    wheelRadius: 2,
                    foot: Size(11, 5),
                    footInset: 12,
                    window: Rect.fromLTWH(5, 5, 83, 41),
                    windowRadius: 9,
                    flaps: <_Flap>[
                      (rect: digit, colors: darkFlap, isFolded: false),
                      (rect: words, colors: darkFlap, isFolded: false),
                      (rect: picture, colors: creamFlap, isFolded: false),
                    ],
                    flapRadius: 6,
                  ),
                  ClockColors.of(0xFFC42F45, Brightness.light),
                  desk.recess,
                ),
                child: Stack(
                  children: <Widget>[
                    Positioned.fromRect(
                        rect: digit.translate(5, 15), child: _number('5', 33)),
                    Positioned.fromRect(
                      rect: words.translate(10, 15),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: <Widget>[
                          _line(14, 4, Colors.white),
                          _line(11, 4, Colors.white),
                        ],
                      ),
                    ),
                    Positioned.fromRect(
                        rect: picture.translate(5, 15),
                        child: Center(child: _line(13, 13, yellowFlap.lower))),
                    Positioned(
                        left: 9, top: 61, child: _line(46, 4, Colors.white)),
                  ],
                ),
              ),
            ),
            Container(
              height: 7,
              color: desk.woodEdge,
              alignment: Alignment.topCenter,
              child: Container(height: 4.5, color: desk.wood),
            ),
            for (final (String number, int color) in const <(String, int)>[
              ('46', 0xFF0A6F6A),
              ('17', 0xFF0B6078),
              ('8', 0xFF8A5A00),
            ])
              Container(
                height: 22,
                margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: desk.wood, width: 2.5))),
                child: Row(
                  spacing: 8,
                  children: <Widget>[
                    Container(
                      width: 32,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                          color: ClockColors.of(color, Brightness.light).body,
                          borderRadius: BorderRadius.circular(6)),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            color: desk.recess,
                            borderRadius: BorderRadius.circular(4)),
                        child: SizedBox.expand(child: _number(number, 13)),
                      ),
                    ),
                    Expanded(child: _line(double.infinity, 4, _text)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
