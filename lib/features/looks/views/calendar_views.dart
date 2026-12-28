import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/insights_provider.dart';
import '../../habits/models/habit_model.dart';
import '../look.dart';
import '../look_views.dart';

/// A wall calendar: the next event is a page of it, the others smaller ones.
class CalendarViews extends LookViews {
  const CalendarViews();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.plusJakartaSans, textStyle,
          weight: FontWeight.w800, letterSpacing: -0.3);
  static TextStyle _body({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.plusJakartaSans, textStyle);

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFF1F2F8),
    ink: Color(0xFF171A2E),
    dim: Color(0xFF555B75),
    line: Color(0xFFDFE1EC),
    accent: Color(0xFF1E2A78),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF1E2A78),
    done: Color(0xFF0A6F6A),
    onDone: Color(0xFFFFFFFF),
    doneSoft: Color(0xFFD3F2EE),
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
  );

  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF12142A),
    card: Color(0xFF1C1F3D),
    soft: Color(0xFF2A2E55),
    ink: Color(0xFFE9EAF6),
    dim: Color(0xFFB0B5D0),
    line: Color(0xFF343963),
    accent: Color(0xFFB9C3FF),
    onAccent: Color(0xFF141A4C),
    link: Color(0xFFB9C3FF),
    done: Color(0xFF5FD3CB),
    onDone: Color(0xFF12142A),
    doneSoft: Color(0xFF123F42),
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
  );

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  Color pageColor(BuildContext context, LookPage page, {EventModel? event}) =>
      LookStyle.of(context).ground;

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice}) {
    final LookStyle style = LookStyle.of(context);
    final EventModel? next = data.next;
    final String? summary = data.eventSummary;
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        sliver: SliverList.list(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        DateFormat('EEEE d MMM').format(data.today),
                        style: style.heading(
                            textStyle:
                                TextStyle(fontSize: 23, color: style.ink)),
                      ),
                      if (summary != null) ...<Widget>[
                        _Summary(summary),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Search events',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: actions.search,
                ),
              ],
            ),
            if (notice != null) notice,
            if (data.habits.isNotEmpty)
              _HabitDots(data: data, onToggle: actions.toggleHabit),
            if (next != null)
              InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => actions.openEvent(next),
                child: _CalendarPage(
                    event: next, exactly: EventCount.exactly(next)),
              )
            else
              _Empty(hasPast: data.past.isNotEmpty, onAdd: actions.addEvent),
            if (data.insights.isNotEmpty)
              _InsightRow(insights: data.insights, actions: actions),
            if (data.coming.isNotEmpty) const _Title('Coming up'),
            for (final EventModel event in data.coming)
              _EventRow(event: event, onTap: () => actions.openEvent(event)),
            if (data.past.isNotEmpty) const _Title('Days since'),
            for (final EventModel event in data.past)
              _EventRow(event: event, onTap: () => actions.openEvent(event)),
          ],
        ),
      ),
    ];
  }

  @override
  List<Widget> habits(
      BuildContext context, LookData data, LookActions actions) {
    final LookStyle style = LookStyle.of(context);
    final String? summary = data.habitSummary;
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        sliver: SliverList.list(
          children: <Widget>[
            Text('Habits',
                style: style.heading(
                    textStyle: TextStyle(fontSize: 23, color: style.ink))),
            if (summary != null) _Summary(summary),
            const SizedBox(height: 8),
            if (data.habits.isEmpty) ...<Widget>[
              Text('Small things you want to do every day.',
                  style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton(
                  onPressed: actions.addHabit,
                  child: const Text('Add a habit')),
            ],
            for (final HabitModel habit in data.habits)
              _HabitRow(
                habit: habit,
                today: data.today,
                onOpen: () => actions.openHabit(habit),
                onToggle: () => actions.toggleHabit(habit),
              ),
          ],
        ),
      ),
    ];
  }

  @override
  Widget eventHeader(BuildContext context, EventModel event,
      {required Widget back, required List<Widget> actions}) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
        child: Column(
          children: <Widget>[
            Row(children: <Widget>[back, const Spacer(), ...actions]),
            _CalendarPage(event: event),
          ],
        ),
      ),
    );
  }

  @override
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close}) {
    final LookStyle style = LookStyle.of(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 20, 14),
        child: Row(
          children: <Widget>[
            close,
            const SizedBox(width: 4),
            Expanded(
              child: Text(draft.id.isEmpty ? 'New event' : 'Edit event',
                  style: style.heading(
                      textStyle: TextStyle(fontSize: 23, color: style.ink))),
            ),
            _Tile(event: draft),
          ],
        ),
      ),
    );
  }

  @override
  Widget navBar(BuildContext context,
      {required int tab,
      required ValueChanged<int> onTab,
      required VoidCallback onAdd}) {
    final LookStyle style = LookStyle.of(context);
    Widget item(int index, IconData icon, String label) {
      final bool selected = tab == index;
      final Color color = selected ? style.link : style.dim;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkResponse(
            onTap: () => onTab(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, color: color),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _body(
                      textStyle: TextStyle(
                        fontSize: 13,
                        color: color,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.ground,
        border: Border(top: BorderSide(color: style.line)),
      ),
      child: SafeArea(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Row(
            children: <Widget>[
              item(0, Icons.calendar_today_outlined, 'Today'),
              item(1, Icons.check_rounded, 'Habits'),
              Expanded(
                child: Center(
                  heightFactor: 1,
                  child: IconButton.filled(
                    tooltip: tab == 1 ? 'Add a habit' : 'Add an event',
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_rounded, size: 28),
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(54),
                      backgroundColor: style.accent,
                      foregroundColor: style.onAccent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                    ),
                  ),
                ),
              ),
              item(2, Icons.tune_rounded, 'Settings'),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) {
    Widget line(double width, Color color) => Container(
        width: width,
        height: 6,
        margin: const EdgeInsets.only(bottom: 5),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(3)));
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            line(44, const Color(0xFF171A2E)),
            const SizedBox(height: 3),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFDFE1EC)),
              ),
              child: Column(
                children: <Widget>[
                  const ColoredBox(
                      color: Color(0xFFC42F45),
                      child: SizedBox(height: 15, width: double.infinity)),
                  Text('5',
                      style: _heading(
                          textStyle: const TextStyle(
                              fontSize: 42,
                              height: 1.3,
                              color: Color(0xFF171A2E)))),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final int color in <int>[0xFF6A45B0, 0xFF0A6F6A, 0xFF1E2A78])
              Row(children: <Widget>[
                Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.only(right: 7, bottom: 6),
                    decoration: BoxDecoration(
                        color: Color(color),
                        borderRadius: BorderRadius.circular(4))),
                line(36, const Color(0xFFDFE1EC)),
              ]),
          ],
        ),
      ),
    );
  }
}

/// The colour of an event, dark enough for white text.
Color readableEventColor(EventModel event) {
  Color color = Color(event.color).withValues(alpha: 1);
  while (1.05 / (color.computeLuminance() + 0.05) < 4.5) {
    color = Color.lerp(color, Colors.black, 0.08)!;
  }
  return color;
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 2),
        child: Text(text,
            style: CalendarViews._heading(
                textStyle:
                    TextStyle(fontSize: 18, color: LookStyle.of(context).ink))),
      );
}

/// The numbers of a page in one line, below its heading.
class _Summary extends StatelessWidget {
  const _Summary(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: Theme.of(context)
          .textTheme
          .bodyMedium
          ?.copyWith(color: LookStyle.of(context).dim));
}

/// A calendar page: a band with the name, and the number below.
class _CalendarPage extends StatelessWidget {
  const _CalendarPage({required this.event, this.exactly});

  final EventModel event;

  /// The count to the day, if it should be shown.
  final String? exactly;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: style.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: style.line),
      ),
      child: Column(
        children: <Widget>[
          Container(
            color: readableEventColor(event),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 13),
            child: Row(
              children: <Widget>[
                Text(event.emoji, style: const TextStyle(fontSize: 19)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(event.title,
                      style: CalendarViews._heading(
                          textStyle: const TextStyle(
                              fontSize: 18, color: Colors.white))),
                ),
                if (event.isPinned)
                  const Icon(Icons.push_pin_rounded,
                      size: 18, color: Colors.white, semanticLabel: 'Pinned'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
            child: Column(
              children: <Widget>[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count.numberText,
                    textScaler: TextScaler.noScaling,
                    style: CalendarViews._heading(
                      textStyle: TextStyle(
                          fontSize: count.isToday ? 64 : 92,
                          height: 1.15,
                          color: style.ink),
                    ),
                  ),
                ),
                Text(
                  count.isToday
                      ? longDate(eventDate(event))
                      : '${count.unit} ${count.isPast ? 'since' : 'until'} '
                          '${longDate(eventDate(event))}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(color: style.dim, fontWeight: FontWeight.w600),
                ),
                if (exactly != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    exactly!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: style.dim),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What is worth knowing today, as small cards side by side.
class _InsightRow extends StatelessWidget {
  const _InsightRow({required this.insights, required this.actions});

  final List<Insight> insights;
  final LookActions actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // As much wider as text of this size gets: Android enlarges large
            // values less.
            final double scale =
                MediaQuery.textScalerOf(context).scale(14) / 14;
            final double width = insights.length == 1
                ? constraints.maxWidth
                : math.min(228 * scale, constraints.maxWidth);
            return SingleChildScrollView(
              // Without it, the place in the page would be used here as well.
              key: const PageStorageKey<String>('insights'),
              scrollDirection: Axis.horizontal,
              // The cards may go up to the edge of the screen.
              clipBehavior: Clip.none,
              child: IntrinsicHeight(
                child: Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final Insight insight in insights)
                      SizedBox(
                        // A card that is held stays the same one if a sync
                        // changes the others.
                        key: ValueKey<InsightKind>(insight.kind),
                        width: width,
                        child: _InsightCard(
                          insight: insight,
                          onTap: switch (insight) {
                            Insight(:final EventModel event) => () =>
                                actions.openEvent(event),
                            Insight(:final HabitModel habit) => () =>
                                actions.openHabit(habit),
                            _ => null,
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );
}

/// A page that can be opened, or a plain note if there is no [onTap].
class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.insight, required this.onTap});

  final Insight insight;
  final VoidCallback? onTap;

  static IconData _icon(InsightKind kind) => switch (kind) {
        InsightKind.comingUp => Icons.event_rounded,
        InsightKind.busyDay => Icons.calendar_month_outlined,
        InsightKind.momentum => Icons.local_fire_department_outlined,
        InsightKind.milestone => Icons.emoji_events_outlined,
        InsightKind.balance => Icons.pie_chart_outline_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final String? emoji = insight.emoji;
    final bool opens = onTap != null;
    return Semantics(
      container: true,
      button: opens,
      child: Material(
        color: opens ? style.card : style.soft.withValues(alpha: 0.6),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: opens ? BorderSide(color: style.line) : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 12),
            child: Row(
              children: <Widget>[
                ExcludeSemantics(
                  child: emoji == null
                      ? Icon(_icon(insight.kind), color: style.link)
                      : Text(emoji,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(fontSize: 23)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(insight.title,
                          style: text.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      Text(insight.subtitle,
                          style: text.bodyMedium?.copyWith(color: style.dim)),
                    ],
                  ),
                ),
                if (opens) ...<Widget>[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 20, color: style.dim),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small calendar page with the emoji on it.
class _Tile extends StatelessWidget {
  const _Tile({required this.event});

  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      width: 50,
      height: 54,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: style.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: style.line),
      ),
      child: Column(
        children: <Widget>[
          Container(height: 12, color: readableEventColor(event)),
          Expanded(
            child: Center(
              child: Text(event.emoji,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 23)),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});

  final EventModel event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final EventCount count = EventCount.of(event);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: style.line))),
        child: Row(
          children: <Widget>[
            _Tile(event: event),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(event.title,
                      style: text.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  Text(
                      '${shortDate(eventDate(event))}'
                      '${event.isPinned ? ', pinned' : ''}',
                      style: text.bodyMedium?.copyWith(color: style.dim)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  count.numberText,
                  style: CalendarViews._heading(
                      textStyle: TextStyle(
                          fontSize: count.isToday ? 20 : 28,
                          height: 1.1,
                          color: style.ink)),
                ),
                if (!count.isToday) Text(count.phrase, style: _small(style)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static TextStyle _small(LookStyle style) =>
      CalendarViews._body(textStyle: TextStyle(fontSize: 13, color: style.dim));
}

/// Today's habits as round buttons, ticked with one tap.
class _HabitDots extends StatelessWidget {
  const _HabitDots({required this.data, required this.onToggle});

  final LookData data;
  final ValueChanged<HabitModel> onToggle;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final int done = data.doneToday;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 14),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          for (final HabitModel habit in data.habits)
            _dot(style, habit, habit.isCheckedOn(data.today)),
          Text(
            done == data.habits.length
                ? 'All done today'
                : '$done of ${data.habits.length} done',
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: style.dim, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _dot(LookStyle style, HabitModel habit, bool done) {
    return Semantics(
      button: true,
      checked: done,
      label: habit.title,
      excludeSemantics: true,
      onTap: () => onToggle(habit),
      child: InkResponse(
        onTap: () => onToggle(habit),
        child: SizedBox.square(
          dimension: 60,
          child: Stack(
            children: <Widget>[
              Container(
                margin: const EdgeInsets.all(1),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? style.doneSoft : null,
                  border: Border.all(
                      color: done ? style.done : style.line, width: 2),
                ),
                child: Text(habit.emoji,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 25)),
              ),
              if (done)
                Align(
                  alignment: Alignment.bottomRight,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: style.done,
                    child: Icon(Icons.check_rounded,
                        size: 16, color: style.onDone),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.habit,
    required this.today,
    required this.onOpen,
    required this.onToggle,
  });

  final HabitModel habit;
  final DateTime today;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final bool done = habit.isCheckedOn(today);
    final int streak = habit.currentStreakOn(today);
    final String? best = bestStreakText(habit, today);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: style.line))),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: <Widget>[
                        Text(habit.emoji, style: const TextStyle(fontSize: 28)),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(habit.title,
                                  style: text.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600)),
                              Text(
                                  <String>[
                                    if (streak > 0)
                                      '$streak-day streak'
                                    else if (habit.checkIns.isEmpty)
                                      'Start today'
                                    else
                                      'Start again today',
                                    if (best != null) best,
                                  ].join(' · '),
                                  style: text.bodyMedium
                                      ?.copyWith(color: style.dim)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                checked: done,
                label: '${habit.title}, done today',
                child: InkResponse(
                  onTap: onToggle,
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? style.done : null,
                      border: Border.all(
                          color: done ? style.done : style.dim, width: 2),
                    ),
                    child: done
                        ? Icon(Icons.check_rounded, color: style.onDone)
                        : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Row(
              children: <Widget>[
                for (final DateTime day in DateHelpers.lastNDays(7))
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        Container(
                          height: 20,
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          decoration: BoxDecoration(
                            color: habit.isCheckedOn(day)
                                ? style.done
                                : style.soft,
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                        Text('MTWTFSS'[day.weekday - 1],
                            style: _EventRow._small(style)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.hasPast, required this.onAdd});

  final bool hasPast;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: style.cardBox,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
              hasPast
                  ? 'Nothing coming up'
                  : 'What are you looking forward to?',
              textAlign: TextAlign.center,
              style: CalendarViews._heading(
                  textStyle: TextStyle(fontSize: 21, color: style.ink))),
          const SizedBox(height: 6),
          Text('A birthday, a trip, or days since something that matters.',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: style.dim)),
          const SizedBox(height: 18),
          FilledButton(onPressed: onAdd, child: const Text('Add an event')),
        ],
      ),
    );
  }
}
