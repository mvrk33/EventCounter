import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/insights_provider.dart';
import '../../habits/models/habit_model.dart';
import '../look.dart';
import '../look_views.dart';
import '../pages/folder_parts.dart';
import '../pages/habit_parts.dart';
import '../pages/look_parts.dart';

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
      {Widget? notice, LookTools? tools}) {
    final EventModel? next = data.next;
    return <Widget>[
      _box(
        const EdgeInsets.fromLTRB(18, 4, 6, 4),
        _PageHeader(
          title: DateFormat('EEEE d MMM').format(data.today),
          summary: data.eventSummary,
          actions: actions,
        ),
      ),
      if (tools != null)
        PinnedHeaderSliver(
          // Covers what scrolls below it, and shows the taps on its buttons.
          child: Material(
            color: pageColor(context, LookPage.today),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 6, 8),
              child: tools.bar,
            ),
          ),
        ),
      if (tools?.filter case final Widget filter)
        _box(const EdgeInsets.only(bottom: 12), filter),
      // Brings its own space at the sides.
      if (notice != null) SliverToBoxAdapter(child: notice),
      if (data.habits.isNotEmpty)
        _box(_sides, _HabitDots(data: data, onToggle: actions.toggleHabit)),
      _box(
        _sides,
        next != null
            ? InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => actions.openEvent(next),
                child: _CalendarPage(
                    event: next, exactly: EventCount.exactly(next)),
              )
            : _Empty(
                title: data.category != null
                    ? 'Nothing coming up in ${data.category}'
                    : data.hasEvents
                        ? 'Nothing coming up'
                        : 'What are you looking forward to?',
                onAdd: actions.addEvent,
              ),
      ),
      if (data.folders.isNotEmpty)
        _box(const EdgeInsets.only(top: 14),
            folderRow(context, data.folders, actions)),
      if (data.insights.isNotEmpty)
        _box(_sides, _InsightRow(insights: data.insights, actions: actions)),
      ...eventGroups(context, data.groups, data.layout, actions.openEvent),
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ];
  }

  @override
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
          LookLayout layout, ValueChanged<EventModel> onOpen) =>
      <Widget>[
        for (final EventGroup group in groups) ...<Widget>[
          _box(_sides, _GroupTitle(group)),
          SliverPadding(
            padding: _sides,
            sliver: layout == LookLayout.cards
                ? _EventCards(events: group.events, onOpen: onOpen)
                : SliverList.builder(
                    itemCount: group.events.length,
                    itemBuilder: (_, int i) => _EventRow(
                      event: group.events[i],
                      isCompact: layout == LookLayout.compact,
                      onTap: () => onOpen(group.events[i]),
                    ),
                  ),
          ),
        ],
      ];

  static const EdgeInsets _sides = EdgeInsets.symmetric(horizontal: 18);

  static Widget _box(EdgeInsets padding, Widget child) =>
      SliverToBoxAdapter(child: Padding(padding: padding, child: child));

  @override
  List<Widget> habits(
      BuildContext context, LookData data, LookActions actions) {
    return <Widget>[
      _box(
        const EdgeInsets.fromLTRB(18, 4, 6, 8),
        _PageHeader(
          title: 'Habits',
          summary: data.habitSummary,
          actions: actions,
          button: data.habits.isEmpty
              ? null
              : IconButton(
                  tooltip: data.fiveWeeks ? 'Show one week' : 'Show five weeks',
                  icon: Icon(data.fiveWeeks
                      ? Icons.calendar_view_week_rounded
                      : Icons.calendar_view_month_rounded),
                  onPressed: actions.toggleFiveWeeks,
                ),
        ),
      ),
      if (data.habits.isEmpty)
        _box(
          _sides,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Small things you want to do every day.',
                  style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton(
                  onPressed: actions.addHabit,
                  child: const Text('Add a habit')),
            ],
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        sliver: SliverList.builder(
          itemCount: data.habits.length,
          itemBuilder: (_, int i) {
            final HabitModel habit = data.habits[i];
            return _HabitRow(
              habit: habit,
              today: data.today,
              fiveWeeks: data.fiveWeeks,
              onOpen: () => actions.openHabit(habit),
              onToggle: () => actions.toggleHabit(habit),
            );
          },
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

/// What a page is about, with its buttons at the right.
class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.summary,
    required this.actions,
    this.button,
  });

  final String title;
  final String? summary;
  final LookActions actions;

  /// Beside the one for the reminders.
  final Widget? button;

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title,
                    style: CalendarViews._heading(
                        textStyle: TextStyle(
                            fontSize: 23, color: LookStyle.of(context).ink))),
                if (summary case final String summary) _Summary(summary),
              ],
            ),
          ),
          if (button case final Widget button) button,
          IconButton(
            tooltip: 'Reminders',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: actions.openReminders,
          ),
        ],
      );
}

/// Above the events of a group, with their number.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.group);

  final EventGroup group;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final int count = group.events.length;
    return Semantics(
      header: true,
      label: '${group.title}, ${DateHelpers.plural(count, 'event')}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Flexible(
              child: Text(group.title,
                  style: CalendarViews._heading(
                      textStyle: TextStyle(fontSize: 18, color: style.ink))),
            ),
            const SizedBox(width: 8),
            Text('$count',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: style.dim)),
          ],
        ),
      ),
    );
  }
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
            // As much wider as the text gets.
            final double width = insights.length == 1
                ? constraints.maxWidth
                : math.min(228 * textScaleOf(context), constraints.maxWidth);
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
                          onTap: insightTap(insight, actions),
                          onRefuse: insightRefusal(insight, actions),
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
  const _InsightCard(
      {required this.insight, required this.onTap, this.onRefuse});

  final Insight insight;
  final VoidCallback? onTap;
  final VoidCallback? onRefuse;

  static IconData _icon(InsightKind kind) => switch (kind) {
        InsightKind.comingUp => Icons.event_rounded,
        InsightKind.folder => Icons.folder_outlined,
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
                if (onRefuse case final VoidCallback onRefuse)
                  RefuseButton(onPressed: onRefuse)
                else if (opens) ...<Widget>[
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
  const _Tile({required this.event, this.isSmall = false});

  final EventModel event;
  final bool isSmall;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      width: isSmall ? 34 : 50,
      height: isSmall ? 37 : 54,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: style.card,
        borderRadius: BorderRadius.circular(isSmall ? 9 : 12),
        border: Border.all(color: style.line),
      ),
      child: Column(
        children: <Widget>[
          Container(height: isSmall ? 8 : 12, color: readableEventColor(event)),
          Expanded(
            child: Center(
              child: Text(event.emoji,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: isSmall ? 16 : 23)),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.isCompact,
    required this.onTap,
  });

  final EventModel event;

  /// For many events on one screen.
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final EventCount count = EventCount.of(event);
    final bool tight = isTight(context);
    final String details = <String>[
      shortDate(eventDate(event)),
      if (!isCompact)
        ...eventExtras(event)
      else if (event.category != 'Other')
        event.category,
      if (event.isPinned) 'pinned',
    ].join(' · ');
    final List<Widget> number = <Widget>[
      Text(
        count.numberText,
        style: CalendarViews._heading(
            textStyle: TextStyle(
                fontSize: isCompact
                    ? 18
                    : count.isToday
                        ? 20
                        : 28,
                height: 1.1,
                color: style.ink)),
      ),
      if (!count.isToday) Text(count.phrase, style: _small(style)),
    ];
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(vertical: isCompact ? 4 : 11),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: style.line))),
          child: Row(
            crossAxisAlignment:
                tight ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: <Widget>[
              _Tile(event: event, isSmall: isCompact),
              SizedBox(width: isCompact ? 11 : 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(event.title,
                        maxLines: isCompact ? 2 : null,
                        overflow: isCompact ? TextOverflow.ellipsis : null,
                        style: text.titleMedium?.copyWith(
                            fontSize: isCompact ? 15 : null,
                            height: isCompact ? 1.25 : null,
                            fontWeight: FontWeight.w600)),
                    Text(details,
                        style: isCompact
                            ? _small(style)
                            : text.bodyMedium?.copyWith(color: style.dim)),
                    if (tight)
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: number,
                      ),
                  ],
                ),
              ),
              if (!tight) ...<Widget>[
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: number,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static TextStyle _small(LookStyle style) =>
      CalendarViews._body(textStyle: TextStyle(fontSize: 13, color: style.dim));
}

/// Small calendar pages side by side, all of a row as high as the highest.
class _EventCards extends StatelessWidget {
  const _EventCards({required this.events, required this.onOpen});

  final List<EventModel> events;
  final ValueChanged<EventModel> onOpen;

  static const double _gap = 12;

  @override
  Widget build(BuildContext context) {
    // As much wider as the text gets, which leaves one column for very large
    // text on a phone.
    final double widest = 220 * math.max(1, textScaleOf(context));
    int shown = 0;
    late Widget rows;
    return SliverLayoutBuilder(
      builder: (_, SliverConstraints constraints) {
        final int columns =
            ((constraints.crossAxisExtent + _gap) / (widest + _gap)).ceil();
        // Called for every step of scrolling: the same widget again keeps the
        // cards from being built again.
        if (columns != shown) {
          shown = columns;
          rows = _rows(columns);
        }
        return rows;
      },
    );
  }

  Widget _rows(int columns) => SliverList.builder(
        itemCount: (events.length / columns).ceil(),
        itemBuilder: (_, int row) => Padding(
          padding: const EdgeInsets.only(bottom: _gap),
          child: IntrinsicHeight(
            child: Row(
              spacing: _gap,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = row * columns; i < (row + 1) * columns; i++)
                  Expanded(
                    child: i < events.length
                        ? _EventCard(
                            event: events[i], onTap: () => onOpen(events[i]))
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// A small page of the calendar, in the colour of the event.
class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.onTap});

  final EventModel event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: style.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: style.line),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                color: readableEventColor(event),
                padding: const EdgeInsets.fromLTRB(12, 5, 12, 6),
                child: Row(
                  children: <Widget>[
                    Text(event.emoji,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(fontSize: 19)),
                    const Spacer(),
                    if (event.isPinned)
                      const Icon(Icons.push_pin_rounded,
                          size: 18,
                          color: Colors.white,
                          semanticLabel: 'Pinned'),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
                child: Column(
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        count.numberText,
                        style: CalendarViews._heading(
                          textStyle: TextStyle(
                              fontSize: 42, height: 1.15, color: style.ink),
                        ),
                      ),
                    ),
                    if (!count.isToday)
                      Text(count.phrase,
                          textAlign: TextAlign.center,
                          style: _EventRow._small(style)),
                    const SizedBox(height: 8),
                    Text(event.title,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                        <String>[
                          shortDate(eventDate(event)),
                          ...eventExtras(event),
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        style: _EventRow._small(style)),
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
    required this.fiveWeeks,
    required this.onOpen,
    required this.onToggle,
  });

  final HabitModel habit;
  final DateTime today;
  final bool fiveWeeks;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final bool done = habit.isCheckedOn(today);
    final int streak = habit.currentStreakOn(today);
    final String? best = bestStreakText(habit, today);
    final bool tight = isTight(context);
    final Widget name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(habit.title,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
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
            style: text.bodyMedium?.copyWith(color: style.dim)),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: style.line))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(habit.emoji, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: 13),
                  if (tight) const Spacer() else Expanded(child: name),
                  const SizedBox(width: 10),
                  Semantics(
                    container: true,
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
                  HabitMenuButton(habit: habit),
                ],
              ),
              if (tight) name,
              const SizedBox(height: 8),
              // On a tablet the days would be far apart.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: fiveWeeks
                    ? HabitWeeks(
                        habit: habit, today: today, ground: style.ground)
                    : _week(style),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _week(LookStyle style) => ExcludeSemantics(
        child: Row(
          children: <Widget>[
            for (final DateTime day in DateHelpers.lastNDays(7))
              Expanded(
                child: _day(style, day, DateHelpers.sameDay(day, today)),
              ),
          ],
        ),
      );

  Widget _day(LookStyle style, DateTime day, bool isToday) {
    final TextStyle letter = _EventRow._small(style);
    return Column(
      children: <Widget>[
        Container(
          height: 20,
          margin: const EdgeInsets.symmetric(horizontal: 2.5),
          decoration: BoxDecoration(
            color: habit.isCheckedOn(day) ? style.done : style.soft,
            borderRadius: BorderRadius.circular(7),
            border: isToday ? Border.all(color: style.ink, width: 2) : null,
          ),
        ),
        Text('MTWTFSS'[day.weekday - 1],
            style: isToday
                ? letter.copyWith(color: style.ink, fontWeight: FontWeight.w800)
                : letter),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.onAdd});

  final String title;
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
          Text(title,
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
