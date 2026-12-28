import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../look.dart';
import '../look_views.dart';
import 'classic_views.dart';
import 'quiet_views.dart';

/// The top takes the colours of the next event. Still drawn like Classic.
class ColourViews extends ClassicViews {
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
  QuietMarks marks(BuildContext context, EventModel? event) {
    final LookStyle style = LookStyle.of(context);
    return (
      plus: style.accent,
      onPlus: style.onAccent,
      chosen: style.accent,
    );
  }
}
