import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../habits/widgets/habit_sheet.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_page.dart';
import 'habit_parts.dart';
import 'look_home.dart';

/// A habit with its calendar, where forgotten days can be filled in.
class HabitPage extends ConsumerWidget {
  const HabitPage({super.key, required this.id});

  final String id;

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
              tooltip: 'Reminders',
              icon: const Icon(Icons.notifications_none_rounded),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const NotificationsScreen())),
            ),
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
        body: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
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
                    HabitWeeks(
                      habit: habit,
                      today: today,
                      onTap: (DateTime day) => toggleHabitDay(context, id, day),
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
      ),
    );
  }
}
