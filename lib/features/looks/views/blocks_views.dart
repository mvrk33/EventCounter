import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../look.dart';
import '../look_views.dart';
import '../main_days.dart';
import '../pages/look_parts.dart';
import 'event_row.dart';
import 'main_picture.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'quiet_views.dart';
import 'row_says.dart';
import 'scene_art.dart';
import 'star_tools.dart';

/// Every number stands in a block of its own.
class BlocksViews extends QuietViews {
  const BlocksViews();

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFF1F6F5),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFECEEF0),
    ink: Color(0xFF17191C),
    dim: Color(0xFF5F656C),
    line: Color(0xFFE8E9EB),
    accent: Color(0xFF0F766E),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF0C6660),
    done: Color(0xFF1F7A4D),
    onDone: Color(0xFFFFFFFF),
    doneSoft: Color(0xFFD3EADD),
    cardRadius: 24,
    buttonRadius: 16,
    heading: lookHeading,
    body: lookBody,
    fieldLine: Color(0xFF7E858C),
    sideSpace: QuietViews.side,
    error: Color(0xFFB3261E),
  );

  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF121417),
    card: Color(0xFF1B1E22),
    soft: Color(0xFF2A2D31),
    ink: Color(0xFFFFFFFF),
    dim: Color(0xFFA7ADB5),
    line: Color(0xFF2A2D31),
    accent: Color(0xFF6FD6CC),
    onAccent: Color(0xFF08302C),
    link: Color(0xFF6FD6CC),
    done: Color(0xFF5CC08A),
    onDone: Color(0xFF0E1A14),
    doneSoft: Color(0xFF1D3B2C),
    cardRadius: 24,
    buttonRadius: 16,
    heading: lookHeading,
    body: lookBody,
    fieldLine: Color(0xFF7E868E),
    sideSpace: QuietViews.side,
    error: Color(0xFFFFB4A9),
  );

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  double get rowIndent => 16;

  @override
  QuietMarks marks(BuildContext context, EventModel? event) {
    final LookStyle style = LookStyle.of(context);
    return (
      plus: style.accent,
      onPlus: style.onAccent,
      chosen: style.accent,
    );
  }

  /// The block of an event in a list: pale by day and deep by night, so that
  /// the text of the look can be read on it whatever colour the event has.
  static Color blockColor(BuildContext context, int color) {
    final Color ground = LookStyle.of(context).ground;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Color.alphaBlend(
        readableOn(ground, lookColour(context, color))
            .withValues(alpha: isDark ? 0.42 : 0.18),
        ground);
  }

  /// The sky of the scene, with the number in its block.
  @override
  TopSkin topSkin(BuildContext context, EventModel? event) {
    final SceneArt art = this.art(context, event);
    return TopSkin(
      art: art,
      ground: art.colors.sky,
      ink: art.colors.ink,
      low: bandOf(art),
      block: event == null ? null : shapeColor(context, shownColour(event)),
      button: art.night ? const Color(0xFF2A2D31) : Colors.white,
      onButton: art.night ? Colors.white : const Color(0xFF17191C),
    );
  }

  @override
  Widget mainRow(BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    if (count.isToday && RowSays.onItsDay(context)) {
      // A block that says "Today" below the date of today says nothing.
      return super.mainRow(context, event, onTap);
    }
    return EventTap(
      event: event,
      onTap: onTap,
      child: MainRow(
        event,
        lead: NumberTap(
          event,
          child: _Block(
            event,
            width: 60,
            height: 60,
            radius: 18,
            unit: count.ownUnit,
            size: count.numberText.length > 2 ? 24 : 28,
          ),
        ),
        trail:
            RingPicture(event, color: pageColour(context, event), size: 48),
      ),
    );
  }

  @override
  Widget star(BuildContext context, QuietStar star) {
    final double block = 156 * star.scale;
    return StarFrame(
      star,
      inset: QuietViews.shapeSide,
      // It stands on the ground, in front of the smaller things.
      count: star.event == null
          ? null
          : Positioned(
              left: QuietViews.shapeSide + 16 * star.scale,
              top: star.pictureHeight - 11 * star.scale - block,
              child: _LargeBlock(star, size: block),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: QuietViews.shapeSide),
            child: StarPicture(star, radius: 28),
          ),
          StarWords(star),
        ],
      ),
    );
  }

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    final bool hasRest = !count.isToday && count.rest.isNotEmpty;
    return EventTap(
      event: event,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: 12, vertical: 5),
        child: QuietRow(
          event,
          lead: NumberTap(
            event,
            child: _Block(
              event,
              width: 60,
              height: 60,
              radius: 18,
              // The words beside it begin with "since".
              unit: count.ownUnit,
              size: count.numberText.length > 2 ? 24 : 28,
            ),
          ),
          // What an exact count has besides would be too small in the block.
          details: <String>[
            // "13 years, 8 days" would be another milestone.
            if (hasRest && !isMilestone(event)) count.rest,
            quietDetails(event),
            if (hasRest && isMilestone(event)) 'in ${count.number} ${count.unit}',
          ].join(', '),
          trail: PictureTile(shownEmoji(event), color: shownColour(event), size: 46),
        ),
      ),
    );
  }

  @override
  Widget compactRow(
      BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    final bool tight = isTight(context);
    final Widget name = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        RowName(event.title,
            isPinned: event.isPinned, size: 16, maxLines: tight ? null : 1),
        RowNoteLine(event),
      ],
    );
    final Widget? unit = count.isToday
        ? null
        : Text(quietUnit(count),
            textAlign: tight ? null : TextAlign.end,
            style: quietText(context, 13, color: LookStyle.of(context).dim));
    return EventTap(
      event: event,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          spacing: 12,
          children: <Widget>[
            NumberTap(event,
                child: _Block(event,
                    width: 56, height: 40, radius: 13, size: 21)),
            Expanded(
              child: tight
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[name, if (unit != null) unit],
                    )
                  : name,
            ),
            // Long if it is exact, but the name needs the room too.
            if (!tight && unit != null)
              ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 104),
                  child: unit),
            EventEmoji(event, size: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget eventCard(BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    return EventTap(
      event: event,
      onTap: onTap,
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Block(event,
              height: 112, radius: 22, size: 58, unit: quietUnit(count)),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 6, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      QuietName(event.title,
                          isPinned: event.isPinned, size: 16, maxLines: 3),
                      Text(quietDate(event),
                          style: quietText(context, 14,
                              height: 1.35, color: LookStyle.of(context).dim)),
                      RowNoteLine(event),
                    ],
                  ),
                ),
                EventEmoji(event, size: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) => QuietThumbnail(
        ground: _light.ground,
        top: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: QuietThumbnail.picture(
              QuietThumbnail.art(Brightness.light),
              number: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 44,
                  height: 44,
                  margin: const EdgeInsets.only(left: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: const Color(0xFF0F766E),
                      borderRadius: BorderRadius.circular(12)),
                  child: QuietThumbnail.number(_light, 30, Colors.white),
                ),
              ),
            ),
          ),
        ),
        rows: <Widget>[
          for (final (String number, int color, double width)
              in const <(String, int, double)>[
            ('7', 0xFFD6E7FA, 44),
            ('19', 0xFFE6DBF7, 34),
            ('44', 0xFFCFEDE4, 48),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                spacing: 7,
                children: <Widget>[
                  Container(
                    width: 25,
                    height: 25,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: Color(color),
                        borderRadius: BorderRadius.circular(8)),
                    child:
                        QuietThumbnail.number(_light, 13, _light.ink, number),
                  ),
                  QuietThumbnail.line(width, _light.line),
                ],
              ),
            ),
        ],
      );
}

/// The number in the picture of an event, in the full colour of the event. A tap
/// on it changes the unit where the picture has tools.
class _LargeBlock extends StatelessWidget {
  const _LargeBlock(this.star, {required this.size});

  final QuietStar star;
  final double size;

  @override
  Widget build(BuildContext context) {
    final EventModel event = star.event!;
    final CardCount shown = star.count;
    final EventCount count = EventCount.of(event);
    final double radius = size * 0.24;
    final Widget block = Material(
      color: shapeColor(context, shownColour(event)),
      borderRadius: BorderRadius.circular(radius),
      child: CountButton(
        event,
        onTap: shown.hasUnit ? star.onCount : null,
        isBeside: star.onOpen != null,
        radius: radius,
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.08),
          child: _Count(
            count,
            number: shown.isReached ? shown.number : null,
            size: size *
                (count.rest.isEmpty || shown.isReached ? 0.63 : 0.42),
            unit: shown.isReached ? shown.below : quietUnit(count),
            unitSize: (size * 0.115).clamp(13, 20),
            unitWeight: FontWeight.w700,
            color: Colors.white,
            hasArrow: star.onCount != null && shown.hasUnit,
          ),
        ),
      ),
    );
    return shown.hasUnit ? block : star.behindTap(block);
  }
}

/// The number of an event in a list.
class _Block extends StatelessWidget {
  const _Block(
    this.event, {
    this.width,
    required this.height,
    required this.radius,
    required this.size,
    this.unit,
  });

  final EventModel event;

  /// As wide as its place if null.
  final double? width;
  final double height;
  final double radius;

  /// Of the number.
  final double size;

  /// Below the number.
  final String? unit;

  @override
  Widget build(BuildContext context) {
    // It grows with the text, but leaves room for the name.
    final double scale = textScaleOf(context).clamp(1, 1.4);
    return Container(
      width: width == null ? null : width! * scale,
      height: height * scale,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: BlocksViews.blockColor(context, shownColour(event)),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: _Count(EventCount.of(event),
          size: size,
          unit: unit,
          unitSize: 13,
          color: LookStyle.of(context).ink),
    );
  }
}

/// A number with its unit in the middle of a block, never larger than it.
class _Count extends StatelessWidget {
  const _Count(
    this.count, {
    this.number,
    required this.size,
    required this.unit,
    required this.unitSize,
    this.unitWeight = FontWeight.w500,
    required this.color,
    this.hasArrow = false,
  });

  final EventCount count;

  /// Instead of the one of [count], for what is reached today.
  final String? number;
  final double size;
  final String? unit;
  final double unitSize;
  final FontWeight unitWeight;
  final Color color;

  /// Whether a tap changes the unit.
  final bool hasArrow;

  /// "years", "8 months", "23 days since".
  List<String> _lines(String unit) => number != null || count.rest.isEmpty
      ? <String>[unit]
      : unit.split(RegExp(r' (?=\d)'));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                QuietNumber(count,
                    text: number,
                    size: size,
                    letterSpacing: -0.03 * size,
                    color: color,
                    alignment: Alignment.center),
                if (unit case final String unit 
                    when number != null || !count.isToday)
                  // An exact count has several, below each other: on one line
                  // they would be too small to read.
                  for (final (int i, String line) in _lines(unit).indexed)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: <Widget>[
                          Text(line,
                              softWrap: false,
                              textScaler: quietScaler(context, unitSize, 22),
                              style: quietText(context, unitSize,
                                  weight: unitWeight,
                                  height: 1.15,
                                  color: color)),
                          if (hasArrow && i == 0)
                            Icon(Icons.keyboard_arrow_down_rounded,
                                size: unitSize * 1.15, color: color),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      );
}
