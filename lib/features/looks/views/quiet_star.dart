import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';
import 'scene_art.dart';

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
    this.hasDots = false,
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

  /// Whether there are others to swipe to. Their dots are below the words.
  final bool hasDots;

  /// Of the title: all are as high as the highest, so one long name would leave
  /// an empty space below the others. Its own page shows it whole.
  int? get maxLines => hasDots ? 2 : null;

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

/// The picture of a [QuietStar] with the number in its sky.
class StarPicture extends StatelessWidget {
  const StarPicture(this.star,
      {super.key,
      this.numberColor,
      this.radius = 0,
      this.side = 20,
      this.moreGround = 0});

  final QuietStar star;

  /// If not the colour the scene has for it.
  final Color? numberColor;
  final double radius;

  /// Left of the number.
  final double side;

  /// Added to the strip of ground, in units of the picture: what hangs from it
  /// is seen whole where the words stand on the same colour.
  final double moreGround;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          height: star.top + star.pictureHeight + moreGround * star.scale,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              RepaintBoundary(
                child: CustomPaint(
                  painter: ScenePainter(star.art,
                      scale: star.scale,
                      ground: (QuietStar._ground + moreGround) * star.scale),
                ),
              ),
              if (star.event case final EventModel event)
                Positioned(
                  left: side + star.margin,
                  right: 0,
                  top: star.top + 12 * star.scale,
                  child: _SkyCount(
                    EventCount.of(event),
                    size: 128 * star.scale,
                    color: numberColor ?? star.art.colors.ink,
                    sky: star.art.colors.sky,
                  ),
                ),
            ],
          ),
        ),
      );
}

/// The large number. Up to two digits have the unit beside them, longer ones
/// have it below, so that they stay clear of the picture on the right.
class _SkyCount extends StatelessWidget {
  const _SkyCount(this.count,
      {required this.size, required this.color, required this.sky});

  final EventCount count;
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
    final int length = count.numberText.length;
    // An imported date can be so far away that there are six digits.
    final double fontSize =
        size * const <double>[1, 1, 0.84, 0.68, 0.56][math.min(length, 5) - 1];
    final Widget number = Text(
      count.numberText,
      textScaler: TextScaler.noScaling,
      style: quietText(context, fontSize,
              weight: FontWeight.w900,
              height: 1,
              color: color,
              letterSpacing: -0.03 * fontSize)
          .copyWith(shadows: _rim(3)),
    );
    final bool isBeside = length < 3;
    final Widget unit = Text(
      isBeside
          ? '${count.unit}\n${count.isPast ? 'since' : 'to go'}'
          : count.phrase,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5),
      style: quietText(context, 19,
              weight: FontWeight.w700, height: 1.15, color: color)
          .copyWith(shadows: _rim(2.5)),
    );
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
                  Padding(
                    padding: EdgeInsets.only(bottom: fontSize * 0.14),
                    child: unit,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[number, if (!count.isToday) unit],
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
    this.maxLines,
    this.padding = const EdgeInsets.fromLTRB(24, 12, 24, 6),
  });

  final QuietStar star;

  /// Of the name, and of the date, if not those of the look.
  final Color? color;
  final Color? dim;
  final bool isCentred;

  /// Of the name.
  final int? maxLines;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding +
            EdgeInsets.fromLTRB(
                star.margin, 0, star.margin, star.hasDots ? dotsHeight : 0),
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
              maxLines: maxLines,
            ),
            if (star.text case final String text)
              Text(text,
                  textAlign: isCentred ? TextAlign.center : null,
                  style: quietText(context, 15,
                      height: 1.4, color: dim ?? LookStyle.of(context).dim)),
          ],
        ),
      );

  /// Kept free for the dots.
  static const double dotsHeight = 22;
}

/// The event whose picture is seen. What has its colours follows it, and
/// swiping changes nothing else.
final ValueNotifier<EventModel?> shownStar = ValueNotifier<EventModel?>(null);

/// The coming events to swipe through. All are as high as the highest.
class StarReel extends StatefulWidget {
  const StarReel({
    super.key,
    required this.events,
    required this.star,
    required this.onOpen,
    required this.dots,
    this.dotsColor,
  });

  final List<EventModel> events;
  final Widget Function(EventModel event) star;
  final ValueChanged<EventModel> onOpen;

  /// Where the dots are, and the space beside them.
  final (Alignment, double) dots;

  /// If not that of the look.
  final Color? dotsColor;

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
        if (mounted) shownStar.value = widget.events[_page];
      });

  void _keepPage() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scroll!.jumpTo(_page * _width);
      });

  bool _onScroll(ScrollUpdateNotification notification) {
    final int page = (notification.metrics.pixels / _width)
        .round()
        .clamp(0, widget.events.length - 1);
    // Not while the page gets another width.
    if (page != _page && notification.metrics.viewportDimension == _width) {
      setState(() => _page = page);
      shownStar.value = widget.events[page];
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
    final (Alignment place, double side) = widget.dots;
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
                child: EvenHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final (int i, EventModel event)
                          in widget.events.indexed)
                        SizedBox(
                          key: ValueKey<String>(event.id),
                          width: _width,
                          child: ExcludeFocus(
                            excluding: i != _page,
                            child: ExcludeSemantics(
                              excluding: i != _page,
                              child: EventTap(
                                event: event,
                                withExact: true,
                                isOver: true,
                                onTap: () => widget.onOpen(event),
                                child: widget.star(event),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        if (count > 1)
          Positioned.fill(
            child: Align(
              alignment: place,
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
                  child: SizedBox(
                    height: 48,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      child: _dots(context, count),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _dots(BuildContext context, int count) {
    final Color color = widget.dotsColor ?? LookStyle.of(context).dim;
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
