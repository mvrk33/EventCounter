import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../special/my_days.dart';
import '../look.dart';
import '../look_views.dart';
import '../main_days.dart';
import '../pages/look_parts.dart';
import 'event_row.dart';
import 'leap_card.dart';
import 'main_picture.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'quiet_views.dart';
import 'scene_art.dart';
import 'scenery.dart';
import 'star_tools.dart';

/// Soft and friendly: round letters, warm white and one orange.
class ClassicViews extends QuietViews {
  const ClassicViews();

  /// For the round button. Words need the darker one of the style.
  static const Color _orange = Color(0xFFE4572E);

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFF8F3EC),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFF4EFE8),
    ink: Color(0xFF17191C),
    dim: Color(0xFF66615A),
    line: Color(0xFFECE7DF),
    accent: Color(0xFFB23C17),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFFB23C17),
    done: Color(0xFF1F7A4D),
    onDone: Color(0xFFFFFFFF),
    doneSoft: Color(0xFFD8EEDF),
    cardRadius: 24,
    buttonRadius: 18,
    heading: lookHeading,
    body: lookBody,
    fieldLine: Color(0xFF8C857B),
    sideSpace: QuietViews.side,
    error: Color(0xFFB3261E),
  );

  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF1A1613),
    card: Color(0xFF241F1B),
    soft: Color(0xFF332C27),
    ink: Color(0xFFF7F1EA),
    dim: Color(0xFFBDB2A7),
    line: Color(0xFF3B342E),
    accent: Color(0xFFFF9B75),
    onAccent: Color(0xFF2B1207),
    link: Color(0xFFFF9B75),
    done: Color(0xFF6CC794),
    onDone: Color(0xFF0E1A14),
    doneSoft: Color(0xFF223B2D),
    cardRadius: 24,
    buttonRadius: 18,
    heading: lookHeading,
    body: lookBody,
    fieldLine: Color(0xFF8F8479),
    sideSpace: QuietViews.side,
    error: Color(0xFFFFB4A9),
  );

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  QuietMarks marks(BuildContext context, EventModel? event) {
    final LookStyle style = LookStyle.of(context);
    // Unless the user has chosen an accent.
    final bool isOwn = style.scheme != null;
    return (
      plus: isOwn ? style.accent : _orange,
      onPlus: isOwn ? style.onAccent : Colors.white,
      chosen: style.ink,
    );
  }

  /// Its card has a form of its own.
  @override
  double get pageStarSize => 1;

  @override
  bool get hasCorner => true;

  /// The colour of the scene, as on the page of the event.
  @override
  TopSkin topSkin(BuildContext context, EventModel? event) {
    final SceneArt art = this.art(context, event);
    final Color ground = event == null
        ? art.cardColour
        : leapColour(context, event) ?? art.cardColour;
    return TopSkin(
      art: art,
      ground: ground,
      low: Color.lerp(ground, Colors.black, 0.27)!,
      hasWaves: true,
      isPlain: false,
    );
  }

  @override
  Color dayColour(BuildContext context, EventModel event) =>
      leapColour(context, event) ?? art(context, event).cardColour;

  @override
  Widget star(BuildContext context, QuietStar star) => _CountCard(star);

  /// White on the page, with a soft edge.
  Widget _card(BuildContext context, EventModel event, VoidCallback onTap,
      {required EdgeInsets padding, required Widget child}) {
    final LookStyle style = LookStyle.of(context);
    return EventTap(
      event: event,
      onTap: onTap,
      color: style.card,
      radius: style.cardRadius,
      edge: style.isDark ? BorderSide(color: style.line) : BorderSide.none,
      shadow: style.softShadow,
      child: Padding(padding: padding, child: child),
    );
  }

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      EventTap(event: event, onTap: onTap, child: EventRow(event));

  @override
  Widget compactRow(
          BuildContext context, EventModel event, VoidCallback onTap) =>
      QuietCompactRow(event, onTap: onTap);

  @override
  Widget eventCard(BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    return _card(
      context,
      event,
      onTap,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
      child: Column(
        children: <Widget>[
          EventEmoji(event, size: 34),
          const SizedBox(height: 2),
          QuietNumber(count,
              size: 44, todaySize: 32, alignment: Alignment.center),
          if (!count.isToday)
            Text(count.phrase,
                textAlign: TextAlign.center,
                style: quietText(context, 13,
                    height: 1.35, color: LookStyle.of(context).dim)),
          const SizedBox(height: 6),
          QuietName(event.title,
              isPinned: event.isPinned,
              size: 16,
              maxLines: 3,
              align: TextAlign.center),
          RowNoteLine(event, align: TextAlign.center),
        ],
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) => QuietThumbnail(
        ground: _light.ground,
        top: Container(
          height: 92,
          margin: const EdgeInsets.fromLTRB(8, 12, 8, 0),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
          child: CustomPaint(
            painter:
                WavePainter(QuietThumbnail.art(Brightness.light).cardColour),
            child: Stack(
              children: <Widget>[
                Positioned(
                  right: 4,
                  top: 14,
                  child: FluentPicture(
                      QuietThumbnail.art(Brightness.light).pictures.large, 46),
                ),
                Positioned(
                    left: 9,
                    top: 6,
                    child: QuietThumbnail.number(_light, 42, Colors.white)),
                Positioned(
                    left: 9,
                    bottom: 12,
                    child: QuietThumbnail.line(48, Colors.white)),
              ],
            ),
          ),
        ),
        rows: <Widget>[
          const SizedBox(height: 12),
          for (final String number in <String>['7', '19'])
            Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: _light.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _light.line),
              ),
              child: Row(
                children: <Widget>[
                  QuietThumbnail.line(36, _light.line),
                  const Spacer(),
                  QuietThumbnail.number(_light, 15, _light.ink, number),
                ],
              ),
            ),
        ],
      );
}

/// The large number on a card in the colour of the event, with its name below,
/// and behind them the scenery with its pictures. Without an event, the words
/// take the place of the number.
class _CountCard extends StatelessWidget {
  const _CountCard(this.star);

  final QuietStar star;

  /// Around the words.
  static const double _side = 20;

  /// How much of the card a number can take, with the space beside it. The rest
  /// is for the picture.
  static const double _part = 0.55;

  /// Between the edge of the card and the [QuietStar.corner].
  static const double _cornerSpace = 8;

  @override
  Widget build(BuildContext context) {
    // 1 on a phone of the usual width.
    final double unit = math.min(1.15, star.scale);
    final BorderRadius corners = BorderRadius.circular(24);
    final EventModel? event = star.event;
    final Color? leap = event == null ? null : leapColour(context, event);
    final Color color = leap ?? star.art.cardColour;
    final List<_Line> lines = _lines(context, unit);
    final EdgeInsets padding = EdgeInsets.fromLTRB(
        _side, (star.event == null ? 24 : 10) * unit, _side, 13);
    final double height = star.event == null
        ? 254
        : 262;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          QuietViews.shapeSide, 4, QuietViews.shapeSide, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: <BoxShadow>[
            if (!LookStyle.of(context).isDark)
              BoxShadow(
                offset: const Offset(0, 8),
                blurRadius: 20,
                color: Color.lerp(color, Colors.black, 0.45)!
                    .withValues(alpha: 0.26),
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: corners,
          child: Stack(
            children: <Widget>[
              // Made for the size that the words give the card.
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                    final List<Rect> words =
                        _places(context, lines, padding, box.biggest);
                    Widget backdrop(int buttons) {
                      final Rect corner = Rect.fromLTWH(
                          box.maxWidth - _cornerSpace - 48.0 * buttons,
                          _cornerSpace,
                          48.0 * buttons,
                          48);
                      return leap != null
                          ? LeapScene(
                              leap, <Rect>[...words, corner], box.biggest)
                          : SceneryBackdrop(Scenery(
                              star.art,
                              box.biggest,
                              words: words,
                              buttons: <Rect>[if (buttons > 0) corner],
                              // Larger where there is more room.
                              unit: math.min(1.5,
                                  box.maxWidth / 360 * 1.1),
                            ));
                    }

                    return star.corner.isEmpty
                        ? backdrop(0)
                        : Consumer(
                            builder: (_, WidgetRef ref, __) => backdrop(ref
                                        .watch(specialDaysProvider)
                                        .of(event!) ==
                                    null
                                ? 1
                                : 2),
                          );
                  },
                ),
              ),
              if ((event, star.onOpen)
                  case (final EventModel event, final VoidCallback onOpen))
                Positioned.fill(
                  child: EventTap(
                    event: event,
                    withExact: true,
                    onTap: onOpen,
                    child: const SizedBox.expand(),
                  ),
                ),
              Container(
                width: double.infinity,
                constraints: BoxConstraints(minHeight: height * unit),
                padding: padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  // The reel makes all cards as high as the highest.
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    for (final bool isTop in <bool>[true, false])
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          // Room for the picture, also above a long name.
                          if (!isTop)
                            SizedBox(
                                height: star.event == null
                                    ? (isTight(context) ? 130 * unit : 0)
                                    : math.max(
                                        2,
                                        170 * unit -
                                            _heightAbove(context, lines))),
                          if (isTop)
                            _top(context, lines)
                          else
                            ..._linesOf(context, lines, isTop: false),
                        ],
                      ),
                  ],
                ),
              ),
              if (star.corner.isNotEmpty)
                Positioned(
                    top: _cornerSpace,
                    right: _cornerSpace,
                    child: Row(children: star.corner)),
            ],
          ),
        ),
      ),
    );
  }

  /// Large words need the room of the page of the calendar.
  bool _hasLeaf(BuildContext context) =>
      star.event != null && hasLeapLeaf(star.event!) && !isTight(context);

  /// What that page takes from the words beside it.
  double _lead(BuildContext context) =>
      _hasLeaf(context) ? LeapLeaf.width + 11 : 0;

  List<Widget> _linesOf(BuildContext context, List<_Line> lines,
          {required bool isTop}) =>
      <Widget>[
        for (final _Line line in lines)
          if (line.isTop == isTop)
            // This one takes what its words need.
            if (line.button != Size.zero)
              _shown(context, line)
            else
              FractionallySizedBox(
                widthFactor: line.part,
                alignment: Alignment.topLeft,
                child: Align(
                  alignment: Alignment.topLeft,
                  heightFactor: 1,
                  child: _shown(context, line),
                ),
              ),
      ];

  /// The number with its unit, or the words of an empty page.
  Widget _top(BuildContext context, List<_Line> lines) {
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _linesOf(context, lines, isTop: true),
    );
    final Widget all = !_hasLeaf(context)
        ? words
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _lead(context) - LeapLeaf.width,
            children: <Widget>[
              star.behindTap(const LeapLeaf()),
              Expanded(child: words),
            ],
          );
    return star.onCount == null ? all : CountButton.around(star, all);
  }

  /// Of the words at the top, if they need one line each.
  double _heightAbove(BuildContext context, List<_Line> lines) {
    double height = 0;
    for (final _Line line in lines) {
      if (line.isTop) {
        height += line
            .measure(double.infinity, Directionality.of(context))
            .height;
      }
    }
    return _hasLeaf(context) ? math.max(LeapLeaf.height, height) : height;
  }

  Widget _shown(BuildContext context, _Line line) {
    if (line.button != Size.zero) {
      return UnitLine(
        UnitButton(star.event!,
            ink: Colors.white,
            ground: UnitButton.groundOn(
                leapColour(context, star.event!) ?? star.art.cardColour,
                Colors.white),
            onTap: star.onCount!,
            isPart: star.onOpen == null),
        line.text,
        style: line.style,
        scaler: line.scaler,
        part: line.part,
        around: star.behindTap,
      );
    }
    final Widget text = star.behindTap(line.isName
        ? QuietName(
            line.text,
            isPinned: star.event?.isPinned ?? false,
            size: _Line.nameSize,
            weight: FontWeight.w700,
            color: Colors.white,
          )
        : Text(line.text,
            softWrap: !line.isNumber,
            textScaler: line.scaler,
            style: line.style));
    if (!line.isNumber) return text;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topLeft,
      child: Row(
        children: <Widget>[
          text,
          if (star.art.hasMedal)
            star.behindTap(Padding(
              padding: EdgeInsets.only(left: line.medal * 0.2),
              child: FluentPicture(SceneArt.medal, line.medal),
            )),
        ],
      ),
    );
  }

  List<_Line> _lines(BuildContext context, double unit) {
    TextStyle white(double size, FontWeight weight, double height) =>
        quietText(context, size,
            weight: weight, height: height, color: Colors.white);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final bool tight = isTight(context);
    // Without a number, the words stand beside the picture, or above it.
    final double beside = star.event != null || tight ? 1 : _part;
    final List<_Line> words = <_Line>[
      _Line(
        star.title,
        white(_Line.nameSize, FontWeight.w700, 1.25),
        quietScaler(context, _Line.nameSize, 34),
        isTop: star.event == null,
        isName: true,
        part: beside,
        isPinned: star.event?.isPinned ?? false,
      ),
      if (star.text case final String text)
        _Line(text, white(14.5, FontWeight.w400, 1.35), scaler,
            isTop: star.event == null, part: beside),
    ];
    final EventModel? event = star.event;
    if (event == null) return words;
    final EventCount count = EventCount.of(event);
    final CardCount shown = star.count;
    final int digits = math.min(shown.number.length, 5) - 1;
    final double size = _hasLeaf(context)
        ? 36
        : const <double>[110, 110, 89, 74, 62][digits] *
            unit;
    return <_Line>[
      _Line(shown.number, white(size, FontWeight.w700, 1.08),
          TextScaler.noScaling,
          isTop: true,
          isNumber: true,
          part: _part,
          medal: star.art.hasMedal ? 40 * unit : 0),
      if (shown.below case final String below)
        _Line(
            star.onCount != null || shown.isReached ? below : count.phrase,
            white(16.5, FontWeight.w600, 1.2),
            scaler.clamp(maxScaleFactor: 1.6),
            isTop: true,
            // The rest of an exact count needs more room.
            part: _hasLeaf(context)
                ? 1
                : (count.rest.isEmpty || shown.isReached) && !tight
                    ? _part
                    : 0.7,
            button: star.onCount != null && shown.hasUnit
                ? Size(UnitButton.widthOf(context, event),
                    UnitButton.heightOf(context))
                : Size.zero),
      ...words,
    ];
  }

  /// Where the [lines] are on a card of this [size].
  List<Rect> _places(BuildContext context, List<_Line> lines,
      EdgeInsets padding, Size size) {
    final double width = size.width - padding.horizontal;
    final Map<_Line, Size> sizes = <_Line, Size>{
      for (final _Line line in lines)
        line: line.measure(
            line.isTop ? width - _lead(context) : width, Directionality.of(context)),
    };
    double top = padding.top;
    double bottom = size.height - padding.bottom;
    for (final _Line line in lines) {
      if (!line.isTop) bottom -= sizes[line]!.height;
    }
    return <Rect>[
      if (_hasLeaf(context))
        padding.topLeft & const Size(LeapLeaf.width, LeapLeaf.height),
      for (final _Line line in lines)
        if (line.isTop)
          Offset(padding.left + _lead(context), (top += sizes[line]!.height) -
                  sizes[line]!.height) &
              sizes[line]!
        else
          Offset(padding.left, (bottom += sizes[line]!.height) -
                  sizes[line]!.height) &
              sizes[line]!,
    ];
  }
}

/// Some words on the large card.
class _Line {
  const _Line(this.text, this.style, this.scaler,
      {required this.isTop,
      this.isNumber = false,
      this.isName = false,
      this.isPinned = false,
      this.part = 1,
      this.medal = 0,
      this.button = Size.zero});

  static const double nameSize = 22;

  final String text;
  final TextStyle style;
  final TextScaler scaler;

  /// Or at the lower edge.
  final bool isTop;
  final bool isNumber;
  final bool isName;
  final bool isPinned;

  /// Of the width.
  final double part;

  /// The size of the medal behind a number, if there is one.
  final double medal;

  /// Of the button before the words, if there is one.
  final Size button;

  /// How large it is on a card with that much [width] for words.
  Size measure(double width, TextDirection direction) {
    final double before = button == Size.zero ? 0 : button.width + UnitLine.gap;
    final TextPainter painter = TextPainter(
      // The pin is about as wide as this.
      text: TextSpan(text: isPinned ? '$text mm' : text, style: style),
      textScaler: scaler,
      textDirection: direction,
    )..layout();
    if (!isNumber) {
      painter.layout(
          maxWidth: math.max(
              0,
              // No word of it is broken, see [UnitLine].
              button == Size.zero
                  ? width * part
                  : math.min(
                      width - before,
                      math.max(width * part - before,
                          painter.minIntrinsicWidth.ceilToDouble() + 1))));
    }
    final Size size = painter.size;
    painter.dispose();
    if (!isNumber) {
      return Size(before + size.width, math.max(button.height, size.height));
    }
    final double all = size.width + medal * 1.2;
    final double scale = math.min(1, width * part / all);
    return Size(all * scale, math.max(size.height, medal) * scale);
  }
}
