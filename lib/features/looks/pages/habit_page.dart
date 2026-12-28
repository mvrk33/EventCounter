import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../habits/widgets/habit_sheet.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_page.dart';
import 'look_home.dart';

/// A habit with its calendar, where forgotten days can be filled in.
class HabitPage extends ConsumerWidget {
  const HabitPage({super.key, required this.id});

  final String id;

  void _toggle(BuildContext context, DateTime day) {
    HapticFeedback.lightImpact();
    // Outlives this page, which may be closed before the message is.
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
      content: Text('Check-in on ${shortDate(day)} removed'),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookViews? views = ref.watch(lookProvider).views;
    final DateTime today = ref.watch(todayProvider);
    final HabitModel? habit = ref.watch(habitsProvider.select(
        (List<HabitModel> all) =>
            all.where((HabitModel h) => h.id == id).firstOrNull));
    if (views == null || habit == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This habit is no longer here.')),
      );
    }
    final Color color = views.pageColor(context, LookPage.habits);
    final TextTheme text = Theme.of(context).textTheme;
    final int streak = habit.currentStreakOn(today);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(color),
      child: Scaffold(
        backgroundColor: color,
        appBar: AppBar(
          actions: <Widget>[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => showHabitSheet(context, existing: habit),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (await confirmDelete(context,
                        kind: 'habit', title: habit.title) &&
                    context.mounted) {
                  final HabitsNotifier habits =
                      ref.read(habitsProvider.notifier);
                  final Future<dynamic>? closed =
                      ModalRoute.of(context)?.completed;
                  // Its "Undo" is not for the habit.
                  ScaffoldMessenger.of(context).clearSnackBars();
                  Navigator.of(context).pop();
                  // Not while the page can still be seen: it would say that
                  // the habit is gone.
                  await closed;
                  await habits.deleteHabit(id);
                }
              },
            ),
          ],
        ),
        body: ListView(
          padding: EdgeInsets.only(
              top: 8, bottom: 20 + MediaQuery.paddingOf(context).bottom),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Text('${habit.emoji} ${habit.title}',
                  style: text.headlineSmall),
            ),
            LookSection(
              title: 'Streak',
              child: Text(
                '${streak > 0 ? '${DateHelpers.plural(streak, 'day')} in a row' : habit.checkIns.isEmpty ? 'Start today' : 'Start again today'}\n'
                'Best: ${DateHelpers.plural(habit.longestStreak, 'day')}',
              ),
            ),
            LookSection(
              title: 'Last five weeks',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _HabitCalendar(
                    habit: habit,
                    today: today,
                    onTap: (DateTime day) => _toggle(context, day),
                  ),
                  const SizedBox(height: 10),
                  Text('Tap a day of the last week to change it.',
                      style: text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitCalendar extends StatelessWidget {
  const _HabitCalendar({
    required this.habit,
    required this.today,
    required this.onTap,
  });

  final HabitModel habit;
  final DateTime today;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final List<DateTime> days = DateHelpers.lastNDays(35);
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final DateTime day in days.take(7))
              Expanded(
                child: Text(
                  'MTWTFSS'[day.weekday - 1],
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: style.dim),
                ),
              ),
          ],
        ),
        for (int week = 0; week < 5; week++)
          Row(
            children: <Widget>[
              for (final DateTime day in days.skip(week * 7).take(7))
                Expanded(child: _day(style, day)),
            ],
          ),
      ],
    );
  }

  Widget _day(LookStyle style, DateTime day) {
    final bool checked = habit.isCheckedOn(day);
    final bool canChange = DateHelpers.daysBetween(day, today) < 7;
    return Semantics(
      button: canChange,
      checked: checked,
      label: longDate(day),
      excludeSemantics: true,
      onTap: canChange ? () => onTap(day) : null,
      child: InkResponse(
        onTap: canChange ? () => onTap(day) : null,
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: checked ? style.done : style.soft,
            borderRadius: BorderRadius.circular(12),
            border: canChange
                ? Border.all(color: checked ? style.done : style.dim)
                : null,
          ),
          child: Text(
            '${day.day}',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: checked ? style.onDone : style.dim,
            ),
          ),
        ),
      ),
    );
  }
}
