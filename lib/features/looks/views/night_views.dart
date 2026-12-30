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

/// White on almost black, by day too. The sky of the picture is the page itself,
/// and only the numbers and pictures have a colour.
class NightViews extends QuietViews {
  const NightViews();

  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF121417),
    card: Color(0xFF1B1E22),
    soft: Color(0xFF2A2D31),
    ink: Color(0xFFFFFFFF),
    dim: Color(0xFFA7ADB5),
    line: Color(0xFF2A2D31),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF121417),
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
  LookStyle style(Brightness brightness) => _dark;

  @override
  Brightness get onlyBrightness => Brightness.dark;

  @override
  QuietMarks marks(BuildContext context, EventModel? event) {
    final LookStyle style = LookStyle.of(context);
    return (plus: style.accent, onPlus: style.onAccent, chosen: style.ink);
  }

  /// The colour of an event in a light version, for its number. All are about
  /// as bright, whatever the hue; a grey one stays grey.
  static Color _light(Color color) {
    final HSLColor hsl = HSLColor.fromColor(color);
    // Greens glare where a blue is calm.
    final double strength = hsl.hue > 70 && hsl.hue < 200 ? 0.55 : 0.75;
    return readableOn(
      _dark.card,
      hsl
          .withSaturation(hsl.saturation < 0.15 ? hsl.saturation : strength)
          .withLightness(hsl.lightness.clamp(0.68, 0.86))
          .toColor(),
      contrast: 7,
    );
  }

  @override
  bool get isEdgeToEdge => true;

  @override
  SceneArt art(BuildContext context, EventModel? event) =>
      super.art(context, event).withSky(LookStyle.of(context).ground);

  @override
  Color skyInk(BuildContext context, EventModel? event) =>
      LookStyle.of(context).ink;

  /// The night itself: only the number and the pictures have a colour, and the
  /// hill is a little lighter.
  @override
  TopSkin topSkin(BuildContext context, EventModel? event) {
    final LookStyle style = LookStyle.of(context);
    return TopSkin(
      art: art(context, event),
      ground: style.ground,
      ink: style.ink,
      number: event == null
          ? null
          : _light(lookColour(context, shownColour(event))),
      low: style.card,
      card: style.card,
      button: style.soft,
      onButton: style.ink,
    );
  }

  @override
  Widget mainRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      EventTap(
        event: event,
        onTap: onTap,
        child: MainRow(event,
            color: _light(lookColour(context, shownColour(event)))),
      );

  @override
  Widget star(BuildContext context, QuietStar star) => StarFrame(
        star,
        side: QuietViews.side,
        numberColor: star.event == null
            ? null
            : _light(lookColour(context, shownColour(star.event!))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StarPicture(star),
            StarWords(star,
                dim: LookStyle.of(context).ink, ),
          ],
        ),
      );

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      EventTap(
        event: event,
        onTap: onTap,
        child: EventRow(event, number: _light(lookColour(context, shownColour(event)))),
      );

  @override
  Widget compactRow(
          BuildContext context, EventModel event, VoidCallback onTap) =>
      QuietCompactRow(event,
          color: _light(lookColour(context, shownColour(event))), onTap: onTap);

  @override
  Widget eventCard(BuildContext context, EventModel event, VoidCallback onTap) {
    final EventCount count = EventCount.of(event);
    return EventTap(
      event: event,
      onTap: onTap,
      color: LookStyle.of(context).card,
      radius: 20,
      child: Container(
        constraints: const BoxConstraints(minHeight: 140),
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 15),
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
                      letterSpacing: -2,
                      color: _light(lookColour(context, shownColour(event)))),
                ),
                EventEmoji(event, size: 24),
              ],
            ),
            const SizedBox(height: 10),
            QuietName(event.title,
                isPinned: event.isPinned, size: 16, maxLines: 3),
            Text(count.isToday ? quietDate(event) : count.phrase,
                style: quietText(context, 13,
                    height: 1.4, color: LookStyle.of(context).dim)),
            RowNoteLine(event),
          ],
        ),
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) => QuietThumbnail(
        ground: _dark.ground,
        top: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 12),
            QuietThumbnail.picture(
              QuietThumbnail.art(Brightness.dark).withSky(_dark.ground),
              number: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: QuietThumbnail.number(
                    _dark, 44, _light(const Color(0xFFC42F45))),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: QuietThumbnail.line(50, _dark.ink),
            ),
          ],
        ),
        rows: <Widget>[
          for (final (String number, int color, double width)
              in const <(String, int, double)>[
            ('7', 0xFF1769C2, 38),
            ('19', 0xFF7A4FC0, 46),
            ('44', 0xFF0F766E, 32),
          ])
            Container(
              height: 27,
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: _dark.line))),
              child: Row(
                children: <Widget>[
                  SizedBox(
                      width: 32,
                      child: QuietThumbnail.number(
                          _dark, 17, _light(Color(color)), number)),
                  QuietThumbnail.line(width, _dark.dim),
                ],
              ),
            ),
        ],
      );
}
