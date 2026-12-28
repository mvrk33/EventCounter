import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../look.dart';
import '../look_views.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'quiet_views.dart';

/// Soft and friendly: round letters, warm white and one orange.
class ClassicViews extends QuietViews {
  const ClassicViews();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.nunito, textStyle,
          weight: FontWeight.w800, letterSpacing: 0);
  static TextStyle _body({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.nunito, textStyle);

  /// For the round button. Words need the darker one of the style.
  static const Color _orange = Color(0xFFE4572E);

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFFFFDF9),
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
    cardRadius: 20,
    buttonRadius: 18,
    heading: _heading,
    body: _body,
    box: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: Color(0xFFECE7DF), width: 1.5))),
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
    cardRadius: 20,
    buttonRadius: 18,
    heading: _heading,
    body: _body,
    box: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: Color(0xFF3B342E), width: 1.5))),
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

  @override
  (Alignment, double) get dots => (Alignment.bottomCenter, QuietViews.side);

  @override
  Widget star(BuildContext context, QuietStar star) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: QuietViews.shapeSide),
            child: StarPicture(star, radius: 24),
          ),
          StarWords(star, isCentred: true),
        ],
      );

  /// White on the page, with a soft edge.
  Widget _card(BuildContext context, EventModel event, VoidCallback onTap,
      {required EdgeInsets padding, required Widget child}) {
    final LookStyle style = LookStyle.of(context);
    return EventTap(
      event: event,
      onTap: onTap,
      color: style.card,
      radius: 20,
      edge: BorderSide(color: style.line, width: 1.5),
      child: Padding(padding: padding, child: child),
    );
  }

  @override
  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(
            QuietViews.shapeSide, 0, QuietViews.shapeSide, 10),
        child: _card(
          context,
          event,
          onTap,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: QuietRow(
            event,
            lead: QuietEmoji(event.emoji, size: 30),
            details: quietDetails(event),
            trail: QuietCount(EventCount.of(event)),
          ),
        ),
      );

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
          QuietEmoji(event.emoji, size: 34),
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
            borderRadius: BorderRadius.circular(9),
            child: QuietThumbnail.picture(
              QuietThumbnail.art(Brightness.light),
              number: Padding(
                padding: const EdgeInsets.only(left: 7),
                child: QuietThumbnail.number(_light, 44,
                    QuietThumbnail.art(Brightness.light).colors.ink),
              ),
            ),
          ),
        ),
        rows: <Widget>[
          Center(child: QuietThumbnail.line(52, _light.ink)),
          const SizedBox(height: 11),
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
