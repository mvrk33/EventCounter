import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../special/my_days.dart';
import '../look_views.dart';
import '../main_days.dart';
import '../pages/count_in_sheet.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'scene_art.dart';
import 'scenery.dart';
import 'star_tools.dart';
import 'top_sliver.dart';

/// The colours of the large picture of an event at the top of the main screen.
@immutable
class TopSkin {
  const TopSkin({
    required this.art,
    required this.ground,
    this.ink = Colors.white,
    this.number,
    required this.low,
    this.block,
    this.card,
    this.hasWaves = false,
    this.isPlain = true,
    this.button = Colors.white,
    this.onButton = const Color(0xFF1F1A17),
  });

  final SceneArt art;

  /// Behind the titles and the number.
  final Color ground;

  /// Of the titles, the unit, and the number unless it has a colour of its own.
  final Color ink;
  final Color? number;

  /// The hill below, dark enough for the white name on it.
  final Color low;

  /// Behind the number, for a look whose numbers stand in blocks.
  final Color? block;

  /// Of the small card, where [ground] is that of the page.
  final Color? card;
  final bool hasWaves;

  /// Only the pictures, without anything drawn around them.
  final bool isPlain;

  /// The round buttons.
  final Color button;
  final Color onButton;
}

/// The colour that [colours] have at [place], between two pages of the reel.
Color _between(List<Color> colours, double place) {
  final double at = place.clamp(0.0, colours.length - 1.0);
  final int page = at.floor();
  return Color.lerp(colours[page],
      colours[math.min(page + 1, colours.length - 1)], at - page)!;
}

/// The colour of the event behind everything. It changes with [shownPlace].
class GroundPainter extends CustomPainter {
  GroundPainter(this.skins, {this.size, this.shift = 0, this.cornerAt})
      : super(repaint: shownPlace);

  final List<TopSkin> skins;

  /// Of the whole ground, if this is only a part of it, which begins [shift]
  /// below its top.
  final Size? size;
  final double shift;

  /// Where the round corner of a sheet beside it is filled.
  final double? cornerAt;

  @override
  void paint(Canvas canvas, Size part) {
    final Paint fill = Paint()
      ..color = _between(
          <Color>[for (final TopSkin s in skins) s.ground], shownPlace.value);
    canvas.drawRect(Offset.zero & part, fill);
    if (cornerAt case final double x) {
      const double r = TopSliver.sheetRadius;
      canvas.drawPath(
          Path()
            ..moveTo(x - 1, 0)
            ..lineTo(x + r, 0)
            ..arcToPoint(Offset(x, r),
                radius: const Radius.circular(r), clockwise: false)
            ..lineTo(x - 1, r)
            ..close(),
          fill);
    }
    if (!skins.first.hasWaves) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & part)
      ..translate(0, -shift);
    WavePainter.drawWaves(canvas, size ?? part);
    canvas.restore();
  }

  @override
  bool shouldRepaint(GroundPainter old) =>
      old.skins != skins ||
      old.size != size ||
      old.shift != shift ||
      old.cornerAt != cornerAt;
}

/// One hill for all pages, so that it stays while they are swiped.
class _HillPainter extends CustomPainter {
  _HillPainter(this.skins, this.top) : super(repaint: shownPlace);

  final List<TopSkin> skins;

  /// The words begin a little below.
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    canvas.drawPath(
        Path()
          ..moveTo(0, top)
          ..quadraticBezierTo(w / 3, top - 34, w * 2 / 3, top - 4)
          ..quadraticBezierTo(w * 0.88, top + 12, w, top - 12)
          ..lineTo(w, size.height)
          ..lineTo(0, size.height)
          ..close(),
        Paint()
          ..color = _between(<Color>[for (final TopSkin s in skins) s.low],
              shownPlace.value));
  }

  @override
  bool shouldRepaint(_HillPainter old) => old.skins != skins || old.top != top;
}

/// The coming events to swipe through, each with its number, its name and its
/// pictures on the ground they share. Without any, it says so.
class MainPicture extends StatefulWidget {
  const MainPicture({
    super.key,
    required this.events,
    required this.skins,
    this.title,
    this.text,
    this.margin = 0,
    this.isFilling = false,
    required this.onOpen,
    required this.sinceOf,
  });

  final List<EventModel> events;

  /// One for each of [events], or a single one if there are none.
  final List<TopSkin> skins;

  /// What is said if there is no event.
  final String? title;
  final String? text;

  /// Left and right of what stands on it.
  final double margin;

  /// Whether it is as high as its place, without a sheet on its end.
  final bool isFilling;
  final ValueChanged<EventModel> onOpen;

  /// The first day of the event that a milestone belongs to.
  final DateTime? Function(EventModel event) sinceOf;

  @override
  State<MainPicture> createState() => _MainPictureState();
}

class _MainPictureState extends State<MainPicture> {
  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_onFonts);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onFonts);
    super.dispose();
  }

  /// The words are measured again with the letters of the look.
  void _onFonts() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) =>
            // Counted in another unit, the words need another space.
            OnCountIn(
          builder: (BuildContext context) => Consumer(
            builder: (BuildContext context, WidgetRef ref, _) =>
                _build(context, box, ref.watch(specialDaysProvider)),
          ),
        ),
      );

  Widget _build(BuildContext context, BoxConstraints box, SpecialDays special) {
    final double unit = widget.isFilling
        ? math.min(box.maxWidth / 372, box.maxHeight / 400).clamp(0.6, 1.5)
        : math.min(1.15, starScale(context) * 0.93);
    List<_Page> pagesOf({required bool isLow}) => <_Page>[
      if (widget.events.isEmpty)
        _Page(context,
            skin: widget.skins.first,
            title: widget.title!,
            text: widget.text,
            unit: unit,
            width: box.maxWidth,
            margin: widget.margin,
            isLow: isLow,
            buttons: 0)
      else
        for (final (int i, EventModel event) in widget.events.indexed)
          _Page(context,
              skin: widget.skins[i],
              event: event,
              since: widget.sinceOf(event),
              unit: unit,
              width: box.maxWidth,
              margin: widget.margin,
              isLow: isLow,
              buttons: special.of(event) == null ? 1 : 2),
    ];
    List<_Page> pages = pagesOf(isLow: false);
    double most(double Function(_Page page) of) => pages.map(of).reduce(math.max);
    // On a phone that lies on its side the words are beside each other.
    if (widget.isFilling &&
        most((_Page p) => p.topHeight) +
                most((_Page p) => p.wordsHeight) +
                _Page.end +
                4 >
            box.maxHeight) {
      pages = pagesOf(isLow: true);
    }
    final double words = most((_Page p) => p.wordsHeight);
    final double above = most((_Page p) => p.topHeight);
    final double end = widget.isFilling ? 0 : TopSliver.sheetOverlap;
    final double seen = widget.isFilling
        ? box.maxHeight
        : math.max((widget.events.isEmpty ? 256 : 248) * unit,
            above + 26 + words + _Page.end);
    final Size size = Size(box.maxWidth, seen + end);
    final double hill = seen - _Page.end - words - 12;
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _HillPainter(widget.skins, hill)),
            ),
          ),
          if (widget.events.isEmpty)
            _PageView(pages.single, size: size, seen: seen, onOpen: null)
          else
            StarReel(
              events: widget.events,
              height: size.height,
              dotsBelow: end + 6,
              dotsColor: Colors.white,
              star: (int i) => _PageView(
                pages[i],
                size: size,
                seen: seen,
                onOpen: () => widget.onOpen(widget.events[i]),
              ),
            ),
        ],
      ),
    );
  }
}

/// The words of one page, and how much room they need.
class _Page {
  _Page(
    this.context, {
    required this.skin,
    this.event,
    String? title,
    String? text,
    DateTime? since,
    required this.unit,
    required this.width,
    required this.margin,
    required this.isLow,
    required this.buttons,
  }) : isTight = _isTight(context) {
    final EventModel? event = this.event;
    if (event == null) {
      name = title!;
      line = text;
    } else {
      final CardCount count = cardCountOf(event);
      number = count.number;
      below = count.below;
      hasUnit = count.hasUnit;
      // The number says already what is reached.
      name = count.isReached ? savedTitle(event) : event.title;
      line = !hasUnit && since != null
          ? sinceLine(event, since)
          : quietDate(event, 'EEEE d MMMM');
    }
    final TextDirection direction = Directionality.of(context);
    double measure(String text, TextStyle style, TextScaler scaler,
        double width, int? lines) {
      final TextPainter painter = TextPainter(
        // As wide as the pin.
        text: TextSpan(
            text: event?.isPinned ?? false ? '$text mm' : text, style: style),
        textScaler: scaler,
        textDirection: direction,
        maxLines: lines,
        ellipsis: lines == null ? null : '\u2026',
      )..layout(maxWidth: math.max(1, width));
      final double height = painter.height;
      painter.dispose();
      return height;
    }

    nameSize = event == null ? 27 : 23;
    nameHeight = measure(
        name,
        quietText(context, nameSize, weight: FontWeight.w700, height: 1.25),
        quietScaler(context, nameSize, 34),
        event == null ? topWidth : wordsWidth,
        maxLines);
    lineHeight = line == null
        ? 0
        : measure(line!, quietText(context, 14.5, height: 1.35),
            MediaQuery.textScalerOf(context), wordsWidth, null);
  }

  /// As [isTight], but for the part of a page that this may be.
  static bool _isTight(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 250 * textScaleOf(context);

  final BuildContext context;
  final TopSkin skin;
  final EventModel? event;
  final double unit;
  final double width;
  final double margin;

  /// Whether there is so little height that the unit is beside the number, and the
  /// name on one line.
  final bool isLow;

  /// How many there are on it: Share, and the star of a special day.
  final int buttons;
  final bool isTight;

  /// See [CardCount].
  String number = '';
  String? below;
  bool hasUnit = false;
  late final String name;
  late final String? line;
  late final double nameSize;
  late final double nameHeight;
  late final double lineHeight;

  /// Left of the words, and right of the buttons.
  static const double side = 24;
  static const double buttonSide = 14;

  /// Between the words and the sheet, where the dots are.
  static const double end = 32;

  int? get maxLines => event == null ? null : isLow ? 1 : 2;

  /// Beside large words there is no room for the buttons.
  double get wordsWidth =>
      width -
      2 * margin -
      2 * side -
      (isTight ? 0 : buttons * 48 - (side - buttonSide) + 6);

  /// Of the number and what is above the pictures.
  double get topWidth =>
      (width - 2 * margin) * (isTight ? 0.9 : isLow ? 0.74 : 0.58) - side;

  double get wordsHeight =>
      event == null ? lineHeight : nameHeight + 2 + lineHeight;

  static const double _top = 6;

  /// Between the number and the unit if [isLow].
  static const double beside = 12;

  double get numberSize =>
      unit *
      (number.length > 6
          ? 44
          : const <double>[84, 84, 84, 80, 62, 54][number.length - 1]);
  double get numberHeight =>
      skin.block == null ? numberSize : math.max(84 * unit, numberSize);
  double get belowHeight => event == null || below == null
      ? 0
      : hasUnit
          ? UnitButton.heightOf(context)
          : MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.6)
                  .scale(17) *
              1.3;

  /// Of the words behind the unit.
  TextStyle get unitStyle => quietText(context, 16.5,
      weight: FontWeight.w600, height: 1.15, color: skin.ink);
  TextScaler get unitScaler =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);

  /// Of the unit with the words behind it, which may need more than [topWidth].
  late final double unitWidth = !hasUnit || isLow
      ? topWidth
      : math.max(
          topWidth,
          math.min(
              width - 2 * margin - 2 * side,
              UnitLine.leastWidth(
                  context, event!, below!, unitStyle, unitScaler)));

  double get topHeight => event == null
      ? 14 + nameHeight + (isTight ? 110 * unit : 0)
      : isLow
          ? _top + math.max(numberHeight, belowHeight)
          : _top +
              math.max(numberHeight, isTight ? 48 : 0) +
              belowHeight +
              (isTight ? 40 : 0);
}

/// One event on the ground: its number and unit above, its pictures at the
/// right, and its name and date below.
class _PageView extends StatelessWidget {
  const _PageView(this.page,
      {required this.size, required this.seen, required this.onOpen});

  final _Page page;
  final Size size;

  /// Of its height, the part above the sheet.
  final double seen;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final TopSkin skin = page.skin;
    final EventModel? event = page.event;
    final double left = page.margin + _Page.side;
    final double words = seen - _Page.end - page.wordsHeight;
    final double buttonsWidth = page.buttons * 48.0;
    final Rect corner = Rect.fromLTWH(
        size.width - page.margin - _Page.buttonSide - buttonsWidth,
        page.isTight ? _Page._top : seen - _Page.end - 44,
        buttonsWidth,
        48);
    Widget text(String text, double size, TextScaler scaler,
            {FontWeight weight = FontWeight.w400,
            double height = 1.35,
            Color? color}) =>
        Text(text,
            textScaler: scaler,
            style: quietText(context, size,
                weight: weight, height: height, color: color ?? Colors.white));
    final Widget name = QuietName(
      page.name,
      isPinned: event?.isPinned ?? false,
      size: page.nameSize,
      weight: FontWeight.w700,
      color: event == null ? skin.ink : Colors.white,
      maxLines: page.maxLines,
    );
    Widget behind(Widget child) => event == null
        ? child
        : IgnorePointer(child: ExcludeSemantics(child: child));
    Widget unit(EventModel event) => page.hasUnit
        ? UnitLine(
            UnitButton(event,
                ink: skin.ink,
                ground: UnitButton.groundOn(skin.ground, skin.ink),
                onTap: () => showCountInSheet(context, eventId: event.id)),
            page.below!,
            style: page.unitStyle,
            scaler: page.unitScaler,
            around: behind,
          )
        : behind(text(page.below!, 17,
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
            weight: FontWeight.w600, height: 1.25, color: skin.ink));
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: <Widget>[
          Positioned(
            left: 0,
            top: 0,
            child: SceneryBackdrop(Scenery(
              skin.art,
              Size(size.width, seen),
              isOnGround: true,
              isPlain: skin.isPlain,
              color: skin.ground,
              margin: page.margin,
              words: _places(context, words),
              buttons: <Rect>[if (page.buttons > 0) corner],
              unit: math.min(
                  size.height == seen ? 2.2 : 1.5,
                  (size.width - 2 * page.margin) / 372 *
                      (event == null || size.height == seen ? 1.15 : 1)),
            )),
          ),
          if ((event, onOpen)
              case (final EventModel event, final VoidCallback onOpen))
            Positioned.fill(
              child: EventTap(
                event: event,
                withExact: true,
                onTap: onOpen,
                child: const SizedBox.expand(),
              ),
            ),
          if (event == null)
            Positioned(
              left: left,
              top: 14,
              width: page.topWidth,
              child: Semantics(header: true, child: name),
            )
          else
            Positioned(
              left: left,
              top: _Page._top,
              width: page.unitWidth,
              child: page.isLow
                  ? Row(
                      spacing: _Page.beside,
                      children: <Widget>[
                        ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth: page.topWidth *
                                  (page.below == null ? 1 : 0.45)),
                          child: behind(_number(context)),
                        ),
                        if (page.below != null) Flexible(child: unit(event)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ConstrainedBox(
                          constraints:
                              BoxConstraints(maxWidth: page.topWidth),
                          child: behind(_number(context)),
                        ),
                        if (page.below != null) unit(event),
                      ],
                    ),
            ),
          Positioned(
            left: left,
            top: words,
            width: page.wordsWidth,
            child: behind(Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: <Widget>[
                if (event != null) name,
                if (page.line case final String line)
                  text(line, 14.5, MediaQuery.textScalerOf(context)),
              ],
            )),
          ),
          if (event != null)
            Positioned(
              // The star comes a moment after the first picture.
              right: page.margin + _Page.buttonSide,
              top: corner.top,
              child: Row(
                children: cornerOf(context, event,
                    hasGround: skin.ink != Colors.white,
                    color: skin.button,
                    ink: skin.onButton),
              ),
            ),
        ],
      ),
    );
  }

  Widget _number(BuildContext context) {
    final TopSkin skin = page.skin;
    final double size = page.numberSize;
    final Widget number = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        page.number,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        style: quietText(context, size,
            weight: FontWeight.w700,
            height: 1,
            letterSpacing: page.number.length > 6 ? -0.5 : -0.03 * size,
            color: skin.block == null
                ? skin.number ?? skin.ink
                : Colors.white),
      ),
    );
    if (skin.block case final Color block) {
      return Container(
        height: page.numberHeight,
        constraints: BoxConstraints(minWidth: page.numberHeight),
        padding: EdgeInsets.symmetric(horizontal: 14 * page.unit),
        decoration: BoxDecoration(
            color: block, borderRadius: BorderRadius.circular(22)),
        child: Center(widthFactor: 1, child: number),
      );
    }
    return SizedBox(height: page.numberHeight, child: number);
  }

  /// What the pictures leave free.
  List<Rect> _places(BuildContext context, double words) {
    final double left = page.margin + _Page.side;
    double widthOf(String text, TextStyle style, TextScaler scaler,
        double most) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textScaler: scaler,
        textDirection: Directionality.of(context),
      )..layout(maxWidth: math.max(1, most));
      final double width = painter.width;
      painter.dispose();
      return width;
    }

    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final double nameWidth = widthOf(
        page.name,
        quietText(context, page.nameSize, weight: FontWeight.w700),
        quietScaler(context, page.nameSize, 34),
        page.event == null ? page.topWidth : page.wordsWidth);
    final double lineWidth = page.line == null
        ? 0
        : widthOf(page.line!, quietText(context, 14.5), scaler,
            page.wordsWidth);
    if (page.event == null) {
      return <Rect>[
        Rect.fromLTWH(left, 14, nameWidth, page.nameHeight),
        Rect.fromLTWH(left, words, lineWidth, page.lineHeight),
      ];
    }
    final double pill = page.hasUnit
        ? UnitButton.widthOf(context, page.event!) + UnitLine.gap
        : 0;
    final double numberWidth = math.min(
        page.topWidth,
        widthOf(
                page.number,
                quietText(context, page.numberSize, weight: FontWeight.w700),
                TextScaler.noScaling,
                double.infinity) +
            (page.skin.block == null ? 0 : 28));
    return <Rect>[
      Rect.fromLTWH(left, _Page._top, numberWidth, page.numberHeight),
      if (page.below case final String below)
        Rect.fromLTWH(
            page.isLow ? left + numberWidth + _Page.beside : left,
            page.isLow ? _Page._top : _Page._top + page.numberHeight,
            math.min(
                page.unitWidth,
                pill +
                    widthOf(
                        below,
                        quietText(context, 17, weight: FontWeight.w600),
                        scaler.clamp(maxScaleFactor: 1.6),
                        page.unitWidth - pill)),
            page.belowHeight),
      Rect.fromLTWH(left, words, nameWidth, page.nameHeight),
      Rect.fromLTWH(
          left, words + page.nameHeight + 2, lineWidth, page.lineHeight),
    ];
  }
}

/// What is left of the picture when the page is scrolled: the event that was
/// seen last.
class SmallStar extends StatelessWidget {
  const SmallStar({super.key, required this.skinOf, required this.onOpen});

  final TopSkin Function(EventModel event) skinOf;
  final ValueChanged<EventModel> onOpen;

  /// "1000 days, today!", "Today" or "5 days to go".
  static String wordsOf(EventModel event) {
    if (reachedToday(event) case (:final String number, :final String unit)) {
      return '$number${unit.isEmpty ? ',' : ''} ${reachedWords(event, unit)}';
    }
    final EventCount count = EventCount.of(event);
    return count.isToday ? 'Today' : count.sentence;
  }

  @override
  Widget build(BuildContext context) => OnCountIn(
        builder: (BuildContext context) => OnShownStar(
          builder: (BuildContext context, EventModel? event) {
            if (event == null) return const SizedBox.shrink();
            final TopSkin skin = skinOf(event);
            Text line(String text, double size, FontWeight weight) =>
                Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.15),
                    style: quietText(context, size,
                        weight: weight, height: 1.3, color: skin.ink));
            return Stack(
              children: <Widget>[
                if (skin.card case final Color card)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: card, borderRadius: BorderRadius.circular(20)),
                    ),
                  ),
                Positioned.fill(
                  child: EventTap(
                    event: event,
                    onTap: () => onOpen(event),
                    radius: 20,
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fill(
                  right: 60,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Row(
                        children: <Widget>[
                          const SizedBox(width: 12),
                          QuietEmoji(shownEmoji(event), size: 34),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                line(wordsOf(event), 16.5, FontWeight.w700),
                                line(savedTitle(event), 13, FontWeight.w400),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 6,
                  top: 0,
                  bottom: 0,
                  child: Center(
                      child: shareOf(event,
                          color: skin.button, ink: skin.onButton)),
                ),
              ],
            );
          },
        ),
      );
}
