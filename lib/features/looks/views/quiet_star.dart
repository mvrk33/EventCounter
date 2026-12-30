import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../look_views.dart';
import '../main_days.dart';
import 'quiet_parts.dart';
import 'scene_art.dart';
import 'scene_picture.dart';
import 'star_tools.dart';

/// What the largest part of a page shows: the picture of an event with its
/// number, its name and its date.
@immutable
class QuietStar {
  const QuietStar({
    required this.art,
    this.event,
    required this.title,
    this.text,
    required this.scale,
    this.top = 0,
    this.margin = 0,
    this.onOpen,
    this.onCount,
    this.corner = const <Widget>[],
  });

  final SceneArt art;

  /// Null if nothing is ahead.
  final EventModel? event;
  final String title;

  /// Below the title.
  final String? text;

  /// The size of a unit of the picture.
  final double scale;

  /// What stands above the number in a picture that goes up to the top.
  final double top;

  /// Left and right of the words where the picture is as wide as the screen.
  final double margin;

  /// What a tap on it does, if anything.
  final VoidCallback? onOpen;

  /// Asks for another unit of the number, if that can be changed here.
  final VoidCallback? onCount;

  /// Buttons in the upper right corner of the picture: the star of a special
  /// day, and Share.
  final List<Widget> corner;

  /// [words] over what can be tapped as a whole: they let taps through, and
  /// screen readers hear one sentence instead.
  Widget behindTap(Widget words) => onOpen == null
      ? words
      : IgnorePointer(child: ExcludeSemantics(child: words));

  /// What it says of [event].
  CardCount get count => cardCountOf(event!);

  /// Sky and a strip of ground, without [top].
  double get pictureHeight => (_sky + _ground) * scale;
  static const double _sky = 222;
  static const double _ground = 11;
}

/// How large the pictures are: as wide as a phone, but never higher than about
/// half of a screen that lies on its side.
double starScale(BuildContext context, {double sides = 0}) {
  final Size size = MediaQuery.sizeOf(context);
  final double width =
      size.width - MediaQuery.paddingOf(context).horizontal - sides;
  return math.min(width / 360, size.height / 530).clamp(0.6, 1.25);
}

/// The picture of a [QuietStar]. Its number stands in the sky, see [StarFrame].
class StarPicture extends StatelessWidget {
  const StarPicture(this.star,
      {super.key, this.radius = 0, this.moreGround = 0});

  final QuietStar star;
  final double radius;

  /// Added to the strip of ground, in units of the picture: what hangs from it
  /// is seen whole where the words stand on the same colour.
  final double moreGround;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          height: star.top + star.pictureHeight + moreGround * star.scale,
          width: double.infinity,
          child: RepaintBoundary(
            child: ScenePicture(star.art,
                scale: star.scale,
                hasCorner: star.corner.isEmpty,
                ground: (QuietStar._ground + moreGround) * star.scale),
          ),
        ),
      );
}

/// Puts the number of a [QuietStar] over [child], its picture with the words
/// below, and what can be tapped: the whole of it, the unit and the buttons in
/// the corner.
class StarFrame extends StatelessWidget {
  const StarFrame(
    this.star, {
    super.key,
    this.numberColor,
    this.side = 20,
    this.inset = 0,
    this.count,
    required this.child,
  });

  final QuietStar star;

  /// If not the colour the scene has for it.
  final Color? numberColor;

  /// Left of the number.
  final double side;

  /// Between [child] and the picture in it, left and right.
  final double inset;

  /// Instead of the number in the sky. A [Positioned].
  final Widget? count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final EventModel? event = star.event;
    if (event == null) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        if (star.onOpen case final VoidCallback onOpen)
          EventTap(
            event: event,
            withExact: true,
            isOver: true,
            onTap: onOpen,
            child: child,
          )
        else
          child,
        count ??
            Positioned(
              left: side + star.margin,
              right: star.margin,
              top: star.top + 12 * star.scale,
              child: _SkyCount(
                star,
                size: 128 * star.scale,
                color: numberColor ?? star.art.colors.ink,
                sky: star.art.colors.sky,
              ),
            ),
        if (star.corner.isNotEmpty)
          Positioned(
            top: star.top + 7,
            right: inset + star.margin + 7,
            child: Row(children: star.corner),
          ),
      ],
    );
  }
}

/// The large number with the unit below on a pill where it can be changed.
/// Elsewhere, up to two digits have it beside them.
class _SkyCount extends StatelessWidget {
  const _SkyCount(this.star,
      {required this.size, required this.color, required this.sky});

  final QuietStar star;
  final double size;
  final Color color;
  final Color sky;

  /// A rim of sky, so that the text can be read in front of a tree or a tower.
  List<Shadow> _rim(double width) => <Shadow>[
        for (int i = 0; i < 12; i++)
          Shadow(
              color: sky, offset: Offset.fromDirection(i * math.pi / 6, width)),
      ];

  @override
  Widget build(BuildContext context) {
    final EventCount count = EventCount.of(star.event!);
    final CardCount shown = star.count;
    final int length = shown.number.length;
    // An imported date can be so far away that there are six digits.
    final double fontSize = size *
        (star.onCount != null ? 0.8 : 1) *
        const <double>[1, 1, 0.84, 0.68, 0.56][math.min(length, 5) - 1];
    final Widget number = Text(
      shown.number,
      textScaler: TextScaler.noScaling,
      style: quietText(context, fontSize,
              weight: FontWeight.w900,
              height: 1,
              color: color,
              letterSpacing: -0.03 * fontSize)
          .copyWith(shadows: _rim(3)),
    );
    final TextScaler scaler =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    TextStyle style(double size) => quietText(context, size,
            weight: FontWeight.w700, height: 1.15, color: color)
        .copyWith(shadows: _rim(2.5));
    Text words(String text, double size) =>
        Text(text, textScaler: scaler, style: style(size));
    if (star.onCount case final VoidCallback onCount) {
      return CountButton.around(star, Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FractionallySizedBox(
            alignment: Alignment.topLeft,
            widthFactor: 0.6,
            child: FittedBox(
              alignment: Alignment.topLeft,
              fit: BoxFit.scaleDown,
              child: star.behindTap(number),
            ),
          ),
          if (shown.hasUnit)
            UnitLine(
              UnitButton(star.event!,
                  ink: color,
                  ground: UnitButton.groundOn(sky, color),
                  onTap: onCount,
                  isPart: star.onOpen == null),
              shown.below!,
              style: style(16.5),
              scaler: scaler,
              part: 0.6,
              around: star.behindTap,
            )
          else if (shown.below case final String below)
            star.behindTap(words(below, 19)),
        ],
      ));
    }
    final bool isBeside =
        length < 3 && count.rest.isEmpty && !shown.isReached;
    return FractionallySizedBox(
      alignment: Alignment.topLeft,
      widthFactor: 0.7,
      child: FittedBox(
        alignment: Alignment.topLeft,
        fit: BoxFit.scaleDown,
        child: isBeside
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 12,
                children: <Widget>[
                  number,
                  // Its last line stands on the line of the number.
                  if (shown.hasUnit)
                    Padding(
                      padding: EdgeInsets.only(bottom: fontSize * 0.14),
                      child: words('${count.unit}\n${count.afterUnit}', 19),
                    ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  number,
                  if (shown.isReached)
                    words(shown.below!, 19)
                  else if (shown.hasUnit)
                    words(count.phrase, 19),
                ],
              ),
      ),
    );
  }
}

/// Name and date of a [QuietStar].
class StarWords extends StatelessWidget {
  const StarWords(
    this.star, {
    super.key,
    this.color,
    this.dim,
    this.isCentred = false,
    this.padding = const EdgeInsets.fromLTRB(24, 12, 24, 6),
  });

  final QuietStar star;

  /// Of the name, and of the date, if not those of the look.
  final Color? color;
  final Color? dim;
  final bool isCentred;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding + EdgeInsets.symmetric(horizontal: star.margin),
        child: Column(
          crossAxisAlignment:
              isCentred ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: <Widget>[
            QuietName(
              star.title,
              isPinned: star.event?.isPinned ?? false,
              size: 26,
              weight: FontWeight.w700,
              color: color,
              align: isCentred ? TextAlign.center : null,
            ),
            if (star.text case final String text)
              Text(text,
                  textAlign: isCentred ? TextAlign.center : null,
                  style: quietText(context, 15,
                      height: 1.4, color: dim ?? LookStyle.of(context).dim)),
          ],
        ),
      );
}

/// The event whose picture is seen. What has its colours follows it, and
/// swiping changes nothing else.
final ValueNotifier<EventModel?> shownStar = ValueNotifier<EventModel?>(null);

/// Where the reel is while it moves: 1.5 between its second and third page. Only
/// for what is painted again for it.
final ValueNotifier<double> shownPlace = ValueNotifier<double>(0);

/// Rebuilds when the picture of another event is seen.
class OnShownStar extends StatelessWidget {
  const OnShownStar({super.key, required this.builder});

  final Widget Function(BuildContext context, EventModel? event) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<EventModel?>(
        valueListenable: shownStar,
        builder: (BuildContext context, EventModel? event, _) =>
            builder(context, event),
      );
}

/// The coming events to swipe through.
class StarReel extends StatefulWidget {
  const StarReel({
    super.key,
    required this.events,
    required this.height,
    required this.star,
    required this.dotsBelow,
    required this.dotsColor,
  });

  final List<EventModel> events;
  final double height;

  /// The page with this number.
  final Widget Function(int index) star;

  /// How much is below the dots.
  final double dotsBelow;
  final Color dotsColor;

  @override
  State<StarReel> createState() => _StarReelState();
}

class _StarReelState extends State<StarReel> {
  /// Coming back to the tab shows the same event again.
  late int _page = math.max(0, _indexOf(shownStar.value));
  double _width = 0;
  ScrollController? _scroll;

  int _indexOf(EventModel? event) =>
      widget.events.indexWhere((EventModel e) => e.id == event?.id);

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(StarReel old) {
    super.didUpdateWidget(old);
    // The same event may have moved to another place, or be gone. A new first
    // one is shown, as it is the nearest.
    final int found = _indexOf(old.events[_page]);
    final int page = widget.events.first.id != old.events.first.id
        ? 0
        : math.min(found < 0 ? _page : found, widget.events.length - 1);
    if (page != _page) {
      _page = page;
      _keepPage();
    }
    _show();
  }

  /// Not during a build, as others listen.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        shownStar.value = widget.events[_page];
        // While it moves, it says so itself.
        if (_scroll?.positions.firstOrNull?.isScrollingNotifier.value != true) {
          shownPlace.value = _page.toDouble();
        }
      });

  void _keepPage() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scroll!.jumpTo(_page * _width);
      });

  bool _onScroll(ScrollUpdateNotification notification) {
    final int page = (notification.metrics.pixels / _width)
        .round()
        .clamp(0, widget.events.length - 1);
    // Not while the page gets another width.
    if (notification.metrics.viewportDimension == _width) {
      shownPlace.value = notification.metrics.pixels / _width;
      if (page != _page) {
        setState(() => _page = page);
        shownStar.value = widget.events[page];
      }
    }
    // The page around it must not take this for its own.
    return true;
  }

  void _next() {
    final double to = (_page + 1) % widget.events.length * _width;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll!.jumpTo(to);
    } else {
      _scroll!.animateTo(to,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int count = widget.events.length;
    return Stack(
      children: <Widget>[
        LayoutBuilder(
          builder: (_, BoxConstraints constraints) {
            if (constraints.maxWidth != _width) {
              _width = constraints.maxWidth;
              if (_scroll == null) {
                _scroll = ScrollController(
                    initialScrollOffset: _page * _width,
                    keepScrollOffset: false);
              } else {
                _keepPage();
              }
            }
            return NotificationListener<ScrollUpdateNotification>(
              onNotification: _onScroll,
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                physics: count > 1
                    ? const PageScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                child: Row(
                  children: <Widget>[
                    for (final (int i, EventModel event)
                        in widget.events.indexed)
                      SizedBox(
                        key: ValueKey<String>(event.id),
                        width: _width,
                        height: widget.height,
                        child: ExcludeFocus(
                          excluding: i != _page,
                          child: ExcludeSemantics(
                            excluding: i != _page,
                            child: widget.star(i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        if (count > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.dotsBelow - 6,
            child: Center(
              child: Semantics(
                container: true,
                button: true,
                label: 'Next event',
                // Read after the event, which it is drawn over.
                sortKey: const OrdinalSortKey(1),
                excludeSemantics: true,
                onTap: _next,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _next,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        minWidth: 48, minHeight: 48, maxHeight: 48),
                    child: _dots(count),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _dots(int count) {
    final Color color = widget.dotsColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 6,
      children: <Widget>[
        for (int i = 0; i < count; i++)
          Container(
            width: i == _page ? 16 : 6,
            height: 6,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: i == _page ? color : color.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}
