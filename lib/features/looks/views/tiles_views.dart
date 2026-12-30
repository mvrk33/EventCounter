import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_row.dart';
import 'main_picture.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'quiet_views.dart';
import 'scene_art.dart';

/// Every event is a tile in its colour.
class TilesViews extends QuietViews {
  const TilesViews();

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFF4F5F6),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFE6E8EB),
    ink: Color(0xFF17191C),
    dim: Color(0xFF5B6168),
    line: Color(0xFFDEE0E3),
    accent: Color(0xFF17191C),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF1259A8),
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
    ground: Color(0xFF111315),
    card: Color(0xFF1B1E21),
    soft: Color(0xFF2A2E32),
    ink: Color(0xFFF3F4F5),
    dim: Color(0xFFADB3BA),
    line: Color(0xFF2F3337),
    accent: Color(0xFFF3F4F5),
    onAccent: Color(0xFF17191C),
    link: Color(0xFF8CC2FF),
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
  LookLayout get usualLayout => LookLayout.cards;

  @override
  bool get rowsAreOnCard => false;

  @override
  QuietMarks marks(BuildContext context, EventModel? event) {
    final LookStyle style = LookStyle.of(context);
    return (plus: style.accent, onPlus: style.onAccent, chosen: style.ink);
  }

  /// The largest tile of all, in the colour that the event itself has.
  @override
  TopSkin topSkin(BuildContext context, EventModel? event) {
    final Color ground = shapeColor(
        context, event == null ? SceneArt.emptyColor : shownColour(event));
    return TopSkin(
      art: art(context, event),
      ground: ground,
      low: Color.lerp(ground, Colors.black, 0.22)!,
    );
  }

  @override
  Widget mainRow(BuildContext context, EventModel event, VoidCallback onTap) {
    final Color color = shapeColor(context, shownColour(event));
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          QuietViews.shapeSide, 0, QuietViews.shapeSide, 8),
      child: EventTap(
        event: event,
        onTap: onTap,
        color: color,
        radius: 20,
        child: MainRow(event, isOnColour: true),
      ),
    );
  }

  @override
  Widget star(BuildContext context, QuietStar star) => Padding(
        padding: const EdgeInsets.fromLTRB(
            QuietViews.shapeSide, 0, QuietViews.shapeSide, 2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: shapeColor(
                context, switch (star.event) {
                  final EventModel event => shownColour(event),
                  null => SceneArt.emptyColor,
                }),
            child: StarFrame(
              star,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  StarPicture(star),
                  StarWords(star,
                      color: Colors.white,
                      dim: Colors.white,
                      padding: const EdgeInsets.fromLTRB(20, 11, 20, 13)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _tile(BuildContext context, EventModel event, VoidCallback onTap,
          {required EdgeInsets padding, required Widget child}) =>
      EventTap(
        event: event,
        onTap: onTap,
        color: shapeColor(context, shownColour(event)),
        radius: 20,
        child: Padding(padding: padding, child: child),
      );

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(
            QuietViews.shapeSide, 0, QuietViews.shapeSide, 8),
        child: _tile(
          context,
          event,
          onTap,
          padding: EdgeInsets.zero,
          child: EventRow(
            event,
            number: Colors.white,
            tile: Colors.white.withValues(alpha: 0.2),
            color: Colors.white,
            dim: Colors.white,
          ),
        ),
      );

  @override
  Widget compactRow(
          BuildContext context, EventModel event, VoidCallback onTap) =>
      QuietCompactRow(event,
          color: readableOn(
              LookStyle.of(context).ground, lookColour(context, shownColour(event)),
              contrast: 4.5),
          onTap: onTap);

  @override
  Widget eventCard(BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    return _tile(
      context,
      event,
      onTap,
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 15),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 126),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: <Widget>[
                Expanded(
                  child: QuietNumber(count,
                      size: 58,
                      todaySize: 40,
                      letterSpacing: -2,
                      color: Colors.white),
                ),
                EventEmoji(event, size: 24),
              ],
            ),
            const SizedBox(height: 10),
            QuietName(event.title,
                isPinned: event.isPinned,
                size: 16,
                color: Colors.white,
                maxLines: 3),
            Text(count.isToday ? quietDate(event) : count.phrase,
                style:
                    quietText(context, 13, height: 1.4, color: Colors.white)),
            RowNoteLine(event, color: Colors.white),
          ],
        ),
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) => QuietThumbnail(
        ground: _light.ground,
        top: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Column(
              children: <Widget>[
                QuietThumbnail.picture(
                  QuietThumbnail.art(Brightness.light),
                  number: Padding(
                    padding: const EdgeInsets.only(left: 7),
                    child: QuietThumbnail.number(_light, 44,
                        QuietThumbnail.art(Brightness.light).colors.ink),
                  ),
                ),
                Container(
                  height: 17,
                  color: const Color(0xFFC42F45),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 7),
                  child: QuietThumbnail.line(46, Colors.white),
                ),
              ],
            ),
          ),
        ),
        rows: <Widget>[
          for (final List<(String, int)> tiles in const <List<(String, int)>>[
            <(String, int)>[('7', 0xFF1C5FB8), ('19', 0xFF6A45B0)],
            <(String, int)>[('44', 0xFF0A6F6A), ('82', 0xFFB24A00)],
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                spacing: 6,
                children: <Widget>[
                  for (final (String number, int color) in tiles)
                    Expanded(
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.only(left: 6, top: 2),
                        decoration: BoxDecoration(
                            color: Color(color),
                            borderRadius: BorderRadius.circular(8)),
                        child: QuietThumbnail.number(
                            _light, 19, Colors.white, number),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
}
