import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/insights_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../../habits/models/habit_model.dart';
import '../look.dart';
import '../look_views.dart';
import '../pages/folder_parts.dart';
import '../pages/habit_parts.dart';
import '../pages/look_parts.dart';
import 'desk_art.dart';

/// The little desk counter: every event is a small clock on a wooden shelf.
/// Wood is only where something stands on it, and yellow only where something
/// is added, is today, or is the app itself.
class DeskViews extends LookViews {
  const DeskViews();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.rubik, textStyle,
          weight: FontWeight.w700, letterSpacing: 0);
  static TextStyle _body({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.rubik, textStyle, letterSpacing: 0);

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFF6F8F6),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFE4EBE8),
    ink: Color(0xFF1F2528),
    dim: Color(0xFF4B585B),
    line: Color(0xFFC6D0CD),
    accent: Color(0xFF23434A),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF17606E),
    done: Color(0xFF1F7A4D),
    onDone: Color(0xFFFFFFFF),
    doneSoft: Color(0xFFD3EADD),
    cardRadius: 10,
    buttonRadius: 10,
    heading: _heading,
    body: _body,
    box: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: Color(0xFFC6D0CD), width: 1.5))),
    fieldLine: Color(0xFF6F7E80),
    sideSpace: 20,
    error: Color(0xFFA9341F),
  );

  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF151A1B),
    card: Color(0xFF1E2527),
    soft: Color(0xFF2A3335),
    ink: Color(0xFFEEF0ED),
    dim: Color(0xFFAAB6B6),
    line: Color(0xFF384446),
    accent: Color(0xFFBFDAD8),
    onAccent: Color(0xFF13282B),
    link: Color(0xFF7FC4D1),
    done: Color(0xFF5CC08A),
    onDone: Color(0xFF0E1A14),
    doneSoft: Color(0xFF1D3B2C),
    cardRadius: 10,
    buttonRadius: 10,
    heading: _heading,
    body: _body,
    box: BoxDecoration(
        border:
            Border(bottom: BorderSide(color: Color(0xFF384446), width: 1.5))),
    fieldLine: Color(0xFF7E8D8F),
    sideSpace: 20,
    error: Color(0xFFFFB0A0),
  );

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  List<LookPage> get pages => const <LookPage>[
        LookPage.today,
        LookPage.habits,
        LookPage.reminders,
        LookPage.settings,
      ];

  @override
  Color pageColor(BuildContext context, LookPage page, {EventModel? event}) =>
      LookStyle.of(context).ground;

  @override
  Color barColor(BuildContext context) => DeskColors.of(context).wall;

  /// The wall goes up to the top.
  @override
  bool drawsBehindStatusBar(LookPage page) => true;

  @override
  Color habitColor(BuildContext context, HabitModel habit) =>
      ClockColors.of(habit.color, Theme.of(context).brightness).body;

  // -------------------------------------------------------------------------
  // The board
  // -------------------------------------------------------------------------

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice, LookTools? tools}) {
    final _Desk desk = _Desk.of(context);
    final List<EventGroup> groups = data.groups;
    final Widget? extras = data.habits.isEmpty && data.insights.isEmpty
        ? null
        : SliverToBoxAdapter(
            child: _Extras(data: data, actions: actions, side: desk.side));
    // With little height the events come first.
    final bool isExtrasLate = desk.isLow && groups.isNotEmpty;
    return <Widget>[
      const _StatusBar(),
      SliverToBoxAdapter(
          child: _BoardTop(data: data, actions: actions, desk: desk)),
      if (data.folders.isNotEmpty)
        SliverToBoxAdapter(child: folderRow(context, data.folders, actions)),
      if (data.next == null)
        SliverToBoxAdapter(
            child: _Nothing(data: data, onAdd: actions.addEvent)),
      if (notice != null)
        SliverToBoxAdapter(
          child: Padding(
            // It has the usual space at the sides itself.
            padding: EdgeInsets.fromLTRB(desk.side - 20, 10, desk.side - 20, 0),
            child: notice,
          ),
        ),
      if (tools != null) ...<Widget>[
        _Tools(tools: tools, desk: desk),
        if (tools.filter case final Widget filter when !desk.isOneRow)
          SliverToBoxAdapter(child: filter),
      ],
      if (extras != null && !isExtrasLate) extras,
      for (final (int i, EventGroup group) in groups.indexed) ...<Widget>[
        ...eventGroups(
            context, <EventGroup>[group], data.layout, actions.openEvent),
        if (extras != null && isExtrasLate && i == 0) extras,
      ],
      if (groups.fold(0, (int sum, EventGroup g) => sum + g.events.length) >= 4)
        _padded(
          desk,
          const Padding(
            padding: EdgeInsets.only(top: 22),
            child: DeskShelf.row(
                child: Center(child: ClockWithEyes(DeskEyes.up, width: 84))),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ];
  }

  @override
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
      LookLayout layout, ValueChanged<EventModel> onOpen) {
    final _Desk desk = _Desk.of(context);
    return <Widget>[
      for (final EventGroup group in groups) ...<Widget>[
        _padded(desk, _GroupTitle(group, isLow: desk.isLow)),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: desk.side),
          sliver: layout == LookLayout.cards
              ? _EventCards(events: group.events, onOpen: onOpen)
              : _EventRows(
                  events: group.events,
                  isCompact: layout == LookLayout.compact,
                  hasColumns: desk.hasColumns,
                  onOpen: onOpen,
                ),
        ),
      ],
    ];
  }

  @override
  Widget folderRow(BuildContext context, List<FolderSummary> folders,
          LookActions actions) =>
      _Drawers(
          folders: folders, actions: actions, side: _Desk.of(context).side);

  static Widget _padded(_Desk desk, Widget child) => SliverToBoxAdapter(
        child: Padding(
            padding: EdgeInsets.symmetric(horizontal: desk.side), child: child),
      );

  // -------------------------------------------------------------------------
  // Habits
  // -------------------------------------------------------------------------

  @override
  List<Widget> habits(
      BuildContext context, LookData data, LookActions actions) {
    final bool isAllDone =
        data.habits.isNotEmpty && data.doneToday == data.habits.length;
    return <Widget>[
      const _StatusBar(),
      SliverToBoxAdapter(
        child: _PageTop(
          title: 'Habits',
          subtitle: data.habitSummary,
          eyes: isAllDone ? DeskEyes.smiling : DeskEyes.down,
          eyesWidth: 82,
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
        SliverToBoxAdapter(
          child: LookWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text('Small things you want to do every day.',
                      style: _text(context, 16, height: 1.4)),
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: actions.addHabit,
                      child: const Text('Add a habit')),
                ],
              ),
            ),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.only(bottom: 24),
        sliver: SliverList.builder(
          itemCount: data.habits.length,
          itemBuilder: (_, int i) {
            final HabitModel habit = data.habits[i];
            return LookWidth(
              child: Padding(
                padding: const EdgeInsets.only(
                    left: 20, right: 20 - _HabitRow._overEdge),
                child: _HabitRow(
                  habit: habit,
                  today: data.today,
                  fiveWeeks: data.fiveWeeks,
                  color: habitColor(context, habit),
                  onOpen: () => actions.openHabit(habit),
                  onToggle: () => actions.toggleHabit(habit),
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  // -------------------------------------------------------------------------
  // The tops of the other pages
  // -------------------------------------------------------------------------

  @override
  Widget pageHeader(BuildContext context, LookPage page,
          {required String title,
          required String subtitle,
          Widget? back,
          bool isOff = false}) =>
      _PageTop(
        title: title,
        subtitle: subtitle,
        back: back,
        hasStatusBar: true,
        eyes: isOff ? DeskEyes.closed : DeskEyes.straight,
        eyesWidth: 88,
      );

  @override
  Widget eventHeader(BuildContext context, EventModel event,
          {required Widget back, required List<Widget> actions}) =>
      _Wall(
        hasStatusBar: true,
        child: Column(
          children: <Widget>[
            _Buttons(back: back, actions: actions),
            Padding(
              padding: _besideWheel,
              child: LargeClock(event),
            ),
          ],
        ),
      );

  @override
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close}) {
    final bool tight = isTight(context);
    final Widget title =
        _Title(draft.id.isEmpty ? 'New event' : 'Edit event', 23, largest: 36);
    final Widget clock =
        ClockPair(ClockFace.of(draft), draft.emoji, scale: tight ? 1.4 : 1);
    if (tight) {
      return _Wall(
        hasStatusBar: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Row(
                spacing: 4,
                children: <Widget>[close, Expanded(child: title)],
              ),
              const SizedBox(height: 12),
              clock,
            ],
          ),
        ),
      );
    }
    return _Wall(
      hasStatusBar: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 20, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Padding(padding: const EdgeInsets.only(bottom: 10), child: close),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                  padding: const EdgeInsets.only(bottom: 21), child: title),
            ),
            clock,
          ],
        ),
      ),
    );
  }

  @override
  Widget habitHeader(BuildContext context, HabitModel habit,
      {required Widget back, required List<Widget> actions}) {
    final bool tight = isTight(context);
    final Widget title = _Title(habit.title, 23, largest: 36);
    final Widget clock = ClockPair(
        ClockFace.streak(habit.currentStreakOn(DateTime.now()), habit.color),
        habit.emoji,
        scale: tight ? 1.4 : 1);
    return _Wall(
      hasStatusBar: true,
      child: Column(
        children: <Widget>[
          _Buttons(back: back, actions: actions),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: tight
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: <Widget>[
                      SizedBox(width: double.infinity, child: title),
                      clock,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 14,
                    children: <Widget>[
                      clock,
                      Expanded(
                        child: Padding(
                            padding: const EdgeInsets.only(bottom: 21),
                            child: title),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget folderHeader(BuildContext context, FolderSummary folder,
          {required Widget back, required List<Widget> actions}) =>
      _OpenDrawer(folder: folder, back: back, actions: actions);

  @override
  Widget folderFormHeader(BuildContext context, Folder draft,
      {required String title, required Widget close}) {
    final bool tight = isTight(context);
    return _Wall(
      hasStatusBar: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 20, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Padding(padding: const EdgeInsets.only(bottom: 10), child: close),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                  padding: const EdgeInsets.only(bottom: 21),
                  child: _Title(title, 23, largest: 36)),
            ),
            if (!tight) ...<Widget>[
              const SizedBox(width: 12),
              SmallDrawer(draft.emoji, draft.color),
            ],
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // The search
  // -------------------------------------------------------------------------

  @override
  Widget searchRow(BuildContext context, EventModel event, String text,
          VoidCallback onTap) =>
      LookWidth(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _CompactRow(event: event, details: text, onTap: onTap),
        ),
      );

  @override
  Widget emptyPicture(BuildContext context) => const SizedBox(
        width: 272,
        child: DeskShelf.row(
            child: Center(child: ClockWithEyes(DeskEyes.sideways, width: 160))),
      );

  // -------------------------------------------------------------------------
  // The bar and the picture for the settings
  // -------------------------------------------------------------------------

  @override
  Widget navBar(BuildContext context,
          {required int tab,
          required ValueChanged<int> onTab,
          required VoidCallback onAdd}) =>
      _NavBar(
        page: pages[tab],
        onPage: (LookPage page) => onTab(pages.indexOf(page)),
        onAdd: onAdd,
      );

  @override
  Widget thumbnail(BuildContext context) => const DeskThumbnail();
}

/// What the measures of the main screen depend on.
@immutable
class _Desk {
  const _Desk._({
    required this.width,
    required this.isLow,
    required this.textScale,
  });

  factory _Desk.of(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    return _Desk._(
      width: media.size.width - media.padding.horizontal,
      isLow: media.size.height < 480,
      textScale: textScaleOf(context),
    );
  }

  final double width;

  /// A phone that is turned.
  final bool isLow;

  final double textScale;

  /// Left and right of everything, so that it is at most 1000 wide with them.
  double get side => math.max(20, (width - 1000) / 2 + 20);

  /// Whether the greeting stands beside the large clock.
  bool get isBeside => width >= (isLow ? 560 : 840);

  /// Whether the categories stand beside the search.
  bool get isOneRow => width >= 600 * math.max(1, textScale);

  /// Whether two events stand side by side in a list. Each has at least the
  /// width of a small phone.
  bool get hasColumns =>
      (width - 2 * side - 24) / 2 >= 280 * math.max(1, textScale);
}

TextStyle _text(BuildContext context, double size,
    {double? height, FontWeight weight = FontWeight.w400, Color? color}) {
  final LookStyle style = LookStyle.of(context);
  return style.body(
      textStyle: TextStyle(
          fontSize: size,
          height: height,
          fontWeight: weight,
          color: color ?? style.ink));
}

/// Around the large clock, whose wheel is outside of it.
const EdgeInsets _besideWheel = EdgeInsets.fromLTRB(20, 1, 27, 0);

/// The title of a page. Stops growing at [largest]: more would only break the
/// words.
class _Title extends StatelessWidget {
  const _Title(this.text, this.size, {this.largest = 40});

  final String text;
  final double size;
  final double largest;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      header: true,
      child: Text(
        text,
        textScaler: MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: largest / size),
        style: style.heading(
            textStyle:
                TextStyle(fontSize: size, height: 1.15, color: style.ink)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The wall
// ---------------------------------------------------------------------------

/// Stays in view while a page scrolls below the status bar.
class _StatusBar extends StatelessWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context) => PinnedHeaderSliver(
        child: ColoredBox(
          color: DeskColors.of(context).wall,
          child: SizedBox(
              height: MediaQuery.paddingOf(context).top,
              width: double.infinity),
        ),
      );
}

/// The top of a page: what stands on the wide shelf in front of the wall. Both
/// go to the edges of the screen.
class _Wall extends StatelessWidget {
  const _Wall({
    this.hasStatusBar = false,
    this.isWide = false,
    required this.child,
  });

  /// Whether the status bar is part of it.
  final bool hasStatusBar;

  /// Whether [child] takes care of its width itself.
  final bool isWide;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: DeskColors.of(context).wall,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          // From below, so that an emoji is drawn in front of the shelf.
          verticalDirection: VerticalDirection.up,
          children: <Widget>[
            MediaQuery.sizeOf(context).height < 480
                ? const DeskShelf.low()
                : const DeskShelf.wide(),
            IconButtonTheme(
              data: IconButtonThemeData(
                  style: IconButton.styleFrom(
                      foregroundColor: LookStyle.of(context).ink)),
              child: SafeArea(
                top: hasStatusBar,
                bottom: false,
                child: isWide ? child : LookWidth(child: child),
              ),
            ),
          ],
        ),
      );
}

/// The buttons at the top of a page.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.back, this.actions = const <Widget>[]});

  final Widget back;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
        child: Row(children: <Widget>[back, const Spacer(), ...actions]),
      );
}

/// The top of a page that is about no event: its title, and the clock with
/// eyes.
class _PageTop extends StatelessWidget {
  const _PageTop({
    required this.title,
    required this.subtitle,
    required this.eyes,
    required this.eyesWidth,
    this.hasStatusBar = false,
    this.back,
    this.button,
  });

  final String title;
  final String? subtitle;
  final DeskEyes eyes;
  final double eyesWidth;
  final bool hasStatusBar;
  final Widget? back;

  /// Beside the clock.
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final bool tight = isTight(context);
    final bool isLow = MediaQuery.sizeOf(context).height < 480;
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: <Widget>[
        _Title(title, 28),
        if (subtitle case final String subtitle)
          Text(subtitle,
              style: _text(context, 15,
                  height: 1.3, color: LookStyle.of(context).dim)),
      ],
    );
    return _Wall(
      hasStatusBar: hasStatusBar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (back case final Widget back) _Buttons(back: back),
          Padding(
            // The wheel of the clock is outside of it.
            padding: const EdgeInsets.only(left: 20, right: 24),
            child: tight
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: 8),
                      words,
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          if (button case final Widget button)
                            Transform.translate(
                                offset: const Offset(-12, -10), child: button),
                          const Spacer(),
                          ClockWithEyes(eyes, width: isLow ? 82 : 104),
                        ],
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 8,
                    children: <Widget>[
                      Expanded(
                        child: Padding(
                          padding: isLow
                              ? const EdgeInsets.only(top: 6, bottom: 8)
                              : const EdgeInsets.only(top: 10, bottom: 16),
                          child: words,
                        ),
                      ),
                      if (button case final Widget button)
                        Padding(
                            padding: EdgeInsets.only(bottom: isLow ? 4 : 10),
                            child: button),
                      ClockWithEyes(eyes, width: isLow ? 72 : eyesWidth),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// How the day begins and ends.
String deskGreeting(int hour) => switch (hour) {
      < 5 => 'Late hours.',
      < 12 => 'Rise & shine.',
      < 17 => 'Keep going.',
      _ => 'Wind down.',
    };

/// The day, the time, and the next event.
class _BoardTop extends StatelessWidget {
  const _BoardTop({
    required this.data,
    required this.actions,
    required this.desk,
  });

  final LookData data;
  final LookActions actions;
  final _Desk desk;

  /// The greeting and how many events there are, in one line or two.
  Widget _summary(BuildContext context, double size) {
    final TextStyle style =
        _text(context, size, height: 1.3, color: LookStyle.of(context).dim);
    return Wrap(
      spacing: 4,
      children: <Widget>[
        EveryMinute(
          builder: (_, DateTime time) =>
              Text(deskGreeting(time.hour), style: style),
        ),
        if (data.eventSummary case final String events)
          Text(events, style: style),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final String day = DateFormat('EEEE d MMM').format(data.today);
    final EventModel? next = data.next;
    if (desk.isBeside) {
      return _Wall(
        isWide: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(desk.side, 0, desk.side + 7, 0),
          child: Row(
            spacing: desk.isLow ? 18 : 24,
            // The clock stands on the shelf, however high the words are.
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              SizedBox(
                width: desk.isLow ? 176 : 270,
                child: Padding(
                  padding: EdgeInsets.only(
                      top: desk.isLow ? 2 : 20, bottom: desk.isLow ? 1 : 46),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _Title(day, desk.isLow ? 21 : 28,
                          largest: desk.isLow ? 28 : 40),
                      SizedBox(height: desk.isLow ? 2 : 4),
                      _summary(context, desk.isLow ? 14 : 15),
                      SizedBox(height: desk.isLow ? 8 : 16),
                      LiveClock(scale: desk.isLow ? 1 : 1.5),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: desk.isLow ? 0 : 5),
                  child: next == null
                      ? Center(
                          heightFactor: 1,
                          child: ClockWithEyes(DeskEyes.down,
                              width: desk.isLow ? 110 : 190),
                        )
                      : Center(
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 660),
                            child: _large(next),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final bool isNarrow = desk.width < 360 * math.max(1, desk.textScale);
    final Widget words = isTight(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _Title(day, 28),
              const SizedBox(height: 4),
              _summary(context, 15),
              const SizedBox(height: 12),
              const LiveClock(scale: 1.4),
            ],
          )
        : isNarrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: <Widget>[
                  _Title(day, 28),
                  Row(
                    spacing: 10,
                    children: <Widget>[
                      Expanded(child: _summary(context, 15)),
                      const LiveClock(),
                    ],
                  ),
                ],
              )
            : Row(
                spacing: 12,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: <Widget>[
                        // "Wednesday" is a little smaller rather than broken.
                        FittedBox(
                            fit: BoxFit.scaleDown, child: _Title(day, 28)),
                        _summary(context, 15),
                      ],
                    ),
                  ),
                  const LiveClock(),
                ],
              );
    final double height = MediaQuery.sizeOf(context).height;
    return _Wall(
      isWide: true,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: SizedBox(width: double.infinity, child: words),
          ),
          if (next != null)
            Padding(
              padding: _besideWheel,
              child: _large(next),
            )
          else ...<Widget>[
            // On a first start there is room, but the button should be seen.
            SizedBox(
                height: data.hasEvents ? 16 : (height - 823).clamp(16, 92)),
            ClockWithEyes(DeskEyes.down,
                width: data.hasEvents || height < 640 ? 160 : 236),
          ],
        ],
      ),
    );
  }

  Widget _large(EventModel next) =>
      LargeClock(next, showExact: true, onTap: () => actions.openEvent(next));
}

/// Below the wall, if nothing is ahead.
class _Nothing extends StatelessWidget {
  const _Nothing({required this.data, required this.onAdd});

  final LookData data;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool isFirst = data.eventCount == 0 && !data.hasEvents;
    return LookWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, isFirst ? 26 : 16, 20, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              data.category != null
                  ? 'Nothing coming up in ${data.category}'
                  : isFirst
                      ? 'What are you looking forward to?'
                      : 'Nothing coming up',
              textAlign: TextAlign.center,
              style: style.heading(
                  textStyle:
                      TextStyle(fontSize: 21, height: 1.25, color: style.ink)),
            ),
            if (isFirst) ...<Widget>[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'A birthday, a trip, or days since something that matters.',
                  textAlign: TextAlign.center,
                  style: _text(context, 16, height: 1.35, color: style.dim),
                ),
              ),
              const SizedBox(height: 22),
              FilledButton(onPressed: onAdd, child: const Text('Add an event')),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Folders
// ---------------------------------------------------------------------------

/// The folders are the drawers of the desk, right under the wide shelf. The
/// wood goes on where there are no more of them.
class _Drawers extends StatelessWidget {
  const _Drawers({
    required this.folders,
    required this.actions,
    required this.side,
  });

  final List<FolderSummary> folders;
  final LookActions actions;
  final double side;

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    final DeskColors desk = DeskColors.of(context);
    final Color ink = LookStyle.of(context).ink;
    // The gap behind a drawer is the edge of the wood.
    Widget face({required VoidCallback onTap, required Widget child}) =>
        DecoratedBox(
          decoration: BoxDecoration(
            border:
                Border(right: BorderSide(color: desk.woodEdge, width: _gap)),
          ),
          child: DeskTap(
            onTap: onTap,
            radius: 0,
            isBehind: true,
            child: Padding(
              padding: const EdgeInsets.only(right: _gap),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: child,
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: desk.wood,
        border: Border(bottom: BorderSide(color: desk.woodEdge, width: _gap)),
      ),
      child: FolderRow(
        folders: folders,
        actions: actions,
        spacing: 0,
        // The emoji of the first one is where everything else begins.
        padding: EdgeInsets.only(left: side - 14),
        card: (FolderSummary folder, VoidCallback onTap) => FolderButton(
          label: folder.spoken,
          onTap: onTap,
          child: face(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 122),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 5, 11, 5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: 11,
                  children: <Widget>[
                    Row(
                      spacing: 10,
                      children: <Widget>[
                        Text(folder.folder.emoji,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(fontSize: 22, height: 1.2)),
                        FolderWords(
                          folder,
                          spacing: 0,
                          name: _text(context, 15,
                              height: 1.2, weight: FontWeight.w500),
                          status: _text(context, 13, height: 1.25),
                        ),
                      ],
                    ),
                    const DrawerHandle.small(),
                  ],
                ),
              ),
            ),
          ),
        ),
        add: (VoidCallback onTap) => FolderButton(
          label: newFolderLabel,
          onTap: onTap,
          child: face(
            onTap: onTap,
            child:
                SizedBox(width: 56, child: Icon(Icons.add_rounded, color: ink)),
          ),
        ),
      ),
    );
  }
}

/// The top of the page of a folder: its drawer, pulled out, with what is in it
/// looking over the edge.
class _OpenDrawer extends StatelessWidget {
  const _OpenDrawer({
    required this.folder,
    required this.back,
    required this.actions,
  });

  final FolderSummary folder;
  final Widget back;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final bool isLow = MediaQuery.sizeOf(context).height < 480;
    final DeskColors desk = DeskColors.of(context);
    return ColoredBox(
      color: desk.wall,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SafeArea(
            bottom: false,
            child: LookWidth(
              child: IconButtonTheme(
                data: IconButtonThemeData(
                    style: IconButton.styleFrom(
                        foregroundColor: LookStyle.of(context).ink)),
                child: _Buttons(back: back, actions: actions),
              ),
            ),
          ),
          if (folder.count == 0)
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                // Its feet are in the drawer.
                heightFactor: 0.82,
                child: Padding(
                  padding: EdgeInsets.only(top: isLow ? 0 : 14),
                  child: ClockWithEyes(DeskEyes.down, width: isLow ? 82 : 118),
                ),
              ),
            )
          else if (folder.emojis.isNotEmpty && !isLow)
            ExcludeSemantics(
              child: SizedBox(
                height: 41,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    maxHeight: 80,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 34,
                      children: <Widget>[
                        for (final String emoji in folder.emojis)
                          Text(emoji,
                              textScaler: TextScaler.noScaling,
                              style:
                                  const TextStyle(fontSize: 44, height: 1.2)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          // The opening of the drawer.
          ColoredBox(color: desk.recess, child: const SizedBox(height: 9)),
          _DrawerFace(folder: folder, isLow: isLow),
          if (isLow) const DeskShelf.low() else const DeskShelf.wide(),
        ],
      ),
    );
  }
}

/// The front of a drawer over the whole width, in the colour of the folder.
class _DrawerFace extends StatelessWidget {
  const _DrawerFace({required this.folder, required this.isLow});

  final FolderSummary folder;
  final bool isLow;

  @override
  Widget build(BuildContext context) {
    final ClockColors colors =
        ClockColors.of(folder.folder.color, Theme.of(context).brightness);
    final Widget label = Container(
      padding: const EdgeInsets.fromLTRB(15, 7, 20, 8),
      decoration: BoxDecoration(
        color: creamFlap.upper,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
            color: colors.frame,
            width: 4,
            strokeAlign: BorderSide.strokeAlignOutside),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 11,
        children: <Widget>[
          ExcludeSemantics(
            child: Text(folder.folder.emoji,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 25, height: 1.2)),
          ),
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                folder.folder.name,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 36 / 25),
                style: LookStyle.of(context).heading(
                    textStyle: TextStyle(
                        fontSize: 25, height: 1.15, color: creamFlap.ink)),
              ),
            ),
          ),
        ],
      ),
    );
    final Widget details = Text(folder.details,
        textAlign: TextAlign.center,
        style: _text(context, 15, height: 1.3, color: Colors.white));
    return ColoredBox(
      color: colors.body,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding:
              EdgeInsets.fromLTRB(24, isLow ? 11 : 14, 24, isLow ? 10 : 17),
          child: isLow
              ? Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 20,
                  runSpacing: 8,
                  children: <Widget>[label, details],
                )
              : Column(
                  children: <Widget>[
                    label,
                    const SizedBox(height: 13),
                    details,
                    const SizedBox(height: 13),
                    DrawerHandle.large(colors.trim),
                  ],
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Between the wall and the events
// ---------------------------------------------------------------------------

/// The search and the menus, with the categories if there is room beside them.
/// Has a line below it while something scrolls under it.
class _Tools extends StatefulWidget {
  const _Tools({required this.tools, required this.desk});

  final LookTools tools;
  final _Desk desk;

  @override
  State<_Tools> createState() => _ToolsState();
}

class _ToolsState extends State<_Tools> {
  bool _isAbove = false;
  Widget? _shown;

  @override
  void didUpdateWidget(_Tools old) {
    super.didUpdateWidget(old);
    _shown = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = null;
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (BuildContext context, SliverConstraints constraints) {
          final bool isAbove =
              constraints.overlap > 0 || constraints.scrollOffset > 0;
          // Called for every step of scrolling: the same widget again is not
          // built again.
          if (isAbove != _isAbove) _shown = null;
          _isAbove = isAbove;
          return _shown ??= PinnedHeaderSliver(child: _bar(context));
        },
      );

  Widget _bar(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final _Desk desk = widget.desk;
    final Widget? filter = desk.isOneRow ? widget.tools.filter : null;
    final EdgeInsets padding = EdgeInsets.fromLTRB(
        desk.side, desk.isLow ? 4 : 10, desk.side - 12, desk.isLow ? 4 : 8);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: _isAbove ? Border(bottom: style.edge) : null,
      ),
      // Covers what scrolls below it, and shows the taps on its buttons.
      child: Material(
        color: style.ground,
        child: filter == null
            ? Padding(padding: padding, child: widget.tools.bar)
            : Row(
                children: <Widget>[
                  Padding(
                    padding: padding.copyWith(right: 0),
                    child: SizedBox(
                      width: (desk.isBeside && !desk.isLow ? 398 : 306) *
                          math.max(1, desk.textScale),
                      child: widget.tools.bar,
                    ),
                  ),
                  Expanded(child: filter),
                ],
              ),
      ),
    );
  }
}

/// The habits of today, and what is worth knowing, in one row that scrolls
/// sideways.
class _Extras extends StatelessWidget {
  const _Extras({
    required this.data,
    required this.actions,
    required this.side,
  });

  final LookData data;
  final LookActions actions;
  final double side;

  @override
  Widget build(BuildContext context) {
    final int done = data.doneToday;
    final int all = data.habits.length;
    // As much wider as the text gets.
    final double noteWidth = math.min(236 * math.max(1, textScaleOf(context)),
        MediaQuery.sizeOf(context).width - 40);
    Widget note(Insight insight) => SizedBox(
          // One that is held stays the same if a sync changes the others.
          key: ValueKey<InsightKind>(insight.kind),
          width: noteWidth,
          child: _Note(
            insight: insight,
            onTap: insightTap(insight, actions),
            onRefuse: insightRefusal(insight, actions),
          ),
        );
    return SingleChildScrollView(
      // Without its own key it would share the position of the page.
      key: const PageStorageKey<String>('extras'),
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(side, 12, side, 7),
      child: Row(
        spacing: 10,
        children: <Widget>[
          // A question, so it must be seen without scrolling.
          for (final Insight insight in data.insights)
            if (insight.kind == InsightKind.folder) note(insight),
          if (all > 0) ...<Widget>[
            ClockWithEyes(done == all ? DeskEyes.smiling : DeskEyes.sideways,
                width: 66),
            for (final HabitModel habit in data.habits)
              HabitFlap(
                key: ValueKey<String>(habit.id),
                title: habit.title,
                emoji: habit.emoji,
                isDone: habit.isCheckedOn(data.today),
                onTap: () => actions.toggleHabit(habit),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '$done of $all\ndone',
                semanticsLabel: '$done of $all done',
                style: _text(context, 14,
                    height: 1.25, color: LookStyle.of(context).dim),
              ),
            ),
          ],
          for (final Insight insight in data.insights)
            if (insight.kind != InsightKind.folder) note(insight),
        ],
      ),
    );
  }
}

/// Something worth knowing. Has an arrow only if it can be opened.
class _Note extends StatelessWidget {
  const _Note({required this.insight, required this.onTap, this.onRefuse});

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
    final String? emoji = insight.emoji;
    return Semantics(
      container: true,
      button: onTap != null,
      child: DecoratedBox(
        decoration: BoxDecoration(
            color: style.soft, borderRadius: BorderRadius.circular(10)),
        child: DeskTap(
          onTap: onTap,
          radius: 10,
          isBehind: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              child: Row(
                spacing: 10,
                children: <Widget>[
                  ExcludeSemantics(
                    child: emoji == null
                        ? Icon(_icon(insight.kind), size: 23, color: style.dim)
                        : Text(emoji,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(fontSize: 23, height: 1.2)),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(insight.title,
                            style: _text(context, 14,
                                height: 1.25, weight: FontWeight.w500)),
                        Text(insight.subtitle,
                            style: _text(context, 14,
                                height: 1.25, color: style.dim)),
                      ],
                    ),
                  ),
                  if (onRefuse case final VoidCallback onRefuse)
                    RefuseButton(onPressed: onRefuse)
                  else if (onTap != null)
                    Icon(Icons.chevron_right_rounded,
                        size: 20, color: style.dim),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Above the events of a group, with their number.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.group, {required this.isLow});

  final EventGroup group;
  final bool isLow;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final int count = group.events.length;
    return Semantics(
      container: true,
      header: true,
      label: '${group.title}, ${DateHelpers.plural(count, 'event')}',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: isLow ? 8 : 16, bottom: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 8,
          children: <Widget>[
            Flexible(
              child: Text(group.title,
                  style: style.heading(
                      textStyle: TextStyle(
                          fontSize: 18, height: 1.2, color: style.ink))),
            ),
            Text('$count', style: _text(context, 15, color: style.dim)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

/// The name of an event, with a pin behind it.
class _EventName extends StatelessWidget {
  const _EventName(
    this.event, {
    required this.size,
    this.pinSize = 15,
    this.height = 1.22,
    this.maxLines,
  });

  final EventModel event;
  final double size;
  final double pinSize;
  final double height;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          text: event.title,
          children: <InlineSpan>[
            if (event.isPinned)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  // Grows with the text around it.
                  child: Icon(Icons.push_pin_rounded,
                      size: pinSize, color: LookStyle.of(context).dim),
                ),
              ),
          ],
        ),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: _text(context, size, height: height, weight: FontWeight.w500),
      );
}

/// An event that can be opened. Screen readers hear one sentence.
class _EventButton extends StatelessWidget {
  const _EventButton({
    required this.event,
    required this.onTap,
    required this.child,
  });

  final EventModel event;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        // The exact count is on the row where the number is rounded.
        label: spokenEvent(event,
            withExact: event.countUnit != EventCountUnit.days),
        excludeSemantics: true,
        onTap: onTap,
        child: DeskTap(onTap: onTap, radius: 10, isBehind: true, child: child),
      );
}

/// The events of a group below each other, or in two columns. In those, one
/// alone in its row has the whole of it.
class _EventRows extends StatelessWidget {
  const _EventRows({
    required this.events,
    required this.isCompact,
    required this.hasColumns,
    required this.onOpen,
  });

  final List<EventModel> events;
  final bool isCompact;
  final bool hasColumns;
  final ValueChanged<EventModel> onOpen;

  Widget _row(BuildContext context, EventModel event) {
    void open() => onOpen(event);
    if (!isCompact) return _EventRow(event: event, onTap: open);
    final EventCount count = EventCount.of(event);
    return _CompactRow(
      event: event,
      details: <String>[
        if (!count.isToday) count.phrase,
        shortDate(eventDate(event)),
      ].join(' · '),
      isOneLine: !isTight(context),
      onTap: open,
    );
  }

  @override
  Widget build(BuildContext context) => !hasColumns
      ? SliverList.builder(
          itemCount: events.length,
          itemBuilder: (BuildContext context, int i) =>
              _row(context, events[i]),
        )
      : SliverList.builder(
          itemCount: (events.length + 1) ~/ 2,
          itemBuilder: (BuildContext context, int i) =>
              2 * i + 1 == events.length
                  ? _row(context, events[2 * i])
                  : Row(
                      spacing: 24,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        for (final EventModel event
                            in events.getRange(2 * i, 2 * i + 2))
                          Expanded(child: _row(context, event)),
                      ],
                    ),
        );
}

/// A small clock on its shelf, and what it counts to.
class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});

  final EventModel event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool tight = isTight(context);
    final Widget words = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        _EventName(event, size: 17),
        Text(
          <String>[shortDate(eventDate(event)), ...eventExtras(event)]
              .join(' · '),
          style:
              _text(context, 14, height: 1.3, color: LookStyle.of(context).dim),
        ),
      ],
    );
    final ClockFace face = ClockFace.of(event);
    return _EventButton(
      event: event,
      onTap: onTap,
      child: tight
          ? _Standing(
              clock: ClockPair(face, event.emoji, scale: 1.5), words: words)
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DeskShelf.row(
                child: _Beside(
                  clock: ClockPair(face, event.emoji),
                  child: words,
                ),
              ),
            ),
    );
  }
}

/// A clock with what belongs to it at its right, in the middle of its height.
/// If that is higher than the clock, the clock still stands on the shelf.
class _Beside extends StatelessWidget {
  const _Beside({required this.clock, required this.child});

  /// At a scale of 1.
  final ClockPair clock;
  final Widget child;

  /// Of a clock with its emoji, and the space behind it.
  static const double indent = 139 + 13;

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned(left: 0, bottom: 0, child: clock),
          ConstrainedBox(
            constraints:
                const BoxConstraints(minHeight: 75, minWidth: double.infinity),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(indent, 2, 0, 4),
              child: child,
            ),
          ),
        ],
      );
}

/// For large text: a larger clock on the shelf, and the words below it.
class _Standing extends StatelessWidget {
  const _Standing({required this.clock, required this.words});

  final Widget clock;
  final Widget words;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DeskShelf.row(
              // Not wider than it is, if the wood is.
              child: Align(
                  alignment: Alignment.bottomLeft,
                  heightFactor: 1,
                  child: clock),
            ),
            const SizedBox(height: 7),
            words,
          ],
        ),
      );
}

/// An event in one low row, for many on one screen and for the search.
class _CompactRow extends StatelessWidget {
  const _CompactRow({
    required this.event,
    required this.details,
    this.isOneLine = false,
    required this.onTap,
  });

  final EventModel event;
  final String details;

  /// Whether a long name is cut off rather than wrapped.
  final bool isOneLine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool tight = isTight(context);
    final Widget flaps =
        CompactFlaps(ClockFace.of(event), scale: tight ? 1.3 : 0.9);
    final Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _EventName(event,
            size: 15,
            height: 1.25,
            pinSize: 14,
            maxLines: isOneLine ? 1 : null),
        Text(details, style: _text(context, 13, height: 1.3, color: style.dim)),
      ],
    );
    final Widget emoji = Text(event.emoji,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontSize: 20, height: 1.2));
    return _EventButton(
      event: event,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(border: Border(bottom: style.edge)),
        // Beside the flaps, large words would be broken.
        child: tight
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: <Widget>[
                  Row(children: <Widget>[flaps, const Spacer(), emoji]),
                  words,
                ],
              )
            : Row(
                spacing: 12,
                children: <Widget>[flaps, Expanded(child: words), emoji],
              ),
      ),
    );
  }
}

/// Larger clocks side by side on one shelf, with the words below it.
class _EventCards extends StatelessWidget {
  const _EventCards({required this.events, required this.onOpen});

  final List<EventModel> events;
  final ValueChanged<EventModel> onOpen;

  static const double _gap = 16;

  @override
  Widget build(BuildContext context) {
    final bool tight = isTight(context);
    // Two on a usual phone, and fewer if the names get large.
    final double narrowest = 150 * math.max(1, textScaleOf(context) / 1.2);
    int shown = 0;
    late Widget rows;
    return SliverLayoutBuilder(
      builder: (_, SliverConstraints constraints) {
        final double width = constraints.crossAxisExtent;
        final int columns = tight
            ? 1
            : math.max(1, ((width + _gap) / (narrowest + _gap)).floor());
        // Called for every step of scrolling: the same widget again keeps the
        // cards from being built again.
        if (columns != shown) {
          shown = columns;
          rows = _rows(
            columns,
            tight
                ? 1.75
                // The emoji of a pair has some air at its right.
                : math.min(1.3, ((width + _gap) / columns - _gap) / 135),
          );
        }
        return rows;
      },
    );
  }

  Widget _rows(int columns, double scale) => SliverList.builder(
        itemCount: (events.length / columns).ceil(),
        itemBuilder: (_, int row) => Stack(
          children: <Widget>[
            // Goes on where there is no clock.
            Positioned(
              left: 0,
              right: 0,
              top: 10 + 75 * scale,
              child: const DeskShelf.row(),
            ),
            Row(
              spacing: _gap,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (int i = row * columns; i < (row + 1) * columns; i++)
                  Expanded(
                    child: i < events.length
                        ? _EventCard(
                            event: events[i],
                            scale: scale,
                            onTap: () => onOpen(events[i]),
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ],
        ),
      );
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.scale,
    required this.onTap,
  });

  final EventModel event;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String? exact = event.countUnit == EventCountUnit.days
        ? null
        : EventCount.exactly(event);
    return _EventButton(
      event: event,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 75 * scale,
              child: OverflowBox(
                alignment: Alignment.bottomLeft,
                maxWidth: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child:
                      ClockPair(ClockFace.of(event), event.emoji, scale: scale),
                ),
              ),
            ),
            // The shelf, which is behind all cards of the row.
            const SizedBox(height: 5.5 + 6),
            _EventName(event, size: 16),
            Text(exact ?? shortDate(eventDate(event)),
                style: _text(context, 13,
                    height: 1.3, color: LookStyle.of(context).dim)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Habits
// ---------------------------------------------------------------------------

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.habit,
    required this.today,
    required this.fiveWeeks,
    required this.color,
    required this.onOpen,
    required this.onToggle,
  });

  final HabitModel habit;
  final DateTime today;
  final bool fiveWeeks;

  /// The finished one, for the five weeks.
  final Color color;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  /// How far the menu goes over the right edge of the page, where its dots end.
  static const double _overEdge = 16;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final int streak = habit.currentStreakOn(today);
    final String? best = bestStreakText(habit, today);
    final String details = <String>[
      if (streak == 0)
        habit.checkIns.isEmpty ? 'Start today' : 'Start again today',
      if (best != null) best,
    ].join(' · ');
    final bool tight = isTight(context);
    final ClockPair clock = ClockPair(
        ClockFace.streak(streak, habit.color), habit.emoji,
        scale: tight ? 1.25 : 1);
    final Widget words = ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: <Widget>[
          Text(habit.title,
              style: _text(context, 17, height: 1.22, weight: FontWeight.w500)),
          if (details.isNotEmpty)
            Text(details,
                style: _text(context, 14, height: 1.3, color: style.dim)),
        ],
      ),
    );
    final Widget buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        HabitTick(
          title: habit.title,
          color: habit.color,
          isDone: habit.isCheckedOn(today),
          onTap: onToggle,
        ),
        HabitMenuButton(habit: habit),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        container: true,
        button: true,
        label: <String>[
          habit.title,
          if (streak > 0) '${DateHelpers.plural(streak, 'day')} in a row',
          if (details.isNotEmpty) details,
        ].join(', '),
        child: DeskTap(
          onTap: onOpen,
          radius: 10,
          isBehind: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: LayoutBuilder(
              builder: (_, BoxConstraints constraints) {
                // Beside the clock and the buttons, a word needs some room.
                final bool isBelow = constraints.maxWidth <
                    _Beside.indent +
                        112 +
                        90 * math.max(1, textScaleOf(context));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Stack(
                      children: <Widget>[
                        const Positioned(
                          left: 0,
                          right: _overEdge,
                          bottom: 0,
                          child: DeskShelf.row(),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5.5),
                          child: isBelow
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[clock, buttons],
                                )
                              : _Beside(
                                  clock: clock,
                                  child: Row(
                                    children: <Widget>[
                                      Expanded(child: words),
                                      const SizedBox(width: 12),
                                      buttons,
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
                    if (isBelow) ...<Widget>[
                      const SizedBox(height: 8),
                      words,
                    ],
                    const SizedBox(height: 9),
                    // On a tablet the days would be far apart.
                    Container(
                      margin: const EdgeInsets.only(right: _overEdge),
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: fiveWeeks
                          ? HabitWeeks(
                              habit: habit,
                              today: today,
                              ground: style.ground,
                              color: color,
                            )
                          : HabitDays(
                              color: habit.color,
                              today: today,
                              done: <bool>[
                                for (int ago = 6; ago >= 0; ago--)
                                  habit.isCheckedOn(DateTime(today.year,
                                      today.month, today.day - ago)),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The bar at the bottom
// ---------------------------------------------------------------------------

/// The tabs, with the button to add something in the middle. The open one
/// stands on a small shelf.
class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.page,
    required this.onPage,
    required this.onAdd,
  });

  final LookPage page;
  final ValueChanged<LookPage> onPage;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Size screen = MediaQuery.sizeOf(context);
    final bool isLow = screen.height < 480 && screen.width >= 560;
    // The words are not as long as each other. That only matters here.
    final bool isNarrow = screen.width < 360;
    final double plusWidth = isLow
        ? 100
        : isNarrow
            ? 66
            : 74;
    final double places =
        math.min(screen.width - MediaQuery.paddingOf(context).horizontal, 880) -
            plusWidth;
    // All words get as small as "Reminders" has to be, the longest one. In bold
    // it is 5.4 times as wide as its size.
    final double labelSize = math.min(
        MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: 1.3)
            .scale(isNarrow ? 12 : 13),
        isLow
            ? double.infinity
            : (places * (isNarrow ? 7 / 23 : 1 / 4) - 6) / 5.4);
    Widget item(LookPage page, String label, IconData icon, IconData openIcon,
            {int flex = 1}) =>
        Expanded(
          flex: isNarrow ? flex : 1,
          child: _NavItem(
            label: label,
            icon: page == this.page ? openIcon : icon,
            isOpen: page == this.page,
            isLow: isLow,
            labelSize: labelSize,
            onTap: () => onPage(page),
          ),
        );
    final String add = page == LookPage.habits ? 'Add a habit' : 'Add an event';
    return DecoratedBox(
      decoration:
          BoxDecoration(color: style.card, border: Border(top: style.edge)),
      child: SafeArea(
        top: false,
        // With the space below, the bar is 80 high.
        minimum: EdgeInsets.only(bottom: isLow ? 0 : 18),
        child: MediaQuery.withNoTextScaling(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Row(
                crossAxisAlignment: isLow
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: <Widget>[
                  item(LookPage.today, 'Board', Icons.grid_view_outlined,
                      Icons.grid_view_rounded,
                      flex: 5),
                  item(
                      LookPage.habits,
                      'Habits',
                      Icons.local_fire_department_outlined,
                      Icons.local_fire_department_rounded,
                      flex: 5),
                  SizedBox(
                    width: plusWidth,
                    child: Padding(
                      padding: EdgeInsets.only(top: isLow ? 0 : 7),
                      child: Center(
                        heightFactor: 1,
                        child: Tooltip(
                          message: add,
                          excludeFromSemantics: true,
                          child: PlusFlap(
                            label: add,
                            onTap: onAdd,
                            size: isLow
                                ? const Size(60, 44)
                                : Size(isNarrow ? 58 : 62, 54),
                            margin:
                                EdgeInsets.symmetric(vertical: isLow ? 3 : 0),
                          ),
                        ),
                      ),
                    ),
                  ),
                  item(
                      LookPage.reminders,
                      'Reminders',
                      Icons.notifications_none_rounded,
                      Icons.notifications_rounded,
                      flex: 7),
                  item(LookPage.settings, 'Settings', Icons.settings_outlined,
                      Icons.settings_rounded,
                      flex: 6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.isOpen,
    required this.isLow,
    required this.labelSize,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isOpen;

  /// Then the word stands beside the icon.
  final bool isLow;

  /// As it is drawn.
  final double labelSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color color = isOpen ? style.ink : style.dim;
    final Widget sign = Icon(icon, size: 24, color: color);
    final Widget words = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        style: _text(
          context,
          labelSize,
          height: 1.2,
          weight: isOpen ? FontWeight.w700 : FontWeight.w500,
          color: color,
        ),
      ),
    );
    final Widget shelf = Container(
      width: isLow ? 44 : 34,
      height: isLow ? 3 : 4,
      decoration: BoxDecoration(
        color: isOpen ? DeskColors.of(context).tabMark : null,
        borderRadius: BorderRadius.circular(1),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      selected: isOpen,
      child: DeskTap(
        onTap: onTap,
        radius: 10,
        isBehind: true,
        child: isLow
            ? SizedBox(
                height: 50,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 7,
                      children: <Widget>[sign, Flexible(child: words)],
                    ),
                    Positioned(bottom: 6, child: shelf),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(3, 10, 3, 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    sign,
                    const SizedBox(height: 1),
                    shelf,
                    const SizedBox(height: 4),
                    words,
                  ],
                ),
              ),
      ),
    );
  }
}
