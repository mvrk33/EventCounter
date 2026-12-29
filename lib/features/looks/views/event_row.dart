import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';
import '../row_words.dart';
import 'quiet_parts.dart';
import 'scene_art.dart' show SceneArt;

/// The colour of something in a list for its number: it can be read on [card].
Color rowColor(BuildContext context, int color) => readableOn(
    LookStyle.of(context).card, lookColour(context, color),
    contrast: 4.5);

/// The picture of something in a list, on a soft tile in its colour.
class PictureTile extends StatelessWidget {
  const PictureTile(this.emoji,
      {super.key, required this.color, this.ground, this.size = 52});

  final String emoji;

  /// As it is stored.
  final int color;

  /// Instead of a light version of [color].
  final Color? ground;
  final double size;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ground ??
            Color.lerp(style.card, lookColour(context, color),
                style.isDark ? 0.3 : 0.15),
        borderRadius: BorderRadius.circular(size / 3),
      ),
      // The picture is a little larger than its letter would be.
      child: QuietEmoji(emoji, size: size * 36 / 52 / 1.2),
    );
  }
}

/// A name on one line, or on two if one would lose too much of it, with a pin
/// behind it that is never lost.
class RowName extends StatelessWidget {
  const RowName(this.name,
      {super.key,
      this.isPinned = false,
      this.size = 16.5,
      this.maxLines = 2,
      this.color});

  final String name;
  final bool isPinned;
  final double size;

  /// Null for all of it.
  final int? maxLines;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final TextScaler scaler = quietScaler(context, size, 34);
    final TextStyle style =
        quietText(context, size, weight: FontWeight.w600, height: 1.25);
    const double pin = 18;
    return LayoutBuilder(
      builder: (_, BoxConstraints box) {
        int? lines = maxLines;
        if (lines != null && lines > 1 && scaler.scale(size) < size * 1.2) {
          final TextPainter painter = TextPainter(
            text: TextSpan(text: name, style: style),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          final double room = box.maxWidth - (isPinned ? pin : 0);
          // The dots take a whole word with them, so only the end of a long
          // last one can go.
          if (painter.width < room * 1.03) lines = 1;
          painter.dispose();
        }
        final Widget words =
            QuietName(name, size: size, color: color, maxLines: lines);
        return isPinned
            ? Row(
                children: <Widget>[
                  Flexible(child: words),
                  SizedBox(
                    width: pin,
                    child: Icon(Icons.push_pin_rounded,
                        size: 14, color: color ?? LookStyle.of(context).dim),
                  ),
                ],
              )
            : words;
      },
    );
  }
}

/// The name of [event] with what it is and when below: "1000 days, Wed 30 Dec".
class RowWords extends StatelessWidget {
  const RowWords(this.event,
      {super.key,
      this.details,
      this.nameSize = 16.5,
      this.color,
      this.dim});

  final EventModel event;

  /// Instead of the date.
  final String? details;
  final double nameSize;

  /// Of the name, and of the line below, if not those of the look.
  final Color? color;
  final Color? dim;

  @override
  Widget build(BuildContext context) {
    final (:String title, :String? about) = rowWords(event);
    final Widget text = Text(
      <String>[if (about != null) about, details ?? quietDetails(event)]
          .join(', '),
      style: quietText(context, 14,
          height: 1.35, color: dim ?? LookStyle.of(context).dim),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        RowName(title,
            isPinned: event.isPinned,
            size: nameSize,
            maxLines: isTight(context) ? null : 2,
            color: color),
        if (isMilestone(event) && !isCalm(event))
          Row(
            spacing: 4,
            children: <Widget>[
              const FluentPicture(SceneArt.medal, 17),
              Flexible(child: text),
            ],
          )
        else
          text,
      ],
    );
  }
}

/// An event in a list: its picture on a tile, its name, and the number in its
/// colour. With large text the words stand below the two.
class EventRow extends StatelessWidget {
  const EventRow(
    this.event, {
    super.key,
    this.number,
    this.tile,
    this.color,
    this.dim,
    this.details,
  });

  final EventModel event;

  /// Of the number, if it is not the usual one.
  final Color? number;

  /// Behind the picture, if not a light version of the colour of the event.
  final Color? tile;

  /// See [RowWords].
  final Color? color;
  final Color? dim;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final Widget picture =
        PictureTile(shownEmoji(event),
            color: shownColour(event), ground: tile);
    final Widget words =
        RowWords(event, details: details, color: color, dim: dim);
    final Widget count = RowCount(EventCount.of(event),
        color: number ?? rowColor(context, shownColour(event)),
        dim: dim,
        // The name needs the room more.
        widest: isTight(context)
            ? 160
            : MediaQuery.sizeOf(context).width < 360
                ? 74
                : 116);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: isTight(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[picture, count],
                ),
                words,
              ],
            )
          : Row(
              spacing: 13,
              children: <Widget>[picture, Expanded(child: words), count],
            ),
    );
  }
}

/// The number at the end of a row with its unit below, or "Today" on a label.
class RowCount extends StatelessWidget {
  const RowCount(this.count,
      {super.key, required this.color, this.dim, this.widest = 116});

  final EventCount count;
  final Color color;

  /// Of the unit, if not that of the look.
  final Color? dim;
  final double widest;

  @override
  Widget build(BuildContext context) => count.isToday
      ? RowLabel(count.numberText, color: color)
      : ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widest),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              QuietNumber(count,
                  size: 27, color: color, alignment: Alignment.centerRight),
              Text(quietUnit(count),
                  textAlign: TextAlign.end,
                  style: quietText(context, 13,
                      height: 1.25, color: dim ?? LookStyle.of(context).dim)),
            ],
          ),
        );
}

/// A word for right now, filled with [color].
class RowLabel extends StatelessWidget {
  const RowLabel(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: ShapeDecoration(
            color: color, shape: const StadiumBorder()),
        child: Text(text,
            textScaler: quietScaler(context, 15, 24),
            style: quietText(context, 15,
                weight: FontWeight.w700, height: 1.25, color: inkOn(color))),
      );
}
