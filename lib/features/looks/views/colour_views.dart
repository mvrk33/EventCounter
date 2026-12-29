import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../look.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'quiet_views.dart';
import 'scene_art.dart';

/// The picture of the next event fills the top of the screen, and its colour is
/// that of the buttons. Below it everything is plain.
class ColourViews extends QuietViews {
  const ColourViews();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.rubik, textStyle,
          weight: FontWeight.w700, letterSpacing: 0);
  static TextStyle _body({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.rubik, textStyle);

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFFFFFFF),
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
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
    box: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: Color(0xFFE8E9EB), width: 1.5))),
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
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
    box: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: Color(0xFF2A2D31), width: 1.5))),
    fieldLine: Color(0xFF7E868E),
    sideSpace: QuietViews.side,
    error: Color(0xFFFFB4A9),
  );

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  bool get isEdgeToEdge => true;

  /// Below the picture, with white words on it. The ground of some pictures is
  /// snow or clouds.
  static Color _band(SceneArt art) {
    final SceneColors colors = art.colors;
    return readableOn(
        Colors.white,
        !art.night && colors.onGround != Colors.white
            ? colors.deep
            : colors.ground,
        contrast: 4.5);
  }

  @override
  QuietMarks marks(BuildContext context, EventModel? event) {
    // In the dark, the band alone could hardly be seen on the bar.
    final Color card = LookStyle.of(context).card;
    final Color band = _band(art(context, event));
    return (
      plus: readableOn(card, band),
      onPlus: Colors.white,
      chosen: readableOn(card, band, contrast: 4.5),
    );
  }

  @override
  Color dotsColor(BuildContext context, EventModel? event) => Colors.white;

  @override
  Widget star(BuildContext context, QuietStar star) => ColoredBox(
        color: _band(star.art),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StarPicture(star, side: QuietViews.side, moreGround: 4),
            StarWords(star,
                color: Colors.white,
                dim: Colors.white,
                maxLines: star.maxLines,
                padding: const EdgeInsets.fromLTRB(
                    QuietViews.side, 8, QuietViews.side, 14)),
          ],
        ),
      );

  /// The colour of an event for its number.
  static Color _number(BuildContext context, EventModel event) =>
      readableOn(LookStyle.of(context).card, lookColour(context, event.color),
          contrast: 4.5);

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      EventTap(
        event: event,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: QuietViews.side),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: LookStyle.of(context).line))),
          child: QuietRow(
            event,
            lead: QuietEmoji(event.emoji, size: 28),
            details: quietDetails(event),
            trail: ConstrainedBox(
              // On a narrow phone the name needs the room more, unless large
              // text puts it below.
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width < 360 &&
                          !isTight(context)
                      ? 84
                      : 136),
              child: QuietCount(EventCount.of(event),
                  color: _number(context, event)),
            ),
          ),
        ),
      );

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
                QuietEmoji(event.emoji, size: 24),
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
              color: _band(art),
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
