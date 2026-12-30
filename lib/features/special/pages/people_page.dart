import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/calm.dart';
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../great_day_words.dart';
import '../search_words.dart';
import '../widgets/special_parts.dart';

/// A great person with the day of the year they were born on.
typedef PersonDay = ({int month, int day, DayFact fact});

/// All of them, through the year.
final Provider<List<PersonDay>> peopleProvider =
    Provider<List<PersonDay>>((Ref ref) {
  final DayFacts facts = ref.watch(dayFactsProvider);
  return <PersonDay>[
    for (int month = 1; month <= 12; month++)
      // Of a leap year.
      for (int day = 1; day <= DateTime(2024, month + 1, 0).day; day++)
        for (final DayFact fact in facts.people(month, day))
          (month: month, day: day, fact: fact),
  ];
});

/// Great people: who was born today, on the user's own days, or in a month.
class PeoplePage extends ConsumerStatefulWidget {
  const PeoplePage({super.key});

  @override
  ConsumerState<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends ConsumerState<PeoplePage> {
  static const int _today = 0;
  static const int _mine = -1;

  final TextEditingController _text = TextEditingController();
  final Map<String, SearchText> _searched = <String, SearchText>{};

  /// [_today], [_mine], or a month from 1.
  int _shown = _today;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Whose day it is too, by month and day.
  Map<(int, int), String> _ownDays() => <(int, int), String>{
        for (final EventModel event in ref.watch(eventsProvider))
          if (!isCalm(event) &&
              event.recurrence != EventRecurrence.weekly &&
              event.recurrence != EventRecurrence.monthly)
            (event.date.month, event.date.day): event.title,
      };

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final List<PersonDay> all = ref.watch(peopleProvider);
    final Map<(int, int), String> own = _ownDays();
    final String query = _text.text.trim();
    final SearchWords wanted = SearchWords(query);
    final List<PersonDay> people = <PersonDay>[
      for (final PersonDay p in all)
        if (query.isNotEmpty
            ? wanted.isInText(_searched[p.fact.id] ??=
                SearchText('${p.fact.title} ${p.fact.text}'))
            : switch (_shown) {
                _today => p.month == today.month && p.day == today.day,
                _mine => own.containsKey((p.month, p.day)),
                _ => p.month == _shown,
              })
          p,
    ];
    return SpecialPage(
      title: 'Great people',
      slivers: <Widget>[
        specialSliver(
          TextField(
            controller: _text,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search a name',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(_text.clear),
                    ),
            ),
          ),
        ),
        if (query.isEmpty)
          SliverToBoxAdapter(
            child: ChoiceLine<int>(
              choices: <(int, String)>[
                (_today, 'Today'),
                (_mine, 'On my days'),
                for (int month = 1; month <= 12; month++)
                  (month, DateFormat('MMMM').format(DateTime(2024, month))),
              ],
              chosen: _shown,
              onChosen: (int one) => setState(() => _shown = one),
            ),
          ),
        SliverList.builder(
          itemCount: people.length,
          itemBuilder: (BuildContext context, int i) {
            final PersonDay p = people[i];
            return SpecialBox(
              child: PersonCard(p.fact,
                  day: DateTime(2024, p.month, p.day),
                  note: own[(p.month, p.day)]),
            );
          },
        ),
        if (people.isEmpty)
          SliverToBoxAdapter(
            child: SpecialNote(query.isNotEmpty
                ? 'Nobody found'
                : switch (_shown) {
                    _today => 'Nobody is known for today. Look through the '
                        'months.',
                    _mine => 'Nobody is known for the days of your events.',
                    _ => 'Nobody is known for this month.',
                  }),
          ),
      ],
    );
  }
}

/// One great person, or another fact, on a card of its own.
class PersonCard extends StatelessWidget {
  const PersonCard(this.fact,
      {super.key, this.day, this.note, this.withYear = false, this.onTap});

  final DayFact fact;

  /// Of any year.
  final DateTime? day;
  final String? note;

  /// Whether the year of [day] is shown.
  final bool withYear;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: SpecialCard(
          onTap: onTap,
          child: SpecialRow(
            lead: SpecialTile(fact.picture,
                color: switch (fact.kind) {
                  FactKind.history => const Color(0xFFA92440),
                  FactKind.person => const Color(0xFF8A5A12),
                  _ => const Color(0xFF27306E),
                }),
            title: nameIn(fact),
            text: fact.text,
            note: note,
            end: day == null
                ? null
                : Text(DateFormat(withYear ? 'd MMM y' : 'd MMM').format(day!),
                    style: quietText(context, 14, weight: FontWeight.w600)),
          ),
        ),
      );
}
