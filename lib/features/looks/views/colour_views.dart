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

/// The picture of the next event fills the top of the screen, and its colour is
/// that of the buttons. Below it everything is plain.
class ColourViews extends QuietViews {
  const ColourViews();

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFF3F5F7),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFECEEF0),
    ink: Color(0xFF17191C),
    dim: Color(0xFF5F656C),
    line: Color(0xFFE8E9EB),
    accent: Color(0xFF1F5A8C),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF1F5A8C),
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
    accent: Color(0xFF9CC9F0),
    onAccent: Color(0xFF0F2233),
    link: Color(0xFF9CC9F0),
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
  bool get isEdgeToEdge => true;

  @override
  QuietMarks marks(BuildContext context, EventModel? event) {
    // In the dark, the band alone could hardly be seen on the bar.
    final Color card = LookStyle.of(context).card;
    final Color band = bandOf(art(context, event));
    return (
      plus: readableOn(card, band),
      onPlus: Colors.white,
      chosen: readableOn(card, band, contrast: 4.5),
    );
  }

  @override
  TopSkin topSkin(BuildContext context, EventModel? event) {
    final SceneArt art = this.art(context, event);
    return TopSkin(
      art: art,
      ground: art.colors.sky,
      ink: art.colors.ink,
      low: bandOf(art),
      button: art.night ? const Color(0xFF2A2D31) : Colors.white,
      onButton: art.night ? Colors.white : const Color(0xFF17191C),
    );
  }

  @override
  Widget star(BuildContext context, QuietStar star) => ColoredBox(
        color: bandOf(star.art),
        child: StarFrame(
          star,
          side: QuietViews.side,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              StarPicture(star, moreGround: 4),
              StarWords(star,
                  color: Colors.white,
                  dim: Colors.white,
                  padding: const EdgeInsets.fromLTRB(
                      QuietViews.side, 8, QuietViews.side, 14)),
            ],
          ),
        ),
      );

  /// The colour of an event for its number.
  static Color _number(BuildContext context, EventModel event) =>
      readableOn(LookStyle.of(context).card, lookColour(context, shownColour(event)),
          contrast: 4.5);

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      EventTap(event: event, onTap: onTap, child: EventRow(event));

  @override
  Widget compactRow(
          BuildContext context, EventModel event, VoidCallback onTap) =>
      QuietCompactRow(event, color: _number(context, event), onTap: onTap);

  @override
  Widget eventCard(BuildContext context, EventModel event, VoidCallback onTap) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    return EventTap(
      event: event,
      onTap: onTap,
      color: style.card,
      radius: 20,
      edge: BorderSide(color: style.line, width: 1.5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: <Widget>[
                Expanded(
                  child: QuietNumber(count,
                      size: 52,
                      todaySize: 36,
                      letterSpacing: -1.5,
                      color: _number(context, event)),
                ),
                EventEmoji(event, size: 24),
              ],
            ),
            if (!count.isToday)
              Text(count.phrase,
                  style:
                      quietText(context, 13, height: 1.35, color: style.dim)),
            const SizedBox(height: 8),
            QuietName(event.title,
                isPinned: event.isPinned, size: 16, maxLines: 3),
            Text(quietDate(event),
                style: quietText(context, 13, height: 1.4, color: style.dim)),
            RowNoteLine(event),
          ],
        ),
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) {
    final SceneArt art = QuietThumbnail.art(Brightness.light);
    return QuietThumbnail(
      ground: _light.ground,
      top: ColoredBox(
        color: art.colors.sky,
        child: Column(
          children: <Widget>[
            const SizedBox(height: 12),
            QuietThumbnail.picture(
              art,
              number: Padding(
                padding: const EdgeInsets.only(left: 9),
                child: QuietThumbnail.number(_light, 48, art.colors.ink),
              ),
            ),
            Container(
              height: 24,
              color: bandOf(art),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 9),
              child: QuietThumbnail.line(50, Colors.white),
            ),
          ],
        ),
      ),
      rows: <Widget>[
        for (final (String number, int color) in const <(String, int)>[
          ('7', 0xFF1769C2),
          ('19', 0xFF7A4FC0),
          ('44', 0xFF0F766E),
        ])
          Container(
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: _light.line))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                QuietThumbnail.line(38, _light.line),
                QuietThumbnail.number(_light, 15, Color(color), number),
              ],
            ),
          ),
      ],
    );
  }
}
