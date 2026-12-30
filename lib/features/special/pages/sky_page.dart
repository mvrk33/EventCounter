import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../day_facts.dart';
import '../great_day_words.dart';
import '../widgets/night_sky.dart';
import '../widgets/special_parts.dart';
import 'discover_view.dart';
import 'sky_of_day.dart';

/// The night from [from] on in which most of the Moon is lit.
DateTime nextFullMoon(DayFacts facts, DateTime from) {
  DateTime best = from;
  double most = -1;
  // One round of the Moon takes 29.5 days.
  for (int i = 0; i < 30; i++) {
    final DateTime day = DateTime(from.year, from.month, from.day + i);
    final double lit = facts.moonOn(day).lit;
    if (lit > most) {
      most = lit;
      best = day;
    }
  }
  return best;
}

/// The Moon, eclipses and shooting stars that come.
class SkyPage extends ConsumerWidget {
  const SkyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    final bool isKnown = facts is! NoFacts;
    final List<GreatDay> days = <GreatDay>[
      for (final GreatDay day
          in facts.greatDays(today, DateTime(today.year + 8, 12, 31)))
        if (day.kind == FactKind.sky) day,
    ];
    final List<GreatDay> eclipses = days.where(isEclipse).toList();
    // Those come every year, so the next time of each is enough.
    final Set<String> seen = <String>{};
    final List<GreatDay> others = <GreatDay>[
      for (final GreatDay day in days)
        if (!isEclipse(day) && seen.add(day.series)) day,
    ];
    final DateTime full = isKnown ? nextFullMoon(facts, today) : today;
    final int left = DateHelpers.daysBetween(today, full);
    Widget list(List<GreatDay> all) => SliverList.builder(
          itemCount: all.length,
          itemBuilder: (_, int i) =>
              SpecialBox(child: GreatDayRow(all[i], text: whenOf(all[i]))),
        );
    return SpecialPage(
      title: 'The sky',
      slivers: <Widget>[
        if (isKnown) ...<Widget>[
          specialSliver(const TodaySkyCard()),
          specialSliver(
            SpecialCard(
              onTap: () => openSky(context, day: full),
              child: SpecialRow(
                lead: MoonPicture(facts.moonOn(full), 44),
                title: left == 0 ? 'Full Moon tonight' : 'The next full Moon',
                text: left == 0
                    ? longDate(full)
                    : '${longDate(full)}, in ${DateHelpers.plural(left, 'day')}',
              ),
            ),
          ),
        ],
        if (eclipses.isNotEmpty) ...<Widget>[
          const SliverToBoxAdapter(child: SpecialTitle('Eclipses')),
          list(eclipses),
        ],
        if (others.isNotEmpty) ...<Widget>[
          const SliverToBoxAdapter(
              child: SpecialTitle('Shooting stars and more')),
          list(others),
        ],
      ],
    );
  }
}
