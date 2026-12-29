import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../look.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'event_page.dart';
import 'habit_parts.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// A habit with its calendar, where forgotten days can be filled in.
class HabitPage extends ConsumerWidget {
  const HabitPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookViews views = ref.watch(lookViewsProvider);
    final DateTime today = ref.watch(todayProvider);
    final HabitModel? habit = ref.watch(habitsProvider.select(
        (List<HabitModel> all) =>
            all.where((HabitModel h) => h.id == id).firstOrNull));
    if (habit == null) {
      return Scaffold(
        appBar: const LookBar(),
        body: const Center(child: Text('This habit is no longer here.')),
      );
    }
    final Color ground = views.pageColor(context, LookPage.habits);
    final Color color = views.habitColor(context, habit) ??
        habitShade(context, habit.color);
    final List<Widget> actions = <Widget>[
      HabitMenuButton(habit: habit, isPage: true),
    ];
    final Widget? header = views.habitHeader(context, habit,
        back: const BackButton(), actions: actions);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(ground),
      child: Scaffold(
        backgroundColor: ground,
        appBar: header == null ? LookBar(actions: actions) : null,
        body: StatusBarStrip(
          color: header == null ? null : views.barColor(context),
          child: ListView(
            padding: EdgeInsets.only(top: header == null ? 8 : 0, bottom: 8),
            children: <Widget>[
              if (header != null) header,
              for (final Widget part in <Widget>[
                _Streak(habit: habit, today: today, color: color),
                LookSection(
                  title: 'Last five weeks',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      HabitWeeks(
                        habit: habit,
                        today: today,
                        color: color,
                        onTap: (DateTime day) =>
                            toggleHabitDay(context, id, day),
                      ),
                      const SizedBox(height: 6),
                      Text('Tap a day of the last week to change it.',
                          style: quietText(context, 13.5,
                              height: 1.35,
                              color: LookStyle.of(context).dim)),
                    ],
                  ),
                ),
                _Numbers(<(String, String)>[
                  ('${habit.longestStreak}', 'best so far'),
                  ('${HabitWeeks.doneOf(habit, today)} of 35', 'days done'),
                ]),
              ])
                SafeArea(top: false, bottom: false, child: part),
            ],
          ),
        ),
        bottomNavigationBar: LookBottomBar(
          child: _DoneButton(
            isDone: habit.isCheckedOn(today),
            color: color,
            onTap: () => toggleHabitDay(context, id, today),
          ),
        ),
      ),
    );
  }
}

/// The days in a row and the name, on the colour of the habit.
class _Streak extends StatelessWidget {
  const _Streak(
      {required this.habit, required this.today, required this.color});

  final HabitModel habit;
  final DateTime today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final int streak = habit.currentStreakOn(today);
    Widget words(String text, double size, double largest, FontWeight weight,
            {double height = 1.25}) =>
        Text(text,
            textScaler: quietScaler(context, size, largest),
            style: quietText(context, size,
                weight: weight, height: height, color: Colors.white));
    final Widget count = streak == 0
        ? words(habit.checkIns.isEmpty ? 'Start today' : 'Start again today',
            32, 44, FontWeight.w700)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FittedBox(
                fit: BoxFit.scaleDown,
                child: words('$streak', 84, 96, FontWeight.w700, height: 1.15),
              ),
              words(streak == 1 ? 'day in a row' : 'days in a row', 17, 26,
                  FontWeight.w600),
            ],
          );
    return HabitWave(
      color: color,
      picture: habit.emoji,
      size: 130,
      below: Semantics(
        header: true,
        child: words(habit.title, 23, 34, FontWeight.w700),
      ),
      child: Semantics(container: true, child: MergeSemantics(child: count)),
    );
  }
}

/// Two numbers with what they are, on a card each. Below each other if the text
/// is large.
class _Numbers extends StatelessWidget {
  const _Numbers(this.numbers);

  final List<(String, String)> numbers;

  @override
  Widget build(BuildContext context) {
    final bool tight = isTight(context);
    final List<Widget> cards = <Widget>[
      for (final (String number, String text) in numbers)
        MergeSemantics(
          child: Container(
            decoration: LookStyle.of(context).cardBox,
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(number,
                    textScaler: quietScaler(context, 26, 40),
                    style: quietText(context, 26,
                        weight: FontWeight.w700, height: 1.3)),
                Text(text,
                    style: quietText(context, 13.5,
                        height: 1.35, color: LookStyle.of(context).dim)),
              ],
            ),
          ),
        ),
    ];
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(LookCard.side, 0, LookCard.side, 12),
        child: tight
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: cards)
            : EvenHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: <Widget>[
                    for (final Widget card in cards) Expanded(child: card),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Today, as on the cards of the list: filled with the colour means done.
class _DoneButton extends StatelessWidget {
  const _DoneButton(
      {required this.isDone, required this.color, required this.onTap});

  final bool isDone;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      checked: isDone,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          backgroundColor: isDone ? color : style.card,
          foregroundColor: isDone ? inkOn(color) : style.ink,
          side: BorderSide(color: color, width: 2),
        ),
        icon: Icon(isDone ? Icons.check_rounded : Icons.circle_outlined,
            color: isDone ? inkOn(color) : color),
        label: Text(isDone ? 'Done today' : 'Mark as done'),
      ),
    );
  }
}
