import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../habits/widgets/habit_sheet.dart';
import '../look_views.dart';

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

/// Edit and delete, for the list of habits.
class HabitMenuButton extends ConsumerWidget {
  const HabitMenuButton({super.key, required this.habit, this.color});

  final HabitModel habit;

  /// Of the icon.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      PopupMenuButton<(bool, HabitModel)>(
        tooltip: 'Options for ${habit.title}',
        icon: Icon(Icons.more_vert_rounded,
            color: color ?? LookStyle.of(context).dim),
        // The habit it was opened for: a sync can put another one here meanwhile.
        onSelected: ((bool, HabitModel) choice) async {
          final (bool isEdit, HabitModel habit) = choice;
          if (isEdit) return showHabitSheet(context, existing: habit);
          // The list may be gone when the question is answered.
          final HabitsNotifier habits = ref.read(habitsProvider.notifier);
          final ScaffoldMessengerState messenger =
              ScaffoldMessenger.of(context);
          if (await confirmDelete(context, kind: 'habit', title: habit.title)) {
            // Its "Undo" is not for the habit.
            messenger.clearSnackBars();
            await habits.deleteHabit(habit.id);
          }
        },
        itemBuilder: (_) => <PopupMenuEntry<(bool, HabitModel)>>[
          PopupMenuItem<(bool, HabitModel)>(
              value: (true, habit), child: const Text('Edit')),
          PopupMenuItem<(bool, HabitModel)>(
              value: (false, habit), child: const Text('Delete')),
        ],
      );
}

/// The last five weeks of a habit, in its colour.
class HabitWeeks extends StatelessWidget {
  const HabitWeeks({
    super.key,
    required this.habit,
    required this.today,
    this.ground,
    this.color,
    this.onTap,
  });

  final HabitModel habit;
  final DateTime today;

  /// The colour behind, if it is not that of a card.
  final Color? ground;

  /// Of the days that are done, as it is. Null for the colour of the habit,
  /// changed so that it can be seen.
  final Color? color;

  /// For the days of the last week. Without it, this is only a picture and
  /// smaller.
  final ValueChanged<DateTime>? onTap;

  static const List<String> _weekdays = <String>[
    'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su', //
  ];

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final List<DateTime> days = <DateTime>[
      for (int ago = 34; ago >= 0; ago--)
        DateTime(today.year, today.month, today.day - ago),
    ];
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
                    style: TextStyle(fontSize: 13, color: style.dim),
                  ),
                ),
            ],
          ),
        ),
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
    final int done = days.where(habit.isCheckedOn).length;
    return Semantics(
      label: 'Done on $done of the last 35 days',
      excludeSemantics: true,
      child: weeks,
    );
  }

  Widget _day(BuildContext context, LookStyle style, DateTime day) {
    final bool checked = habit.isCheckedOn(day);
    final bool canChange =
        onTap != null && DateHelpers.daysBetween(day, today) < 7;
    final bool isToday = DateHelpers.sameDay(day, today);
    final Color done =
        color ?? readableOn(ground ?? style.card, lookColour(context, habit.color));
    final Widget box = Container(
      height: onTap == null ? 26 : 44,
      margin: const EdgeInsets.all(2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: checked ? done : style.soft,
        borderRadius: BorderRadius.circular(onTap == null ? 8 : 12),
        border: isToday
            ? Border.all(color: style.ink, width: 2)
            : canChange
                ? Border.all(color: checked ? done : style.dim)
                : null,
      ),
      child: Text(
        '${day.day}',
        textScaler: TextScaler.noScaling,
        style: style.body(
          textStyle: TextStyle(
            fontSize: onTap == null ? 12 : 14,
            fontWeight: FontWeight.w700,
            color: checked ? inkOn(done) : style.dim,
          ),
        ),
      ),
    );
    if (onTap == null) return box;
    return Semantics(
      button: canChange,
      checked: checked,
      label: isToday ? 'Today' : longDate(day),
      excludeSemantics: true,
      onTap: canChange ? () => onTap!(day) : null,
      child: InkResponse(
        onTap: canChange ? () => onTap!(day) : null,
        child: box,
      ),
    );
  }
}
