import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'look_parts.dart';

/// The accent of a look for a large area, dark enough for white words. A look
/// without a colour of its own gets a quiet grey at night.
Color mainShade(LookStyle style) => _isGrey(style)
    ? (style.isDark ? style.soft : style.accent)
    // A little darker at night, where it would glare.
    : Color.lerp(readableOn(Colors.white, style.accent, contrast: 4.5),
        style.ground, style.isDark ? 0.18 : 0)!;

bool _isGrey(LookStyle style) =>
    HSLColor.fromColor(style.accent).saturation < 0.15;

/// The same for a whole page, as bright as white words on it allow by day.
Color pageShade(LookStyle? style) {
  // The page about damaged data has no look.
  if (style == null) return const Color(0xFFC8431C);
  final Color shade = mainShade(style);
  if (style.isDark || _isGrey(style)) return shade;
  HSLColor color = HSLColor.fromColor(shade);
  while (color.lightness < 1) {
    final HSLColor next =
        color.withLightness((color.lightness + 0.01).clamp(0, 1));
    if (next.toColor().computeLuminance() > 1.05 / 4.8 - 0.05) break;
    color = next;
  }
  return color.toColor();
}

/// A page on one colour with fine waves, for the first and the locked screen.
/// Fills the screen, and scrolls where that is too small.
class WavePage extends StatelessWidget {
  const WavePage({super.key, required this.top, this.sheet, this.bottom});

  /// On the colour, in the middle of what is left. In white.
  final Widget top;

  /// In a sheet with round corners at the bottom.
  final Widget? sheet;

  /// Instead of the sheet, on the colour.
  final Widget? bottom;

  static const double _widest = 480;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final LookStyle? style = theme.extension<LookStyle>();
    final Color shade = pageShade(style);
    // Not a box with a limit: the page asks how high all of this is in its full
    // width, and would be too low.
    final EdgeInsets cutOut = MediaQuery.paddingOf(context);
    final double side = math.max(
        24,
        (MediaQuery.sizeOf(context).width - cutOut.horizontal - _widest) / 2);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(shade),
      child: Scaffold(
        backgroundColor: shade,
        body: CustomPaint(
          painter: const _Waves(),
          child: CustomScrollView(
            slivers: <Widget>[
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: SafeArea(
                        bottom: false,
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(side, 24, side, 28),
                            child: top,
                          ),
                        ),
                      ),
                    ),
                    if (sheet case final Widget sheet)
                      Container(
                        decoration: BoxDecoration(
                          color: style?.ground ?? theme.colorScheme.surface,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30)),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(side, 28, side, 12),
                            child: sheet,
                          ),
                        ),
                      ),
                    if (bottom case final Widget bottom)
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(side, 0, side, 40),
                          child: bottom,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A title with one line below it, white on a [WavePage].
class WaveWords extends StatelessWidget {
  const WaveWords(
      {super.key, required this.title, required this.text, this.isAlert = false});

  final String title;
  final String text;

  /// Read aloud by itself, as something does not work.
  final bool isAlert;

  @override
  Widget build(BuildContext context) {
    final TextTheme words = Theme.of(context).textTheme;
    return Column(
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(title,
              textAlign: TextAlign.center,
              textScaler: quietScaler(context, 27, 40),
              style: words.headlineMedium
                  ?.copyWith(fontSize: 27, height: 1.25, color: Colors.white)),
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: isAlert,
          child: Text(text,
              textAlign: TextAlign.center,
              style: words.bodyLarge
                  ?.copyWith(fontSize: 15.5, height: 1.4, color: Colors.white)),
        ),
      ],
    );
  }
}

/// The sign of the lock of the phone, in a faint white circle.
class FingerSign extends StatelessWidget {
  const FingerSign({super.key, required this.size, this.onTap});

  final double size;

  /// Only for the finger: screen readers have a button for it.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Material(
          color: Colors.white.withValues(alpha: 0.18),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(
              dimension: size,
              child: Icon(Icons.fingerprint_rounded,
                  size: size * 0.56, color: Colors.white),
            ),
          ),
        ),
      );
}

class _Waves extends CustomPainter {
  const _Waves();

  @override
  void paint(Canvas canvas, Size size) => WavePainter.drawWaves(canvas, size);

  @override
  bool shouldRepaint(_Waves old) => false;
}
