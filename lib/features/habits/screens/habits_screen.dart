import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../../core/user_context_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../models/habit_model.dart';
import '../providers/habits_provider.dart';
import '../widgets/habit_sheet.dart';
import '../widgets/streak_calendar.dart';

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(habitsProvider);
    final isStressed = ref.watch(userContextProvider
        .select((UserContext c) => c.stressLevel == UserStressLevel.high));
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Compute totals
    final DateTime today = ref.watch(todayProvider);
    final int activeStreaks =
        habits.where((h) => h.currentStreakOn(today) > 0).length;
    final int checkedToday = habits.where((h) {
      return h.checkIns.any((d) => DateHelpers.sameDay(d, today));
    }).length;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: <Widget>[
            // ── Header ────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Title row
                    // The button moves below the title if the text is large.
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 12,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text('Habits',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1.0,
                                      )),
                              const SizedBox(height: 2),
                              Text(
                                habits.isEmpty
                                    ? 'Start tracking your streaks'
                                    : '${habits.length} habit${habits.length == 1 ? '' : 's'} tracked',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: scheme.onSurface
                                          .withValues(alpha: 0.65),
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                          _NewHabitButton(
                            onPressed: () => showHabitSheet(context),
                          ),
                        ],
                      ),
                    ),
                    // ── Summary banner (only if we have habits) ───────────
                    if (habits.isNotEmpty && !isStressed) ...<Widget>[
                      const SizedBox(height: 24),
                      LiquidGlassContainer(
                        color: Colors.orange,
                        opacity: 0.1,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 20),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: Colors.orange
                                  .withValues(alpha: isDark ? 0.2 : 0.15),
                              width: 1.5,
                            ),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: _HabitSummaryBadge(
                                    icon: '🔥',
                                    label: 'On streak',
                                    value: '$activeStreaks',
                                    color: Colors.orange,
                                  ),
                                ),
                                VerticalDivider(
                                  color: Colors.orange.withValues(alpha: 0.2),
                                  thickness: 1,
                                  width: 32,
                                  indent: 4,
                                  endIndent: 4,
                                ),
                                Expanded(
                                  child: _HabitSummaryBadge(
                                    icon: '✅',
                                    label: 'Done today',
                                    value: '$checkedToday/${habits.length}',
                                    color: Colors.green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            // ── Empty state ───────────────────────────────────────────────
            if (habits.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        SizedBox(
                          width: 120,
                          height: 120,
                          child: Stack(
                            alignment: Alignment.center,
                            children: <Widget>[
                              Container(
                                width: 120,
                                height: 120,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.orange.withValues(alpha: 0.08),
                                ),
                              ),
                              Container(
                                width: 86,
                                height: 86,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.orange.withValues(alpha: 0.14),
                                ),
                              ),
                              const Text('🔥',
                                  style: TextStyle(
                                      fontSize: 40, fontFamily: 'sans-serif')),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text('No habits yet',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                )),
                        const SizedBox(height: 10),
                        Text(
                          'Tap "New habit" above to start\nyour first daily streak.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: scheme.onSurface.withValues(alpha: 0.65),
                                height: 1.55,
                              ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (BuildContext context, int index) =>
                        _HabitCard(habit: habits[index]),
                    childCount: habits.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Shared Helpers ──────────────────────────────────────────────────────────

class _NewHabitButton extends ConsumerWidget {
  const _NewHabitButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdaptiveButton(
      onPressed: onPressed,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_rounded, size: 18),
          SizedBox(width: 8),
          Flexible(child: Text('New habit')),
        ],
      ),
    );
  }
}

class _HabitCard extends ConsumerWidget {
  const _HabitCard({required this.habit});

  final HabitModel habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStressed = ref.watch(userContextProvider
        .select((UserContext c) => c.stressLevel == UserStressLevel.high));
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color habitColor = Color(habit.color);
    final Color doneColor =
        isDark ? Colors.green.shade300 : Colors.green.shade800;
    final DateTime today = ref.watch(todayProvider);
    final bool checkedToday =
        habit.checkIns.any((DateTime d) => DateHelpers.sameDay(d, today));

    return LiquidGlassContainer(
      color: habitColor,
      opacity: isStressed ? 0.15 : 0.08,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: habitColor.withValues(alpha: isDark ? 0.15 : 0.08),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: <Widget>[
            // ── Coloured header ──────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 14, 18),
              child: Row(
                children: <Widget>[
                  // Emoji circle
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: habitColor.withValues(alpha: 0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    // Any text can be entered as the emoji.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        habit.emoji,
                        // Its box has a fixed size.
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 28,
                          fontFamily: 'sans-serif',
                          color: isDark ? Colors.black87 : Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Title + streak badges
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          habit.title,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: <Widget>[
                            _StreakBadge(
                              icon: '🔥',
                              label:
                                  '${habit.currentStreakOn(today)} day streak',
                              color: Colors.orange,
                            ),
                            if (!isStressed)
                              _StreakBadge(
                                icon: '🏆',
                                label: '${habit.longestStreak} best',
                                color: Colors.amber.shade800,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Options for ${habit.title}',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: scheme.onSurface.withValues(alpha: 0.6),
                      size: 22,
                    ),
                    onSelected: (String choice) => choice == 'edit'
                        ? showHabitSheet(context, existing: habit)
                        : _confirmDelete(context, ref),
                    itemBuilder: (_) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
                      PopupMenuItem<String>(
                          value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
            ),
            // ── Calendar section (Hide if stressed) ───────────────────────
            if (!isStressed)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: StreakCalendar(
                  checkIns: habit.checkIns,
                  accentColor: habitColor,
                ),
              ),
            // ── Check-in button ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              // Not a fixed height: the text and padding of the button vary.
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: isStressed ? 64 : 52,
                ),
                child: checkedToday
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: Colors.green.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: <Widget>[
                            const SizedBox(width: 20),
                            Icon(Icons.check_circle_rounded,
                                size: 20, color: doneColor),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Completed today',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: doneColor,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            // Small, so that a double tap on the check-in
                            // button does not hit it.
                            TextButton(
                              onPressed: () => ref
                                  .read(habitsProvider.notifier)
                                  .undoToday(habit),
                              style: TextButton.styleFrom(
                                  foregroundColor: doneColor),
                              child: const Text('Undo'),
                            ),
                            const SizedBox(width: 4),
                          ],
                        ),
                      )
                    : AdaptiveButton(
                        onPressed: () => ref
                            .read(habitsProvider.notifier)
                            .checkInToday(habit),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_task_rounded, size: 18),
                            SizedBox(width: 8),
                            Flexible(
                                child: Text('Check in today',
                                    textAlign: TextAlign.center)),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    // Read up front: a sync can remove this card while the dialog is open.
    final HabitsNotifier habits = ref.read(habitsProvider.notifier);
    if (await confirmDelete(context, kind: 'habit', title: habit.title)) {
      await habits.deleteHabit(habit.id);
    }
  }
}

class _StreakBadge extends StatelessWidget {
  const _StreakBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final String icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(icon,
              style: const TextStyle(fontSize: 12, fontFamily: 'sans-serif')),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Summary badge used in the habits hero panel ───────────────────────────
class _HabitSummaryBadge extends StatelessWidget {
  const _HabitSummaryBadge({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final String icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(icon,
                // Its box has a fixed size.
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 22, fontFamily: 'sans-serif')),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: color,
                  height: 1.1,
                  letterSpacing: -0.5,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color.withValues(alpha: 0.6),
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
