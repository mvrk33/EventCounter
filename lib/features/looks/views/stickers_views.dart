import 'dart:math' as math;
import 'dart:ui' show PathMetric;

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

const Color _ink = Color(0xFF1E1A3A);
const Color _sun = Color(0xFFFFD43B);
const Color _pink = Color(0xFFFF8FB1);
const Color _green = Color(0xFF4FE092);

/// Bright stickers with thick outlines: things to tap are pressed in.
class StickersViews extends LookViews {
  const StickersViews();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.bagelFatOne, textStyle,
          weight: FontWeight.w400, letterSpacing: 0);

  /// Only these three weights come with the app.
  static TextStyle _body({TextStyle? textStyle}) {
    final int weight = (textStyle?.fontWeight ?? FontWeight.w500).value;
    return lookFont(LookFontFamily.fredoka, textStyle,
        weight: weight >= 700
            ? FontWeight.w700
            : weight == 600
                ? FontWeight.w600
                : FontWeight.w500,
        letterSpacing: 0);
  }

  static const LookStyle _light = LookStyle(
    ground: Color(0xFFBDE6FF),
    card: Color(0xFFFFFFFF),
    soft: Color(0xFFF1EFF9),
    ink: _ink,
    dim: Color(0xFF4E4969),
    line: Color(0xFFDEDBEA),
    // The settings also write with this colour, so it cannot be the yellow.
    accent: _ink,
    button: _sun,
    onButton: _ink,
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF2438B8),
    done: _green,
    onDone: _ink,
    doneSoft: Color(0xFFC6F7DB),
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
    outline: BorderSide(color: _ink, width: 3),
    shadow: <BoxShadow>[BoxShadow(color: _ink, offset: Offset(4, 4))],
  );

  /// Light edges, as on cut out stickers, and shadows darker than the page.
  static const LookStyle _dark = LookStyle(
    ground: Color(0xFF2B3070),
    card: Color(0xFF1E1A42),
    soft: Color(0xFF353066),
    ink: Color(0xFFF6F3FF),
    dim: Color(0xFFCBC6E6),
    line: Color(0xFF47427C),
    accent: _sun,
    onAccent: _ink,
    link: Color(0xFFFFE07A),
    done: _green,
    onDone: _ink,
    doneSoft: Color(0xFF1F5A4A),
    cardRadius: 20,
    buttonRadius: 16,
    heading: _heading,
    body: _body,
    outline: BorderSide(color: Color(0xFFF6F3FF), width: 2.5),
    shadow: <BoxShadow>[
      BoxShadow(color: Color(0xFF0C0A20), offset: Offset(4, 4))
    ],
  );

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  Color pageColor(BuildContext context, LookPage page, {EventModel? event}) {
    final bool dark = _isDark(context);
    if (event != null) {
      final Color bright = _bright(event.color);
      return dark ? Color.lerp(bright, const Color(0xFF17123A), 0.7)! : bright;
    }
    return switch (page) {
      LookPage.habits => Color(dark ? 0xFF1B4A52 : 0xFFBFF3D3),
      LookPage.settings => Color(dark ? 0xFF4A2A63 : 0xFFFFE48A),
      _ => LookStyle.of(context).ground,
    };
  }

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice, LookTools? tools}) {
    final EventModel? next = data.next;
    final String? summary = data.eventSummary;
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 6, 18, 4),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _Ends(
                      start: const _PageTitle('Today'),
                      end: _Pill(DateFormat('EEE d MMM').format(data.today)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _Bell(onTap: actions.openReminders),
                ],
              ),
              if (summary != null) _Summary(summary),
            ],
          ),
        ),
      ),
      if (tools != null) ...<Widget>[
        PinnedHeaderSliver(
          // Not only a coloured box: taps on the menus are drawn on it.
          child: Material(
            color: pageColor(context, LookPage.today),
            child: Padding(
              // The menus bring space of their own.
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
              child: tools.bar,
            ),
          ),
        ),
        if (tools.filter case final Widget filter)
          SliverToBoxAdapter(
            // Without its own key it would share the position of the page.
            key: const PageStorageKey<String>('filter'),
            child: filter,
          ),
      ],
      if (notice != null)
        SliverToBoxAdapter(
          child:
              Padding(padding: const EdgeInsets.only(top: 10), child: notice),
        ),
      SliverPadding(
        // The sticker sticks out of its card.
        padding: const EdgeInsets.fromLTRB(16, 16, 20, 14),
        sliver: SliverToBoxAdapter(
          child: next != null
              ? RepaintBoundary(
                  child:
                      _Hero(event: next, onTap: () => actions.openEvent(next)))
              : _Empty(
                  title: !data.hasEvents
                      ? 'What are you looking forward to?'
                      : data.category == null
                          ? 'Nothing coming up'
                          : 'Nothing coming up in ${data.category}',
                  text: 'A birthday, a trip, or days since something that '
                      'matters.',
                  button: 'Add an event',
                  onAdd: actions.addEvent,
                ),
        ),
      ),
      if (data.folders.isNotEmpty)
        SliverToBoxAdapter(child: folderRow(context, data.folders, actions)),
      if (data.habits.isNotEmpty) ...<Widget>[
        _Label('Habits', cheer: _cheer(data)),
        _TileRows(
          titles: <String>[for (final HabitModel h in data.habits) h.title],
          titleSize: 13.5,
          builder: (int i) {
            final HabitModel habit = data.habits[i];
            return _HabitTile(
              habit: habit,
              done: habit.isCheckedOn(data.today),
              onToggle: () => actions.toggleHabit(habit),
            );
          },
        ),
      ],
      if (data.insights.isNotEmpty)
        SliverToBoxAdapter(
          child: _InsightRow(insights: data.insights, actions: actions),
        ),
      ...eventGroups(context, data.groups, data.layout, actions.openEvent),
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
    ];
  }

  @override
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
          LookLayout layout, ValueChanged<EventModel> onOpen) =>
      <Widget>[
        for (final EventGroup group in groups) ...<Widget>[
          _Label(group.title, count: group.events.length),
          _events(group.events, layout, onOpen),
        ],
      ];

  @override
  Widget folderRow(BuildContext context, List<FolderSummary> folders,
          LookActions actions) =>
      FolderRow(
        folders: folders,
        actions: actions,
        // The stickers stick out at the top, the shadows at the bottom.
        padding: const EdgeInsets.fromLTRB(16, 6, 20, 16),
        spacing: 12,
        card: (FolderSummary folder, VoidCallback onTap) =>
            _FolderSticker(folder: folder, onTap: onTap),
        add: (VoidCallback onTap) => _AddFolder(onTap: onTap),
      );

  @override
  Widget folderHeader(BuildContext context, FolderSummary folder,
          {required Widget back, required List<Widget> actions}) =>
      _FolderHeader(folder: folder, back: back, actions: actions);

  @override
  Widget folderFormHeader(BuildContext context, Folder draft,
          {required String title, required Widget close}) =>
      _FolderFormHeader(draft: draft, title: title, close: close);

  /// This look has always had tiles.
  @override
  LookLayout get usualLayout => LookLayout.cards;

  static Widget _events(List<EventModel> events, LookLayout layout,
      ValueChanged<EventModel> onOpen) {
    if (layout == LookLayout.cards) {
      return _TileRows(
        titles: <String>[for (final EventModel e in events) e.title],
        titleSize: _EventTile.titleSize,
        widest: 260,
        builder: (int i) =>
            _EventTile(event: events[i], onTap: () => onOpen(events[i])),
      );
    }
    final bool isCompact = layout == LookLayout.compact;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
      sliver: SliverList.builder(
        itemCount: events.length,
        itemBuilder: (_, int i) => Padding(
          padding: EdgeInsets.only(bottom: isCompact ? 9 : 14),
          child: _EventRow(
            event: events[i],
            isCompact: isCompact,
            onTap: () => onOpen(events[i]),
          ),
        ),
      ),
    );
  }

  static String _cheer(LookData data) {
    final int all = data.habits.length;
    final int done = data.doneToday;
    if (done == all) return 'All done. High five!';
    if (done == 0) return "0 of $all. You've got this!";
    return '$done of $all done. '
        '${all - done == 1 ? 'Nearly there!' : 'Good start!'}';
  }

  @override
  List<Widget> habits(
      BuildContext context, LookData data, LookActions actions) {
    final int all = data.habits.length;
    final int left = all - data.doneToday;
    final String? summary = data.habitSummary;
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 18, 14),
        sliver: SliverList.list(
          children: <Widget>[
            _Ends(
              start: const _PageTitle('Habits'),
              end: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: <Widget>[
                  if (all > 0)
                    _IconBox(
                      child: IconButton(
                        tooltip: data.fiveWeeks
                            ? 'Show one week'
                            : 'Show five weeks',
                        icon: Icon(data.fiveWeeks
                            ? Icons.calendar_view_week_rounded
                            : Icons.calendar_view_month_rounded),
                        onPressed: actions.toggleFiveWeeks,
                      ),
                    ),
                  _Bell(onTap: actions.openReminders),
                ],
              ),
            ),
            if (summary != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _Ends(
                  start: _Summary(summary),
                  end: _Pill(left == 0
                      ? 'All done. High five!'
                      : left == all
                          ? 'Pick an easy one to start.'
                          : left == 1
                              ? 'Nearly there. One to go!'
                              : 'Good start. $left to go!'),
                ),
              ),
          ],
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 20, 8),
        sliver: all == 0
            ? SliverToBoxAdapter(
                child: _Empty(
                  title: 'Small things, every day',
                  text: 'Drink water, read a page, go for a walk.',
                  button: 'Add a habit',
                  onAdd: actions.addHabit,
                ),
              )
            : SliverList.builder(
                itemCount: all,
                itemBuilder: (_, int i) {
                  final HabitModel habit = data.habits[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _HabitCard(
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
  }

  @override
  Widget eventHeader(BuildContext context, EventModel event,
      {required Widget back, required List<Widget> actions}) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    final int length = count.numberText.length;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                _IconBox(child: back),
                const Spacer(),
                for (final Widget action in actions) ...<Widget>[
                  const SizedBox(width: 10),
                  _IconBox(child: action),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _EventName(event.title,
                size: event.title.length > 18 ? 24 : 28, color: style.ink),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _BigNumber(
                        count.numberText,
                        size: switch (length) {
                          1 || 2 => 106,
                          3 => 88,
                          4 => 70,
                          _ => 60,
                        },
                        color: _isDark(context)
                            ? _bright(event.color)
                            : Colors.white,
                      ),
                      const SizedBox(height: 10),
                      Text(_unit(count, 'to go'),
                          style: _heading(
                              textStyle: TextStyle(
                                  fontSize: 22,
                                  height: 1.1,
                                  color: style.ink))),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _Sticker(event.emoji,
                    size: length > 3 ? 108 : 128, shape: _wavySeed(event.id)),
              ],
            ),
            const SizedBox(height: 4),
            _DateLine(event, longDate(eventDate(event)),
                style: _strong(17, style.ink)),
          ],
        ),
      ),
    );
  }

  @override
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close}) {
    final LookStyle style = LookStyle.of(context);
    final String count = EventCount.of(draft).sentence;
    // Large text gets the whole width, below the pictures.
    final bool isLarge = _isLarge(context);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _EventName(
          draft.title.isNotEmpty
              ? draft.title
              : draft.id.isEmpty
                  ? 'New event'
                  : 'Edit event',
          size: 22,
          color: style.ink,
        ),
        const SizedBox(height: 4),
        Text('${count[0].toUpperCase()}${count.substring(1)}',
            style: _strong(16, style.ink)),
      ],
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                _IconBox(child: close),
                const SizedBox(width: 14),
                Expanded(child: isLarge ? const SizedBox() : words),
                const SizedBox(width: 10),
                _Sticker(draft.emoji, size: 80, shape: 0),
              ],
            ),
            if (isLarge) ...<Widget>[const SizedBox(height: 8), words],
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
      final Color color = selected ? _ink : style.ink;
      final BorderRadius radius = BorderRadius.circular(17);
      return Expanded(
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          child: Material(
            color: selected ? _sun : Colors.transparent,
            shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: selected ? style.outline : BorderSide.none),
            child: InkWell(
              borderRadius: radius,
              onTap: () => onTab(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(icon, color: color),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, style: _strong(14, color)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final String add = tab == 1 ? 'Add a habit' : 'Add an event';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.card,
        border: Border(top: style.outline),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 9),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                item(0, Icons.calendar_today_rounded, 'Today'),
                const SizedBox(width: 4),
                item(1, Icons.check_circle_outline_rounded, 'Habits'),
                const SizedBox(width: 10),
                // Higher than the tabs, as if stuck on by hand.
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Transform.rotate(
                    angle: -0.07,
                    child: Tooltip(
                      message: add,
                      excludeFromSemantics: true,
                      child: _Chunk(
                        label: add,
                        color: _pink,
                        radius: 22,
                        padding: EdgeInsets.zero,
                        onTap: onAdd,
                        child: const SizedBox.square(
                          dimension: 54,
                          child: Icon(Icons.add_rounded, size: 40, color: _ink),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                item(2, Icons.tune_rounded, 'Settings'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget thumbnail(BuildContext context) {
    BoxDecoration box(Color color, double radius) => BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: _ink, width: 2),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: _ink, offset: Offset(2, 2))
          ],
        );
    Widget tiles(List<Color> colors, double height) => Row(
          children: <Widget>[
            for (final Color color in colors)
              Expanded(
                child: Container(
                  height: height,
                  margin: const EdgeInsets.only(right: 5, bottom: 8),
                  decoration: box(color, 7),
                ),
              ),
          ],
        );
    TextStyle text(double size) => _heading(
        textStyle: TextStyle(fontSize: size, height: 1.1, color: _ink));
    return ColoredBox(
      color: _light.ground,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 6, 5, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Today', style: text(17)),
            const SizedBox(height: 7),
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(right: 5, bottom: 10),
                  padding: const EdgeInsets.fromLTRB(7, 6, 7, 4),
                  decoration: box(_pink, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const _BigNumber('5', size: 40),
                      const SizedBox(height: 4),
                      Text('days to go', style: text(11)),
                    ],
                  ),
                ),
                const Positioned(
                    right: 1,
                    top: -7,
                    child: _Sticker('🎂', size: 42, shape: 0)),
              ],
            ),
            tiles(const <Color>[_green, Colors.white, Colors.white], 20),
            tiles(
                const <Color>[_sun, Color(0xFF5FE0C3), Color(0xFF86B8FF)], 32),
          ],
        ),
      ),
    );
  }
}

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

bool _isLarge(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 15;

/// How much larger than usual the small text is, never less than 1.
double _textScale(BuildContext context) =>
    math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

TextStyle _strong(double size, Color color) => StickersViews._body(
    textStyle: TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: color));

/// "days to go", "days since"; [ahead] is how to say the first.
String _unit(EventCount count, String ahead) => count.isToday
    ? "It's here!"
    : '${count.unit} ${count.isPast ? 'since' : ahead}';

/// "8 Jan", with the year if it is another one.
String _dayMonth(DateTime date) =>
    DateFormat(date.year == DateTime.now().year ? 'd MMM' : 'd MMM y')
        .format(date);

/// The same shape and tilt for an event every time it is drawn.
int _seed(String id) => id.codeUnits.fold(0, (int a, int b) => a + b);

/// Large stickers look best with many waves.
int _wavySeed(String id) => _seed(id).isEven ? 0 : 2;

/// Sticker colours by hue. Dark ink has a contrast of over 6 on all of them.
const List<(double, Color)> _hues = <(double, Color)>[
  (0, Color(0xFFFF8585)),
  (25, Color(0xFFFFA95C)),
  (42, _sun),
  (60, Color(0xFFFFE94D)),
  (95, Color(0xFFB5E655)),
  (130, Color(0xFF7BE287)),
  (170, Color(0xFF5FE0C3)),
  (193, Color(0xFF68D8F2)),
  (215, Color(0xFF86B8FF)),
  (235, Color(0xFFA3AAFF)),
  (262, Color(0xFFC6A0FF)),
  (290, Color(0xFFE79BFF)),
  (322, Color(0xFFFF93D6)),
  (348, _pink),
  (360, Color(0xFFFF8585)),
];

/// The bright sticker colour with the hue of [color]. Dull colours stay duller,
/// so that brown does not turn into orange.
Color _bright(int color) {
  final HSVColor hsv = HSVColor.fromColor(Color(color).withValues(alpha: 1));
  final int above =
      _hues.indexWhere(((double, Color) h) => h.$1 >= hsv.hue).clamp(1, 14);
  final (double low, Color from) = _hues[above - 1];
  final (double high, Color to) = _hues[above];
  final Color vivid = Color.lerp(from, to, (hsv.hue - low) / (high - low))!;
  return Color.lerp(const Color(0xFFDDD9E8), vivid,
      (hsv.saturation * 1.7).clamp(0, 1).toDouble())!;
}

/// A sticker with a thick edge and a hard shadow. It goes down when it is
/// tapped, and stays down while [isDown].
class _Chunk extends StatefulWidget {
  const _Chunk({
    required this.color,
    required this.child,
    this.radius = 20,
    this.padding = const EdgeInsets.all(14),
    this.isDown = false,
    this.checked,
    this.label,
    this.onTap,
  });

  final Color color;
  final double radius;
  final EdgeInsets padding;
  final bool isDown;
  final bool? checked;
  final String? label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_Chunk> createState() => _ChunkState();
}

class _ChunkState extends State<_Chunk> {
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final double down = widget.isDown || _held ? 3 : 0;
    return Semantics(
      container: true,
      button: widget.onTap != null,
      checked: widget.checked,
      label: widget.label,
      child: AnimatedContainer(
        duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 90),
        transform: Matrix4.translationValues(down, down, 0),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.fromBorderSide(style.outline),
          boxShadow: <BoxShadow>[
            BoxShadow(
                color: style.shadow.first.color,
                offset: Offset(4 - down, 4 - down)),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius:
                BorderRadius.circular(widget.radius - style.outline.width),
            onTap: widget.onTap,
            onHighlightChanged: (bool held) => setState(() => _held = held),
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// An emoji on a wavy sticker, a little tilted.
class _Sticker extends StatelessWidget {
  const _Sticker(this.emoji,
      {required this.size, required this.shape, this.color = Colors.white});

  final String emoji;
  final double size;
  final int shape;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Transform.rotate(
        angle: const <double>[0.14, -0.12, 0.09, -0.15][shape % 4],
        child: CustomPaint(
          painter: _StickerPainter(shape % _shapes.length, color),
          child: SizedBox.square(
            dimension: size,
            child: Padding(
              padding: EdgeInsets.all(size * 0.17),
              child: FittedBox(
                child: Text(emoji,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                        fontSize: 40, height: 1.2, color: _ink)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static final List<Path> _shapes = <Path>[
    _wave(12, 0.026),
    _wave(4, -0.035),
    _wave(8, 0.034),
    _wave(5, 0.036),
  ];

  /// A circle of size 1 with [count] waves.
  static Path _wave(int count, double height) => Path()
    ..addPolygon(<Offset>[
      for (int i = 0; i < 144; i++)
        const Offset(0.5, 0.5) +
            Offset.fromDirection(i / 72 * math.pi,
                0.46 + height * math.cos(count * i / 72 * math.pi)),
    ], true);
}

class _StickerPainter extends CustomPainter {
  const _StickerPainter(this.shape, this.color);

  final int shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = _Sticker._shapes[shape]
        .transform(Matrix4.diagonal3Values(size.width, size.height, 1).storage);
    final Paint edge = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width < 50 ? 2.4 : 2.8
      ..strokeJoin = StrokeJoin.round;
    final Path shadow = path.shift(const Offset(2.4, 2.4));
    canvas
      ..drawPath(shadow, Paint()..color = _ink)
      ..drawPath(shadow, edge)
      ..drawPath(path, Paint()..color = color)
      ..drawPath(path, edge);
  }

  @override
  bool shouldRepaint(_StickerPainter old) =>
      old.shape != shape || old.color != color;
}

/// A light number with a thick dark outline. It keeps its size, as it is large
/// enough, and shrinks where there is no room.
class _BigNumber extends StatelessWidget {
  const _BigNumber(this.text, {required this.size, this.color = Colors.white});

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget layer(Paint paint) => Text(
          text,
          maxLines: 1,
          softWrap: false,
          textScaler: TextScaler.noScaling,
          style: StickersViews._heading(
              textStyle:
                  TextStyle(fontSize: size, height: 0.9, foreground: paint)),
        );
    final Paint edge = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.105
      ..strokeJoin = StrokeJoin.round;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(size * 0.05, size * 0.04, size * 0.1, 0),
        child: Stack(
          children: <Widget>[
            ExcludeSemantics(
              child: Transform.translate(
                  offset: Offset(size * 0.045, size * 0.045),
                  child: layer(edge)),
            ),
            ExcludeSemantics(child: layer(edge)),
            layer(Paint()..color = color),
          ],
        ),
      ),
    );
  }
}

class _PageTitle extends StatelessWidget {
  const _PageTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: StickersViews._heading(
          textStyle: TextStyle(
              fontSize: 30, height: 1.1, color: LookStyle.of(context).ink)));
}

/// The name of an event. Smaller if its longest word would not fit on a line.
class _EventName extends StatelessWidget {
  const _EventName(this.text, {required this.size, required this.color});

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    TextStyle style(double size) => StickersViews._heading(
        textStyle: TextStyle(fontSize: size, height: 1.1, color: color));
    final double word = _wordWidth(context, text, style(size));
    return LayoutBuilder(
      builder: (_, BoxConstraints constraints) => Text(text,
          style: style(
              size * (constraints.maxWidth / (word + 1)).clamp(0.6, 1.0))),
    );
  }
}

/// How wide the longest word of [text] is.
double _wordWidth(BuildContext context, String text, TextStyle style) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final double width = painter.minIntrinsicWidth;
  painter.dispose();
  return width;
}

/// Two things at both ends of a line, or below each other if they do not fit.
class _Ends extends StatelessWidget {
  const _Ends({required this.start, this.end});

  final Widget start;
  final Widget? end;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: <Widget>[start, if (end != null) end!],
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: style.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.fromBorderSide(style.outline.copyWith(width: 2.5)),
      ),
      child: Text(text, style: _strong(15, style.ink)),
    );
  }
}

/// How many there are, below the title of a page.
class _Summary extends StatelessWidget {
  const _Summary(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, top: 4),
        child: Text(text, style: _strong(15, LookStyle.of(context).dim)),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.count, this.cheer});

  final String text;

  /// How many events there are below it.
  final int? count;
  final String? cheer;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 8, 22, 10),
      sliver: SliverToBoxAdapter(
        child: _Ends(
          start: Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                text: text,
                children: <InlineSpan>[
                  if (count != null)
                    TextSpan(text: '  $count', style: _strong(15, style.dim)),
                ],
              ),
              semanticsLabel: count == null
                  ? null
                  : '$text, ${DateHelpers.plural(count!, 'event')}',
              style: StickersViews._heading(
                  textStyle: TextStyle(fontSize: 18, color: style.ink)),
            ),
          ),
          end: cheer == null
              ? null
              : Text(cheer!, style: _strong(15, style.ink)),
        ),
      ),
    );
  }
}

/// A small sticker around an icon button that comes from the page.
class _IconBox extends StatelessWidget {
  const _IconBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.fromBorderSide(style.outline),
        boxShadow: <BoxShadow>[
          BoxShadow(
              color: style.shadow.first.color, offset: const Offset(2.5, 2.5)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: IconButtonTheme(
          data: IconButtonThemeData(
              style: IconButton.styleFrom(foregroundColor: style.ink)),
          child: SizedBox.square(dimension: 48, child: child),
        ),
      ),
    );
  }
}

class _Bell extends StatelessWidget {
  const _Bell({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _IconBox(
        child: IconButton(
          tooltip: 'Reminders',
          icon: const Icon(Icons.notifications_none_rounded),
          onPressed: onTap,
        ),
      );
}

class _DateLine extends StatelessWidget {
  const _DateLine(this.event, this.date, {required this.style});

  final EventModel event;
  final String date;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          children: <InlineSpan>[
            if (event.isPinned)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: Icon(Icons.push_pin_rounded,
                      size: style.fontSize! + 1,
                      color: style.color,
                      semanticLabel: 'Pinned'),
                ),
              ),
            TextSpan(text: date),
          ],
        ),
        style: style,
      );
}

/// The next event, as the largest sticker of the page.
class _Hero extends StatelessWidget {
  const _Hero({required this.event, required this.onTap});

  final EventModel event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final EventCount count = EventCount.of(event);
    final String? exact = EventCount.exactly(event);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        _Chunk(
          color: _bright(event.color),
          radius: 26,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
          onTap: onTap,
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  constraints: const BoxConstraints(minHeight: 82),
                  padding: const EdgeInsets.only(right: 104),
                  alignment: Alignment.bottomLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: <Widget>[
                      _BigNumber(count.numberText,
                          size: count.numberText.length > 2 ? 60 : 88),
                      Text(_unit(count, 'to go'),
                          style: StickersViews._heading(
                              textStyle: const TextStyle(
                                  fontSize: 20, height: 1.1, color: _ink))),
                    ],
                  ),
                ),
                if (exact != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(exact, style: _strong(16, _ink)),
                ],
                const SizedBox(height: 8),
                _EventName(event.title, size: 24, color: _ink),
                const SizedBox(height: 3),
                _DateLine(event, longDate(eventDate(event)),
                    style: _strong(16, _ink)),
              ],
            ),
          ),
        ),
        Positioned(
          right: 6,
          top: -12,
          child: IgnorePointer(
              child:
                  _Sticker(event.emoji, size: 110, shape: _wavySeed(event.id))),
        ),
      ],
    );
  }
}

/// A bright folder with the emoji as a sticker on its corner. Like the other
/// stickers, it goes down when it is tapped.
class _FolderSticker extends StatefulWidget {
  const _FolderSticker({required this.folder, required this.onTap});

  final FolderSummary folder;
  final VoidCallback onTap;

  @override
  State<_FolderSticker> createState() => _FolderStickerState();
}

class _FolderStickerState extends State<_FolderSticker> {
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final FolderSummary folder = widget.folder;
    final double down = _held ? 3 : 0;
    return FolderButton(
      label: folder.spoken,
      onTap: widget.onTap,
      child: Transform.translate(
        offset: Offset(down, down),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            CustomPaint(
              painter: _FolderPainter.of(context, folder.folder.color,
                  shadow: 4 - down),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(17),
                  onTap: widget.onTap,
                  onHighlightChanged: (bool held) =>
                      setState(() => _held = held),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 124),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 29, 13, 11),
                      child: _FolderText(folder, size: 16),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: -5,
              right: -4,
              child: IgnorePointer(
                child: _Sticker(folder.folder.emoji,
                    size: 42, shape: _seed(folder.folder.id)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Name and status on a bright folder, always dark on light.
class _FolderText extends StatelessWidget {
  const _FolderText(this.folder, {required this.size});

  final FolderSummary folder;
  final double size;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: folderNameWidth(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: <Widget>[
            Text(folder.folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: StickersViews._heading(
                    textStyle:
                        TextStyle(fontSize: size, height: 1.1, color: _ink))),
            _FolderPill(folder.status, size: 13.5),
          ],
        ),
      );
}

class _FolderPill extends StatelessWidget {
  const _FolderPill(this.text, {required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _ink, width: 2),
        ),
        child: Text(text, style: _strong(size, _ink)),
      );
}

/// The outline of a folder: its tab ends in a slope.
class _FolderPainter extends CustomPainter {
  const _FolderPainter({
    required this.color,
    required this.outline,
    required this.shadowColor,
    required this.shadow,
    this.isLarge = false,
  });

  factory _FolderPainter.of(BuildContext context, int color,
      {required double shadow, bool isLarge = false}) {
    final LookStyle style = LookStyle.of(context);
    return _FolderPainter(
      color: _bright(color),
      outline: style.outline,
      shadowColor: style.shadow.first.color,
      shadow: shadow,
      isLarge: isLarge,
    );
  }

  final Color color;
  final BorderSide outline;
  final Color shadowColor;
  final double shadow;
  final bool isLarge;

  @override
  void paint(Canvas canvas, Size size) {
    final double r = isLarge ? 24 : 17;
    final double drop = isLarge ? 18 : 12;
    final double inset = outline.width / 2;
    final double w = size.width - inset;
    final double h = size.height - inset;
    final double tab = math.min(size.width * 0.4, 150);
    final Radius corner = Radius.circular(r);
    final Path path = Path()
      ..moveTo(inset, h - r)
      ..lineTo(inset, inset + r)
      ..arcToPoint(Offset(inset + r, inset), radius: corner)
      ..lineTo(tab, inset)
      ..cubicTo(tab + drop * 0.8, inset, tab + drop * 0.8, inset + drop,
          tab + drop * 1.8, inset + drop)
      ..lineTo(w - r, inset + drop)
      ..arcToPoint(Offset(w, inset + drop + r), radius: corner)
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: corner)
      ..lineTo(inset + r, h)
      ..arcToPoint(Offset(inset, h - r), radius: corner)
      ..close();
    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = outline.width
      ..color = shadowColor;
    final Path below = path.shift(Offset(shadow, shadow));
    canvas
      ..drawPath(below, Paint()..color = shadowColor)
      ..drawPath(below, edge)
      ..drawPath(path, Paint()..color = color)
      ..drawPath(path, edge..color = outline.color);
  }

  @override
  bool shouldRepaint(_FolderPainter old) =>
      old.color != color ||
      old.outline != outline ||
      old.shadowColor != shadowColor ||
      old.shadow != shadow ||
      old.isLarge != isLarge;
}

class _AddFolder extends StatelessWidget {
  const _AddFolder({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Padding(
      // As high as the folders without their tabs.
      padding: const EdgeInsets.only(top: 12),
      child: _Chunk(
        color: style.card,
        radius: 17,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        label: newFolderLabel,
        onTap: onTap,
        child: Icon(Icons.add_rounded, color: style.ink),
      ),
    );
  }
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
    final bool isLarge = _isLarge(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                _IconBox(child: back),
                const Spacer(),
                for (final Widget action in actions) ...<Widget>[
                  const SizedBox(width: 10),
                  _IconBox(child: action),
                ],
              ],
            ),
            const SizedBox(height: 20),
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                CustomPaint(
                  painter: _FolderPainter.of(context, folder.folder.color,
                      shadow: 4, isLarge: true),
                  child: Padding(
                    // Beside the sticker, or below it.
                    padding: isLarge
                        ? const EdgeInsets.fromLTRB(18, 84, 18, 18)
                        : const EdgeInsets.fromLTRB(20, 40, 112, 22),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      heightFactor: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 9,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: _EventName(folder.folder.name,
                                size: 28, color: _ink),
                          ),
                          _FolderPill(folder.details, size: 15),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: -10,
                  right: -2,
                  child: _Sticker(folder.folder.emoji,
                      size: isLarge ? 84 : 104, shape: _seed(folder.folder.id)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderFormHeader extends StatelessWidget {
  const _FolderFormHeader({
    required this.draft,
    required this.title,
    required this.close,
  });

  final Folder draft;
  final String title;
  final Widget close;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: <Widget>[
              _IconBox(child: close),
              const SizedBox(width: 14),
              Expanded(
                child: Semantics(
                  header: true,
                  child: _EventName(title,
                      size: 24, color: LookStyle.of(context).ink),
                ),
              ),
              const SizedBox(width: 10),
              _Sticker(draft.emoji,
                  size: 72, shape: 0, color: _bright(draft.color)),
            ],
          ),
        ),
      );
}

/// Worth knowing, next to each other: they share the width if all of them fit.
class _InsightRow extends StatelessWidget {
  const _InsightRow({required this.insights, required this.actions});

  final List<Insight> insights;
  final LookActions actions;

  static const double _gap = 10;

  @override
  Widget build(BuildContext context) {
    final double scale = _textScale(context);
    return LayoutBuilder(
      builder: (_, BoxConstraints constraints) {
        final double room = constraints.maxWidth - 36;
        final double shared =
            (room - _gap * (insights.length - 1)) / insights.length;
        // Otherwise the edge of the next one shows that there are more.
        final double width = math.max(
            shared, math.min(220 * (1 + (scale - 1) * 0.7), room - 34));
        return SingleChildScrollView(
          // Without its own key it would share the position of the page.
          key: const PageStorageKey<String>('insights'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 2, 20, 14),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (int i, Insight insight)
                    in insights.indexed) ...<Widget>[
                  if (i > 0) const SizedBox(width: _gap),
                  SizedBox(
                    // A tap stays with its card if a sync changes the others.
                    key: ValueKey<InsightKind>(insight.kind),
                    width: width,
                    child: _InsightCard(insight,
                        onTap: insightTap(insight, actions),
                        onRefuse: insightRefusal(insight, actions)),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard(this.insight, {required this.onTap, this.onRefuse});

  final Insight insight;
  final VoidCallback? onTap;
  final VoidCallback? onRefuse;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final int? color = insight.event?.color ?? insight.habit?.color;
    final (String emoji, Color plain) = switch (insight.kind) {
      InsightKind.comingUp => ('⏰', _pink),
      InsightKind.folder => ('📁', _sun),
      InsightKind.busyDay => ('📅', _pink),
      InsightKind.momentum => ('🔥', _sun),
      InsightKind.milestone => ('🎉', _sun),
      InsightKind.balance => ('🎯', _sun),
    };
    const EdgeInsets padding = EdgeInsets.fromLTRB(9, 9, 10, 10);
    final Widget sticker = _Sticker(insight.emoji ?? emoji,
        size: 42,
        shape: insight.kind.index,
        color: color == null ? plain : _bright(color));
    final Widget words = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(insight.title,
            style: StickersViews._heading(
                textStyle:
                    TextStyle(fontSize: 16, height: 1.15, color: style.ink))),
        const SizedBox(height: 2),
        Text(insight.subtitle, style: _strong(13.5, style.dim)),
      ],
    );
    final Widget? refuse =
        onRefuse == null ? null : RefuseButton(onPressed: onRefuse!);
    // Large text gets the whole width, below the picture.
    final Widget content = _isLarge(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  sticker,
                  const Spacer(),
                  if (refuse != null) refuse
                ],
              ),
              const SizedBox(height: 8),
              words,
            ],
          )
        : Row(
            children: <Widget>[
              sticker,
              const SizedBox(width: 10),
              Expanded(child: words),
              if (refuse != null) refuse,
            ],
          );
    if (onTap != null) {
      return _Chunk(
          color: style.card,
          radius: 18,
          padding: padding,
          onTap: onTap,
          child: content);
    }
    // Lies flat, as there is nothing to press.
    return Semantics(
      container: true,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: style.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.fromBorderSide(style.outline.copyWith(width: 2.5)),
        ),
        child: content,
      ),
    );
  }
}

/// Tiles in rows of equal height, as many next to each other as can be read.
class _TileRows extends StatelessWidget {
  const _TileRows({
    required this.titles,
    required this.titleSize,
    required this.builder,
    this.widest,
  });

  final List<String> titles;
  final double titleSize;

  /// Then there are only as many tiles in a row as it takes to keep them
  /// narrower than this, but two if they can be read.
  final double? widest;
  final Widget Function(int index) builder;

  static const double _gap = 10;

  @override
  Widget build(BuildContext context) {
    final double scale = _textScale(context);
    final double grow = 1 + (scale - 1) * 0.7;
    // Wide enough for the longest word, so that it is not broken in two. Short
    // words always fit, and measuring them would take time.
    final Set<String> words = titles
        .expand((String title) => title.split(' '))
        .where((String word) => word.length > 8)
        .toSet();
    final double word = _wordWidth(
        context,
        words.join('\n'),
        StickersViews._body(
            textStyle:
                TextStyle(fontSize: titleSize, fontWeight: FontWeight.w700)));
    final double least = (word + 22).clamp(100 * grow, 155 * grow);
    int shown = 0;
    late Widget rows;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
      sliver: SliverLayoutBuilder(
        builder: (_, constraints) {
          final double room = constraints.crossAxisExtent + _gap;
          final int most = widest == null
              // One or two tiles share the whole width.
              ? titles.length.clamp(2, 6)
              : math.max(2, (room / (widest! * grow + _gap)).ceil());
          final int columns = (room ~/ (least + _gap)).clamp(1, most);
          // Called for every step of scrolling: the same widget again keeps
          // the tiles from being built again.
          if (columns != shown) {
            shown = columns;
            rows = _rows(columns);
          }
          return rows;
        },
      ),
    );
  }

  Widget _rows(int columns) => SliverList.builder(
        itemCount: (titles.length / columns).ceil(),
        itemBuilder: (_, int row) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = row * columns;
                    i < (row + 1) * columns;
                    i++) ...<Widget>[
                  if (i > row * columns) const SizedBox(width: _gap),
                  Expanded(
                      child: i < titles.length ? builder(i) : const SizedBox()),
                ],
              ],
            ),
          ),
        ),
      );
}

/// An event in the list. Small and in two lines if [isCompact].
class _EventRow extends StatelessWidget {
  const _EventRow(
      {required this.event, required this.isCompact, required this.onTap});

  final EventModel event;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    final Color bright = _bright(event.color);
    final Color ink = count.isPast ? style.ink : _ink;
    final DateTime date = eventDate(event);
    final double scale = _textScale(context);
    return _Chunk(
      color: count.isPast ? style.card : bright,
      radius: isCompact ? 15 : 20,
      padding: isCompact
          ? const EdgeInsets.fromLTRB(7, 4, 11, 4)
          : const EdgeInsets.fromLTRB(10, 9, 14, 9),
      onTap: onTap,
      child: LayoutBuilder(
        builder: (_, BoxConstraints constraints) {
          // Then the words get the whole width, below the picture and the
          // count.
          final bool isTall =
              constraints.maxWidth < (isCompact ? 230 : 270) * scale;
          final Widget words = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(event.title,
                  maxLines: isCompact ? (isTall ? 2 : 1) : null,
                  overflow: isCompact ? TextOverflow.ellipsis : null,
                  style: StickersViews._body(
                      textStyle: TextStyle(
                          fontSize: isCompact ? 15 : 17,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          color: ink))),
              SizedBox(height: isCompact ? 1 : 4),
              _DateLine(
                event,
                <String>[
                  isCompact ? _dayMonth(date) : shortDate(date),
                  if (!isCompact)
                    ...eventExtras(event)
                  else if (event.category != 'Other')
                    event.category,
                ].join(' · '),
                style: _strong(isCompact ? 13 : 14, ink),
              ),
            ],
          );
          final Widget number = Text.rich(
            TextSpan(
              text: count.numberText,
              style: StickersViews._heading(
                  textStyle: TextStyle(
                      fontSize: isCompact ? 19 : 29, height: 1.1, color: ink)),
              children: <InlineSpan>[
                TextSpan(
                  text: '${isTall ? ' ' : '\n'}${_unit(count, 'left')}',
                  style: _strong(isCompact ? 12.5 : 14, ink),
                ),
              ],
            ),
            textAlign: isTall ? TextAlign.start : TextAlign.end,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: <Widget>[
                    _Sticker(event.emoji,
                        size: isCompact ? 32 : 50,
                        shape: _seed(event.id),
                        color: count.isPast ? bright : Colors.white),
                    SizedBox(width: isCompact ? 9 : 12),
                    Expanded(child: isTall ? number : words),
                    if (!isTall) ...<Widget>[const SizedBox(width: 10), number],
                  ],
                ),
              ),
              if (isTall) ...<Widget>[
                SizedBox(height: isCompact ? 0 : 6),
                words,
              ],
            ],
          );
        },
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event, required this.onTap});

  static const double titleSize = 15;

  final EventModel event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final EventCount count = EventCount.of(event);
    final Color bright = _bright(event.color);
    final Color ink = count.isPast ? style.ink : _ink;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: <Widget>[
        _Chunk(
          color: count.isPast ? style.card : bright,
          radius: 18,
          padding: const EdgeInsets.fromLTRB(11, 7, 8, 9),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 32),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          count.numberText,
                          maxLines: 1,
                          softWrap: false,
                          style: StickersViews._heading(
                              textStyle: TextStyle(
                                  fontSize:
                                      count.numberText.length > 3 ? 30 : 36,
                                  height: 1.1,
                                  color: ink)),
                        ),
                      ),
                    ),
                    Text(_unit(count, 'left'), style: _strong(14, ink)),
                    const SizedBox(height: 5),
                    Text(event.title,
                        style: StickersViews._body(
                            textStyle: TextStyle(
                                fontSize: titleSize,
                                height: 1.15,
                                fontWeight: FontWeight.w700,
                                color: ink))),
                    const SizedBox(height: 5),
                  ],
                ),
                _DateLine(
                  event,
                  <String>[
                    _dayMonth(eventDate(event)),
                    ...eventExtras(event),
                  ].join(' · '),
                  style: _strong(13, ink),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: -7,
          top: -9,
          child: IgnorePointer(
            child: _Sticker(event.emoji,
                size: 46,
                shape: _seed(event.id),
                color: count.isPast ? bright : Colors.white),
          ),
        ),
      ],
    );
  }
}

/// A habit on the first screen; the whole tile ticks it.
class _HabitTile extends StatelessWidget {
  const _HabitTile(
      {required this.habit, required this.done, required this.onToggle});

  final HabitModel habit;
  final bool done;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color ink = done ? _ink : style.ink;
    return _Chunk(
      color: done ? _green : style.card,
      radius: 18,
      padding: const EdgeInsets.fromLTRB(7, 6, 6, 8),
      isDown: done,
      checked: done,
      onTap: () {
        if (!done) _throwConfetti(context);
        onToggle();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _Pop(
                isOn: done,
                child: _Sticker(habit.emoji, size: 38, shape: _seed(habit.id)),
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? _ink : null,
                  border: Border.all(color: ink, width: 2.5),
                ),
                child: done
                    ? const Icon(Icons.check_rounded,
                        size: 20, color: Colors.white)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(habit.title, style: _strong(13.5, ink)),
        ],
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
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
    final bool done = habit.isCheckedOn(today);
    final int streak = habit.currentStreakOn(today);
    final String? best = bestStreakText(habit, today);
    final String more = best == null ? '' : ' · $best';
    final Color bright = _bright(habit.color);
    final double scale = _textScale(context);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(habit.title, style: _strong(19, style.ink)),
        const SizedBox(height: 2),
        if (streak == 0)
          Text('Fresh start today$more', style: _strong(15, style.dim))
        else
          Text.rich(
            TextSpan(
              text: '$streak',
              style: StickersViews._heading(
                  textStyle: TextStyle(fontSize: 20, color: style.ink)),
              children: <InlineSpan>[
                TextSpan(
                    text: '${streak == 1 ? ' day' : ' days in a row'}$more',
                    style: _strong(15, style.dim)),
              ],
            ),
          ),
      ],
    );
    return _Chunk(
      color: style.card,
      radius: 24,
      // The menu brings space of its own.
      padding: const EdgeInsets.fromLTRB(12, 12, 2, 12),
      onTap: onOpen,
      child: LayoutBuilder(
        builder: (_, BoxConstraints constraints) {
          // Otherwise the words get the whole width, below the pictures.
          final bool isWide = constraints.maxWidth > 180 + 120 * scale;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _Pop(
                    isOn: done,
                    child: _Sticker(habit.emoji,
                        size: 56, shape: _seed(habit.id), color: bright),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: isWide ? words : const SizedBox()),
                  const SizedBox(width: 8),
                  _TickButton(habit: habit, done: done, onToggle: onToggle),
                  HabitMenuButton(habit: habit),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (!isWide) ...<Widget>[const SizedBox(height: 8), words],
                    const SizedBox(height: 12),
                    if (fiveWeeks)
                      // On a wide screen the days would be long bars.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: HabitWeeks(
                            habit: habit, today: today, ground: style.card),
                      )
                    else
                      _Week(habit: habit, today: today, color: bright),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TickButton extends StatelessWidget {
  const _TickButton(
      {required this.habit, required this.done, required this.onToggle});

  final HabitModel habit;
  final bool done;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return _Chunk(
      color: done ? _green : style.card,
      radius: 18,
      padding: EdgeInsets.zero,
      isDown: done,
      checked: done,
      label: '${habit.title}, done today',
      onTap: () {
        if (!done) _throwConfetti(context);
        onToggle();
      },
      child: SizedBox(
        width: 52,
        height: 48,
        child: _Pop(
          isOn: done,
          child: Icon(Icons.check_rounded,
              size: 34, color: done ? _ink : style.dim),
        ),
      ),
    );
  }
}

/// The last seven days of a habit.
class _Week extends StatelessWidget {
  const _Week({required this.habit, required this.today, required this.color});

  final HabitModel habit;
  final DateTime today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final List<DateTime> days = DateHelpers.lastNDays(7);
    return Semantics(
      label: 'Done on ${days.where(habit.isCheckedOn).length} '
          'of the last 7 days',
      excludeSemantics: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Row(
          children: <Widget>[
            for (final DateTime day in days)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: Column(
                    children: <Widget>[
                      _box(style, habit.isCheckedOn(day),
                          DateHelpers.sameDay(day, today)),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          day == today ? 'Today' : DateFormat.E().format(day),
                          style:
                              _strong(13, day == today ? style.ink : style.dim),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _box(LookStyle style, bool done, bool isToday) {
    if (isToday && !done) {
      return CustomPaint(
        painter: _DashedBox(style.ink),
        child: const SizedBox(height: 34, width: double.infinity),
      );
    }
    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: done ? color : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color:
                done ? style.outline.color : style.dim.withValues(alpha: 0.5),
            width: 2.5),
      ),
      child: done
          ? const Center(
              child: Icon(Icons.check_rounded, size: 20, color: _ink))
          : null,
    );
  }
}

/// Today, still to be filled.
class _DashedBox extends CustomPainter {
  const _DashedBox(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Path outline = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1.25), const Radius.circular(11)));
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final PathMetric line in outline.computeMetrics()) {
      final double step = line.length / 14;
      for (int i = 0; i < 14; i++) {
        canvas.drawPath(line.extractPath(i * step, (i + 0.6) * step), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

/// A short bounce when something is ticked.
class _Pop extends StatefulWidget {
  const _Pop({required this.isOn, required this.child});

  final bool isOn;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  static final Animatable<double> _scale = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: 0.6, end: 1.25), weight: 3),
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: 1.25, end: 1), weight: 2),
    ],
  );
  static final Animatable<double> _turn = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: -0.04, end: 0.025), weight: 3),
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: 0.025, end: 0), weight: 2),
    ],
  );

  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380), value: 1);

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.isOn && !old.isOn && !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: _controller.drive(_scale),
        child: RotationTransition(
            turns: _controller.drive(_turn), child: widget.child),
      );
}

/// A few paper bits fly from the middle of [context], above everything else.
void _throwConfetti(BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final RenderBox box = context.findRenderObject()! as RenderBox;
  final Offset from = box.localToGlobal(box.size.center(Offset.zero));
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOut,
        onEnd: () => entry
          ..remove()
          ..dispose(),
        builder: (_, double time, __) =>
            CustomPaint(painter: _Confetti(from, time)),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
}

class _Confetti extends CustomPainter {
  const _Confetti(this.from, this.time);

  final Offset from;
  final double time;

  static const List<Color> _colors = <Color>[
    _pink,
    _sun,
    Color(0xFF5FE0C3),
    Color(0xFF86B8FF),
    Color(0xFFFFA95C),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final Paint edge = Paint()
      ..color = _ink.withValues(alpha: 1 - time)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (int i = 0; i < 10; i++) {
      final Offset at =
          from + Offset.fromDirection(i / 5 * math.pi, 14 + 58 * time);
      final RRect bit = RRect.fromRectAndRadius(
          Rect.fromCircle(center: Offset.zero, radius: 5 - 2 * time),
          const Radius.circular(2));
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(time * 2.4 + i)
        ..drawRRect(
            bit,
            Paint()
              ..color = _colors[i % _colors.length].withValues(alpha: 1 - time))
        ..drawRRect(bit, edge)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.time != time || old.from != from;
}

/// What to do first, while there is nothing to show.
class _Empty extends StatelessWidget {
  const _Empty({
    required this.title,
    required this.text,
    required this.button,
    required this.onAdd,
  });

  final String title;
  final String text;
  final String button;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return _Chunk(
      color: style.card,
      radius: 26,
      padding: const EdgeInsets.fromLTRB(18, 18, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Center(child: _Sticker('⭐', size: 92, shape: 0, color: _sun)),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style: StickersViews._heading(
                  textStyle:
                      TextStyle(fontSize: 23, height: 1.15, color: style.ink))),
          const SizedBox(height: 8),
          Text(text,
              textAlign: TextAlign.center, style: _strong(16, style.dim)),
          const SizedBox(height: 18),
          _Chunk(
            color: _sun,
            radius: 18,
            onTap: onAdd,
            child: Text(button,
                textAlign: TextAlign.center,
                style: StickersViews._body(
                    textStyle: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _ink))),
          ),
        ],
      ),
    );
  }
}
