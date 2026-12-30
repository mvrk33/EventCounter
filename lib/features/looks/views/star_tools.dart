import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/utils/milestones.dart';
import '../../share/share_page.dart';
import '../../special/widgets/day_star.dart';
import '../look_board.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';

/// Builds again when the user counts in another unit, wherever it is changed.
class OnCountIn extends ConsumerWidget {
  const OnCountIn({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref
      ..watch(countInProvider)
      ..watch(countInOfProvider);
    return Builder(builder: builder);
  }
}

/// Something with the count of an [event] on it that asks for another unit.
class CountButton extends StatelessWidget {
  const CountButton(this.event,
      {super.key,
      required this.onTap,
      this.isBeside = false,
      this.radius = 18,
      required this.child});

  /// The number and the unit of [star] as one button, unless the whole card can
  /// be tapped: then only the unit is one.
  static Widget around(QuietStar star, Widget child) =>
      star.onOpen == null && star.count.hasUnit
      ? CountButton(star.event!, onTap: star.onCount, child: child)
      : child;

  final EventModel event;

  /// Nothing can be changed without it, nor on the day itself.
  final VoidCallback? onTap;

  /// Whether screen readers hear the count from the card around it.
  final bool isBeside;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final EventCount count = EventCount.of(event);
    if (onTap == null || count.isToday) return child;
    return Semantics(
      container: true,
      button: true,
      label: isBeside ? 'Count in' : count.sentence,
      value: isBeside ? DateHelpers.countInFor(event).label : null,
      hint: isBeside ? null : 'Count in days, months or years',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: child,
        ),
      ),
    );
  }
}

/// The unit on a large card, with an arrow: a tap asks for another one.
class UnitButton extends StatelessWidget {
  const UnitButton(this.event,
      {super.key,
      required this.ink,
      required this.ground,
      required this.onTap,
      this.isPart = false});

  final EventModel event;
  final VoidCallback onTap;

  /// Whether the button is around the number as well, see [CountButton.around].
  final bool isPart;
  final Color ink;

  /// Behind the pill. See [groundOn].
  final Color ground;

  static const double _size = 16.5;
  static const double _arrow = 18;
  static const EdgeInsets _padding = EdgeInsets.fromLTRB(12, 3, 7, 3);

  /// As high as what can be tapped; the pill is lower.
  static double heightOf(BuildContext context) =>
      math.max(48, _scaler(context).scale(_size) * 1.25 + 8);

  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);

  static TextStyle styleOf(BuildContext context, Color color) =>
      quietText(context, _size,
          weight: FontWeight.w600, height: 1.25, color: color);

  /// With the space for the words behind it.
  static double widthOf(BuildContext context, EventModel event) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
          text: EventCount.of(event).ownUnit,
          style: styleOf(context, Colors.white)),
      textScaler: _scaler(context),
      textDirection: Directionality.of(context),
    )..layout();
    final double width = painter.width + _arrow + _padding.horizontal;
    painter.dispose();
    return math.max(48, width.ceilToDouble());
  }

  /// A lighter version of [card] on which [ink] can still be read, or else a
  /// darker one.
  static Color groundOn(Color card, Color ink) {
    final bool isInkLight = ink.computeLuminance() > card.computeLuminance();
    final Color towards = isInkLight ? Colors.white : Colors.black;
    final double a = ink.computeLuminance() + 0.05;
    for (double part = 0.2; part > 0.1; part -= 0.02) {
      final Color near = Color.lerp(card, towards, part)!;
      final double b = near.computeLuminance() + 0.05;
      if (math.max(a, b) / math.min(a, b) >= 4.5) return near;
    }
    return Color.lerp(card, isInkLight ? Colors.black : Colors.white, 0.28)!;
  }

  @override
  Widget build(BuildContext context) {
    final Widget pill = SizedBox(
      width: widthOf(context, event),
      height: heightOf(context),
      child: Center(
        child: DecoratedBox(
          decoration: ShapeDecoration(
              color: ground, shape: const StadiumBorder()),
          child: Padding(
            padding: _padding,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(EventCount.of(event).ownUnit,
                    softWrap: false,
                    textScaler: _scaler(context),
                    style: styleOf(context, ink)),
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: _arrow, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
    return isPart
        ? pill
        : CountButton(event,
            onTap: onTap, isBeside: true, radius: 24, child: pill);
  }
}

/// The unit and the words behind it: "days" and "to go".
class UnitLine extends StatelessWidget {
  const UnitLine(this.unit, this.words,
      {super.key,
      required this.style,
      required this.scaler,
      this.part = 1,
      this.around});

  final UnitButton unit;
  final String words;
  final TextStyle style;
  final TextScaler scaler;

  /// How much of the width it takes, unless its longest word needs more.
  final double part;

  /// Put around the words.
  final Widget Function(Widget words)? around;

  static const double gap = 8;

  /// What a line must have that breaks no word.
  static double leastWidth(BuildContext context, EventModel event, String words,
          TextStyle style, TextScaler scaler) =>
      UnitButton.widthOf(context, event) +
      gap +
      longestWord(context, words, style, scaler);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double least =
              leastWidth(context, unit.event, words, style, scaler);
          final Widget text = WholeWords(words, style: style, scaler: scaler);
          return SizedBox(
            width: math.min(
                box.maxWidth, math.max(box.maxWidth * part, least)),
            child: Row(
              spacing: gap,
              children: <Widget>[
                unit,
                Flexible(child: around?.call(text) ?? text),
              ],
            ),
          );
        },
      );
}

/// The width of the longest word of [text], or of a number with its unit.
double longestWord(BuildContext context, String text, TextStyle style,
    TextScaler scaler) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: scaler,
    textDirection: Directionality.of(context),
  )..layout();
  final double width = painter.minIntrinsicWidth;
  painter.dispose();
  return width.ceilToDouble() + 1;
}

/// Text that is smaller where its longest word has no room, as no line may end
/// within a word.
class WholeWords extends StatelessWidget {
  const WholeWords(this.text,
      {super.key, required this.style, required this.scaler});

  final String text;
  final TextStyle style;
  final TextScaler scaler;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double part = math.min(
              1, box.maxWidth / longestWord(context, text, style, scaler));
          final double size = style.fontSize!;
          return Text(text,
              textScaler: part == 1
                  ? scaler
                  : TextScaler.linear(scaler.scale(size) / size * part),
              style: style);
        },
      );
}

/// The round button that shares what a card shows.
class ShareButton extends StatelessWidget {
  const ShareButton({super.key, required this.onTap, this.color, this.ink});

  final VoidCallback onTap;

  /// Of its ground and its sign, if not those of the look.
  final Color? color;
  final Color? ink;

  @override
  Widget build(BuildContext context) => RoundGround(
        color: color,
        child: IconButton(
          tooltip: 'Share',
          color: ink ?? LookStyle.of(context).ink,
          icon: const Icon(Icons.share_outlined),
          onPressed: onTap,
        ),
      );
}

/// Shares [event], which may count down to its next time or be a milestone: the
/// one that is saved is shared.
Widget shareOf(EventModel event, {Color? color, Color? ink}) => Consumer(
      builder: (BuildContext context, WidgetRef ref, _) => ShareButton(
        color: color,
        ink: ink,
        onTap: () {
          final String id = savedEventId(event.id);
          openShare(
            context,
            ref.read(eventsProvider).firstWhere((EventModel e) => e.id == id,
                orElse: () => event),
            openedAs: isMilestone(event) ? event.id : null,
          );
        },
      ),
    );

/// What stands in the corner of a picture in the reel.
List<Widget> cornerOf(BuildContext context, EventModel event,
        {bool hasGround = false, Color? color, Color? ink}) =>
    <Widget>[
      DayStar(event: event, hasGround: hasGround),
      shareOf(event, color: color, ink: ink),
    ];
