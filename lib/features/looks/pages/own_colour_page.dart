import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../colour_math.dart';
import '../colour_scheme.dart';
import '../look.dart';
import '../look_colours.dart';
import '../look_views.dart';
import '../views/scene_art.dart';
import 'colour_parts.dart';
import 'event_page.dart';
import 'look_colours_page.dart';
import 'look_parts.dart';

/// Mixes an own accent or background. There is no way to make one that cannot
/// be read: how light it is, is not a choice, and the page says so when a
/// colour comes out differently.
class OwnColourPage extends ConsumerStatefulWidget {
  const OwnColourPage({super.key, required this.isAccent});

  /// Otherwise the background.
  final bool isAccent;

  @override
  ConsumerState<OwnColourPage> createState() => _OwnColourPageState();
}

class _OwnColourPageState extends ConsumerState<OwnColourPage> {
  final TextEditingController _code = TextEditingController();
  late final LookColours _before = ref.read(lookColoursProvider);
  late Tint _draft = widget.isAccent
      ? _before.accent ?? const Tint(255, 85)
      : _before.background ?? const Tint(235, 75);

  /// Which preview is shown, once that was chosen.
  bool? _isDark;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  LookColours _with(LookColours colours, Tint? tint) =>
      widget.isAccent ? colours.withAccent(tint) : colours.withBackground(tint);

  void _slide(Tint draft) => setState(() {
        _draft = draft;
        // It would no longer be the code of what is shown.
        _code.clear();
      });

  void _save() {
    final LookColoursNotifier notifier = ref.read(lookColoursProvider.notifier);
    final Tint draft = _draft;
    final LookColours before = _before;
    final bool isAccent = widget.isAccent;
    notifier.change((LookColours c) => _with(c, draft));
    showColoursUndo(
      context,
      () => notifier.change((LookColours c) => isAccent
          ? c.withAccent(before.accent)
          : c.withBackground(before.background)),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppLook look = ref.watch(lookProvider);
    final LookStyle style = LookStyle.of(context);
    final bool isDark =
        _isDark ?? Theme.of(context).brightness == Brightness.dark;
    final Brightness brightness = isDark ? Brightness.dark : Brightness.light;
    final LookColours colours = _with(_before, _draft);
    LookStyle styleIn(Brightness brightness) =>
        styleWith(look.views.style(brightness), colours);
    final LookStyle shown = styleIn(brightness);
    final String name = tintName(_draft, isDark: isDarkStyle(shown));

    final Color? code = colourFromCode(_code.text);
    final bool isBadCode =
        code == null && _code.text.replaceFirst('#', '').length >= 6;
    String hexIn(Brightness brightness) {
      final LookStyle style = styleIn(brightness);
      return hexOf(widget.isAccent ? style.accent : style.ground);
    }

    final String? message = code == null
        ? null
        : look.views.onlyBrightness != null
            ? 'Shown as ${hexIn(Brightness.dark)}, so that everything can '
                'be read.'
            : 'Shown as ${hexIn(Brightness.light)} in the light and '
                '${hexIn(Brightness.dark)} in the dark, so that everything '
                'can be read.';

    final TextStyle label = style.body(
        textStyle: TextStyle(
            fontSize: 16, fontWeight: FontWeight.w600, color: style.ink));
    final SliderThemeData sliders = SliderTheme.of(context).copyWith(
      thumbColor: style.ink,
      activeTrackColor: style.accent,
      inactiveTrackColor: style.soft,
      overlayColor: style.ink.withValues(alpha: 0.1),
      trackHeight: 14,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
    );
    const EdgeInsets space = EdgeInsets.symmetric(horizontal: 4, vertical: 14);

    return LookSettingsPage(
      page: LookPage.settings,
      title: widget.isAccent ? 'Your accent' : 'Your background',
      subtitle: 'Mix it, or type its code',
      children: <Widget>[
        LookSection(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: <Widget>[
                ColourPreview(style: shown, brightness: brightness),
                if (look.views.onlyBrightness == null)
                  WordChoice<bool>(
                    choices: const <(bool, String)>[
                      (false, 'Light'),
                      (true, 'Dark'),
                    ],
                    chosen: isDark,
                    onChanged: (bool isDark) =>
                        setState(() => _isDark = isDark),
                  ),
              ],
            ),
          ),
        ),
        LookSection(
          isLast: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: 8),
              ExcludeSemantics(child: Text('Colour: $name', style: label)),
              SliderTheme(
                data: sliders.copyWith(trackShape: const _HueTrack()),
                child: Semantics(
                  label: 'Colour',
                  child: Slider(
                    padding: space,
                    max: 355,
                    divisions: 71,
                    value: (_draft.hue ~/ 5) * 5,
                    semanticFormatterCallback: (double hue) =>
                        '$name, ${hue.round()} of 355',
                    onChanged: (double hue) =>
                        _slide(Tint(hue.round(), _draft.strength)),
                  ),
                ),
              ),
              ExcludeSemantics(
                child: Text('Strength: ${_draft.strength}%', style: label),
              ),
              SliderTheme(
                data: sliders,
                child: Semantics(
                  label: 'Strength',
                  child: Slider(
                    padding: space,
                    max: 100,
                    divisions: 20,
                    value: _draft.strength.toDouble(),
                    semanticFormatterCallback: (double value) =>
                        '${value.round()}%',
                    onChanged: (double strength) =>
                        _slide(Tint(_draft.hue, strength.round())),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _code,
                // What becomes of the colour stands below the field.
                scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 130),
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: <TextInputFormatter>[
                  LengthLimitingTextInputFormatter(7),
                ],
                style: style.body(
                    textStyle: TextStyle(fontSize: 16, color: style.ink)),
                decoration: InputDecoration(
                  labelText: 'Colour code',
                  helperText: 'If you have one, such as 2F6B5E',
                  helperStyle: style.body(
                      textStyle: TextStyle(fontSize: 13, color: style.dim)),
                  helperMaxLines: 3,
                  errorText: isBadCode
                      ? 'Use 6 letters and numbers, such as 2F6B5E'
                      : null,
                  errorMaxLines: 3,
                ),
                onChanged: (String text) => setState(() {
                  if (colourFromCode(text) case final Color color) {
                    _draft = widget.isAccent
                        ? accentTintOf(color)
                        : backgroundTintOf(color);
                  }
                }),
              ),
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding:
                      EdgeInsets.symmetric(vertical: message == null ? 6 : 10),
                  child: Text(
                    message ?? '',
                    style: style.body(
                        textStyle: TextStyle(
                            fontSize: 14, height: 1.35, color: style.dim)),
                  ),
                ),
              ),
              FilledButton(
                onPressed: _save,
                child: const Text('Use this colour'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }
}

/// [style] on a small piece of the app.
class ColourPreview extends StatelessWidget {
  const ColourPreview(
      {super.key, required this.style, required this.brightness});

  final LookStyle style;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    TextStyle body(double size, Color color,
            [FontWeight weight = FontWeight.w500]) =>
        style.body(
            textStyle: TextStyle(
                fontSize: size,
                height: 1.25,
                color: color,
                fontWeight: weight));
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Summer holiday', style: body(17, style.ink, FontWeight.w700)),
        Text('days to go', style: body(14, style.dim)),
      ],
    );
    return Semantics(
      label: 'Example of how the app will look',
      child: ExcludeSemantics(
        child: ExcludeFocus(
          child: IgnorePointer(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Theme(
                data: buildLookTheme(style, brightness),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: style.ground,
                    borderRadius: BorderRadius.circular(style.cardRadius),
                    // Of the page around it, which may have the same colour.
                    border: Border.all(
                        color: LookStyle.of(context).line, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: <Widget>[
                      SizedBox(
                        height: 58,
                        child: Row(
                          spacing: 8,
                          children: <Widget>[
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: CustomPaint(
                                  painter: ScenePainter(
                                    SceneArt.empty(brightness,
                                        scene: Scene.birthday,
                                        scheme: style.scheme),
                                    scale: 0.34,
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                            // The first ones events get.
                            for (final (int color, String number)
                                in <(int, String)>[
                              (lookColors[0], '7'),
                              (lookColors[6], '19'),
                              (lookColors[3], '44'),
                            ])
                              Container(
                                width: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: style.scheme?.colourOf(color) ??
                                      Color(color),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(number,
                                    style: style.heading(
                                        textStyle: const TextStyle(
                                            fontSize: 20,
                                            color: Colors.white))),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: style.card,
                          borderRadius: BorderRadius.circular(style.cardRadius),
                          border: Border.fromBorderSide(style.edge),
                          boxShadow: style.shadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 10,
                          children: <Widget>[
                            Row(
                              spacing: 12,
                              children: <Widget>[
                                Text('24',
                                    style: style.heading(
                                        textStyle: TextStyle(
                                            fontSize: 40,
                                            height: 1.1,
                                            color: style.ink))),
                                Expanded(child: words),
                                // A habit that is done keeps its colour.
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: style.done),
                                  child: Icon(Icons.check_rounded,
                                      size: 18, color: style.onDone),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: style.accent,
                                    borderRadius: BorderRadius.circular(
                                        style.buttonRadius),
                                  ),
                                  child: Text('Chosen',
                                      style: body(
                                          14, style.onAccent, FontWeight.w700)),
                                ),
                                Text('Change',
                                    style:
                                        body(15, style.link, FontWeight.w700)),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 40),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 18),
                                  ),
                                  onPressed: () {},
                                  child: const Text('Save'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// All hues in a row, in flat steps.
class _HueTrack extends RoundedRectSliderTrackShape {
  const _HueTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final Rect rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(7)));
    const int steps = 72;
    for (int i = 0; i < steps; i++) {
      context.canvas.drawRect(
        Rect.fromLTWH(rect.left + rect.width * i / steps, rect.top,
            rect.width / steps + 0.5, rect.height),
        Paint()..color = fromOklch(0.65, 0.12, i * 5),
      );
    }
    context.canvas.restore();
  }
}
