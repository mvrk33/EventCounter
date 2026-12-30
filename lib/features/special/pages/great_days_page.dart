import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../day_facts.dart';
import '../great_day_words.dart';
import '../my_days.dart';
import '../widgets/special_parts.dart';

/// Which of the great days are listed.
enum _Shown {
  best('Worth waiting for'),
  festivals('Festivals'),
  sky('The sky'),
  all('All');

  const _Shown(this.label);
  final String label;
}

/// Great days that come, each to add as an event: the rare ones and those that
/// fall on a day of the user first.
class GreatDaysPage extends ConsumerStatefulWidget {
  const GreatDaysPage({super.key});

  @override
  ConsumerState<GreatDaysPage> createState() => _GreatDaysPageState();
}

class _GreatDaysPageState extends ConsumerState<GreatDaysPage> {
  _Shown _shown = _Shown.best;

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final Map<String, MyDay> mine = <String, MyDay>{
      for (final Meeting m in ref.watch(meetingsProvider)) m.great.id: m.mine,
    };
    final Set<String> seen = <String>{};
    final List<GreatDay> days = <GreatDay>[
      for (final GreatDay day in ref.watch(dayFactsProvider).greatDays(
          today, DateTime(today.year + 13, 12, 31),
          choice: ref.watch(factChoiceProvider)))
        if (switch (_shown) {
          _Shown.best => isRare(day) || mine.containsKey(day.id),
          _Shown.festivals => day.kind == FactKind.festival,
          _Shown.sky => day.kind == FactKind.sky,
          _Shown.all => true,
        })
          // Only the next time of each. The others are on its page.
          if (seen.add(day.series)) day,
    ];
    return SpecialPage(
      title: 'Worth waiting for',
      hasSearch: true,
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ChoiceLine<_Shown>(
            choices: <(_Shown, String)>[
              for (final _Shown one in _Shown.values)
                (one, one == _Shown.best ? 'The great ones' : one.label),
            ],
            chosen: _shown,
            onChosen: (_Shown one) => setState(() => _shown = one),
          ),
        ),
        SliverList.builder(
          itemCount: days.length,
          itemBuilder: (_, int i) => SpecialBox(
              child: GreatDayCard(days[i],
                  key: ValueKey<String>(days[i].id), mine: mine[days[i].id])),
        ),
        SliverToBoxAdapter(
          child: SpecialNote(days.isEmpty
              ? 'Nothing here. Choose more under Settings, "What makes a day '
                  'special".'
              : 'Add one and it becomes an event of yours, with its card and a '
                  'reminder. "Tell me" is for those whose day is not known '
                  'yet: once it is, the app offers to add them.'),
        ),
      ],
    );
  }
}
