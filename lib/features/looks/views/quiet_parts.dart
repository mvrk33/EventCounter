import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';
import 'first_that_fits.dart';

/// Text in the font of the look.
TextStyle quietText(BuildContext context, double size,
    {FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing}) {
  final LookStyle style = LookStyle.of(context);
  return style.body(
      textStyle: TextStyle(
          fontSize: size,
          height: height,
          letterSpacing: letterSpacing,
          fontWeight: weight,
          color: color ?? style.ink));
}

/// For large words: they do not grow beyond [largest], which would only break
/// them.
TextScaler quietScaler(BuildContext context, double size, double largest) =>
    MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: math.max(1, largest / size));

/// The colour of an event for a shape on the page: white text can be read on
/// it, and it can be told from the page.
Color shapeColor(BuildContext context, int color) => readableOn(Colors.white,
    readableOn(LookStyle.of(context).ground, lookColour(context, color)),
    contrast: 4.5);

/// What screen readers say for an event, wherever it is shown. [withExact] if
/// the exact count is shown too.
String spokenEvent(EventModel event, {bool withExact = false}) => <String>[
      event.title,
      EventCount.of(event).sentence,
      if (withExact)
        if (EventCount.exactly(event) case final String exact) exact,
      longDate(eventDate(event)),
      if (event.category != 'Other') event.category,
      if (event.isPinned) 'pinned',
    ].join(', ');

/// The date of [event] in [pattern], with the year only if it could be another
/// one: "4 Jan" is the next one.
String quietDate(EventModel event, [String pattern = 'd MMM']) {
  final DateTime date = eventDate(event);
  final int ahead = DateHelpers.daysBetween(DateTime.now(), date);
  final bool isClear =
      date.year == DateTime.now().year || (ahead > 0 && ahead < 330);
  return DateFormat(isClear ? pattern : '$pattern y').format(date);
}

/// The same with what the number does not say: "since 23 Nov 2025", and the
/// exact count where the number is rounded. [withUnit] for a number that stands
/// alone: "days, 4 Jan".
String quietDetails(EventModel event, {bool withUnit = false}) {
  final EventCount count = EventCount.of(event);
  final String date = quietDate(event);
  final String unit = withUnit ? count.unit : '';
  return <String>[
    if (count.isToday)
      date
    else if (count.isPast)
      '$unit since $date'.trim()
    else ...<String>[if (withUnit) unit, date],
    if (DateHelpers.shownUnit(event) != EventCountUnit.days)
      if (EventCount.exactly(event) case final String exact) exact,
  ].join(', ');
}

/// "days", and "days since" for what is over.
String quietUnit(EventCount count) =>
    count.isPast ? '${count.unit} since' : count.unit;

/// An event that can be opened, in a shape of its own if it has a [color].
/// Screen readers hear one sentence.
class EventTap extends StatelessWidget {
  const EventTap({
    super.key,
    required this.event,
    required this.onTap,
    this.withExact = false,
    this.isOver = false,
    this.color,
    this.radius = 0,
    this.edge = BorderSide.none,
    required this.child,
  });

  final EventModel event;
  final VoidCallback onTap;
  final bool withExact;

  /// Whether taps are shown over [child], which would hide them otherwise.
  final bool isOver;
  final Color? color;
  final double radius;
  final BorderSide edge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget button(Widget? child) => Material(
          type: color == null ? MaterialType.transparency : MaterialType.canvas,
          color: color,
          clipBehavior: radius == 0 ? Clip.none : Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius), side: edge),
          child: InkWell(onTap: onTap, child: child),
        );
    return Semantics(
      container: true,
      button: true,
      label: spokenEvent(event,
          withExact: withExact ||
              DateHelpers.shownUnit(event) != EventCountUnit.days),
      excludeSemantics: true,
      onTap: onTap,
      child: isOver
          ? Stack(
              fit: StackFit.passthrough,
              children: <Widget>[child, Positioned.fill(child: button(null))],
            )
          : button(child),
    );
  }
}

/// The number of an event, or "Today". Never wider than its place.
class QuietNumber extends StatelessWidget {
  const QuietNumber(
    this.count, {
    super.key,
    required this.size,
    this.color,
    this.letterSpacing = 0,
    this.todaySize,
    this.alignment = Alignment.centerLeft,
  });

  final EventCount count;
  final double size;
  final Color? color;
  final double letterSpacing;

  /// Of the word, if it should not be as large as a number.
  final double? todaySize;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(
          count.numberText,
          // Its height is asked for a narrow place, where it would wrap.
          softWrap: false,
          // Already the largest thing around it.
          textScaler: quietScaler(context, size, 44),
          style: quietText(
            context,
            count.isToday ? todaySize ?? size : size,
            weight: FontWeight.w900,
            height: 1.05,
            letterSpacing: letterSpacing,
            color: color,
          ),
        ),
      );
}

/// The name of an event, with a small pin behind it.
class QuietName extends StatelessWidget {
  const QuietName(
    this.name, {
    super.key,
    this.isPinned = false,
    required this.size,
    this.weight = FontWeight.w600,
    this.color,
    this.maxLines,
    this.align,
  });

  final String name;
  final bool isPinned;
  final double size;
  final FontWeight weight;
  final Color? color;
  final int? maxLines;
  final TextAlign? align;

  static const IconData _pin = Icons.push_pin_rounded;

  @override
  Widget build(BuildContext context) => isPinned
      ? FirstThatFits(
          // The space does not end a line, so the pin is never alone on one.
          wanted: _text(context, '\u202F'),
          // Then a last word that only just fits would be torn apart.
          other: _text(context, ' '),
        )
      : _text(context, null);

  /// With the pin after [space], or without one. The pin is a letter here, as a
  /// line can always end before a widget.
  Widget _text(BuildContext context, String? space) => Text.rich(
        TextSpan(
          text: '$name${space ?? ''}',
          children: <InlineSpan>[
            if (space != null)
              TextSpan(
                text: String.fromCharCode(_pin.codePoint),
                semanticsLabel: '',
                style: TextStyle(
                  fontFamily: _pin.fontFamily,
                  package: _pin.fontPackage,
                  fontSize: size > 20 ? 18 : 14,
                  fontWeight: FontWeight.w400,
                  color: color ?? LookStyle.of(context).dim,
                ),
              ),
          ],
        ),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        textAlign: align,
        textScaler: quietScaler(context, size, 34),
        style: quietText(context, size,
            weight: weight, height: 1.25, color: color),
      );
}

class QuietEmoji extends StatelessWidget {
  const QuietEmoji(this.emoji, {super.key, required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Text(emoji,
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: size, height: 1.2)),
      );
}

/// What a row says about an event, between what the look puts at both sides.
/// With large text it stands below them.
class QuietRow extends StatelessWidget {
  const QuietRow(
    this.event, {
    super.key,
    required this.lead,
    required this.details,
    required this.trail,
    this.nameSize = 17,
    this.color,
    this.dim,
  });

  final EventModel event;
  final Widget lead;
  final String details;
  final Widget trail;
  final double nameSize;

  /// Of the name, and of the details, if not those of the look.
  final Color? color;
  final Color? dim;

  @override
  Widget build(BuildContext context) {
    final Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        QuietName(event.title,
            isPinned: event.isPinned, size: nameSize, color: color),
        Text(details,
            style: quietText(context, 14,
                height: 1.35, color: dim ?? LookStyle.of(context).dim)),
      ],
    );
    return isTight(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[lead, trail],
              ),
              words,
            ],
          )
        : Row(
            spacing: 14,
            children: <Widget>[lead, Expanded(child: words), trail],
          );
  }
}

/// The number at the end of a row, with its unit below it.
class QuietCount extends StatelessWidget {
  const QuietCount(this.count, {super.key, this.color});

  final EventCount count;

  /// Of the number, if not that of the look.
  final Color? color;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 136),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            QuietNumber(count,
                size: 32,
                todaySize: 22,
                color: color,
                alignment: Alignment.centerRight),
            if (!count.isToday)
              Text(quietUnit(count),
                  textAlign: TextAlign.end,
                  style: quietText(context, 12,
                      height: 1.35, color: LookStyle.of(context).dim)),
          ],
        ),
      );
}

/// Emoji, name and number in one low line, for many events on one screen.
class QuietCompactRow extends StatelessWidget {
  const QuietCompactRow(this.event,
      {super.key, this.color, required this.onTap});

  final EventModel event;

  /// Of the number, if not that of the look.
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    final Widget number = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 5,
      children: <Widget>[
        Text(count.numberText,
            style: quietText(context, count.isToday ? 17 : 20,
                weight: FontWeight.w900, height: 1.2, color: color)),
        if (!count.isToday)
          Text(quietUnit(count),
              style: quietText(context, 12, color: style.dim)),
      ],
    );
    final bool tight = isTight(context);
    final Widget name = QuietName(event.title,
        isPinned: event.isPinned, size: 16, maxLines: tight ? null : 1);
    return EventTap(
      event: event,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: style.line))),
        child: Row(
          spacing: 12,
          children: <Widget>[
            QuietEmoji(event.emoji, size: 20),
            Expanded(
              child: tight
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        name,
                        // Five digits can be too wide.
                        FittedBox(fit: BoxFit.scaleDown, child: number),
                      ],
                    )
                  : name,
            ),
            if (!tight) number,
          ],
        ),
      ),
    );
  }
}

/// Above the events or reminders of a group, with their number.
class QuietGroupTitle extends StatelessWidget {
  const QuietGroupTitle(this.title,
      {super.key, this.count, this.noun = 'event'});

  final String title;
  final int? count;

  /// What is counted, for screen readers.
  final String noun;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        header: true,
        label: <String>[
          title,
          if (count case final int count) DateHelpers.plural(count, noun),
        ].join(', '),
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(<Object>[title, if (count != null) count!].join('  '),
              style: quietText(context, 14,
                  weight: FontWeight.w500, color: LookStyle.of(context).dim)),
        ),
      );
}

