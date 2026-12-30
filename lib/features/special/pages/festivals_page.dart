import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../day_facts.dart';
import '../my_days.dart';
import '../widgets/special_parts.dart';

const int lastFestivalYear = 2040;

int firstFestivalYear(DateTime today) =>
    math.min(lastFestivalYear, math.max(2027, today.year));

/// Festivals and great days, year by year.
class FestivalsPage extends ConsumerStatefulWidget {
  const FestivalsPage({super.key});

  @override
  ConsumerState<FestivalsPage> createState() => _FestivalsPageState();
}

class _FestivalsPageState extends ConsumerState<FestivalsPage> {
  final ScrollController _scroll = ScrollController();
  late int _year = firstFestivalYear(ref.read(todayProvider));

  /// Null for all.
  FestivalGroup? _group;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(VoidCallback change) {
    setState(change);
    _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final DateTime from = _year == today.year ? today : DateTime(_year);
    final DateTime to = DateTime(_year, 12, 31);
    final FactChoice choice = ref.watch(factChoiceProvider);
    final List<GreatDay> all = ref
        .watch(dayFactsProvider)
        .greatDays(from, to, choice: choice);
    final Set<FestivalGroup> there = <FestivalGroup>{
      for (final GreatDay day in all)
        for (final FestivalGroup one in day.groups)
          if (choice.groups.contains(one)) one,
    };
    final FestivalGroup? group = there.contains(_group) ? _group : null;
    final List<GreatDay> days = <GreatDay>[
      for (final GreatDay day in all)
        if (group == null || day.groups.contains(group)) day,
    ];
    final Map<String, MyDay> mine = <String, MyDay>{
      for (final Meeting m
          in meetingsOf(days, ref.watch(myDaysProvider((from, to)))))
        m.great.id: m.mine,
    };
    return SpecialPage(
      title: 'Festivals',
      hasSearch: true,
      controller: _scroll,
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ChoiceLine<int>(
            choices: <(int, String)>[
              for (int year = firstFestivalYear(today);
                  year <= lastFestivalYear;
                  year++)
                (year, '$year'),
            ],
            chosen: _year,
            onChosen: (int year) => _show(() => _year = year),
          ),
        ),
        if (there.length > 1)
          SliverToBoxAdapter(
            child: ChoiceLine<FestivalGroup?>(
              choices: <(FestivalGroup?, String)>[
                (null, 'All'),
                for (final FestivalGroup one in FestivalGroup.values)
                  if (there.contains(one)) (one, one.label),
              ],
              chosen: group,
              onChosen: (FestivalGroup? one) => _show(() => _group = one),
            ),
          ),
        SliverList.builder(
          itemCount: days.length,
          itemBuilder: (_, int i) => SpecialBox(
            child: GreatDayRow(days[i],
                note: switch (mine[days[i].id]) {
                  final MyDay own => shortWhose(own),
                  null => null,
                }),
          ),
        ),
        if (days.isEmpty)
          SliverToBoxAdapter(
              child: SpecialNote('Nothing is known for $_year yet.')),
      ],
    );
  }
}
