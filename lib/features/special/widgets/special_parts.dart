import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/event_form_page.dart' show LookChoice;
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/pages/search_page.dart';
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../great_day_events.dart';
import '../great_day_words.dart';
import '../my_days.dart';
import '../pages/great_day_page.dart';
import '../waiting_days.dart';
import 'night_sky.dart';

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context)
        .push<T>(MaterialPageRoute<T>(builder: (_) => page));

/// A page about special days: the way back, its title and what scrolls below.
class SpecialPage extends StatelessWidget {
  const SpecialPage({
    super.key,
    required this.title,
    this.hasSearch = false,
    this.controller,
    this.bottom,
    required this.slivers,
  });

  final String title;

  /// A button for the search of the app, which finds great days too.
  final bool hasSearch;
  final ScrollController? controller;
  final Widget? bottom;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(style.ground),
      child: Scaffold(
        backgroundColor: style.ground,
        appBar: AppBar(
          backgroundColor: style.ground,
          toolbarHeight: 64,
          titleSpacing: Navigator.canPop(context) ? 0 : 20,
          leadingWidth: 72,
          automaticallyImplyLeading: false,
          leading: Navigator.canPop(context)
              ? const Center(child: RoundGround(child: BackButton()))
              : null,
          // Some titles are longer than a small phone is wide.
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.4),
                style: style.heading(
                    textStyle: TextStyle(fontSize: 24, color: style.ink))),
          ),
          actions: <Widget>[
            if (hasSearch)
              RoundGround(
                child: IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => openPage<void>(context, const SearchPage()),
                ),
              ),
            const SizedBox(width: 13),
          ],
        ),
        bottomNavigationBar: bottom,
        body: SafeArea(
          bottom: false,
          child: CustomScrollView(
            controller: controller,
            slivers: <Widget>[
              const SliverToBoxAdapter(child: SizedBox(height: 4)),
              ...slivers,
              SliverToBoxAdapter(
                child:
                    SizedBox(height: 28 + MediaQuery.paddingOf(context).bottom),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [child] in the middle of a wide screen, with the space of all cards beside it.
class SpecialBox extends StatelessWidget {
  const SpecialBox({super.key, this.below = 10, required this.child});

  final double below;
  final Widget child;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              LookCard.side, 0, LookCard.side, below),
          child: child,
        ),
      );
}

Widget specialSliver(Widget child, {double below = 10}) => SliverToBoxAdapter(
    child: SpecialBox(below: below, child: child));

/// Above a part of a page.
class SpecialTitle extends StatelessWidget {
  const SpecialTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(LookCard.side + 4, 0, 20, 0),
          child: QuietGroupTitle(title),
        ),
      );
}

/// A quiet line in the middle of a page.
class SpecialNote extends StatelessWidget {
  const SpecialNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 4, 28, 12),
          child: Text(text,
              textAlign: TextAlign.center,
              style: quietText(context, 14,
                  height: 1.35, color: LookStyle.of(context).dim)),
        ),
      );
}

/// Choices in one line that scrolls sideways.
class ChoiceLine<T> extends StatelessWidget {
  const ChoiceLine({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  final List<(T value, String label)> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(LookCard.side, 0, LookCard.side, 10),
          child: Row(
            spacing: 8,
            children: <Widget>[
              for (final (T value, String label) in choices)
                LookChoice(
                  label: label,
                  selected: value == chosen,
                  onTap: () => onChosen(value),
                ),
            ],
          ),
        ),
      );
}

/// A white card of its own for one line of a page.
class SpecialCard extends StatelessWidget {
  const SpecialCard({
    super.key,
    this.onTap,
    this.isChosen = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    required this.child,
  });

  final VoidCallback? onTap;
  final bool isChosen;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    const double radius = 20;
    final BoxDecoration box = style.boxOf(radius);
    return DecoratedBox(
      decoration: isChosen
          ? box.copyWith(
              border: Border.all(
                  color: readableOn(style.card, style.accent), width: 2))
          : box,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// How much smaller [text] has to be for its longest word to fit into [width], at
/// most 1. "Pushkaravahini" must not go on in the next line.
double fitOfWords(BuildContext context, String text, TextStyle style,
    TextScaler scaler, double width) {
  double longest = 0;
  for (final String word in text.split(' ')) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
          text: word, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    longest = math.max(longest, painter.width);
    painter.dispose();
  }
  // Letters are not placed at whole pixels.
  return longest <= width ? 1 : math.max(0.5, (width - 1) / longest);
}

/// A title whose letters are smaller where its longest word would be broken.
class WholeWords extends StatelessWidget {
  const WholeWords(this.text,
      {super.key, required this.style, required this.largest});

  final String text;
  final TextStyle style;

  /// As in [quietScaler].
  final double largest;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final TextScaler scaler =
              quietScaler(context, style.fontSize!, largest);
          final double fit =
              fitOfWords(context, text, style, scaler, box.maxWidth);
          return Text(text,
              textScaler: scaler,
              style: fit == 1
                  ? style
                  : style.copyWith(fontSize: style.fontSize! * fit));
        },
      );
}

/// A picture on a soft tile in its colour.
class SpecialTile extends StatelessWidget {
  const SpecialTile(this.picture, {super.key, required this.color, this.child});

  final String picture;
  final Color color;

  /// Instead of [picture].
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(style.card, color, style.isDark ? 0.4 : 0.15),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child ?? FluentPicture(picture, 31),
    );
  }
}

/// A line with a picture, two texts and something at its end, which stands below
/// them with large text.
class SpecialRow extends StatelessWidget {
  const SpecialRow({
    super.key,
    required this.lead,
    required this.title,
    this.text,
    this.note,
    this.end,
  });

  final Widget lead;
  final String title;
  final String? text;

  /// Behind [text], in the accent.
  final String? note;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        WholeWords(title,
            largest: 30,
            style: quietText(context, 16,
                weight: FontWeight.w700, height: 1.3)),
        if (text != null || note != null)
          Text.rich(
            TextSpan(children: <InlineSpan>[
              if (text case final String text)
                TextSpan(text: note == null ? text : '$text. '),
              if (note case final String note)
                TextSpan(
                    text: note,
                    style: quietText(context, 13.5,
                        weight: FontWeight.w700,
                        color: readableOn(style.card, style.accent,
                            contrast: 4.5))),
            ]),
            style: quietText(context, 13.5, height: 1.35, color: style.dim),
          ),
      ],
    );
    if (isTight(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              lead,
              if (end case final Widget end) Flexible(child: end),
            ],
          ),
          words,
        ],
      );
    }
    return Row(
      spacing: 12,
      children: <Widget>[
        lead,
        Expanded(child: words),
        if (end case final Widget end) end,
      ],
    );
  }
}

/// How many days are left, with their unit below.
class DaysLeft extends StatelessWidget {
  const DaysLeft(this.day,
      {super.key, required this.color, this.size = 23, this.isAtStart = false});

  final GreatDay day;

  /// Of the number and of the unit. Null for the colour of [day] on a card.
  final Color? color;
  final double size;

  /// Whether it stands at the left.
  final bool isAtStart;

  @override
  Widget build(BuildContext context) => Consumer(
        builder: (BuildContext context, WidgetRef ref, _) {
          final LookStyle style = LookStyle.of(context);
          final (:String number, :String unit) =
              countTo(day, ref.watch(todayProvider));
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: isAtStart
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: <Widget>[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(number,
                      softWrap: false,
                      textScaler: quietScaler(context, size, 40),
                      style: quietText(context,
                          int.tryParse(number) == null ? size * 0.75 : size,
                          weight: FontWeight.w700,
                          height: 1.15,
                          color: color ??
                              readableOn(style.card, colourOf(day),
                                  contrast: 4.5))),
                ),
                if (unit.isNotEmpty)
                  Text(unit,
                      style: quietText(context, 13,
                          height: 1.2, color: color ?? style.dim)),
              ],
            ),
          );
        },
      );
}

/// A great day in a list.
class GreatDayRow extends StatelessWidget {
  const GreatDayRow(this.day,
      {super.key, this.title, this.text, this.note});

  final GreatDay day;

  /// Instead of its name.
  final String? title;
  final String? text;
  final String? note;

  @override
  Widget build(BuildContext context) => SpecialCard(
        onTap: () => openGreatDay(context, day),
        child: SpecialRow(
          lead: SpecialTile(day.picture,
              color: colourOf(day),
              child: isEclipse(day) && day.series.contains('sun')
                  ? const CustomPaint(
                      size: Size.square(28), painter: EclipsePainter())
                  : null),
          title: title ?? day.name,
          text: text ??
              '${whenInYear(day)}${day.isOfficial ? '' : ', expected'}',
          note: note,
          end: DaysLeft(day, color: null),
        ),
      );
}

/// Adds a great day as an event, or opens the event that is there already. One
/// whose day is not known can only be waited for.
class AddDayButton extends ConsumerWidget {
  const AddDayButton(this.day, {super.key});

  final GreatDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EventModel? added = ref.watch(addedDaysProvider).of(day);
    final bool isKnown = day.isExact || added != null;
    // What is over without a day that is known.
    if (!isKnown && lastDayOf(day).isBefore(ref.watch(todayProvider))) {
      return const SizedBox.shrink();
    }
    final bool isOn = isKnown
        ? added != null
        : ref.watch(waitedForProvider).contains(day.id);
    void tap() =>
        isKnown ? _tap(context, added) : toggleWaiting(context, day);
    return Semantics(
      label: switch ((isKnown, isOn)) {
        (true, false) => 'Add ${day.name}',
        (true, true) => '${day.name} is added. Open it',
        (false, false) => 'Tell me when the day of ${day.name} is known',
        (false, true) => 'Waiting for the day of ${day.name}. Stop waiting',
      },
      button: true,
      excludeSemantics: true,
      onTap: tap,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor:
              isOn ? Colors.white.withValues(alpha: 0.2) : Colors.white,
          foregroundColor: isOn ? Colors.white : const Color(0xFF1C1714),
          minimumSize: const Size(80, 38),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          textStyle: quietText(context, 14, weight: FontWeight.w600),
        ),
        onPressed: tap,
        icon: Icon(
            isOn
                ? Icons.check_rounded
                : isKnown
                    ? Icons.add_rounded
                    : Icons.notifications_none_rounded,
            size: 18),
        label: Text(switch ((isKnown, isOn)) {
          (true, false) => 'Add',
          (true, true) => 'Added',
          (false, false) => 'Tell me',
          (false, true) => 'Waiting',
        }),
      ),
    );
  }

  void _tap(BuildContext context, EventModel? added) => added == null
      ? addGreatDay(context, day)
      : Navigator.of(context).push(MaterialPageRoute<void>(
          settings: RouteSettings(name: EventPage.routeOf(added.id)),
          builder: (_) => EventPage(id: added.id)));
}

/// What stands for a great day on its large card.
Widget artOf(GreatDay day) => isPushkaralu(day)
    ? const SizedBox(
        width: 74,
        height: 52,
        child: Stack(children: <Widget>[
          Positioned(left: 0, bottom: 0, child: FluentPicture('diya_lamp', 28)),
          Positioned(right: 0, top: 4, child: FluentPicture('diya_lamp', 40)),
        ]),
      )
    : isEclipse(day) && day.series.contains('sun')
        ? const CustomPaint(size: Size.square(60), painter: EclipsePainter())
        : FluentPicture(day.picture, 56, isOnColour: true);

/// A great day on a large card in its colour, with a button that adds it.
class GreatDayCard extends StatelessWidget {
  const GreatDayCard(this.day,
      {super.key,
      this.title,
      this.about,
      this.mine,
      this.opens = true,
      this.hasStatus = false});

  final GreatDay day;

  /// Instead of its name.
  final String? title;

  /// Below the title: "on the Ganga".
  final String? about;

  /// The own day it falls on, which is said then.
  final MyDay? mine;

  /// Whether a tap opens the page about it.
  final bool opens;

  /// Whether it says "Official" too, and not only "Expected".
  final bool hasStatus;

  @override
  Widget build(BuildContext context) {
    final Color color = cardColour(colourOf(day));
    final bool tight = isTight(context);
    final bool isSky = day.kind == FactKind.sky;
    final bool hasToran =
        day.kind == FactKind.festival && day.group == FestivalGroup.telugu;
    Widget white(String text, double size,
            {FontWeight weight = FontWeight.w400}) =>
        Text(text,
            textScaler: quietScaler(context, size, 34),
            style: quietText(context, size,
                weight: weight, height: 1.3, color: Colors.white));
    final TextStyle nameStyle = quietText(context, 19,
        weight: FontWeight.w700, height: 1.3, color: Colors.white);
    final Widget name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        WholeWords(title ?? day.name, largest: 34, style: nameStyle),
        if (about case final String about) white(about, 14),
      ],
    );
    final String status = hasStatus || !day.isOfficial ? statusOf(day) : '';
    final Widget when = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        white(whenOf(day), 14.5, weight: FontWeight.w600),
        white(
            <String>[
              if (status.isNotEmpty) status,
              if (mine case final MyDay mine)
                onWhoseDay(mine)
              else if (!hasStatus)
                whyOf(day)
              else if (day.last case final DateTime last)
                'last in ${last.year}',
            ].join(hasStatus ? ', ' : '. '),
            13),
      ],
    );
    final Widget left = 
        DaysLeft(day, color: Colors.white, size: 31, isAtStart: tight);
    return WaveCard(
      color: color,
      radius: 24,
      margin: EdgeInsets.zero,
      onTap: opens ? () => openGreatDay(context, day) : null,
      child: Stack(
        children: <Widget>[
          if (isSky)
            const Positioned.fill(
                child: CustomPaint(painter: StarsPainter(seed: 31, count: 40))),
          if (isPushkaralu(day))
            const Positioned.fill(
              child: CustomPaint(
                  painter: WaterPainter(
                      <Color>[Color(0xFF0A5D7D), Color(0xFF084B66)])),
            ),
          if (isKumbh(day))
            const Positioned.fill(
              child: CustomPaint(
                  painter:
                      WaterPainter(<Color>[Color(0x33000000)], top: 0.7)),
            ),
          if (hasToran)
            const Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 50,
                child: CustomPaint(painter: ToranPainter())),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 142),
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, hasToran ? 52 : 14, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 12,
                children: tight
                    ? <Widget>[
                        Align(alignment: Alignment.centerLeft, child: left),
                        name,
                        when,
                        Align(
                            alignment: Alignment.centerLeft,
                            child: AddDayButton(day)),
                      ]
                    : <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: <Widget>[
                            Expanded(
                              child: hasToran
                                  ? name
                                  : LayoutBuilder(
                                      builder: (BuildContext context,
                                              BoxConstraints box) =>
                                          Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        spacing: 8,
                                        children: <Widget>[
                                          Expanded(child: name),
                                          // Only beside a name that has room.
                                          if (fitOfWords(
                                                  context,
                                                  title ?? day.name,
                                                  nameStyle,
                                                  quietScaler(context, 19, 34),
                                                  box.maxWidth - 82) ==
                                              1)
                                            artOf(day),
                                        ],
                                      ),
                                    ),
                            ),
                            left,
                          ],
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          spacing: 8,
                          children: <Widget>[
                            Expanded(child: when),
                            AddDayButton(day),
                          ],
                        ),
                      ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
