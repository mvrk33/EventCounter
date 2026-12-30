import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_fields.dart';
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../great_day_words.dart';
import '../widgets/great_day_actions.dart';
import '../widgets/special_parts.dart';
import '../waiting_days.dart';
import 'plan_visit_page.dart';
import 'sky_of_day.dart';

Future<void> openGreatDay(BuildContext context, GreatDay day) =>
    openPage<void>(context, GreatDayPage(day));

/// One great day: what it is, and all the times it comes.
class GreatDayPage extends ConsumerWidget {
  const GreatDayPage(this.day, {super.key});

  final GreatDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    final List<GreatDay> times = facts.series(day.series);
    final bool isOver = lastDayOf(day).isBefore(today);
    return SpecialPage(
      title: day.name,
      bottom: isOver
          ? null
          : day.isExact && !isVisit(day)
          ? LookBottomBar(child: GreatDayActions(day))
          : !day.isExact
          ? LookBottomBar(child: WaitButton(day))
          : LookBottomBar(
              child: FilledButton(
                onPressed: () => openPage<void>(context, PlanVisitPage(day)),
                child: const Text('Plan a visit'),
              ),
            ),
      slivers: <Widget>[
        specialSliver(GreatDayCard(day, opens: false, hasStatus: true)),
        specialSliver(
          SpecialCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: <Widget>[
                Text(day.text, style: quietText(context, 15.5, height: 1.45)),
                for (final String line in <String>[
                  if (day.place case final String place) place,
                  if ((day.everyYears ?? 1) > 1)
                    'Comes every ${day.everyYears} years',
                  if (!day.isOfficial)
                    day.isExact
                        ? 'Expected: the date is worked out, and may still '
                            'change when it is announced.'
                        : 'Expected: the day is not known yet.',
                  if (day.source case final String source) 'Source: $source',
                ])
                  Text(line,
                      style: quietText(context, 13.5,
                          height: 1.35, color: LookStyle.of(context).dim)),
                if (day.isExact)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => openSky(context, day: day.start),
                      icon: const Icon(Icons.nightlight_round, size: 18),
                      label: const Text('The sky of this day'),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (times.length > 1) ...<Widget>[
          const SliverToBoxAdapter(child: SpecialTitle('All its years')),
          SliverList.builder(
            itemCount: times.length,
            itemBuilder: (_, int i) => SpecialBox(
              child: YearRow(times[i],
                  isChosen: times[i].id == day.id,
                  onTap: times[i].id == day.id
                      ? null
                      : () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                              builder: (_) => GreatDayPage(times[i])))),
            ),
          ),
        ],
      ],
    );
  }
}

/// One time of what comes again: when, and whether that is announced.
class YearRow extends ConsumerWidget {
  const YearRow(this.day, {super.key, this.isChosen = false, this.onTap});

  final GreatDay day;
  final bool isChosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookStyle style = LookStyle.of(context);
    final DateTime today = ref.watch(todayProvider);
    final bool isOver = lastDayOf(day).isBefore(today);
    return SpecialCard(
      isChosen: isChosen,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: <Widget>[
            Text(whenOf(day),
                style: quietText(context, 15.5,
                    weight: FontWeight.w600,
                    color: isOver ? style.dim : style.ink)),
            Text(
                isOver
                    ? 'over'
                    : '${inWords(day, today)}, '
                        '${statusOf(day).toLowerCase()}',
                style: quietText(context, 13.5, color: style.dim)),
          ],
        ),
      ),
    );
  }
}
