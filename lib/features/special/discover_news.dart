import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import '../../shared/utils/date_helpers.dart';
import '../events/providers/filtered_events_provider.dart';
import 'day_facts.dart';
import 'great_day_events.dart';
import 'great_day_words.dart';
import 'my_days.dart';
import 'waiting_days.dart';

const String _openedKey = 'discover_opened_on';
const String _foundKey = 'discover_found_seen';

dynamic _saved(String key) => Hive.isBoxOpen(HiveBoxes.settings)
    ? Hive.box<dynamic>(HiveBoxes.settings).get(key)
    : null;

/// The day on which the page to discover was opened last.
final StateProvider<DateTime?> discoverOpenedProvider =
    StateProvider<DateTime?>((Ref ref) {
  // As 2027-1-5.
  final List<int?> parts = <int?>[
    for (final String part in '${_saved(_openedKey)}'.split('-'))
      int.tryParse(part),
  ];
  return parts.length == 3 && !parts.contains(null)
      ? DateTime(parts[0]!, parts[1]!, parts[2]!)
      : null;
});

/// The found days, see [foundDaysProvider], that were there when it was opened.
final StateProvider<Set<String>> _seenFoundProvider =
    StateProvider<Set<String>>((Ref ref) => switch (_saved(_foundKey)) {
          final List<dynamic> ids => <String>{for (final dynamic id in ids) '$id'},
          _ => const <String>{},
        });

Future<void> markDiscoverOpened(WidgetRef ref) async {
  final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
  final DateTime today = ref.read(todayProvider);
  final Set<String> found = <String>{
    for (final WaitedDay one in ref.read(foundDaysProvider)) one.id,
  };
  final Set<String> seen = ref.read(_seenFoundProvider);
  if (found.length != seen.length || !seen.containsAll(found)) {
    ref.read(_seenFoundProvider.notifier).state = found;
    await settings.put(_foundKey, found.toList());
  }
  if (ref.read(discoverOpenedProvider) == today) return;
  ref.read(discoverOpenedProvider.notifier).state = today;
  await settings.put(_openedKey, '${today.year}-${today.month}-${today.day}');
}

/// So many days before it something is news.
const int _ahead = 3;

/// Whether there is something new to discover that matters to this user: what
/// falls on one of their own days, a day they wait for that is known now, or a
/// day that is rare or a great festival. Each only until the page was opened.
final Provider<bool> hasDiscoverNewsProvider = Provider<bool>((Ref ref) {
  final Set<String> seen = ref.watch(_seenFoundProvider);
  if (ref
      .watch(foundDaysProvider)
      .any((WaitedDay one) => !seen.contains(one.id))) {
    return true;
  }
  final DateTime today = ref.watch(todayProvider);
  final DateTime? opened = ref.watch(discoverOpenedProvider);
  DateTime dayIn(int days) =>
      DateTime(today.year, today.month, today.day + days);
  // What comes in so many days was news already when the page was opened.
  bool isNew(int days) =>
      opened == null || opened.isBefore(dayIn(days - _ahead));
  if (!isNew(_ahead)) return false;

  final DayFacts facts = ref.watch(dayFactsProvider);
  final FactChoice choice = ref.watch(factChoiceProvider);
  final AddedDays added = ref.watch(addedDaysProvider);
  final List<MyDay> mine =
      ref.watch(myDaysProvider((today, dayIn(_ahead))));
  final List<GreatDay> great =
      facts.greatDays(today, dayIn(_ahead), choice: choice);
  // Of everybody's festivals there are too many to tell of each in advance.
  final bool hasChosen = choice.groups.length < FestivalGroup.values.length;
  for (int days = 0; days <= _ahead; days++) {
    if (!isNew(days)) continue;
    final DateTime day = dayIn(days);
    final List<DayFact> on = <DayFact>[
      for (final DayFact fact in facts.on(day, choice: choice))
        if (fact.weight >= 3) fact,
    ];
    final List<MyDay> own = <MyDay>[
      for (final MyDay one in mine)
        if (DateHelpers.sameDay(one.day, day)) one,
    ];
    if (own.any((MyDay one) =>
        on.any((DayFact fact) => !isAbout(fact, one.event.title)))) {
      return true;
    }
    final List<GreatDay> begins = <GreatDay>[
      for (final GreatDay one in great)
        if (one.isExact && DateHelpers.sameDay(one.start, day)) one,
    ];
    if (meetingsOf(begins, own).isNotEmpty ||
        begins.any(
            (GreatDay one) => isRareInIndia(one) && added.of(one) == null)) {
      return true;
    }
    if ((days == 0 || hasChosen) &&
        on.any((DayFact fact) =>
            fact.kind == FactKind.festival &&
            added.of(greatDayOf(facts, fact, day)) == null)) {
      return true;
    }
  }
  return false;
});
