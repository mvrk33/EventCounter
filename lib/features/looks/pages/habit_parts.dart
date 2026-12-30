import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../habits/widgets/habit_form.dart';
import '../../settings/screens/notification_times_screen.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'look_parts.dart';
import 'wave_page.dart';

/// Checks the habit in on [day], or takes it back and offers to undo that.
void toggleHabitDay(BuildContext context, String id, DateTime day) {
  HapticFeedback.lightImpact();
  // Outlives the page, which may be closed before the message is.
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  // Read anew each time: a sync or a quick second tap may have changed or
  // deleted it.
  HabitModel? latest() => container
      .read(habitsProvider)
      .where((HabitModel h) => h.id == id)
      .firstOrNull;
  final HabitModel? habit = latest();
  if (habit == null) return;
  container.read(habitsProvider.notifier).toggleDay(habit, day);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context)
    ..clearSnackBars();
  if (!habit.isCheckedOn(day)) return;
  messenger.showSnackBar(SnackBar(
    content: Text(DateHelpers.sameDay(day, DateTime.now())
        ? 'Check-in for today removed'
        : 'Check-in on ${shortDate(day)} removed'),
    persist: false,
    action: SnackBarAction(
      label: 'Undo',
      onPressed: () {
        final HabitModel? habit = latest();
        if (habit == null || habit.isCheckedOn(day)) return;
        container.read(habitsProvider.notifier).toggleDay(habit, day);
      },
    ),
  ));
}

/// The colour of a habit for a whole card: white words can be read on it, and it
/// can be told from a card that is not filled.
Color habitShade(BuildContext context, int color) => readableOn(Colors.white,
    readableOn(LookStyle.of(context).card, lookColour(context, color)),
    contrast: 4.5);

/// "3 days, best 12", as short as a small card needs it.
String habitCardText(HabitModel habit, DateTime today) {
  final int streak = habit.currentStreakOn(today);
  final int best = habit.longestStreak;
  if (streak == 0) {
    return habit.checkIns.isEmpty
        ? 'Start today'
        : best < 2
            ? 'Start again'
            : 'Start again, best $best';
  }
  return best > streak
      ? '${DateHelpers.plural(streak, 'day')}, best $best'
      : '${DateHelpers.plural(streak, 'day')} in a row';
}

enum HabitChoice {
  edit('Edit'),
  reminders('Reminders'),
  delete('Delete');

  const HabitChoice(this.label);
  final String label;

  static List<PopupMenuEntry<HabitChoice>> get entries =>
      <PopupMenuEntry<HabitChoice>>[
        for (final HabitChoice choice in values)
          PopupMenuItem<HabitChoice>(value: choice, child: Text(choice.label)),
      ];
}

/// Does what was chosen for [habit]. On its own page, [isPage], deleting it
/// closes the page first.
Future<void> onHabitChoice(
    BuildContext context, HabitModel habit, HabitChoice choice,
    {bool isPage = false}) async {
  switch (choice) {
    case HabitChoice.edit:
      return showHabitForm(context, existing: habit);
    case HabitChoice.reminders:
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const NotificationTimesScreen()));
    case HabitChoice.delete:
      // The list may be gone when the question is answered.
      final HabitsNotifier habits = ProviderScope.containerOf(context,
              listen: false)
          .read(habitsProvider.notifier);
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      if (!await confirmDelete(context, kind: 'habit', title: habit.title)) {
        return;
      }
      // Its "Undo" is not for the habit.
      messenger.clearSnackBars();
      if (isPage) {
        if (!context.mounted) return;
        final Future<dynamic>? closed = ModalRoute.of(context)?.completed;
        Navigator.of(context).pop();
        // Not while the page can still be seen: it would say that the habit is
        // gone.
        await closed;
      }
      await habits.deleteHabit(habit.id);
  }
}

/// Edit, reminders and delete.
class HabitMenuButton extends StatelessWidget {
  const HabitMenuButton({super.key, required this.habit, this.isPage = false});

  final HabitModel habit;

  /// See [onHabitChoice].
  final bool isPage;

  @override
  Widget build(BuildContext context) =>
      PopupMenuButton<(HabitChoice, HabitModel)>(
        tooltip: 'Options for ${habit.title}',
        icon: Icon(Icons.more_vert_rounded, color: LookStyle.of(context).ink),
        // The habit it was opened for: a sync can put another one here meanwhile.
        onSelected: ((HabitChoice, HabitModel) chosen) =>
            onHabitChoice(context, chosen.$2, chosen.$1, isPage: isPage),
        itemBuilder: (_) => <PopupMenuEntry<(HabitChoice, HabitModel)>>[
          for (final HabitChoice choice in HabitChoice.values)
            PopupMenuItem<(HabitChoice, HabitModel)>(
                value: (choice, habit), child: Text(choice.label)),
        ],
      );
}

/// How many are done today, as the main thing of the page.
class HabitsDoneCard extends StatelessWidget {
  const HabitsDoneCard({super.key, required this.data});

  final LookData data;

  /// More parts than these could not be told apart.
  static const int _mostParts = 12;

  @override
  Widget build(BuildContext context) {
    final int all = data.habits.length;
    final int done = data.doneToday;
    final int streaks = data.onStreak;
    final Widget number = Text('$done of $all',
        textScaler: quietScaler(context, 40, 52),
        style: quietText(context, 40,
            weight: FontWeight.w700, height: 1.2, color: Colors.white));
    final Widget rest = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
            <String>[
              'done today',
              if (streaks > 0) '$streaks on a streak',
            ].join(MediaQuery.sizeOf(context).width < 360 ? '\n' : ' · '),
            style: quietText(context, 15, height: 1.35, color: Colors.white)),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 196),
          child: all > _mostParts
              ? LinearProgressIndicator(
                  value: done / all,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  color: Colors.white,
                  backgroundColor: Colors.white30,
                )
              : Row(
                  spacing: 5,
                  children: <Widget>[
                    for (int i = 0; i < all; i++)
                      Expanded(child: _bar(i < done, Colors.white30)),
                  ],
                ),
        ),
      ],
    );
    // Large words need the whole width.
    final bool tight = isTight(context);
    return Semantics(
      container: true,
      label: data.habitSummary,
      excludeSemantics: true,
      child: HabitWave(
        picture: '🔥',
        below: tight ? rest : null,
        child: tight
            ? number
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[number, rest]),
      ),
    );
  }
}

Widget _bar(bool isDone, Color otherwise, [Color done = Colors.white]) =>
    Container(
      height: 8,
      decoration: BoxDecoration(
        color: isDone ? done : otherwise,
        borderRadius: BorderRadius.circular(4),
      ),
    );

/// A main card with words at the left and one large picture. White words.
class HabitWave extends StatelessWidget {
  const HabitWave({
    super.key,
    this.color,
    required this.picture,
    this.size = 88,
    this.below,
    required this.child,
  });

  /// Null for that of the page.
  final Color? color;

  /// As an emoji.
  final String picture;
  final double size;
  final Widget child;

  /// Over the whole width.
  final Widget? below;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: WaveCard(
          color: color ?? mainShade(LookStyle.of(context)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  spacing: 10,
                  children: <Widget>[
                    Expanded(child: child),
                    // As high as a line of text of the size.
                    QuietEmoji(picture,
                        size: math.min(size,
                                MediaQuery.sizeOf(context).width * 0.34) /
                            1.2),
                  ],
                ),
                if (below case final Widget below) ...<Widget>[
                  const SizedBox(height: 10),
                  below,
                ],
              ],
            ),
          ),
        ),
      );
}

/// The habits as cards, side by side where there is room.
class HabitCards extends StatelessWidget {
  const HabitCards({super.key, required this.data, required this.actions});

  final LookData data;
  final LookActions actions;

  static const double _gap = 10;

  @override
  Widget build(BuildContext context) {
    // Three quarters of what the text grows: two still fit with slightly larger
    // text on a phone.
    final double least = (data.fiveWeeks ? 280 : 136) *
        (1 + (textScaleOf(context) - 1).clamp(0, 3) * 0.75);
    return SliverLayoutBuilder(
      builder: (_, SliverConstraints box) {
        final double width =
            math.min(box.crossAxisExtent, 680) - 2 * LookCard.side;
        final int columns = math.max(1, (width + _gap) ~/ (least + _gap));
        return SliverList.builder(
          itemCount: (data.habits.length / columns).ceil(),
          itemBuilder: (BuildContext context, int row) => LookWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  LookCard.side, 0, LookCard.side, _gap + 2),
              child: EvenHeight(
                child: Row(
                  spacing: _gap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (int i = row * columns; i < (row + 1) * columns; i++)
                      Expanded(
                        child: i < data.habits.length
                            ? _card(data.habits[i])
                            : const SizedBox(),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _card(HabitModel habit) => HabitCard(
        // Or another habit would seem to be ticked when one is gone.
        key: ValueKey<String>(habit.id),
        habit: habit,
        today: data.today,
        fiveWeeks: data.fiveWeeks,
        onToggle: () => actions.toggleHabit(habit),
        onOpen: () => actions.openHabit(habit),
      );
}

/// A habit that is ticked with a tap: filled with its colour means done.
class HabitCard extends StatelessWidget {
  const HabitCard({
    super.key,
    required this.habit,
    required this.today,
    required this.fiveWeeks,
    required this.onToggle,
    required this.onOpen,
  });

  final HabitModel habit;
  final DateTime today;
  final bool fiveWeeks;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  Future<void> _showMenu(BuildContext context) async {
    final RenderBox card = context.findRenderObject()! as RenderBox;
    final RenderBox page =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    HapticFeedback.mediumImpact();
    final HabitChoice? choice = await showMenu<HabitChoice>(
      context: context,
      position: RelativeRect.fromRect(
          Rect.fromCenter(
              center: card.localToGlobal(card.size.center(Offset.zero),
                  ancestor: page),
              width: 0,
              height: 0),
          Offset.zero & page.size),
      items: HabitChoice.entries,
    );
    if (choice != null && context.mounted) {
      await onHabitChoice(context, habit, choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDone = habit.isCheckedOn(today);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: isDone ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      builder: (BuildContext context, double filled, _) =>
          _card(context, isDone, filled),
    );
  }

  Widget _card(BuildContext context, bool isDone, double filled) {
    final LookStyle style = LookStyle.of(context);
    final Color shade = habitShade(context, habit.color);
    final Color ink = Color.lerp(style.ink, Colors.white, filled)!;
    final Color dim = Color.lerp(style.dim, Colors.white, filled)!;
    final BorderRadius corners = BorderRadius.circular(style.cardRadius);
    final String text = habitCardText(habit, today);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        QuietName(habit.title,
            size: 16.5, weight: FontWeight.w700, color: ink),
        const SizedBox(height: 2),
        Text(text, style: quietText(context, 13.5, height: 1.35, color: dim)),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: style.softShadow,
        border: style.isDark
            ? Border.all(color: Color.lerp(style.line, shade, filled)!)
            : null,
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: CustomPaint(
          painter: WavePainter(
            Color.lerp(style.card, shade, filled)!,
            // Not seen on a card that is not filled.
            Color.lerp(style.card, Colors.white, filled)!,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.passthrough,
              children: <Widget>[
                Semantics(
                  container: true,
                  button: true,
                  checked: isDone,
                  label: '${habit.title}, done today',
                  value: fiveWeeks
                      ? '$text, ${HabitWeeks.spoken(habit, today)}'
                      : text,
                  onTap: onToggle,
                  onLongPress: () => _showMenu(context),
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onToggle,
                    onLongPress: () => _showMenu(context),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              QuietEmoji(habit.emoji, size: 60 / 1.2),
                              _tick(shade, filled),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (fiveWeeks) ...<Widget>[
                            Padding(
                              padding: const EdgeInsets.only(right: 40),
                              child: words,
                            ),
                            const SizedBox(height: 10),
                            HabitWeeks(
                              habit: habit,
                              today: today,
                              color: shade,
                              isOnColor: isDone,
                            ),
                          ] else ...<Widget>[
                            words,
                            const SizedBox(height: 12),
                            const Spacer(),
                            _week(style, shade, isDone),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 1,
                  // Beside the name, or beside the week.
                  top: fiveWeeks ? 82 : null,
                  bottom: fiveWeeks ? null : 1,
                  child: _open(style, filled),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tick(Color shade, double filled) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: filled),
          border: Border.all(
              color: Color.lerp(shade, Colors.white, filled)!, width: 2.5),
        ),
        child: Opacity(
            opacity: filled,
            child: Icon(Icons.check_rounded, size: 24, color: shade)),
      );

  /// The way to the page of the habit.
  Widget _open(LookStyle style, double filled) => Semantics(
        container: true,
        button: true,
        label: 'Open ${habit.title}',
        excludeSemantics: true,
        onTap: onOpen,
        child: InkResponse(
          onTap: onOpen,
          radius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.lerp(style.soft, Colors.black26, filled),
                ),
                child: Icon(Icons.chevron_right_rounded,
                    size: 22,
                    color: Color.lerp(style.ink, Colors.white, filled)),
              ),
            ),
          ),
        ),
      );

  Widget _week(LookStyle style, Color shade, bool isDone) => Padding(
        // As high as the arrow beside it.
        padding: const EdgeInsets.only(right: 34, bottom: 7),
        child: Row(
          spacing: 4,
          children: <Widget>[
            for (int ago = 6; ago >= 0; ago--)
              Expanded(
                child: _bar(
                  habit.isCheckedOn(
                      DateTime(today.year, today.month, today.day - ago)),
                  isDone ? Colors.white30 : style.line,
                  isDone ? Colors.white : shade,
                ),
              ),
          ],
        ),
      );
}

/// The place for one more habit, at the end of the others.
class NewHabitButton extends StatelessWidget {
  const NewHabitButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LookCard.side),
        child: CustomPaint(
          painter: _Dashes(style.fieldLine ?? style.dim, 20),
          child: Semantics(
            container: true,
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 8,
                      children: <Widget>[
                        Icon(Icons.add_rounded, size: 24, color: style.ink),
                        Flexible(
                          child: Text('New habit',
                              style: quietText(context, 15,
                                  weight: FontWeight.w600)),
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
    );
  }
}

class _Dashes extends CustomPainter {
  const _Dashes(this.color, this.radius);

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Path edge = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1), Radius.circular(radius)));
    final Paint line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final metric in edge.computeMetrics()) {
      for (double at = 0; at < metric.length; at += 11) {
        canvas.drawPath(metric.extractPath(at, at + 6), line);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) =>
      old.color != color || old.radius != radius;
}

/// The last five weeks of a habit, in its colour.
class HabitWeeks extends StatelessWidget {
  const HabitWeeks({
    super.key,
    required this.habit,
    required this.today,
    this.color,
    this.isOnColor = false,
    this.onTap,
  });

  final HabitModel habit;
  final DateTime today;

  /// Of the days that are done. Null for that of the habit.
  final Color? color;

  /// Whether all of it is on a card of that colour. The days are white then.
  final bool isOnColor;

  /// For the days of the last week. Without it, this is only a picture and
  /// smaller.
  final ValueChanged<DateTime>? onTap;

  static const List<String> _weekdays = <String>[
    'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su', //
  ];

  static List<DateTime> daysUntil(DateTime today) => <DateTime>[
        for (int ago = 34; ago >= 0; ago--)
          DateTime(today.year, today.month, today.day - ago),
      ];

  static int doneOf(HabitModel habit, DateTime today) =>
      daysUntil(today).where(habit.isCheckedOn).length;

  static String spoken(HabitModel habit, DateTime today) =>
      'Done on ${doneOf(habit, today)} of the last 35 days';

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final List<DateTime> days = daysUntil(today);
    final Widget weeks = Column(
      children: <Widget>[
        // The days below say their weekday themselves.
        ExcludeSemantics(
          child: Row(
            children: <Widget>[
              for (final DateTime day in days.take(7))
                Expanded(
                  child: Text(
                    _weekdays[day.weekday - 1],
                    textAlign: TextAlign.center,
                    // Two letters must fit above the day.
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.5),
                    style: quietText(context, 12.5,
                        color: isOnColor ? Colors.white : style.dim),
                  ),
                ),
            ],
          ),
        ),
        if (onTap != null) const SizedBox(height: 4),
        for (int week = 0; week < 5; week++)
          Row(
            children: <Widget>[
              for (final DateTime day in days.skip(week * 7).take(7))
                Expanded(child: _day(context, style, day)),
            ],
          ),
      ],
    );
    if (onTap != null) return weeks;
    return Semantics(
      label: spoken(habit, today),
      excludeSemantics: true,
      child: weeks,
    );
  }

  Widget _day(BuildContext context, LookStyle style, DateTime day) {
    final bool isChecked = habit.isCheckedOn(day);
    final bool canChange =
        onTap != null && DateHelpers.daysBetween(day, today) < 7;
    final bool isToday = DateHelpers.sameDay(day, today);
    final Color shade = color ?? habitShade(context, habit.color);
    final Color done = isOnColor ? Colors.white : shade;
    final bool isSmall = onTap == null;
    final Widget circle = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isChecked
            ? done
            : isOnColor
                ? null
                : style.soft,
        border: isToday
            ? Border.all(
                color: isOnColor ? Colors.white : style.ink, width: 2)
            : canChange
                ? Border.all(color: isChecked ? done : style.dim)
                : null,
      ),
      child: Text(
        '${day.day}',
        textScaler: TextScaler.noScaling,
        style: quietText(context, isSmall ? 12 : 14,
            weight: FontWeight.w600,
            color: isChecked
                ? (isOnColor ? shade : inkOn(done))
                : isOnColor
                    ? Colors.white
                    : style.dim),
      ),
    );
    final Widget box = SizedBox(
      // Those that can be tapped are as high as a finger needs.
      height: isSmall ? 30 : (canChange ? 48 : 43),
      child: Padding(
        // Apart from each other on a small phone too.
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints.loose(Size.square(isSmall ? 26 : 38)),
            child: AspectRatio(aspectRatio: 1, child: circle),
          ),
        ),
      ),
    );
    if (isSmall) return box;
    return Semantics(
      button: canChange,
      checked: isChecked,
      label: isToday ? 'Today' : longDate(day),
      excludeSemantics: true,
      onTap: canChange ? () => onTap!(day) : null,
      child: InkResponse(
        onTap: canChange ? () => onTap!(day) : null,
        radius: 24,
        child: box,
      ),
    );
  }
}
