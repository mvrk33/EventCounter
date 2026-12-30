import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/fluent_picture.dart';
import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../look_views.dart';
import '../pages/count_in_sheet.dart';
import '../pages/look_parts.dart';
import 'event_row.dart';
import 'first_that_fits.dart';
import 'row_says.dart';
import 'scene_art.dart' show SceneArt;

export '../../../shared/widgets/fluent_picture.dart'
    show EmojiText, FluentPicture, QuietEmoji;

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
      '${DateHelpers.isUnderway(event) ? 'until ' : ''}${longDate(eventDate(event))}',
      if (ageLabel(event) case final String age) age,
      if (event.category != 'Other') event.category,
      if (event.isPinned) 'pinned',
    ].join(', ');

/// See [RowSays.noteOf]. Takes no room if there is nothing to say.
class RowNoteLine extends StatelessWidget {
  const RowNoteLine(this.event, {super.key, this.size = 13, this.color, this.align});

  final EventModel event;
  final double size;

  /// If not the quiet one of the look.
  final Color? color;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => switch (RowSays.noteOf(context, event)) {
        null => const SizedBox.shrink(),
        final String note => Text(note,
            textAlign: align,
            style: quietText(context, size,
                height: 1.35, color: color ?? LookStyle.of(context).dim)),
      };
}

/// The date of [event] in [pattern], with the year only if it could be another
/// one: "4 Jan" is the next one. "until 7 Jul" for what goes on.
String quietDate(EventModel event, [String pattern = 'd MMM']) {
  final DateTime date = eventDate(event);
  final int ahead = DateHelpers.daysBetween(DateTime.now(), date);
  final bool isClear =
      date.year == DateTime.now().year || (ahead > 0 && ahead < 330);
  return '${DateHelpers.isUnderway(event) ? 'until ' : ''}'
      '${DateFormat(isClear ? pattern : '$pattern y').format(date)}';
}

/// The same with what the number does not say: "since Sun 23 Nov 2025", and the
/// exact count where the number is rounded.
String quietDetails(EventModel event) {
  final EventCount count = EventCount.of(event);
  final String date = quietDate(event, 'EEE d MMM');
  return <String>[
    if (count.isToday)
      date
    else if (count.isPast)
      'since $date'
    else
      date,
    if (DateHelpers.shownUnit(event) != EventCountUnit.days)
      if (EventCount.exactly(event) case final String exact) exact,
  ].join(', ');
}

/// What stands below the name on the page of [event]: "Tuesday 5 January, born
/// 1967", or "2 years 8 months 23 days, since 7 April 2024".
String eventLine(EventModel event) {
  final EventCount count = EventCount.of(event);
  final DateTime date = eventDate(event);
  if (!count.isPast || count.isToday) {
    final bool hasBegun = event.recurrence == EventRecurrence.yearly &&
        knowsFirstDay(event) &&
        event.date.year < date.year;
    final String day = quietDate(event, 'EEEE d MMMM');
    return <String>[
      if (DateHelpers.isUnderway(event))
        count.isToday ? 'Its last day' : 'U${day.substring(1)}'
      else if (event.lastDay case final DateTime last)
        '$day to ${DateFormat('d MMMM').format(last)}'
      else
        day,
      if (count.isToday && ageLabel(event) != null)
        ageLabel(event)!
      else if (hasBegun)
        isBirthday(event) && !isLoss(event)
            ? 'born ${event.date.year}'
            : 'since ${event.date.year}',
      if (DateHelpers.shownUnit(event) != EventCountUnit.days)
        if (EventCount.exactly(event) case final String exact) exact,
    ].join(', ');
  }
  final String? exact = EventCount.exactly(event);
  return exact == null ||
          count.number <= 31 &&
              DateHelpers.shownUnit(event) == EventCountUnit.days
      ? 'Since ${DateFormat('EEEE d MMMM y').format(date)}'
      : '$exact, since ${DateFormat('d MMMM y').format(date)}';
}

/// "days", and "days since" for what is over.
String quietUnit(EventCount count) => count.inList;

/// An event that can be opened, in a shape of its own if it has a [color].
/// Screen readers hear one sentence. Holding it down asks how to count, which
/// they offer as an action.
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
    this.shadow = const <BoxShadow>[],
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
  final List<BoxShadow> shadow;
  final Widget child;

  Widget _lifted(Widget child) => shadow.isEmpty
      ? child
      : DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius), boxShadow: shadow),
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    // Then there is no unit.
    final bool isToday = EventCount.of(event).isToday;
    final String? note = RowSays.noteOf(context, event);
    void change() => showCountInSheet(context, eventId: event.id);
    Widget button(Widget? child) => _lifted(Material(
          type: color == null ? MaterialType.transparency : MaterialType.canvas,
          color: color,
          clipBehavior: radius == 0 ? Clip.none : Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius), side: edge),
          child: InkWell(
              onTap: onTap,
              onLongPress: isToday ? null : change,
              child: child),
        ));
    return Semantics(
      container: true,
      button: true,
      label: <String>[
        spokenEvent(event,
            withExact: withExact ||
                DateHelpers.shownUnit(event) != EventCountUnit.days),
        if (note != null) note,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        if (!isToday)
          const CustomSemanticsAction(label: 'Count in another unit'): change,
      },
      child: isOver
          ? Stack(
              fit: StackFit.passthrough,
              children: <Widget>[child, Positioned.fill(child: button(null))],
            )
          : button(child),
    );
  }
}

/// The number of an event in a row, or what stands for it: a tap asks how to
/// count, instead of opening the event. At least 48 in both directions. Screen
/// readers have the action of [EventTap].
class NumberTap extends StatelessWidget {
  const NumberTap(this.event,
      {super.key, this.alignment = Alignment.center, required this.child});

  final EventModel event;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Widget box = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: Align(
          alignment: alignment,
          widthFactor: 1,
          heightFactor: 1,
          child: child),
    );
    return EventCount.of(event).isToday
        ? box
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showCountInSheet(context, eventId: event.id),
            child: box,
          );
  }
}

/// The number of an event, or "Today". Never wider than its place.
class QuietNumber extends StatelessWidget {
  const QuietNumber(
    this.count, {
    super.key,
    this.text,
    required this.size,
    this.color,
    this.letterSpacing = 0,
    this.todaySize,
    this.alignment = Alignment.centerLeft,
  });

  final EventCount count;

  /// Instead of the number of [count].
  final String? text;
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
          text ?? count.numberText,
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

/// The picture of an event in a list, with a medal on it if it is a milestone.
class EventEmoji extends StatelessWidget {
  const EventEmoji(this.event, {super.key, required this.size});

  final EventModel event;
  final double size;

  @override
  Widget build(BuildContext context) => isMilestone(event) && !isCalm(event)
      ? Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            QuietEmoji(shownEmoji(event), size: size),
            Positioned(
              right: -0.2 * size,
              bottom: -0.12 * size,
              child: FluentPicture(
                  SceneArt.medal, math.max(15, size * 0.68)),
            ),
          ],
        )
      : QuietEmoji(shownEmoji(event), size: size);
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
  });

  final EventModel event;
  final Widget lead;
  final String details;
  final Widget trail;

  @override
  Widget build(BuildContext context) {
    final Widget words = RowWords(event, details: details);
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
    final bool tight = isTight(context);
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
          Flexible(
            child: Text(quietUnit(count),
                style: quietText(context, 12, height: 1.2, color: style.dim)),
          ),
      ],
    );
    final Widget name = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        RowName(event.title,
            isPinned: event.isPinned, size: 16, maxLines: tight ? null : 1),
        RowNoteLine(event),
      ],
    );
    return EventTap(
      event: event,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          spacing: 12,
          children: <Widget>[
            EventEmoji(event, size: 20),
            Expanded(
              child: tight
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        name,
                        NumberTap(event,
                            alignment: Alignment.centerLeft, child: number),
                      ],
                    )
                  : name,
            ),
            // An exact count is long, but the name needs the room too.
            if (!tight)
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: count.rest.isEmpty ? 160 : 132),
                child: NumberTap(event,
                    alignment: Alignment.centerRight, child: number),
              ),
          ],
        ),
      ),
    );
  }
}

/// Above the events or reminders of a group.
class QuietGroupTitle extends StatelessWidget {
  const QuietGroupTitle(this.title,
      {super.key,
      this.count,
      this.noun = 'event',
      this.padding = const EdgeInsets.only(top: 16, bottom: 10)});

  final String title;

  /// How many there are, and of what: only screen readers say it.
  final int? count;
  final String noun;
  final EdgeInsets padding;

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
          padding: padding,
          child: Text(title,
              textScaler: quietScaler(context, 18, 30),
              style: quietText(context, 18,
                  weight: FontWeight.w700, height: 1.25)),
        ),
      );
}

