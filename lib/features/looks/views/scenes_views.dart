import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/insights_provider.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../../habits/models/habit_model.dart';
import '../look.dart';
import '../look_views.dart';
import '../pages/folder_parts.dart';
import '../pages/habit_parts.dart';
import 'scenes_art.dart';

/// Every event is a place: a drawing over the whole width with the number in
/// the sky, and stamps of the others below.
class ScenesViews extends LookViews {
  const ScenesViews();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.caprasimo, textStyle, weight: FontWeight.w400);

  /// Only three weights are in the app; the others would be downloaded.
  static TextStyle _body({TextStyle? textStyle}) {
    final int weight = (textStyle?.fontWeight ?? FontWeight.w500).value;
    return lookFont(LookFontFamily.figtree, textStyle,
        weight: weight >= 700
            ? FontWeight.w700
            : (weight == 600 ? FontWeight.w600 : FontWeight.w500));
  }

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFEDF5FD),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFE6EDF6),
    ink: Color(0xFF1D2433),
    dim: Color(0xFF4A5468),
    line: Color(0xFFD5DEEA),
    accent: Color(0xFF2C5AA0),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF2C5AA0),
    done: Color(0xFF2C5AA0),
    onDone: Color(0xFFFFFFFF),
    doneSoft: Color(0xFFD6E6FA),
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
  );

  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF121D34),
    card: Color(0xFF1C2944),
    soft: Color(0xFF2A3957),
    ink: Color(0xFFEDF2FB),
    dim: Color(0xFFB7C3D9),
    line: Color(0xFF324262),
    accent: Color(0xFFFFD34D),
    onAccent: Color(0xFF1D2433),
    link: Color(0xFFA9CBFF),
    done: Color(0xFFFFD34D),
    onDone: Color(0xFF1D2433),
    doneSoft: Color(0xFF3D4157),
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
      switch (page) {
        LookPage.today => _colorsOf(context, _shown.value).tint,
        LookPage.event || LookPage.form => _colorsOf(context, event).tint,
        LookPage.habits ||
        LookPage.reminders ||
        LookPage.settings ||
        LookPage.folder =>
          LookStyle.of(context).ground,
      };

  @override
  bool drawsBehindStatusBar(LookPage page) => page == LookPage.today;

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice, LookTools? tools}) {
    final List<EventModel> scenes = data.ahead.take(8).toList();
    return <Widget>[
      _StatusBarCover(
        height: MediaQuery.paddingOf(context).top,
        child: _Shown(
          builder: (_, SceneColors colors) =>
              AnnotatedRegion<SystemUiOverlayStyle>(
                  value: _barStyle(colors),
                  child: ColoredBox(color: colors.sky)),
        ),
      ),
      _Tint(
        builder: (Color color, Widget? child) => DecoratedSliver(
            decoration: BoxDecoration(color: color), sliver: child),
        child: SliverMainAxisGroup(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (scenes.isEmpty)
                    _Empty(
                        hasEvents: data.hasEvents,
                        category: data.category,
                        onAdd: actions.addEvent)
                  else
                    _Reel(events: scenes, onOpen: actions.openEvent),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 2, 8, 0),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                              <String>[
                                shortDate(data.today),
                                if (data.eventSummary != null)
                                  data.eventSummary!,
                              ].join(' · '),
                              style: _text(14, LookStyle.of(context).dim)),
                        ),
                        _HeaderButton(
                          tooltip: 'Reminders',
                          icon: Icons.notifications_none_rounded,
                          onPressed: actions.openReminders,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (tools != null)
              PinnedHeaderSliver(
                child: _Tint(
                  builder: (Color color, Widget? child) =>
                      Material(color: color, child: child),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
                    child: tools.bar,
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (tools?.filter case final Widget filter)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 2),
                      child: filter,
                    ),
                  if (notice != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: notice,
                    ),
                  if (data.folders.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 2),
                      child: folderRow(context, data.folders, actions),
                    ),
                  if (data.habits.isNotEmpty)
                    _HabitChips(data: data, onToggle: actions.toggleHabit),
                  if (data.insights.isNotEmpty)
                    _Insights(insights: data.insights, actions: actions),
                ],
              ),
            ),
            ...eventGroups(
                context, data.groups, data.layout, actions.openEvent),
            // The colour of the scene goes on to the end of the screen.
            const SliverFillRemaining(
                hasScrollBody: false, child: SizedBox(height: 20)),
          ],
        ),
      ),
    ];
  }

  @override
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
          LookLayout layout, ValueChanged<EventModel> onOpen) =>
      <Widget>[
        for (final EventGroup group in groups) ...<Widget>[
          SliverToBoxAdapter(
              child: _Title(group.title, count: group.events.length)),
          if (layout == LookLayout.cards)
            _cards(context, group.events, onOpen)
          else
            SliverList.builder(
              itemCount: group.events.length,
              itemBuilder: (_, int i) => _EventRow(
                event: group.events[i],
                isSmall: layout == LookLayout.compact,
                onTap: () => onOpen(group.events[i]),
              ),
            ),
        ],
      ];

  @override
  Widget folderRow(BuildContext context, List<FolderSummary> folders,
          LookActions actions) =>
      FolderRow(
        folders: folders,
        actions: actions,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        spacing: 9,
        card: (FolderSummary folder, VoidCallback onTap) =>
            _FolderCard(folder: folder, onTap: onTap),
        add: (VoidCallback onTap) => _AddFolder(onTap: onTap),
      );

  @override
  Widget folderHeader(BuildContext context, FolderSummary folder,
          {required Widget back, required List<Widget> actions}) =>
      _FolderHeader(folder: folder, back: back, actions: actions);

  /// Rows of cards, each as high as its longest name needs.
  Widget _cards(BuildContext context, List<EventModel> events,
      ValueChanged<EventModel> onOpen) {
    const double side = 14;
    const double gap = 10;
    final double room = MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal -
        2 * side;
    // Large text needs wider cards, or its words would be broken.
    final double least = 120 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final int columns = math.max(
        1,
        math.min(((room + gap) / (230 + gap)).ceil(),
            (room + gap) ~/ (least + gap)));
    final double width = (room - gap * (columns - 1)) / columns;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: side),
      sliver: SliverList.builder(
        itemCount: (events.length / columns).ceil(),
        itemBuilder: (_, int row) => Padding(
          padding: const EdgeInsets.only(bottom: gap),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: <Widget>[
                for (final EventModel event
                    in events.skip(row * columns).take(columns))
                  SizedBox(
                    width: width,
                    child: _EventCard(
                      event: event,
                      pictureHeight: math.min(width * 0.6, 150),
                      onTap: () => onOpen(event),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  List<Widget> habits(
      BuildContext context, LookData data, LookActions actions) {
    final LookStyle style = LookStyle.of(context);
    final List<HabitModel> habits = data.habits;
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text('Habits',
                        style: style.heading(
                            textStyle:
                                TextStyle(fontSize: 30, color: style.ink))),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (habits.isNotEmpty)
                        _HeaderButton(
                          tooltip: data.fiveWeeks
                              ? 'Show one week'
                              : 'Show five weeks',
                          icon: data.fiveWeeks
                              ? Icons.calendar_view_week_rounded
                              : Icons.calendar_view_month_rounded,
                          onPressed: actions.toggleFiveWeeks,
                        ),
                      _HeaderButton(
                        tooltip: 'Reminders',
                        icon: Icons.notifications_none_rounded,
                        onPressed: actions.openReminders,
                      ),
                    ],
                  ),
                ],
              ),
              if (habits.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(data.habitSummary!, style: _text(14, style.dim)),
                ),
            ],
          ),
        ),
      ),
      if (habits.isEmpty)
        SliverToBoxAdapter(child: _NoHabits(onAdd: actions.addHabit))
      else
        SliverLayoutBuilder(
          builder: (_, SliverConstraints constraints) {
            // A few habits share the screen; more of them scroll.
            final double share =
                (constraints.viewportMainAxisExtent - 90) / habits.length;
            return SliverList.builder(
              itemCount: habits.length,
              itemBuilder: (_, int i) => _HabitBand(
                key: ValueKey<String>(habits[i].id),
                habit: habits[i],
                color: _bandColor(habits, i),
                index: i,
                today: data.today,
                fiveWeeks: data.fiveWeeks,
                minHeight: share.clamp(204, 250),
                onOpen: () => actions.openHabit(habits[i]),
                onToggle: () => actions.toggleHabit(habits[i]),
              ),
            );
          },
        ),
    ];
  }

  @override
  Widget eventHeader(BuildContext context, EventModel event,
      {required Widget back, required List<Widget> actions}) {
    final double scale = _sceneScale(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _Scene(
        art: SceneArt.of(event, Theme.of(context).brightness),
        event: event,
        pictureHeight: MediaQuery.paddingOf(context).top + 54 + 232 * scale,
        scale: scale,
        numberSize: 136 * scale,
        buttons: Row(children: <Widget>[back, const Spacer(), ...actions]),
        caption: _Caption(event: event, date: longDate(eventDate(event))),
      ),
    );
  }

  @override
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close}) {
    // Low, to leave room for the keyboard. The scene is smaller so that it
    // stays clear of the number.
    final double scale = _sceneScale(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _Scene(
        art: SceneArt.of(draft, Theme.of(context).brightness),
        event: draft,
        pictureHeight: MediaQuery.paddingOf(context).top + 118 * scale,
        scale: 0.74 * scale,
        numberSize: 84 * scale,
        buttons: Row(children: <Widget>[const Spacer(), close]),
        inset: 40 * scale,
        numberBesideButtons: true,
        caption: _Caption(
            event: draft,
            title: draft.title.trim().isEmpty ? 'Your new event' : null),
      ),
    );
  }

  @override
  Widget navBar(BuildContext context,
      {required int tab,
      required ValueChanged<int> onTab,
      required VoidCallback onAdd}) {
    // On the first tab in the colour of the scene that is shown.
    if (tab == 0) {
      return _Shown(
          builder: (_, SceneColors colors) =>
              _NavBar(colors: colors, tab: tab, onTab: onTab, onAdd: onAdd));
    }
    return _NavBar(
        colors: _colorsOf(context, null), tab: tab, onTab: onTab, onAdd: onAdd);
  }

  @override
  Widget thumbnail(BuildContext context) {
    const SceneArt art = SceneArt.empty(Brightness.light, scene: Scene.beach);
    Widget line(double width, Color color) => Container(
        width: width,
        height: 5,
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(3)));
    return ColoredBox(
      color: art.colors.tint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ClipRect(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                CustomPaint(
                  painter: const ScenePainter(art, scale: 0.46, below: 40),
                  child: Container(
                    width: 110,
                    height: 84,
                    padding: const EdgeInsets.fromLTRB(8, 4, 0, 0),
                    child: Text('23',
                        style: _heading(
                            textStyle: TextStyle(
                                fontSize: 38,
                                height: 1.1,
                                color: art.colors.ink))),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
                  child: line(52, Colors.white),
                ),
              ],
            ),
          ),
          for (final Scene scene in <Scene>[
            Scene.birthday,
            Scene.concert,
            Scene.home,
          ])
            Padding(
              padding: const EdgeInsets.only(left: 7, top: 5),
              child: Row(
                children: <Widget>[
                  CustomPaint(
                    size: const Size(22, 18),
                    painter: ScenePainter.stamp(
                        SceneArt.empty(Brightness.light, scene: scene)),
                  ),
                  const SizedBox(width: 7),
                  line(44, const Color(0xFFB9CBD0)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The event whose scene is shown on the first tab, or null without any. The
/// scroll view and the bottom bar both follow it, and swiping changes nothing
/// else.
final ValueNotifier<EventModel?> _shown = ValueNotifier<EventModel?>(null);

SceneColors _colorsOf(BuildContext context, EventModel? event) {
  final Brightness brightness = Theme.of(context).brightness;
  return (event == null
          ? SceneArt.empty(brightness)
          : SceneArt.of(event, brightness))
      .colors;
}

SystemUiOverlayStyle _barStyle(SceneColors colors) =>
    colors.sky.computeLuminance() > 0.35
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;

TextStyle _text(double size, Color color,
        [FontWeight weight = FontWeight.w600]) =>
    ScenesViews._body(
        textStyle: TextStyle(
            fontSize: size, height: 1.25, color: color, fontWeight: weight));

Duration _duration(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: milliseconds);

/// How large the drawings are: as wide as a phone, but never higher than half
/// of a screen that lies on its side.
double _sceneScale(BuildContext context) {
  final Size size = MediaQuery.sizeOf(context);
  final double width = size.width - MediaQuery.paddingOf(context).horizontal;
  return math.min(width / 360, size.height / 560).clamp(0.7, 1.25);
}

/// Rebuilds when another scene is shown.
class _Shown extends StatelessWidget {
  const _Shown({required this.builder});

  final Widget Function(BuildContext context, SceneColors colors) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<EventModel?>(
        valueListenable: _shown,
        builder: (BuildContext context, EventModel? event, _) =>
            builder(context, _colorsOf(context, event)),
      );
}

/// The page colour of the scene that is shown. All parts that use it change
/// together when another one comes up.
class _Tint extends StatelessWidget {
  const _Tint({required this.builder, required this.child});

  final Widget Function(Color color, Widget? child) builder;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Shown(
        builder: (BuildContext context, SceneColors colors) =>
            TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: colors.tint),
          duration: _duration(context, 350),
          builder: (_, Color? color, Widget? child) =>
              builder(color ?? colors.tint, child),
          child: child,
        ),
      );
}

/// Once the page is scrolled, keeps its text from running through the clock.
/// Takes no room, so that the scene starts at the top of the screen.
class _StatusBarCover extends SingleChildRenderObjectWidget {
  const _StatusBarCover({required this.height, required Widget super.child});

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStatusBarCover(height);

  @override
  void updateRenderObject(
          BuildContext context, _RenderStatusBarCover renderObject) =>
      renderObject.height = height;
}

class _RenderStatusBarCover extends RenderSliverSingleBoxAdapter {
  _RenderStatusBarCover(this._height);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(BoxConstraints.tightFor(
        width: constraints.crossAxisExtent, height: _height));
    final bool scrolled = constraints.scrollOffset > 4;
    geometry = SliverGeometry(
      paintExtent: math.min(_height, constraints.remainingPaintExtent),
      layoutExtent: 0,
      maxPaintExtent: _height,
      hitTestExtent: 0,
      visible: scrolled && _height > 0,
    );
  }
}

/// A picture with the count in its sky, and [caption] on the band below. If it
/// [fills] its parent, a short caption leaves more sky, not an empty band.
class _Scene extends StatelessWidget {
  const _Scene({
    required this.art,
    this.pictureHeight = 0,
    this.fills = false,
    required this.scale,
    required this.caption,
    this.event,
    this.exact,
    this.numberSize = 0,
    this.buttons,
    this.inset = 0,
    this.numberBesideButtons = false,
  });

  final SceneArt art;
  final EventModel? event;

  /// The count to the day, below the large number.
  final String? exact;
  final double pictureHeight;
  final bool fills;
  final double scale;
  final double numberSize;
  final double inset;
  final Widget caption;

  /// Over the picture, below the status bar.
  final Widget? buttons;
  final bool numberBesideButtons;

  @override
  Widget build(BuildContext context) {
    final SceneColors colors = art.colors;
    // The picture fills the screen, but nothing to read or press may be behind
    // a camera at the side. The pages with a safe area have no padding here.
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final double top = padding.top;
    final EventModel? event = this.event;
    final Color round = colors.card;
    final Widget picture = ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          // More than any name needs; the rest is clipped.
          painter: ScenePainter(art, scale: scale, inset: inset, below: 2000),
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _barStyle(colors),
      child: ClipRect(
        child: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (fills)
                  Expanded(child: picture)
                else
                  SizedBox(height: pictureHeight, child: picture),
                DefaultTextStyle.merge(
                  style: TextStyle(color: colors.onGround),
                  child: Padding(
                    padding: EdgeInsets.only(
                        left: padding.left, right: padding.right),
                    child: caption,
                  ),
                ),
              ],
            ),
            if (event != null)
              Positioned(
                left: 20 + padding.left,
                right: 20 + padding.right,
                top: top + (buttons == null || numberBesideButtons ? 2 : 54),
                child: _SkyCount(
                  event: event,
                  exact: exact,
                  colors: colors,
                  size: numberSize,
                ),
              ),
            if (buttons != null)
              Positioned(
                left: 8 + padding.left,
                right: 8 + padding.right,
                top: top + 4,
                child: IconButtonTheme(
                  data: IconButtonThemeData(
                    style: IconButton.styleFrom(
                      backgroundColor: round,
                      foregroundColor: LookStyle.of(context).ink,
                      fixedSize: const Size.square(44),
                      // Always 48 to the finger.
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: LookStyle.of(context).ink),
                    child: buttons!,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The large number. Up to two digits can have the unit [beside] them, longer
/// ones have it below, so that they stay clear of the picture on the right.
class _SkyCount extends StatelessWidget {
  const _SkyCount({
    required this.event,
    this.exact,
    required this.colors,
    required this.size,
    this.unitSize = 20,
    this.beside = true,
  });

  final EventModel event;
  final String? exact;
  final SceneColors colors;
  final double size;
  final double unitSize;
  final bool beside;

  /// A rim of sky, so that the text can be read in front of a tree or a tower.
  List<Shadow> _rim(double width) => <Shadow>[
        for (int i = 0; i < 12; i++)
          Shadow(
              color: colors.sky,
              offset: Offset.fromDirection(i * math.pi / 6, width)),
      ];

  @override
  Widget build(BuildContext context) {
    final EventCount count = EventCount.of(event);
    final int length = count.numberText.length;
    // An imported date can be so far away that there are six digits.
    final double fontSize =
        size * const <double>[1, 1, 0.84, 0.72, 0.6][math.min(length, 5) - 1];
    final Widget number = Text(
      count.numberText,
      textScaler: TextScaler.noScaling,
      style: lookFont(
        LookFontFamily.caprasimo,
        TextStyle(
            fontSize: fontSize,
            height: 1.06,
            color: colors.ink,
            shadows: _rim(3)),
        weight: FontWeight.w400,
        letterSpacing: -0.03 * fontSize,
      ),
    );
    final bool beside = this.beside && length < 3;
    final Widget unit = Text(
      beside ? _twoLines(count) : count.phrase,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5),
      style: _text(unitSize, colors.ink, FontWeight.w700)
          .copyWith(height: 1.1, shadows: _rim(unitSize / 8)),
    );
    return Semantics(
      label: count.sentence,
      excludeSemantics: true,
      child: FractionallySizedBox(
        alignment: Alignment.topLeft,
        widthFactor: 0.72,
        child: FittedBox(
          alignment: Alignment.topLeft,
          fit: BoxFit.scaleDown,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (beside)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    number,
                    const SizedBox(width: 10),
                    // Its last line stands on the line of the number.
                    Padding(
                      padding: EdgeInsets.only(bottom: fontSize * 0.2),
                      child: unit,
                    ),
                  ],
                )
              else ...<Widget>[number, if (!count.isToday) unit],
              if (exact != null)
                // A long one goes on below, to stay clear of the picture.
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.54),
                  child: Text(
                    _unbroken(exact!),
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.3),
                    style: _text(15, colors.ink).copyWith(shadows: _rim(2)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "days" above "to go" or "since", for beside a number.
String _twoLines(EventCount count) =>
    '${count.unit}\n${count.isPast ? 'since' : 'to go'}';

/// [text] with numbers kept on one line with what they count: "3 days".
String _unbroken(String text) => text.replaceAll(RegExp(r'(?<=\d) '), '\u00A0');

/// What a screen reader says for an event. [exact] is the count to the day, if
/// it is shown.
String _spoken(EventModel event, String? exact) => <String>[
      event.title,
      EventCount.of(event).sentence,
      if (exact != null) exact,
      longDate(eventDate(event)),
      if (event.category != 'Other') event.category,
      if (event.isPinned) 'pinned',
    ].join(', ');

/// The same for the rows and cards, which show [eventExtras].
String _spokenInList(EventModel event) => _spoken(event,
    event.countUnit == EventCountUnit.days ? null : EventCount.exactly(event));

/// Name and date, on the band below the picture.
class _Caption extends StatelessWidget {
  const _Caption({
    required this.event,
    this.title,
    this.date,
    this.end = 0,
    this.bottom = 0,
  });

  final EventModel event;
  final String? title;
  final String? date;

  /// Kept free beside the date.
  final double end;

  /// Kept free below it.
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final String title = this.title ?? event.title;
    final Color? color = DefaultTextStyle.of(context).style.color;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 15, 20, 15 + bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              '$title\u00A0${event.emoji}',
              style: ScenesViews._heading(
                textStyle: TextStyle(
                    fontSize: title.length > 22 ? 20 : 24,
                    height: 1.15,
                    color: color),
              ),
            ),
          ),
          if (date != null)
            Padding(
              padding: EdgeInsets.only(top: 5, right: end),
              child: Row(
                children: <Widget>[
                  if (event.isPinned)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: Icon(Icons.push_pin_rounded,
                          size: 16, color: color, semanticLabel: 'Pinned'),
                    ),
                  Expanded(
                    child: Text(date!, style: _text(15, color!)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The coming events as scenes to swipe through.
class _Reel extends StatefulWidget {
  const _Reel({required this.events, required this.onOpen});

  final List<EventModel> events;
  final ValueChanged<EventModel> onOpen;

  @override
  State<_Reel> createState() => _ReelState();
}

class _ReelState extends State<_Reel> {
  /// Coming back to the tab shows the same scene again.
  late int _page = math.max(0, _indexOf(_shown.value));

  // Not kept in the PageStorage: there the page would share its place with the
  // scroll position of the list around it.
  late final PageController _controller =
      PageController(initialPage: _page, keepPage: false);

  int _indexOf(EventModel? event) =>
      widget.events.indexWhere((EventModel e) => e.id == event?.id);

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(_Reel old) {
    super.didUpdateWidget(old);
    // The same event may have moved to another place, or be gone. A new first
    // one is shown, as it is not in the list below.
    final int found = _indexOf(old.events[_page]);
    final int page = widget.events.first.id != old.events.first.id
        ? 0
        : math.min(found < 0 ? _page : found, widget.events.length - 1);
    if (page != _page) {
      _page = page;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.jumpToPage(_page);
      });
    }
    _show();
  }

  /// Not during a build, as others listen.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _shown.value = widget.events[_page];
      });

  void _onPage(int page) {
    setState(() => _page = page);
    _shown.value = widget.events[page];
  }

  void _next() {
    final int page = (_page + 1) % widget.events.length;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(page,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int count = widget.events.length;
    final double scale = _sceneScale(context);
    final double height = MediaQuery.paddingOf(context).top + 226 * scale;
    // The dots are beside the date, or below it if the text is large.
    final bool dotsBelow = MediaQuery.textScalerOf(context).scale(15) > 20;
    final double end = count > 1 && !dotsBelow ? 58 + count * 11 : 0;
    _Caption caption(EventModel event) => _Caption(
        event: event,
        date: <String>[
          shortDate(eventDate(event)),
          if (event.category != 'Other') event.category,
        ].join(' · '),
        end: end,
        bottom: count > 1 && dotsBelow ? 34 : 0);
    return Stack(
      children: <Widget>[
        // All pages are as high as the one with the longest name.
        ExcludeSemantics(
          child: Visibility.maintain(
            visible: false,
            child: Padding(
              padding: EdgeInsets.only(top: height),
              child: Stack(
                children: <Widget>[
                  for (final EventModel event in widget.events) caption(event),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: PageView.builder(
            controller: _controller,
            onPageChanged: _onPage,
            itemCount: count,
            itemBuilder: (BuildContext context, int i) {
              final EventModel event = widget.events[i];
              final String? exact = EventCount.exactly(event);
              return Semantics(
                button: true,
                label: _spoken(event, exact),
                onTap: () => widget.onOpen(event),
                excludeSemantics: true,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    _Scene(
                      art: SceneArt.of(event, Theme.of(context).brightness),
                      event: event,
                      exact: exact,
                      fills: true,
                      scale: scale,
                      numberSize: 128 * scale,
                      caption: caption(event),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(onTap: () => widget.onOpen(event)),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (count > 1)
          Positioned(
            right: 8,
            bottom: 2,
            child: _Shown(
              builder: (_, SceneColors colors) => Semantics(
                button: true,
                label: 'Next event',
                onTap: _next,
                excludeSemantics: true,
                child: InkResponse(
                  onTap: _next,
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: <Widget>[
                        for (int i = 0; i < count; i++)
                          AnimatedContainer(
                            duration: _duration(context, 200),
                            width: i == _page ? 16 : 7,
                            height: 7,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: i == _page ? colors.onGround : null,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                  color: colors.onGround, width: 1.5),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right_rounded,
                            size: 28, color: colors.onGround),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The balloon, while there is nothing to count down to.
class _Empty extends StatefulWidget {
  const _Empty({
    required this.hasEvents,
    required this.category,
    required this.onAdd,
  });

  /// Whether there are any, though none of them is ahead.
  final bool hasEvents;

  /// If only its events are shown.
  final String? category;
  final VoidCallback onAdd;

  @override
  State<_Empty> createState() => _EmptyState();
}

class _EmptyState extends State<_Empty> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _shown.value = null);
  }

  @override
  Widget build(BuildContext context) {
    final SceneArt art = SceneArt.empty(Theme.of(context).brightness);
    final Color color = art.colors.onGround;
    final double scale = _sceneScale(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Scene(
          art: art,
          pictureHeight: MediaQuery.paddingOf(context).top + 226 * scale,
          scale: scale,
          caption: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.category != null
                      ? 'Nothing coming up in ${widget.category}'
                      : widget.hasEvents
                          ? 'Nothing coming up'
                          : 'What are you looking forward to?',
                  style: ScenesViews._heading(
                      textStyle:
                          TextStyle(fontSize: 23, height: 1.15, color: color)),
                ),
                const SizedBox(height: 6),
                Text(
                    'A birthday, a trip, or days since something that matters.',
                    style: _text(15, color)),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: FilledButton(
              onPressed: widget.onAdd, child: const Text('Add an event')),
        ),
      ],
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: LookStyle.of(context).ink),
          onPressed: onPressed,
        ),
      );
}

class _Title extends StatelessWidget {
  const _Title(this.text, {required this.count});

  final String text;

  /// Of the events below.
  final int count;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      header: true,
      label: '$text, ${DateHelpers.plural(count, 'event')}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Text.rich(
          TextSpan(
            text: text,
            style: ScenesViews._heading(
                textStyle: TextStyle(fontSize: 19, color: style.ink)),
            children: <InlineSpan>[
              TextSpan(text: '  $count', style: _text(15, style.dim)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The colour of an event for the paper of its stamp, where it can be told from
/// the page.
Color _paper(BuildContext context, SceneArt art) =>
    readableOn(LookStyle.of(context).ground, art.accent);

/// A postage stamp with a piece of the event's scene.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.event, required this.isSmall});

  final EventModel event;
  final bool isSmall;

  @override
  Widget build(BuildContext context) {
    final SceneArt art = SceneArt.of(event, Theme.of(context).brightness);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: isSmall ? 46 : 64,
          height: isSmall ? 40 : 56,
          child: CustomPaint(
            painter: StampPainter(_paper(context, art)),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: CustomPaint(painter: ScenePainter.stamp(art)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small line of a row or card, after a pin if the event has one.
class _Details extends StatelessWidget {
  const _Details({
    required this.event,
    required this.parts,
    required this.style,
    this.maxLines,
  });

  final EventModel event;
  final List<String> parts;
  final TextStyle style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final double pin = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (event.isPinned)
          Padding(
            padding: EdgeInsets.only(top: pin / 8, right: 3),
            child: Icon(Icons.push_pin_rounded, size: pin, color: style.color),
          ),
        Expanded(
          child: Text(
            parts.map(_unbroken).join(' · '),
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.isSmall,
    required this.onTap,
  });

  final EventModel event;

  /// For the compact list.
  final bool isSmall;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    final Widget number = Text(
      count.numberText,
      style: ScenesViews._heading(
        textStyle: TextStyle(
            fontSize:
                isSmall ? (count.isToday ? 17 : 21) : (count.isToday ? 20 : 26),
            height: 1.1,
            color: style.ink),
      ),
    );
    final TextStyle unit = _text(isSmall ? 12 : 13, style.dim, FontWeight.w500)
        .copyWith(height: 1.1);
    // Beside the name a long or enlarged number may leave no room for whole
    // words. Without the stamp and the gaps the row has 122 less.
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final bool below = MediaQuery.sizeOf(context).width -
            122 -
            scaler.scale(48.0 + 16 * count.numberText.length) <
        scaler.scale(100);
    return Semantics(
      button: true,
      label: _spokenInList(event),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding:
                EdgeInsets.fromLTRB(16, isSmall ? 2 : 5, 20, isSmall ? 2 : 5),
            child: Row(
              children: <Widget>[
                _Stamp(event: event, isSmall: isSmall),
                SizedBox(width: isSmall ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${event.title}\u00A0${event.emoji}',
                        maxLines: isSmall ? 2 : null,
                        overflow: isSmall ? TextOverflow.ellipsis : null,
                        style: _text(
                            isSmall ? 15 : 16, style.ink, FontWeight.w700),
                      ),
                      _Details(
                        event: event,
                        parts: <String>[
                          shortDate(eventDate(event)),
                          if (!isSmall)
                            ...eventExtras(event)
                          else if (event.category != 'Other')
                            event.category,
                        ],
                        maxLines: isSmall ? (below ? 2 : 1) : null,
                        style: _text(
                            isSmall ? 13 : 14, style.dim, FontWeight.w500),
                      ),
                      if (below)
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: <Widget>[
                            number,
                            if (!count.isToday) Text(count.phrase, style: unit),
                          ],
                        ),
                    ],
                  ),
                ),
                if (!below) ...<Widget>[
                  const SizedBox(width: 10),
                  number,
                  if (!count.isToday)
                    Container(
                      constraints: const BoxConstraints(minWidth: 44),
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(_twoLines(count), style: unit),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The whole scene of an event as a large stamp.
class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.pictureHeight,
    required this.onTap,
  });

  final EventModel event;
  final double pictureHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final SceneArt art = SceneArt.of(event, Theme.of(context).brightness);
    final SceneColors colors = art.colors;
    // The sky is as high as in the large scene.
    final double scale = pictureHeight / 226;
    return Semantics(
      button: true,
      label: _spokenInList(event),
      onTap: onTap,
      excludeSemantics: true,
      child: CustomPaint(
        painter: StampPainter(_paper(context, art)),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: ClipRect(
            child: Stack(
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(
                      height: pictureHeight,
                      child: CustomPaint(
                        painter: ScenePainter(art, scale: scale, below: 2000),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(9, 2, 9, 0),
                          child: _SkyCount(
                            event: event,
                            colors: colors,
                            size: 104 * scale,
                            unitSize: 13,
                            beside: false,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(9, 9, 9, 9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${event.title}\u00A0${event.emoji}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: ScenesViews._heading(
                              textStyle: TextStyle(
                                  fontSize: 16,
                                  height: 1.15,
                                  color: colors.onGround),
                            ),
                          ),
                          const SizedBox(height: 4),
                          _Details(
                            event: event,
                            parts: <String>[
                              shortDate(eventDate(event)),
                              ...eventExtras(event),
                            ],
                            style: _text(13, colors.onGround),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: onTap),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Today's habits, ticked with one tap. Up to three share the width if their
/// names are short enough; otherwise they are pushed along.
class _HabitChips extends StatelessWidget {
  const _HabitChips({required this.data, required this.onToggle});

  static const double _gap = 8;

  /// What a chip needs beside its text.
  static const double _around = 55;

  final LookData data;
  final ValueChanged<HabitModel> onToggle;

  @override
  Widget build(BuildContext context) {
    final int count = data.habits.length;
    final double letter = MediaQuery.textScalerOf(context).scale(7.6);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 2),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double room =
              (constraints.maxWidth - 28 - _gap * (count - 1)) / count -
                  _around;
          final bool fits = count <= 3 &&
              data.habits.every((HabitModel h) =>
                  h.title.length * letter < room * 2 &&
                  h.title
                      .split(' ')
                      .every((String word) => word.length * letter < room));
          Widget row(Widget Function(HabitModel habit) chip) => IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: <Widget>[
                    for (final HabitModel habit in data.habits) chip(habit),
                  ],
                ),
              );
          if (fits) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: row((HabitModel h) => Expanded(child: _chip(context, h))),
            );
          }
          return SingleChildScrollView(
            key: const PageStorageKey<String>('habit chips'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: row(
              (HabitModel h) => ConstrainedBox(
                constraints: BoxConstraints(
                    minWidth: 100,
                    maxWidth:
                        math.min(constraints.maxWidth * 0.8, letter * 30)),
                child: _chip(context, h),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chip(BuildContext context, HabitModel habit) {
    final bool done = habit.isCheckedOn(data.today);
    return _Shown(
      builder: (_, SceneColors colors) => Semantics(
        button: true,
        checked: done,
        label: habit.title,
        onTap: () => onToggle(habit),
        excludeSemantics: true,
        child: Material(
          color: colors.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onToggle(habit),
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.fromLTRB(8, 5, 6, 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AnimatedContainer(
                    duration: _duration(context, 180),
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? colors.deep : null,
                      border: Border.all(color: colors.deep, width: 2),
                    ),
                    child: done
                        ? Icon(Icons.check_rounded,
                            size: 22, color: colors.onDeep)
                        : Text(habit.emoji,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(fontSize: 16)),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(habit.title,
                        style: _text(13, LookStyle.of(context).ink)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A folder with a small scene looking out of it: the emoji on a hill.
class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.folder, required this.onTap});

  final FolderSummary folder;
  final VoidCallback onTap;

  /// Where the front of the folder begins.
  static const double _front = 52;

  @override
  Widget build(BuildContext context) => FolderButton(
        label: folder.spoken,
        onTap: onTap,
        child: CustomPaint(
          painter: _FolderPainter(
            folderColor(context, folder.folder.color),
            front: _front,
            isNight: Theme.of(context).brightness == Brightness.dark,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 126),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _FolderEmoji(folder.folder.emoji, height: _front, size: 34),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      child: FolderWords(
                        folder,
                        name: ScenesViews._heading(
                            textStyle: const TextStyle(
                                fontSize: 16,
                                height: 1.2,
                                color: Colors.white)),
                        status: _text(14, Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Stands on the front of its folder. As wide as that lets it be.
class _FolderEmoji extends StatelessWidget {
  const _FolderEmoji(this.emoji, {required this.height, required this.size});

  final String emoji;
  final double height;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: 126,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Text(emoji,
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size, height: 1.1)),
          ),
        ),
      );
}

/// Back with a tab, a window with sky, sun and hills, and the front.
class _FolderPainter extends CustomPainter {
  const _FolderPainter(this.color,
      {required this.front, required this.isNight, this.isLarge = false});

  final Color color;

  /// Where the front begins.
  final double front;
  final bool isNight;
  final bool isLarge;

  @override
  void paint(Canvas canvas, Size size) {
    final double tab = isLarge ? 14 : 9;
    final double frame = isLarge ? 12 : 8;
    final Radius radius = Radius.circular(isLarge ? 22 : 14);
    final double w = size.width;
    final Paint back = Paint()..color = Color.lerp(color, Colors.black, 0.24)!;
    canvas
      ..drawRRect(
          RRect.fromLTRBR(0, 0, math.min(w * 0.42, 150), size.height, radius),
          back)
      ..drawRRect(RRect.fromLTRBR(0, tab, w, size.height, radius), back);

    final Rect window =
        Rect.fromLTRB(frame, tab + frame * 0.7, w - frame, front + radius.y);
    final Color sky = isNight
        ? Color.lerp(color, const Color(0xFF101A30), 0.72)!
        : Color.lerp(color, Colors.white, 0.8)!;
    Paint hill(double strength) => Paint()
      ..color = Color.lerp(sky, color, isNight ? strength + 0.1 : strength)!;
    final double h = front - window.top;
    canvas
      ..save()
      ..clipRRect(
          RRect.fromRectAndRadius(window, Radius.circular(isLarge ? 12 : 7)))
      ..drawRect(window, Paint()..color = sky)
      ..drawCircle(
          Offset(w * 0.84, window.top + h * 0.34),
          h * 0.16,
          Paint()
            ..color =
                isNight ? const Color(0xFFFFF0B8) : const Color(0xFFFFCB5C))
      ..drawOval(
          Rect.fromCenter(
              center: Offset(w * 0.2, front + h * 0.3),
              width: w * 0.95,
              height: h * 1.35),
          hill(0.26))
      ..drawOval(
          Rect.fromCenter(
              center: Offset(w * 0.86, front + h * 0.45),
              width: w,
              height: h * 1.3),
          hill(0.4))
      ..restore()
      ..drawRRect(RRect.fromLTRBR(0, front, w, size.height, radius),
          Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FolderPainter old) =>
      old.color != color ||
      old.front != front ||
      old.isNight != isNight ||
      old.isLarge != isLarge;
}

class _AddFolder extends StatelessWidget {
  const _AddFolder({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FolderButton(
        label: newFolderLabel,
        onTap: onTap,
        child: Padding(
          // The tab is above the others.
          padding: const EdgeInsets.only(top: 9),
          child: _Shown(
            builder: (_, SceneColors colors) => Material(
              color: colors.card,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: 54,
                  child: Icon(Icons.add_rounded, color: colors.deep),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The folder over the whole width of its page.
class _FolderHeader extends StatelessWidget {
  const _FolderHeader({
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
    final double front = isLow ? 74 : 142;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(children: <Widget>[back, const Spacer(), ...actions]),
            const SizedBox(height: 4),
            CustomPaint(
              painter: _FolderPainter(
                folderColor(context, folder.folder.color),
                front: front,
                isNight: Theme.of(context).brightness == Brightness.dark,
                isLarge: true,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: _FolderEmoji(folder.folder.emoji,
                        height: front, size: isLow ? 44 : 88),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: <Widget>[
                        Semantics(
                          header: true,
                          child: Text(folder.folder.name,
                              style: ScenesViews._heading(
                                  textStyle: const TextStyle(
                                      fontSize: 27,
                                      height: 1.15,
                                      color: Colors.white))),
                        ),
                        Text(folder.details, style: _text(15, Colors.white)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is worth knowing, as notes with a small stamp. Those that open
/// something are cards like the habits above; the others lie flat on the page.
class _Insights extends StatelessWidget {
  const _Insights({required this.insights, required this.actions});

  final List<Insight> insights;
  final LookActions actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) =>
              SingleChildScrollView(
            key: const PageStorageKey<String>('insights'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: <Widget>[
                  for (final Insight insight in insights)
                    ConstrainedBox(
                      // A card that is held stays the same one if a sync
                      // changes the others.
                      key: ValueKey<InsightKind>(insight.kind),
                      // As much wider as text of this size gets: Android
                      // enlarges large values less.
                      constraints: BoxConstraints(
                          maxWidth: math.min(
                              constraints.maxWidth * 0.8,
                              260 *
                                  MediaQuery.textScalerOf(context).scale(14) /
                                  14)),
                      child: _card(context, insight),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _card(BuildContext context, Insight insight) {
    final LookStyle style = LookStyle.of(context);
    final VoidCallback? onTap = insightTap(insight, actions);
    final VoidCallback? onRefuse = insightRefusal(insight, actions);
    return _Shown(
      builder: (_, SceneColors colors) => Semantics(
        container: true,
        button: onTap != null,
        label:
            onRefuse == null ? '${insight.title}, ${insight.subtitle}' : null,
        onTap: onRefuse == null ? onTap : null,
        // The button inside has to be heard as well.
        excludeSemantics: onRefuse == null,
        child: Material(
          color: onTap == null ? Colors.transparent : colors.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.fromLTRB(8, 7, 6, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CustomPaint(
                    painter:
                        StampPainter(onTap == null ? colors.card : colors.tint),
                    child: SizedBox.square(
                      dimension: 40,
                      child: Center(
                        child: insight.emoji != null
                            ? Text(insight.emoji!,
                                textScaler: TextScaler.noScaling,
                                style: const TextStyle(fontSize: 19))
                            : Icon(_icon(insight.kind),
                                size: 21, color: colors.deep),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(insight.title,
                            style: _text(14, style.ink, FontWeight.w700)),
                        Text(insight.subtitle,
                            style: _text(13, style.dim, FontWeight.w500)),
                      ],
                    ),
                  ),
                  if (onRefuse != null)
                    RefuseButton(onPressed: onRefuse)
                  else if (onTap == null)
                    const SizedBox(width: 6)
                  else
                    Icon(Icons.chevron_right_rounded,
                        size: 22, color: style.dim),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static IconData _icon(InsightKind kind) => switch (kind) {
        InsightKind.comingUp => Icons.event_repeat_rounded,
        InsightKind.folder => Icons.folder_outlined,
        InsightKind.busyDay => Icons.calendar_month_rounded,
        InsightKind.momentum => Icons.local_fire_department_rounded,
        InsightKind.milestone => Icons.emoji_events_rounded,
        InsightKind.balance => Icons.pie_chart_rounded,
      };
}

/// The habit's own colour, or another one if an earlier habit has it already:
/// many people never change it, and bands of one colour would run together.
Color _bandColor(List<HabitModel> habits, int index) {
  const List<int> others = <int>[
    0xFF2358A3, 0xFF17705A, 0xFF9C2350, 0xFF8A4A1C, 0xFF5A3F9C, 0xFF0B6078, //
  ];
  final int own = habits[index].color;
  return Color(habits.take(index).any((HabitModel h) => h.color == own)
      ? others[index % others.length]
      : own);
}

/// A habit as a stretch of land, over which a sun rises on every day done.
class _HabitBand extends StatelessWidget {
  const _HabitBand({
    super.key,
    required this.habit,
    required this.color,
    required this.index,
    required this.today,
    required this.fiveWeeks,
    required this.minHeight,
    required this.onOpen,
    required this.onToggle,
  });

  final HabitModel habit;
  final Color color;
  final int index;
  final DateTime today;

  /// Shows five weeks in place of the seven suns.
  final bool fiveWeeks;
  final double minHeight;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final bool night = Theme.of(context).brightness == Brightness.dark;
    final LandColors colors = LandColors.of(color, night: night);
    final int streak = habit.currentStreakOn(today);
    final String? best = bestStreakText(habit, today);
    final bool done = habit.isCheckedOn(today);
    final List<DateTime> days = DateHelpers.lastNDays(7);
    final List<bool> checked = <bool>[
      for (final DateTime day in days) habit.isCheckedOn(day),
    ];
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: done ? 1 : 0),
        duration: _duration(context, 450),
        curve: Curves.easeOutBack,
        builder: (_, double up, Widget? child) => CustomPaint(
          painter: SunsPainter(
            land: Land.of(habit, index),
            colors: colors,
            days: fiveWeeks ? const <bool>[] : checked,
            today: up.clamp(0, 1.15),
            night: night,
          ),
          child: child,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onOpen,
            // For screen readers the name is the button.
            excludeFromSemantics: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: fiveWeeks ? 0 : minHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                          child: _name(streak, best == null ? '' : ' · $best')),
                      _tick(done),
                      Padding(
                        padding: const EdgeInsets.only(top: 17, right: 4),
                        child:
                            HabitMenuButton(habit: habit, color: Colors.white),
                      ),
                    ],
                  ),
                  if (fiveWeeks)
                    _weeks(context)
                  else ...<Widget>[
                    const SizedBox(height: 74),
                    _week(days),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// On a card of its own, as the land behind has too many colours.
  Widget _weeks(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: LookStyle.of(context).card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: HabitWeeks(
              // In the colour of the band.
              habit: habit.copyWith(color: color.toARGB32()),
              today: today),
        ),
      );

  Widget _name(int streak, String best) => Semantics(
        container: true,
        button: true,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('${habit.emoji} ${habit.title}',
                  style: ScenesViews._heading(
                      textStyle: const TextStyle(
                          fontSize: 21, height: 1.15, color: Colors.white))),
              const SizedBox(height: 4),
              if (streak == 0)
                Text('Start a new streak today$best',
                    style: _text(16, Colors.white))
              else
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '$streak ',
                        style: ScenesViews._heading(
                            textStyle:
                                const TextStyle(fontSize: 40, height: 1.1)),
                      ),
                      TextSpan(
                          text: '${streak == 1 ? 'day' : 'days'} in a row'
                              '$best'),
                    ],
                  ),
                  style: _text(16, Colors.white),
                ),
            ],
          ),
        ),
      );

  Widget _tick(bool done) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Semantics(
          button: true,
          checked: done,
          label: '${habit.title}, done today',
          child: InkResponse(
            onTap: onToggle,
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? SunsPainter.sun : null,
                border: Border.all(
                    color: done ? SunsPainter.sun : Colors.white, width: 3),
              ),
              child: Icon(Icons.check_rounded,
                  size: 30,
                  color: done ? const Color(0xFF1D2433) : Colors.white),
            ),
          ),
        ),
      );

  Widget _week(List<DateTime> days) => ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Row(
              children: <Widget>[
                for (final DateTime day in days)
                  Expanded(
                    child: Center(
                      child: day == days.last
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 2),
                                decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(9)),
                                child: Text('Today',
                                    style: _text(12, const Color(0xFF1D2433),
                                        FontWeight.w700)),
                              ),
                            )
                          : Text(DateFormat('EEEEE').format(day),
                              style: _text(13, Colors.white)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _NoHabits extends StatelessWidget {
  const _NoHabits({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool night = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExcludeSemantics(
          child: SizedBox(
            height: 170,
            child: CustomPaint(
              painter: SunsPainter(
                land: Land.hills,
                colors: LandColors.of(const Color(0xFF17705A), night: night),
                days: const <bool>[
                  true,
                  true,
                  true,
                  false,
                  false,
                  false,
                  false
                ],
                today: 0,
                night: night,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Small things you want to do every day',
                  style: ScenesViews._heading(
                      textStyle: TextStyle(fontSize: 21, color: style.ink))),
              const SizedBox(height: 6),
              Text('For each day you do them, a sun comes up.',
                  style: _text(16, style.dim, FontWeight.w500)),
              const SizedBox(height: 18),
              FilledButton(onPressed: onAdd, child: const Text('Add a habit')),
            ],
          ),
        ),
      ],
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.colors,
    required this.tab,
    required this.onTab,
    required this.onAdd,
  });

  final SceneColors colors;
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.card,
      child: SafeArea(
        top: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
            child: Row(
              children: <Widget>[
                _item(context, 0, Icons.calendar_today_outlined,
                    Icons.calendar_today_rounded, 'Today'),
                _item(context, 1, Icons.wb_twilight_outlined,
                    Icons.wb_twilight_rounded, 'Habits'),
                _item(context, 2, Icons.tune_rounded, Icons.tune_rounded,
                    'Settings'),
                const SizedBox(width: 6),
                Tooltip(
                  message: tab == 1 ? 'Add a habit' : 'Add an event',
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      onTap: onAdd,
                      child: CustomPaint(
                        painter: StampPainter(colors.deep),
                        child: SizedBox(
                          width: 72,
                          height: 50,
                          child: Icon(Icons.add_rounded,
                              size: 28, color: colors.onDeep),
                        ),
                      ),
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

  Widget _item(BuildContext context, int index, IconData icon,
      IconData selectedIcon, String label) {
    final bool selected = tab == index;
    final Color color = selected ? colors.deep : LookStyle.of(context).dim;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkResponse(
          onTap: () => onTab(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(selected ? selectedIcon : icon, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(
                      13, color, selected ? FontWeight.w700 : FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
