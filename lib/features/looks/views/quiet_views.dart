import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/insights_provider.dart';
import '../../habits/models/habit_model.dart';
import '../look_views.dart';
import '../pages/event_tools.dart';
import '../pages/folder_parts.dart';
import '../pages/habit_parts.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'scene_art.dart';
import 'tab_pictures.dart';

/// What the looks have in common: an event and its number are the largest
/// things on the screen, and everything else is a quiet line. Each look adds
/// its colours and fonts, and how it draws an event.
///
/// A look must override [style], [marks], [star], [eventRow], [compactRow],
/// [eventCard] and [thumbnail]. It may override [isEdgeToEdge], [art], [skyInk],
/// [dots], [dotsColor], [usualLayout] and [onlyBrightness].
abstract class QuietViews extends LookViews {
  const QuietViews();

  /// Left and right of all words, and of what has a shape of its own.
  static const double side = 24;
  static const double shapeSide = 16;

  /// The button that adds something, the sign on it, and the words that are
  /// chosen. [event] is the one whose picture is seen.
  QuietMarks marks(BuildContext context, EventModel? event);

  /// The picture with the number, and the name. Over the whole width.
  Widget star(BuildContext context, QuietStar star);

  /// Whether the picture goes up to the top of the screen.
  bool get isEdgeToEdge => false;

  /// The picture of [event], or the one for none.
  SceneArt art(BuildContext context, EventModel? event) {
    final Brightness brightness = Theme.of(context).brightness;
    return event == null
        ? SceneArt.empty(brightness, scheme: LookStyle.of(context).scheme)
        : SceneArt.of(event, brightness, LookStyle.of(context).scheme);
  }

  /// Of the words and signs in the sky of a picture that goes up to the top.
  Color skyInk(BuildContext context, EventModel? event) =>
      art(context, event).colors.ink;

  /// Where the dots below the name are, with the space beside them, and their
  /// colour if it is not that of the look.
  (Alignment, double) get dots => (Alignment.bottomLeft, side);
  Color? dotsColor(BuildContext context, EventModel? event) => null;

  Widget eventRow(BuildContext context, EventModel event, VoidCallback onTap);

  /// One low row, for many on one screen.
  Widget compactRow(BuildContext context, EventModel event, VoidCallback onTap);

  /// One of several side by side. It is as high as the highest of them.
  Widget eventCard(BuildContext context, EventModel event, VoidCallback onTap);

  @override
  Color pageColor(BuildContext context, LookPage page, {EventModel? event}) =>
      LookStyle.of(context).ground;

  @override
  Color barColor(BuildContext context, {EventModel? event}) =>
      isEdgeToEdge && event != null
          ? art(context, event).colors.sky
          : LookStyle.of(context).ground;

  @override
  bool drawsBehindStatusBar(LookPage page) => page == LookPage.today;

  /// What is left at each side of the page on a wide screen.
  static double _margin(BuildContext context, LookLayout layout) {
    final MediaQueryData media = MediaQuery.of(context);
    final double widest = layout == LookLayout.cards ? 1000 : 680;
    return math.max(
        0, (media.size.width - media.padding.horizontal - widest) / 2);
  }

  static Widget _box(Widget child, {EdgeInsets padding = EdgeInsets.zero}) =>
      SliverToBoxAdapter(child: Padding(padding: padding, child: child));

  double _scale(BuildContext context) =>
      starScale(context, sides: isEdgeToEdge ? 0 : 2 * shapeSide);

  // -------------------------------------------------------------------------
  // The main screen
  // -------------------------------------------------------------------------

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice}) {
    final List<EventModel> ahead = data.ahead.take(8).toList();
    final double margin = _margin(context, data.layout);
    final EdgeInsets sides = EdgeInsets.symmetric(horizontal: margin);
    final double top = isEdgeToEdge ? _SlimLine.heightOf(context) : 0;
    final Insight? offer =
        data.insights.where((Insight i) => i.isQuestion).firstOrNull;
    final List<Insight> facts = <Insight>[
      for (final Insight insight in data.insights)
        // Habits have their own page.
        if (insight != offer && insight.kind != InsightKind.momentum) insight,
    ];
    final Widget large = ahead.isEmpty
        ? _Nothing(
            data: data,
            onAdd: actions.addEvent,
            star: (QuietStar star) => this.star(context, star),
            art: art(context, null),
            scale: _scale(context),
            top: top,
            margin: isEdgeToEdge ? margin : 0,
          )
        : StarReel(
            events: ahead,
            star: (EventModel event) => star(
              context,
              _starOf(context, event,
                  exact: _exactly(event),
                  top: top,
                  margin: isEdgeToEdge ? margin : 0,
                  hasDots: ahead.length > 1),
            ),
            onOpen: actions.openEvent,
            dots: isEdgeToEdge ? (dots.$1, dots.$2 + margin) : dots,
            dotsColor: dotsColor(context, ahead.first),
          );
    return <Widget>[
      _SlimLine(
        today: data.today,
        side: margin + side,
        actions: data.eventCount == 0 ? null : actions,
        sky: isEdgeToEdge
            ? (EventModel? event) => (
                  behind: art(context, event).colors.sky,
                  ink: skyInk(context, event),
                )
            : null,
      ),
      _box(large, padding: isEdgeToEdge ? EdgeInsets.zero : sides),
      if (data.folders.isNotEmpty)
        _box(
          FolderRow(
              folders: data.folders,
              actions: actions,
              side: margin + shapeSide),
          padding: const EdgeInsets.only(top: 14),
        ),
      if (data.categories.length > 1)
        _box(
          _Shown(
            builder: (BuildContext context, EventModel? event) => CategoryLine(
              categories: data.categories,
              chosen: data.category,
              onChosen: actions.showCategory,
              side: margin + side,
              color: marks(context, event).chosen,
            ),
          ),
          padding: const EdgeInsets.only(top: 6),
        ),
      // One of them at a time. Both have their own space at the sides.
      if (notice != null)
        _box(notice, padding: sides)
      else if (offer != null)
        _box(
          LookNotice(
            emoji: offer.emoji,
            title: offer.title,
            text: offer.subtitle,
            closeLabel: 'No, thanks',
            onTap: insightTap(offer, actions),
            onClose: insightRefusal(offer, actions)!,
          ),
          padding: sides,
        ),
      ...eventGroups(context, data.groups, data.layout, actions.openEvent),
      if (facts.isNotEmpty)
        _box(_Facts(insights: facts, actions: actions), padding: sides),
      const SliverToBoxAdapter(child: SizedBox(height: 28)),
    ];
  }

  /// The count to the day, where the number alone says little.
  static String? _exactly(EventModel event) =>
      event.countUnit == EventCountUnit.days &&
              EventCount.of(event).number < 100
          ? null
          : EventCount.exactly(event);

  QuietStar _starOf(BuildContext context, EventModel event,
          {String? title,
          String? exact,
          double top = 0,
          double margin = 0,
          double size = 1,
          bool hasDots = false}) =>
      QuietStar(
        art: art(context, event),
        event: event,
        title: title ?? event.title,
        text: <String>[
          quietDate(event, 'EEEE d MMMM'),
          if (exact != null) exact,
        ].join('\n'),
        scale: _scale(context) * size,
        top: top,
        margin: margin,
        hasDots: hasDots,
      );

  @override
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
      LookLayout layout, ValueChanged<EventModel> onOpen) {
    final double margin = _margin(context, layout);
    return <Widget>[
      for (final EventGroup group in groups) ...<Widget>[
        _box(
          _GroupTitle(group.title, count: group.events.length),
          padding: EdgeInsets.symmetric(horizontal: margin + side),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          sliver: layout == LookLayout.cards
              ? SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: shapeSide),
                  sliver: _Cards(
                    count: group.events.length,
                    card: (BuildContext context, int i) => eventCard(context,
                        group.events[i], () => onOpen(group.events[i])),
                  ),
                )
              : SliverList.builder(
                  itemCount: group.events.length,
                  itemBuilder: (BuildContext context, int i) {
                    final EventModel event = group.events[i];
                    void open() => onOpen(event);
                    return layout == LookLayout.compact
                        ? Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: side),
                            child: compactRow(context, event, open),
                          )
                        : eventRow(context, event, open);
                  },
                ),
        ),
      ],
    ];
  }

  @override
  Widget navBar(BuildContext context,
          {required LookPage page,
          required ValueChanged<LookPage> onPage,
          required VoidCallback onAdd}) =>
      _Shown(
        builder: (BuildContext context, EventModel? event) => _NavBar(
          page: page,
          marks: marks(context, event),
          onPage: onPage,
          onAdd: onAdd,
        ),
      );

  // -------------------------------------------------------------------------
  // The other pages
  // -------------------------------------------------------------------------

  @override
  List<Widget> habits(
          BuildContext context, LookData data, LookActions actions) =>
      <Widget>[
        _box(LookWidth(
          child: _PageTop(
            title: 'Habits',
            subtitle: data.habitSummary,
            actions: <Widget>[
              if (data.habits.isNotEmpty)
                IconButton(
                  tooltip: data.fiveWeeks ? 'Show one week' : 'Show five weeks',
                  icon: Icon(data.fiveWeeks
                      ? Icons.calendar_view_week_rounded
                      : Icons.calendar_view_month_rounded),
                  onPressed: actions.toggleFiveWeeks,
                ),
            ],
          ),
        )),
        if (data.habits.isEmpty)
          _box(LookWidth(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: <Widget>[
                  Text('Small things you want to do every day.',
                      style: quietText(context, 16, height: 1.4)),
                  FilledButton(
                      onPressed: actions.addHabit,
                      child: const Text('Add a habit')),
                ],
              ),
            ),
          )),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 24),
          sliver: SliverList.builder(
            itemCount: data.habits.length,
            itemBuilder: (_, int i) {
              final HabitModel habit = data.habits[i];
              return LookWidth(
                child: _HabitRow(
                  habit: habit,
                  today: data.today,
                  fiveWeeks: data.fiveWeeks,
                  onOpen: () => actions.openHabit(habit),
                  onToggle: () => actions.toggleHabit(habit),
                ),
              );
            },
          ),
        ),
      ];

  @override
  Widget pageHeader(BuildContext context, LookPage page,
          {required String title,
          required String subtitle,
          Widget? back,
          bool isOff = false}) =>
      SafeArea(
        bottom: false,
        child: LookWidth(
            child: _PageTop(title: title, subtitle: subtitle, back: back)),
      );

  @override
  Widget habitHeader(BuildContext context, HabitModel habit,
          {required Widget back, required List<Widget> actions}) =>
      SafeArea(
        bottom: false,
        child: LookWidth(
          child: _PageTop(
              emoji: habit.emoji,
              title: habit.title,
              back: back,
              actions: actions),
        ),
      );

  @override
  Widget eventHeader(BuildContext context, EventModel event,
          {required Widget back, required List<Widget> actions}) =>
      _withButtons(
        context,
        event,
        buttons: <Widget>[back, const Spacer(), ...actions],
        star: (double top, double margin) =>
            _starOf(context, event, top: top, margin: margin),
      );

  /// The picture is smaller, to leave room for the keyboard.
  @override
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close}) {
    final Color? ink = isEdgeToEdge ? skyInk(context, draft) : null;
    return _withButtons(
      context,
      draft,
      buttons: <Widget>[
        close,
        const SizedBox(width: 2),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(draft.id.isEmpty ? 'New event' : 'Edit event',
                textScaler: quietScaler(context, 17, 28),
                style: quietText(context, 17,
                    weight: FontWeight.w600, color: ink)),
          ),
        ),
      ],
      star: (double top, double margin) => _starOf(context, draft,
          title: draft.title.trim().isEmpty ? 'Your new event' : null,
          top: top,
          margin: margin,
          size: 0.72),
    );
  }

  /// The buttons of a page above its picture, or in the sky of it.
  Widget _withButtons(BuildContext context, EventModel event,
      {required List<Widget> buttons,
      required QuietStar Function(double top, double margin) star}) {
    final double status = MediaQuery.paddingOf(context).top;
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final double margin = _margin(context, LookLayout.list);
    final Widget row = Padding(
      padding: EdgeInsets.fromLTRB(11 + margin + padding.left, status + 2,
          11 + margin + padding.right, 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _SlimLine.height - 4),
        child: Row(children: buttons),
      ),
    );
    if (!isEdgeToEdge) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          row,
          Padding(
            padding: EdgeInsets.only(
                left: margin + padding.left, right: margin + padding.right),
            child: this.star(context, star(0, 0)),
          ),
        ],
      );
    }
    final Color ink = skyInk(context, event);
    return Stack(
      children: <Widget>[
        this.star(
            context, star(status + _SlimLine.height, margin + padding.left)),
        IconButtonTheme(
          data: IconButtonThemeData(
              style: IconButton.styleFrom(foregroundColor: ink)),
          child: IconTheme.merge(data: IconThemeData(color: ink), child: row),
        ),
      ],
    );
  }
}

/// See [QuietViews.marks].
typedef QuietMarks = ({Color plus, Color onPlus, Color chosen});

/// Rebuilds when the picture of another event is seen.
class _Shown extends StatelessWidget {
  const _Shown({required this.builder});

  final Widget Function(BuildContext context, EventModel? event) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<EventModel?>(
        valueListenable: shownStar,
        builder: (BuildContext context, EventModel? event, _) =>
            builder(context, event),
      );
}

// ---------------------------------------------------------------------------
// The main screen
// ---------------------------------------------------------------------------

/// The day, the search and the menu. Stays in view, status bar included, and
/// covers what scrolls below it. Over a picture it takes no room itself.
class _SlimLine extends StatelessWidget {
  const _SlimLine({
    required this.today,
    required this.side,
    required this.actions,
    required this.sky,
  });

  final DateTime today;
  final double side;

  /// Null while there is nothing to search and to order.
  final LookActions? actions;

  /// The colours of the picture behind it, if there is one.
  final ({Color behind, Color ink}) Function(EventModel? event)? sky;

  /// Without the status bar.
  static const double height = 52;

  static double heightOf(BuildContext context) =>
      MediaQuery.paddingOf(context).top + height;

  @override
  Widget build(BuildContext context) => sky == null
      ? PinnedHeaderSliver(
          child: _line(
            context,
            behind: LookStyle.of(context).ground,
            isCovering: true,
            dim: LookStyle.of(context).dim,
            ink: LookStyle.of(context).ink,
          ),
        )
      : SliverLayoutBuilder(
          builder: (_, SliverConstraints constraints) => _Overlay(
            child: _Shown(
              builder: (BuildContext context, EventModel? event) {
                final ({Color behind, Color ink}) colors = sky!(event);
                return _line(
                  context,
                  behind: colors.behind,
                  // What hangs from the top of the picture is seen behind it.
                  isCovering: constraints.scrollOffset > 0,
                  dim: colors.ink,
                  ink: colors.ink,
                );
              },
            ),
          ),
        );

  Widget _line(BuildContext context,
          {required Color behind,
          required bool isCovering,
          required Color dim,
          required Color ink}) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(behind),
        child: Material(
          color: isCovering ? behind : behind.withValues(alpha: 0),
          child: Container(
            height: heightOf(context),
            // The signs end where the words do.
            padding: EdgeInsets.fromLTRB(
                side, MediaQuery.paddingOf(context).top, side - 13, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      DateFormat('EEEE d MMMM').format(today),
                      textScaler: quietScaler(context, 15, 24),
                      style: quietText(context, 15,
                          weight: FontWeight.w500, color: dim),
                    ),
                  ),
                ),
                if (actions case final LookActions actions) ...<Widget>[
                  IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Icons.search_rounded),
                    color: ink,
                    onPressed: actions.search,
                  ),
                  EventMenuButton(onNewFolder: actions.addFolder, color: ink),
                ],
              ],
            ),
          ),
        ),
      );
}

/// Stays at the top over what scrolls, without taking any room.
class _Overlay extends SingleChildRenderObjectWidget {
  const _Overlay({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOverlay();
}

class _RenderOverlay extends RenderSliverSingleBoxAdapter {
  @override
  void performLayout() {
    child!.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final double height = child!.size.height;
    final double seen = math.min(height, constraints.remainingPaintExtent);
    geometry = SliverGeometry(
      paintExtent: seen,
      layoutExtent: 0,
      maxPaintExtent: height,
      maxScrollObstructionExtent: height,
      hitTestExtent: seen,
      hasVisualOverflow: true,
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) => 0;
}

/// Instead of the next event.
class _Nothing extends StatefulWidget {
  const _Nothing({
    required this.data,
    required this.onAdd,
    required this.star,
    required this.art,
    required this.scale,
    required this.top,
    required this.margin,
  });

  final LookData data;
  final VoidCallback onAdd;
  final Widget Function(QuietStar star) star;
  final SceneArt art;
  final double scale;
  final double top;
  final double margin;

  @override
  State<_Nothing> createState() => _NothingState();
}

class _NothingState extends State<_Nothing> {
  @override
  void initState() {
    super.initState();
    // Not during a build, as others listen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) shownStar.value = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final LookData data = widget.data;
    final bool isFirst = data.eventCount == 0 && !data.hasEvents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        widget.star(QuietStar(
          art: widget.art,
          title: data.category != null
              ? 'Nothing coming up in ${data.category}'
              : isFirst
                  ? 'What are you looking forward to?'
                  : 'Nothing coming up',
          text: isFirst
              ? 'A birthday, a trip, or days since something that matters.'
              : null,
          // Below it there are events to see.
          scale: widget.scale * (isFirst ? 1 : 0.6),
          top: widget.top,
          margin: widget.margin,
        )),
        if (isFirst)
          Padding(
            padding: EdgeInsets.fromLTRB(widget.margin + QuietViews.side, 18,
                widget.margin + QuietViews.side, 0),
            child: FilledButton(
                onPressed: widget.onAdd, child: const Text('Add an event')),
          ),
      ],
    );
  }
}

/// Above the events of a group, with their number.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, {this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        header: true,
        label: <String>[
          title,
          if (count case final int count) DateHelpers.plural(count, 'event'),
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

/// What is worth knowing, as plain lines at the end of the page.
class _Facts extends StatelessWidget {
  const _Facts({required this.insights, required this.actions});

  final List<Insight> insights;
  final LookActions actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: QuietViews.side),
              child: _GroupTitle('Good to know'),
            ),
            for (final Insight insight in insights)
              _Fact(
                insight,
                // One that is held stays the same if a sync changes the others.
                key: ValueKey<InsightKind>(insight.kind),
                onTap: insightTap(insight, actions),
              ),
          ],
        ),
      );
}

class _Fact extends StatelessWidget {
  const _Fact(this.insight, {super.key, required this.onTap});

  final Insight insight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: QuietViews.side, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(insight.title,
                        style: quietText(context, 15,
                            weight: FontWeight.w600, height: 1.3)),
                    Text(insight.subtitle,
                        style: quietText(context, 14,
                            height: 1.35, color: LookStyle.of(context).dim)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Cards side by side, all of a row as high as the highest.
class _Cards extends StatelessWidget {
  const _Cards({required this.count, required this.card});

  final int count;
  final Widget Function(BuildContext context, int index) card;

  static const double _gap = 12;

  @override
  Widget build(BuildContext context) {
    // As much wider as the text gets, which leaves one column for very large
    // text on a phone.
    final double widest = 260 * math.max(1, textScaleOf(context));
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
        itemCount: (count / columns).ceil(),
        itemBuilder: (BuildContext context, int row) => Padding(
          padding: const EdgeInsets.only(bottom: _gap),
          child: IntrinsicHeight(
            child: Row(
              spacing: _gap,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = row * columns; i < (row + 1) * columns; i++)
                  Expanded(
                      child: i < count ? card(context, i) : const SizedBox()),
              ],
            ),
          ),
        ),
      );
}

/// The pages with their pictures and names, and the round button between them.
class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.page,
    required this.marks,
    required this.onPage,
    required this.onAdd,
  });

  final LookPage page;
  final QuietMarks marks;
  final ValueChanged<LookPage> onPage;
  final VoidCallback onAdd;

  /// A phone that lies on its side has no height to spare.
  static bool _isLow(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 480;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool isLow = _isLow(context);
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final double cutOut = math.max(padding.left, padding.right);
    return Material(
      color: style.card,
      child: DecoratedBox(
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: style.line))),
        child: SafeArea(
          top: false,
          // With the space below, the bar is 82 high.
          // A cut-out at one side does not move the button either.
          minimum: EdgeInsets.fromLTRB(cutOut, 0, cutOut, isLow ? 0 : 8),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: SizedBox(
                  height: isLow ? 58 : 74,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // Two equal halves keep the button in the middle of the
                      // screen. The longer word of a half gets more room.
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _tab(context, LookPage.today, 'Events', 1),
                            _tab(context, LookPage.habits, 'Habits', 1),
                          ],
                        ),
                      ),
                      Center(
                        child: IconButton(
                          tooltip: page == LookPage.habits
                              ? 'Add a habit'
                              : 'Add an event',
                          onPressed: onAdd,
                          icon: const Icon(Icons.add_rounded, size: 28),
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(54),
                            backgroundColor: marks.plus,
                            foregroundColor: marks.onPlus,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _tab(context, LookPage.reminders, 'Reminders', 7),
                            _tab(context, LookPage.settings, 'Settings', 6),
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

  Widget _tab(BuildContext context, LookPage page, String label, int flex) {
    final bool isOpen = page == this.page;
    final bool isLow = _isLow(context);
    return Expanded(
      flex: flex,
      child: Semantics(
        container: true,
        button: true,
        selected: isOpen,
        child: InkResponse(
          onTap: () => onPage(page),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: isLow ? 1 : 4,
                  children: <Widget>[
                    // All take the same space, so that nothing moves.
                    AnimatedScale(
                      scale: isOpen ? 1 : 0.86,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: TabPicture(page,
                          isOpen: isOpen, size: isLow ? 26 : 34),
                    ),
                    Text(label,
                        style: quietText(context, 12.5,
                            weight: isOpen ? FontWeight.w700 : FontWeight.w500,
                            color: isOpen
                                ? marks.chosen
                                : LookStyle.of(context).dim)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The other pages
// ---------------------------------------------------------------------------

/// What a page is about, with its buttons.
class _PageTop extends StatelessWidget {
  const _PageTop({
    this.emoji,
    required this.title,
    this.subtitle,
    this.back,
    this.actions = const <Widget>[],
  });

  final String? emoji;
  final String title;
  final String? subtitle;

  /// With it, all buttons stand above the title.
  final Widget? back;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (back case final Widget back)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
              child: Row(children: <Widget>[back, const Spacer(), ...actions]),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
                QuietViews.side, back == null ? 20 : 8, 11, 18),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (emoji case final String emoji)
                        QuietEmoji(emoji, size: 44),
                      Semantics(
                        header: true,
                        child: Text(title,
                            textScaler: quietScaler(context, 26, 36),
                            style: quietText(context, 26,
                                weight: FontWeight.w700, height: 1.2)),
                      ),
                      if (subtitle case final String subtitle)
                        Text(subtitle,
                            style: quietText(context, 15,
                                height: 1.4, color: LookStyle.of(context).dim)),
                    ],
                  ),
                ),
                if (back == null) ...actions else const SizedBox(width: 13),
              ],
            ),
          ),
        ],
      );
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
    final bool isDone = habit.isCheckedOn(today);
    final int streak = habit.currentStreakOn(today);
    final String? best = bestStreakText(habit, today);
    final bool tight = isTight(context);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        QuietName(habit.title, size: 17),
        Text(
            <String>[
              if (streak > 0)
                '${DateHelpers.plural(streak, 'day')} in a row'
              else if (habit.checkIns.isEmpty)
                'Start today'
              else
                'Start again today',
              if (best != null) best,
            ].join(', '),
            style: quietText(context, 14, height: 1.35, color: style.dim)),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(QuietViews.side, 12, 11, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    QuietEmoji(habit.emoji, size: 28),
                    const SizedBox(width: 14),
                    if (tight) const Spacer() else Expanded(child: words),
                    const SizedBox(width: 8),
                    Semantics(
                      container: true,
                      button: true,
                      checked: isDone,
                      label: '${habit.title}, done today',
                      child: InkResponse(
                        onTap: onToggle,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDone ? style.done : null,
                            border: Border.all(
                                color: isDone ? style.done : style.dim,
                                width: 2),
                          ),
                          child: isDone
                              ? Icon(Icons.check_rounded, color: style.onDone)
                              : null,
                        ),
                      ),
                    ),
                    HabitMenuButton(habit: habit),
                  ],
                ),
                if (tight) words,
                const SizedBox(height: 10),
                Container(
                  // On a tablet the days would be far apart.
                  constraints: const BoxConstraints(maxWidth: 480),
                  margin: const EdgeInsets.only(right: 13),
                  child: fiveWeeks
                      ? HabitWeeks(
                          habit: habit, today: today, ground: style.ground)
                      : _week(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _week(BuildContext context) => ExcludeSemantics(
        child: Row(
          children: <Widget>[
            for (int ago = 6; ago >= 0; ago--)
              Expanded(
                child: _day(
                    context, DateTime(today.year, today.month, today.day - ago),
                    isToday: ago == 0),
              ),
          ],
        ),
      );

  Widget _day(BuildContext context, DateTime day, {required bool isToday}) {
    final LookStyle style = LookStyle.of(context);
    return Column(
      children: <Widget>[
        Container(
          height: 10,
          margin: const EdgeInsets.fromLTRB(2, 0, 2, 3),
          decoration: BoxDecoration(
            color: habit.isCheckedOn(day) ? style.done : style.soft,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
        Text('MTWTFSS'[day.weekday - 1],
            style: quietText(context, 12,
                weight: isToday ? FontWeight.w700 : FontWeight.w400,
                color: isToday ? style.ink : style.dim)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// The settings
// ---------------------------------------------------------------------------

/// A look in small: the picture of its large event, and [rows] for the others.
class QuietThumbnail extends StatelessWidget {
  const QuietThumbnail(
      {super.key,
      required this.ground,
      required this.top,
      required this.rows,
      this.side = 8});

  final Color ground;
  final Widget top;
  final double side;
  final List<Widget> rows;

  /// Always the same event, by day or by night.
  static SceneArt art(Brightness brightness) =>
      SceneArt.empty(brightness, scene: Scene.birthday);

  static Widget picture(SceneArt art, {double scale = 0.36, Widget? number}) =>
      SizedBox(
        height: 74,
        width: double.infinity,
        child: ClipRect(
          child: CustomPaint(
            painter: ScenePainter(art, scale: scale, ground: 6),
            child: number,
          ),
        ),
      );

  static Widget number(LookStyle style, double size, Color color,
          [String text = '3']) =>
      Text(text,
          style: style.body(
              textStyle: TextStyle(
                  fontSize: size,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  color: color)));

  /// Stands for words.
  static Widget line(double width, Color color) => Container(
        width: width,
        height: 5,
        decoration:
            BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      );

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: ground,
        child: SizedBox(
          width: 110,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              top,
              Padding(
                padding: EdgeInsets.symmetric(horizontal: side),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: rows),
              ),
            ],
          ),
        ),
      );
}
