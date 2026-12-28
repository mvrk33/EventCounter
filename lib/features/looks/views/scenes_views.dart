import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/insights_provider.dart';
import '../../habits/models/habit_model.dart';
import '../look.dart';
import '../look_views.dart';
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
        LookPage.habits || LookPage.settings => LookStyle.of(context).ground,
      };

  @override
  bool drawsBehindStatusBar(LookPage page) => page == LookPage.today;

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice}) {
    final EventModel? next = data.next;
    final List<EventModel> scenes = <EventModel>[
      if (next != null) next,
      ...data.coming,
    ].take(8).toList();
    // Beside the first heading: a single event needs no search.
    final Widget search = IconButton(
      tooltip: 'Search events',
      icon: Icon(Icons.search_rounded, color: LookStyle.of(context).ink),
      onPressed: actions.search,
    );
    Widget rows(List<EventModel> events) => SliverList.builder(
          itemCount: events.length,
          itemBuilder: (_, int i) => _EventRow(
              event: events[i], onTap: () => actions.openEvent(events[i])),
        );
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
      _Tinted(
        sliver: SliverMainAxisGroup(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (scenes.isEmpty)
                    _Empty(
                        hasPast: data.past.isNotEmpty, onAdd: actions.addEvent)
                  else
                    _Reel(events: scenes, onOpen: actions.openEvent),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 11, 20, 0),
                    child: Text(
                        <String>[
                          shortDate(data.today),
                          if (data.eventSummary != null) data.eventSummary!,
                        ].join(' · '),
                        style: _text(14, LookStyle.of(context).dim)),
                  ),
                  if (notice != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: notice,
                    ),
                  if (data.habits.isNotEmpty)
                    _HabitChips(data: data, onToggle: actions.toggleHabit),
                  if (data.insights.isNotEmpty)
                    _Insights(insights: data.insights, actions: actions),
                ],
              ),
            ),
            if (data.coming.isNotEmpty) ...<Widget>[
              SliverToBoxAdapter(child: _Title('Coming up', trailing: search)),
              rows(data.coming),
            ],
            if (data.past.isNotEmpty) ...<Widget>[
              SliverToBoxAdapter(
                child: _Title('Days since',
                    trailing: data.coming.isEmpty ? search : null),
              ),
              rows(data.past),
            ],
            // The colour of the scene goes on to the end of the screen.
            const SliverFillRemaining(
                hasScrollBody: false, child: SizedBox(height: 20)),
          ],
        ),
      ),
    ];
  }

  @override
  List<Widget> habits(
      BuildContext context, LookData data, LookActions actions) {
    final LookStyle style = LookStyle.of(context);
    final List<HabitModel> habits = data.habits;
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 16,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text('Habits',
                    style: style.heading(
                        textStyle: TextStyle(fontSize: 30, color: style.ink))),
              ),
              if (habits.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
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
                (constraints.viewportMainAxisExtent - 70) / habits.length;
            return SliverList.builder(
              itemCount: habits.length,
              itemBuilder: (_, int i) => _HabitBand(
                key: ValueKey<String>(habits[i].id),
                habit: habits[i],
                color: _bandColor(habits, i),
                index: i,
                today: data.today,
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

/// Puts the page colour of the scene that is shown behind [sliver].
class _Tinted extends StatelessWidget {
  const _Tinted({required this.sliver});

  final Widget sliver;

  @override
  Widget build(BuildContext context) => _Shown(
        builder: (BuildContext context, SceneColors colors) =>
            TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: colors.tint),
          duration: _duration(context, 350),
          builder: (_, Color? color, Widget? child) => DecoratedSliver(
              decoration: BoxDecoration(color: color), sliver: child!),
          child: sliver,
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
    final double top = MediaQuery.paddingOf(context).top;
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
                  child: caption,
                ),
              ],
            ),
            if (event != null)
              Positioned(
                left: 20,
                right: 20,
                top: top + (buttons == null || numberBesideButtons ? 2 : 54),
                child: _SkyCount(
                  event: event,
                  exact: exact,
                  colors: colors,
                  size: numberSize,
                  low: numberBesideButtons,
                ),
              ),
            if (buttons != null)
              Positioned(
                left: 8,
                right: 8,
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

/// The large number. Up to two digits have the unit beside them, longer ones
/// have it below, so that they stay clear of the picture on the right.
class _SkyCount extends StatelessWidget {
  const _SkyCount({
    required this.event,
    this.exact,
    required this.colors,
    required this.size,
    required this.low,
  });

  final EventModel event;
  final String? exact;
  final SceneColors colors;
  final double size;

  /// Whether the picture is too low for the unit to stand below two digits.
  final bool low;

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
    final Widget unit = Text(
      count.isPast ? count.phrase : count.unit,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5),
      style:
          _text(20, colors.ink, FontWeight.w700).copyWith(shadows: _rim(2.5)),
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
              if (length < 3 && (low || !count.isPast))
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    number,
                    const SizedBox(width: 10),
                    unit,
                  ],
                )
              else ...<Widget>[number, if (!count.isToday) unit],
              if (exact != null)
                // A long one goes on below, to stay clear of the picture.
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.54),
                  child: Text(
                    exact!.replaceAll(RegExp(r'(?<=\d) '), '\u00A0'),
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

/// Name and date, on the band below the picture.
class _Caption extends StatelessWidget {
  const _Caption({required this.event, this.title, this.date, this.end = 0});

  final EventModel event;
  final String? title;
  final String? date;

  /// Kept free beside the date.
  final double end;

  @override
  Widget build(BuildContext context) {
    final String title = this.title ?? event.title;
    final Color? color = DefaultTextStyle.of(context).style.color;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 15, 20, 15),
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
    final double end = count > 1 ? 58 + count * 11 : 0;
    _Caption caption(EventModel event) =>
        _Caption(event: event, date: shortDate(eventDate(event)), end: end);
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
              final String date = longDate(eventDate(event));
              final String? exact = EventCount.exactly(event);
              return Semantics(
                button: true,
                label: '${event.title}, ${EventCount.of(event).sentence}, '
                    '${exact == null ? '' : '$exact, '}'
                    '$date${event.isPinned ? ', pinned' : ''}',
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
  const _Empty({required this.hasPast, required this.onAdd});

  final bool hasPast;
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
                  widget.hasPast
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

class _Title extends StatelessWidget {
  const _Title(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(text,
                      style: ScenesViews._heading(
                          textStyle: TextStyle(
                              fontSize: 19, color: LookStyle.of(context).ink))),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      );
}

/// A postage stamp with a piece of the event's scene.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.event});

  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final Brightness brightness = Theme.of(context).brightness;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: 64,
          height: 56,
          child: CustomPaint(
            painter: StampPainter(brightness == Brightness.dark
                ? const Color(0xFFD9DFEC)
                : Colors.white),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: CustomPaint(
                  painter: ScenePainter.stamp(SceneArt.of(event, brightness))),
            ),
          ),
        ),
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
    final EventCount count = EventCount.of(event);
    final DateTime day = eventDate(event);
    final String date = count.isPast
        ? 'Since ${DateFormat('d MMM y').format(day)}'
        : shortDate(day);
    final List<Widget> number = <Widget>[
      Text(
        count.numberText,
        style: ScenesViews._heading(
          textStyle: TextStyle(
              fontSize: count.isToday ? 20 : 26, height: 1.1, color: style.ink),
        ),
      ),
      if (!count.isToday)
        Container(
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.only(left: 8),
          child: Text(count.unit, style: _text(13, style.dim, FontWeight.w500)),
        ),
    ];
    // Beside the name a long or enlarged number may leave no room for whole
    // words. Without the stamp and the gaps the row has 122 less.
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final bool below = MediaQuery.sizeOf(context).width -
            122 -
            scaler.scale(48.0 + 16 * count.numberText.length) <
        scaler.scale(100);
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 20, 5),
            child: Row(
              children: <Widget>[
                _Stamp(event: event),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('${event.title}\u00A0${event.emoji}',
                          style: _text(16, style.ink, FontWeight.w700)),
                      Row(
                        children: <Widget>[
                          if (event.isPinned)
                            Padding(
                              padding: const EdgeInsets.only(right: 3),
                              child: Icon(Icons.push_pin_rounded,
                                  size: 14,
                                  color: style.dim,
                                  semanticLabel: 'Pinned'),
                            ),
                          Expanded(
                            child: Text(date,
                                style: _text(14, style.dim, FontWeight.w500)),
                          ),
                        ],
                      ),
                      if (below) Row(children: number),
                    ],
                  ),
                ),
                if (!below) ...<Widget>[const SizedBox(width: 10), ...number],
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
    final EventModel? event = insight.event;
    final HabitModel? habit = insight.habit;
    final VoidCallback? onTap = event != null
        ? () => actions.openEvent(event)
        : habit != null
            ? () => actions.openHabit(habit)
            : null;
    return _Shown(
      builder: (_, SceneColors colors) => Semantics(
        container: true,
        button: onTap != null,
        label: '${insight.title}, ${insight.subtitle}',
        onTap: onTap,
        excludeSemantics: true,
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
                  if (onTap == null)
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
    required this.minHeight,
    required this.onOpen,
    required this.onToggle,
  });

  final HabitModel habit;
  final Color color;
  final int index;
  final DateTime today;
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
            days: checked,
            today: up.clamp(0, 1.15),
            night: night,
          ),
          child: child,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                      child: _name(streak, best == null ? '' : ' · $best')),
                  _tick(done),
                  const SizedBox(width: 16),
                ],
              ),
              const SizedBox(height: 74),
              _week(days),
            ],
          ),
        ),
      ),
    );
  }

  Widget _name(int streak, String best) => Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('${habit.emoji} ${habit.title}',
                      style: ScenesViews._heading(
                          textStyle: const TextStyle(
                              fontSize: 21,
                              height: 1.15,
                              color: Colors.white))),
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
