import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/providers/insights_provider.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/widgets/habit_form.dart';
import '../../settings/screens/notification_times_screen.dart';
import '../../settings/widgets/sync_paused_banner.dart';
import '../../special/widgets/night_sky.dart' show nightGradient;
import '../../special/widgets/tonight.dart';
import '../look_views.dart';
import '../main_days.dart';
import '../pages/care_parts.dart';
import '../pages/count_in_sheet.dart';
import '../pages/folder_parts.dart';
import '../pages/habit_parts.dart';
import '../pages/look_parts.dart';
import '../pages/shown_sheet.dart';
import 'event_row.dart';
import 'main_picture.dart';
import 'main_top.dart';
import 'quiet_parts.dart';
import 'quiet_star.dart';
import 'row_says.dart';
import 'scene_art.dart';
import 'scene_picture.dart';
import 'star_tools.dart';
import 'top_sliver.dart';
import 'week_strip.dart';

/// What the looks have in common: an event and its number are the largest
/// things on the screen, and everything else is a quiet line. Each look adds
/// its colours and fonts, and how it draws an event.
///
/// A look must override [style], [marks], [topSkin], [star], [eventRow],
/// [compactRow], [eventCard] and [thumbnail]. It may override [mainRow],
/// [dayColour], [isEdgeToEdge], [art], [skyInk], [usualLayout] and
/// [onlyBrightness].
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

  /// Whether the events of a list stand together on one card. Not where each
  /// has a shape of its own.
  bool get rowsAreOnCard => true;

  /// Where the lines between them begin.
  double get rowIndent => 70;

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

  /// How the large picture at the top of the main screen looks for [event].
  TopSkin topSkin(BuildContext context, EventModel? event);

  /// Behind an event in the week, with white words on it.
  Color dayColour(BuildContext context, EventModel event) =>
      shapeColor(context, shownColour(event));

  /// An event in the list of the main screen, on the page itself.
  Widget mainRow(BuildContext context, EventModel event, VoidCallback onTap) =>
      EventTap(event: event, onTap: onTap, child: MainRow(event));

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

  /// Of the picture on the page of an event, where it is drawn for the whole
  /// width.
  double get pageStarSize => 0.8;

  // -------------------------------------------------------------------------
  // The main screen
  // -------------------------------------------------------------------------

  /// How wide the picture is beside the list, on a tablet or a phone that lies on
  /// its side. Null where there is only room for one below the other.
  static double? _columnOf(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    final double width = media.size.width - media.padding.horizontal;
    // Not where large text would then stand below its numbers.
    return width < 660 || width / 2 < 250 * textScaleOf(context)
        ? null
        : math.min(width * 0.46, 560) + media.padding.left;
  }

  /// Whether what comes next stays in view as a small card. A low screen has no
  /// room for it, nor has large text.
  static bool _keepsCard(BuildContext context) =>
      MediaQuery.sizeOf(context).height >= 560 && textScaleOf(context) <= 1.5;

  List<TopSkin> _skins(BuildContext context, LookData data) => <TopSkin>[
        if (data.large.isEmpty)
          topSkin(context, null)
        else
          for (final EventModel event in data.large) topSkin(context, event),
      ];

  MainPicture _picture(BuildContext context, LookData data, LookActions actions,
      List<TopSkin> skins,
      {required double margin, bool isFilling = false}) {
    final bool isFirst = data.eventCount == 0;
    return MainPicture(
      events: data.large,
      skins: skins,
      title: data.category != null
          ? 'Nothing coming up in ${data.category}'
          : isFirst
              ? 'What are you looking forward to?'
              : 'Nothing coming up',
      text: isFirst ? 'A birthday, a trip, a day to remember' : null,
      margin: margin,
      isFilling: isFilling,
      onOpen: actions.openEvent,
      sinceOf: (EventModel event) {
        final String id = savedEventId(event.id);
        final EventModel? saved = data.events
            .where((DatedEvent e) => e.event.id == id)
            .firstOrNull
            ?.event;
        return saved != null &&
                saved.date.isBefore(data.today) &&
                (knowsFirstDay(saved) || isMilestone(event))
            ? saved.date
            : null;
      },
    );
  }

  @override
  Widget mainTop(BuildContext context, LookData data, LookActions actions,
      {required bool isDiscover, bool hasNews = false}) {
    final MediaQueryData media = MediaQuery.of(context);
    final double? column = isDiscover ? null : _columnOf(context);
    final double margin = column == null
        ? _margin(context, isDiscover ? LookLayout.list : data.layout)
        : 0;
    final bool hasOwn = data.eventCount > 0 || data.hasCare;
    MainTop bar(Color ground, Color ink, Color button, Color onButton) =>
        MainTop(
          isDiscover: isDiscover,
          hasNews: hasNews,
          side: EdgeInsets.only(
              left: side + margin + media.padding.left,
              right: side + margin + media.padding.right),
          actions: actions,
          // Festivals and people are found without an event of one's own.
          hasSearch: isDiscover || hasOwn,
          hasMenu: hasOwn,
          ground: ground,
          ink: ink,
          button: button,
          onButton: onButton,
        );
    if (isDiscover) {
      const Color white = Colors.white;
      return TopSliver(
        sheet: LookStyle.of(context).ground,
        ground: const RepaintBoundary(child: TonightGround()),
        picture: RepaintBoundary(
            child: TonightPicture(margin: margin + media.padding.left)),
        card: _keepsCard(context)
            ? const ExcludeFocus(child: TonightCard())
            : null,
        bar: RepaintBoundary(
          child: bar(nightGradient.colors.first, white,
              LookStyle.of(context).isDark ? const Color(0xFF2A2F5E) : white,
              LookStyle.of(context).isDark ? white : const Color(0xFF1F1A17)),
        ),
      );
    }
    final List<TopSkin> skins = _skins(context, data);
    final Widget titles = RepaintBoundary(
      child: OnShownStar(
        builder: (_, EventModel? event) {
          final int at =
              data.large.indexWhere((EventModel e) => e.id == event?.id);
          final TopSkin skin = skins[math.max(0, at)];
          return bar(skin.ground, skin.ink, skin.button, skin.onButton);
        },
      ),
    );
    if (column != null) {
      return PinnedHeaderSliver(
        child: CustomPaint(
            painter: GroundPainter(skins, size: media.size), child: titles),
      );
    }
    return TopSliver(
      sheet: LookStyle.of(context).ground,
      ground:
          RepaintBoundary(child: CustomPaint(painter: GroundPainter(skins))),
      picture: RepaintBoundary(
        child: _picture(context, data, actions, skins,
            margin: margin + math.max(media.padding.left, media.padding.right)),
      ),
      card: data.large.isEmpty || !_keepsCard(context)
          ? null
          : RepaintBoundary(
              // The picture has the same, and the card cannot be seen always.
              child: ExcludeFocus(
                child: SmallStar(
                  skinOf: (EventModel event) => topSkin(context, event),
                  onOpen: actions.openEvent,
                ),
              ),
            ),
      bar: titles,
    );
  }

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice}) {
    final double? column = _columnOf(context);
    if (column == null) {
      return <Widget>[
        SliverSafeArea(
          top: false,
          bottom: false,
          sliver: SliverMainAxisGroup(
              slivers: _sheet(context, data, actions, notice,
                  _margin(context, data.layout))),
        ),
      ];
    }
    final MediaQueryData media = MediaQuery.of(context);
    final double rest = media.size.width - column - media.padding.right;
    final List<TopSkin> skins = _skins(context, data);
    return <Widget>[
      SliverCrossAxisGroup(slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: column,
          sliver: StayingSliver(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: GroundPainter(skins,
                    size: media.size,
                    shift: MainTop.heightOf(context),
                    cornerAt: column),
                child: MediaQuery(
                  data: media.copyWith(size: Size(column, media.size.height)),
                  child: Builder(
                    builder: (BuildContext context) => _picture(
                        context, data, actions, skins,
                        margin: media.padding.left, isFilling: true),
                  ),
                ),
              ),
            ),
          ),
        ),
        SliverCrossAxisExpanded(
          flex: 1,
          // Everything in it goes by the width it has.
          sliver: SliverPadding(
            padding: EdgeInsets.only(right: media.padding.right),
            sliver: MediaQuery(
              data: media.copyWith(
                  size: Size(rest, media.size.height),
                  padding: media.padding.copyWith(left: 0, right: 0)),
              child: Builder(
                builder: (BuildContext context) => SliverMainAxisGroup(
                  slivers: <Widget>[
                    const SliverToBoxAdapter(child: SizedBox(height: 14)),
                    ..._sheet(context, data, actions, notice,
                        _margin(context, data.layout)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ]),
    ];
  }

  static Insight? _offerOf(LookData data) =>
      data.insights.where((Insight i) => i.isQuestion).firstOrNull;

  /// What lies on the picture: the week, what is due, the folders and the events.
  List<Widget> _sheet(BuildContext context, LookData data, LookActions actions,
      Widget? notice, double margin) {
    final EdgeInsets sides = EdgeInsets.symmetric(horizontal: margin);
    final Insight? offer = _offerOf(data);
    final List<Insight> facts = <Insight>[
      for (final Insight insight in data.insights)
        // Habits have their own page.
        if (insight != offer && insight.kind != InsightKind.momentum) insight,
    ];
    return <Widget>[
      // Nobody should overlook this one.
      if (notice is SyncPausedBanner) _box(notice, padding: sides),
      if (data.eventCount == 0)
        _box(
          Padding(
            padding: const EdgeInsets.fromLTRB(side, 6, side, 6),
            child: FilledButton(
                onPressed: actions.addEvent, child: const Text('Add an event')),
          ),
          padding: sides,
        ),
      _box(
        QuietGroupTitle('This week',
            padding:
                EdgeInsets.only(top: data.eventCount == 0 ? 14 : 2, bottom: 10)),
        padding: EdgeInsets.symmetric(horizontal: margin + 22),
      ),
      _box(WeekStrip(
        week: data.week,
        actions: actions,
        colourOf: (EventModel event) => dayColour(context, event),
        row: mainRow,
        margin: margin,
      )),
      // As long as the days are all there is.
      if (data.groups.isEmpty)
        _box(
          Text('Tap a day to put something on it.',
              textAlign: TextAlign.center,
              style: quietText(context, 14.5,
                  height: 1.4, color: LookStyle.of(context).dim)),
          padding: sides + const EdgeInsets.fromLTRB(side, 12, side, 4),
        ),
      if (data.due.isNotEmpty)
        _box(DueToday(due: data.due, actions: actions),
            padding: sides + const EdgeInsets.only(bottom: 4)),
      if (data.folders.isNotEmpty)
        _box(
          FolderRow(
              folders: data.folders,
              onOpen: actions.openFolder,
              side: margin + shapeSide),
          padding: const EdgeInsets.only(top: 14),
        ),
      // One of them at a time. Both have their own space at the sides.
      if (notice != null) ...<Widget>[
        if (notice is! SyncPausedBanner)
          _box(notice, padding: sides + const EdgeInsets.only(top: 6)),
      ] else if (offer != null)
        _box(
          LookNotice(
            emoji: offer.emoji,
            title: offer.title,
            text: offer.subtitle,
            closeLabel: 'No, thanks',
            onTap: insightTap(offer, actions),
            onClose: insightRefusal(offer, actions)!,
          ),
          padding: sides + const EdgeInsets.only(top: 6),
        ),
      ..._groups(context, data.groups, data.layout, actions.openEvent,
          trailing: _ShownButtons(data: data, actions: actions),
          notes: data.notes,
          isMain: true),
      // The only event of a kind is in the large picture.
      if (data.groups.isEmpty && data.categories.length > 1)
        _box(
          Align(
              alignment: Alignment.centerRight,
              child: _ShownButtons(data: data, actions: actions)),
          padding: sides + const EdgeInsets.fromLTRB(shapeSide, 8, shapeSide, 0),
        ),
      if (data.groups.isEmpty && data.eventCount > 0)
        _box(
            _MoreEvents(
                isCalm: data.events.any((DatedEvent e) => isCalm(e.event)),
                onAdd: actions.addEvent),
            padding: sides),
      if (facts.isNotEmpty)
        _box(_Facts(insights: facts, actions: actions), padding: sides),
      const SliverToBoxAdapter(child: SizedBox(height: 28)),
    ];
  }

  QuietStar _starOf(BuildContext context, EventModel event,
          {String? title,
          String? text,
          double top = 0,
          double margin = 0,
          double size = 1,
          VoidCallback? onCount,
          List<Widget> corner = const <Widget>[],
          VoidCallback? onOpen}) =>
      QuietStar(
        art: art(context, event),
        event: event,
        title: title ?? event.title,
        text: text ?? quietDate(event, 'EEEE d MMMM'),
        scale: _scale(context) * size,
        top: top,
        margin: margin,
        onCount: onCount,
        corner: corner,
        onOpen: onOpen,
      );

  @override
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
          LookLayout layout, ValueChanged<EventModel> onOpen,
          {Widget? trailing}) =>
      _groups(context, groups, layout, onOpen, trailing: trailing);

  /// On the main screen they stand on the page itself.
  List<Widget> _groups(BuildContext context, List<EventGroup> groups,
      LookLayout layout, ValueChanged<EventModel> onOpen,
      {Widget? trailing,
      Map<String, RowNote>? notes,
      bool isMain = false}) {
    final double margin = _margin(context, layout);
    // Large text stands below the pictures.
    final double indent = isTight(context) ? 16 : rowIndent;
    return <Widget>[
      for (final EventGroup group in groups) ...<Widget>[
        trailing == null || group != groups.first
            ? _box(QuietGroupTitle(group.title, count: group.events.length),
                padding: EdgeInsets.symmetric(horizontal: margin + side))
            : _box(
                SizedBox(
                  width: double.infinity,
                  // Below each other if the text is large.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(left: side - shapeSide),
                        child: QuietGroupTitle(group.title,
                            count: group.events.length,
                            padding: const EdgeInsets.symmetric(vertical: 4)),
                      ),
                      trailing,
                    ],
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                    margin + shapeSide, isMain ? 12 : 6, margin + shapeSide, 2),
              ),
        // Also on the page of a folder.
        OnCountIn(
          builder: (BuildContext context) => RowSays(
            notes: notes,
            child: SliverPadding(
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
                  : isMain || !rowsAreOnCard && layout != LookLayout.compact
                      ? SliverList.builder(
                          itemCount: group.events.length,
                          itemBuilder: (BuildContext context, int i) {
                            final EventModel event = group.events[i];
                            void open() => onOpen(event);
                            return isMain
                                ? layout == LookLayout.compact
                                    ? Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8),
                                        child: compactRow(context, event, open),
                                      )
                                    : mainRow(context, event, open)
                                : eventRow(context, event, open);
                          },
                        )
                      : LookCardList(
                          itemCount: group.events.length,
                          indent: layout == LookLayout.compact ? 16 : indent,
                          itemBuilder: (BuildContext context, int i) {
                            final EventModel event = group.events[i];
                            void open() => onOpen(event);
                            return layout == LookLayout.compact
                                ? compactRow(context, event, open)
                                : eventRow(context, event, open);
                          },
                        ),
            ),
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
      OnShownStar(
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
            actions: <Widget>[
              const HabitBell(),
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
          _box(HabitWave(
            picture: '🔥',
            child: Text('Small things you want to do every day.',
                textScaler: quietScaler(context, 20, 32),
                style: quietText(context, 20,
                    weight: FontWeight.w700,
                    height: 1.3,
                    color: Colors.white)),
          ))
        else ...<Widget>[
          _box(HabitsDoneCard(data: data)),
          HabitCards(data: data, actions: actions),
        ],
        _box(NewHabitButton(onTap: actions.addHabit)),
        if (data.habits.isEmpty)
          _box(const ReadyHabits(), padding: const EdgeInsets.only(top: 18)),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ];

  @override
  Widget pageHeader(BuildContext context, LookPage page,
          {required String title,
          required String subtitle,
          Widget? back,
          List<Widget> actions = const <Widget>[],
          bool isOff = false}) =>
      SafeArea(
        bottom: false,
        child: LookWidth(
            child: _PageTop(
                title: title,
                subtitle: subtitle.isEmpty ? null : subtitle,
                back: back,
                actions: actions)),
      );

  /// Only the buttons: the name is on the card below them.
  @override
  Widget habitHeader(BuildContext context, HabitModel habit,
          {required Widget back, required List<Widget> actions}) =>
      SafeArea(
        bottom: false,
        child: LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 4, 13, 8),
            child: Row(
              children: <Widget>[
                RoundGround(child: back),
                const Spacer(),
                for (final Widget action in actions) RoundGround(child: action),
              ],
            ),
          ),
        ),
      );

  @override
  Widget eventHeader(BuildContext context, EventModel event,
      {required Widget back,
      required List<Widget> actions,
      required List<Widget> corner,
      required VoidCallback onCount}) {
    return _withButtons(
      context,
      event,
      margin: _margin(context,
          isWidePage(context) ? LookLayout.cards : LookLayout.list),
      buttons: <Widget>[
        RoundGround(isOnPicture: isEdgeToEdge, child: back),
        const Spacer(),
        if (!hasCorner) ...corner,
        for (final Widget action in actions)
          RoundGround(isOnPicture: isEdgeToEdge, child: action),
      ],
      star: (double top, double margin) => _starOf(context, event,
          text: cardCountOf(event).isReached
              ? sinceLine(event, event.date)
              : eventLine(event),
          top: top,
          margin: margin,
          size: pageStarSize,
          onCount: onCount,
          corner: hasCorner ? corner : const <Widget>[]),
    );
  }

  /// The picture is smaller, to leave room for the keyboard.
  @override
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close}) {
    final Color? ink = isEdgeToEdge ? skyInk(context, draft) : null;
    return _withButtons(
      context,
      draft,
      buttons: <Widget>[
        RoundGround(isOnPicture: isEdgeToEdge, child: close),
        const SizedBox(width: 8),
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
      double? margin,
      required QuietStar Function(double top, double margin) star}) {
    final double status = MediaQuery.paddingOf(context).top;
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final double space = margin ?? _margin(context, LookLayout.list);
    final Widget row = Padding(
      padding: EdgeInsets.fromLTRB(11 + space + padding.left, status + 2,
          11 + space + padding.right, 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MainTop.height - 4),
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
                left: space + padding.left, right: space + padding.right),
            child: OnCountIn(
                builder: (BuildContext context) =>
                    this.star(context, star(0, 0))),
          ),
        ],
      );
    }
    final Color ink = skyInk(context, event);
    return Stack(
      children: <Widget>[
        OnCountIn(
            builder: (BuildContext context) => this.star(context,
                star(status + MainTop.height, space + padding.left))),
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

// ---------------------------------------------------------------------------
// The main screen
// ---------------------------------------------------------------------------

/// Which events are shown, and how they are counted, on two pills that open the
/// choices.
class _ShownButtons extends StatelessWidget {
  const _ShownButtons({required this.data, required this.actions});

  final LookData data;
  final LookActions actions;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        children: <Widget>[
          // One kind alone is nothing to choose from.
          if (data.categories.length > 1)
            _pill(context,
                label: switch (data.category) {
                  null => 'All',
                  final String category => categoryName(category),
                },
                spoken: 'Show',
                isChanged: data.category != null,
                onTap: actions.chooseShown),
          _pill(context,
              label: data.countIn.label,
              spoken: 'Count in',
              onTap: () => showCountInSheet(context)),
        ],
      );

  Widget _pill(BuildContext context,
      {required String label,
      required String spoken,
      bool isChanged = false,
      required VoidCallback onTap}) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      container: true,
      button: true,
      label: spoken,
      value: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          // Lower than what can be tapped.
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: style.boxOf(20),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 9, 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 3,
                      children: <Widget>[
                        Text(label,
                            textScaler: quietScaler(context, 14.5, 24),
                            style: quietText(context, 14.5,
                                weight: isChanged
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                height: 1.3,
                                color: isChanged ? style.link : style.ink)),
                        Icon(Icons.keyboard_arrow_down_rounded,
                            size: 18, color: style.ink),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Of what else could be added. The calendar is among [tabPictures].
const List<String> moreEventsPictures = <String>[
  'birthday_cake', 'airplane', 'graduation_cap', //
];

/// Where nothing is listed below the week: a way to add more.
class _MoreEvents extends StatelessWidget {
  const _MoreEvents({required this.isCalm, required this.onAdd});

  /// Whether there is a hard day among the events, which no cake should follow.
  final bool isCalm;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
            QuietViews.side, 26, QuietViews.side, 8),
        child: Column(
          spacing: 12,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 16,
              children: <Widget>[
                for (final String name in isCalm
                    ? const <String>['spiral_calendar']
                    : moreEventsPictures)
                  FluentPicture(name, 44),
              ],
            ),
            Text(
                isCalm
                    ? 'Other days you want to remember go here.'
                    : 'Birthdays, trips, exams: what comes later is listed here.',
                textAlign: TextAlign.center,
                style: quietText(context, 15.5, height: 1.4)),
            OutlinedButton(
                onPressed: onAdd, child: const Text('Add another event')),
          ],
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
              child: QuietGroupTitle('Good to know'),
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
          child: EvenHeight(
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

/// The pictures of the pages in the bar.
const Map<LookPage, String> tabPictures = <LookPage, String>{
  LookPage.today: 'spiral_calendar',
  LookPage.habits: 'fire',
  LookPage.reminders: 'bell',
  LookPage.settings: 'gear',
};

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
    final double side = MediaQuery.sizeOf(context).width < 350 ? 8 : 14;
    final double below = math.max(padding.bottom, isLow ? 6 : 12);
    return DecoratedBox(
      // What scrolls below the bar fades out, and is not cut off.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const <double>[0, 0.35],
          colors: <Color>[style.ground.withValues(alpha: 0), style.ground],
        ),
      ),
      child: Padding(
        // A cut-out at one side does not move the button either.
        padding: EdgeInsets.fromLTRB(
            side + cutOut, isLow ? 4 : 8, side + cutOut, below),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: DecoratedBox(
                decoration: style.boxOf(28),
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: SizedBox(
                      height: isLow ? 58 : 76,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          // Two equal halves keep the button in the middle.
                          // The longer word of a half gets more room.
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                _tab(context, LookPage.today, 'Events', 1),
                                _tab(context, LookPage.habits, 'Habits', 1),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Center(child: _plus(context, isLow)),
                          ),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                _tab(context, LookPage.reminders, 'Reminders',
                                    5),
                                _tab(context, LookPage.settings, 'Settings',
                                    4),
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
        ),
      ),
    );
  }

  Widget _plus(BuildContext context, bool isLow) => IconButton(
        tooltip: switch (page) {
          LookPage.habits => 'Add a habit',
          LookPage.reminders => 'Add a reminder',
          _ => 'Add',
        },
        onPressed: onAdd,
        icon: const Icon(Icons.add_rounded, size: 28),
        style: IconButton.styleFrom(
          fixedSize: Size.square(isLow ? 48 : 56),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          backgroundColor: marks.plus,
          foregroundColor: marks.onPlus,
        ),
      );

  Widget _tab(BuildContext context, LookPage page, String label, int flex) {
    final bool isOpen = page == this.page;
    final bool isLow = _isLow(context);
    return Expanded(
      flex: flex,
      child: Semantics(
        container: true,
        button: true,
        selected: isOpen,
        child: InkWell(
          onTap: () => onPage(page),
          borderRadius: BorderRadius.circular(22),
          child: Container(
            margin: EdgeInsets.symmetric(vertical: isLow ? 3 : 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isOpen ? marks.plus.withValues(alpha: 0.13) : null,
              borderRadius: BorderRadius.circular(22),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: isLow ? 0 : 2,
                  children: <Widget>[
                    // All take the same space, so that nothing moves.
                    AnimatedScale(
                      scale: isOpen ? 1 : 0.94,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: FluentPicture(
                          tabPictures[page]!, isLow ? 25 : 32),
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
    required this.title,
    this.subtitle,
    this.back,
    this.actions = const <Widget>[],
  });

  final String title;
  final String? subtitle;

  /// With it, all buttons stand above the title.
  final Widget? back;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(title,
              textScaler: quietScaler(context, 25, 36),
              style: quietText(context, 25,
                  weight: FontWeight.w700, height: 1.2)),
        ),
        if (subtitle case final String subtitle)
          Text(subtitle,
              style: quietText(context, 15,
                  height: 1.35, color: LookStyle.of(context).dim)),
      ],
    );
    final List<Widget> buttons = <Widget>[
      for (final Widget action in actions) RoundGround(child: action),
    ];
    // Large words need the whole width.
    final bool isBelow =
        (back != null || actions.length > 1) && isTight(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (back case final Widget back) ...<Widget>[
                RoundGround(child: back),
                const SizedBox(width: 8),
              ] else
                const SizedBox(width: 11, height: 48),
              if (isBelow) const Spacer() else Expanded(child: words),
              ...buttons,
            ],
          ),
          if (isBelow)
            Padding(
                padding: const EdgeInsets.fromLTRB(11, 8, 11, 0),
                child: words),
        ],
      ),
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
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ScenePicture(art, scale: scale, ground: 6),
            if (number case final Widget number)
              Align(alignment: Alignment.topLeft, child: number),
          ],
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
