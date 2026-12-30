import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import '../notifications/notification_service.dart';
import '../notifications/notifications_allowed.dart';
import 'day_facts.dart';
import 'great_day_words.dart';
import 'my_days.dart';

const String _key = 'special_mornings_on';

final StateProvider<bool> specialMorningsOnProvider = StateProvider<bool>(
    (Ref ref) =>
        Hive.isBoxOpen(HiveBoxes.settings) &&
        Hive.box<dynamic>(HiveBoxes.settings).get(_key) == true);

Future<void> setSpecialMornings(WidgetRef ref, bool on) async {
  ref.read(specialMorningsOnProvider.notifier).state = on;
  await Hive.box<dynamic>(HiveBoxes.settings).put(_key, on);
  // Those that were scheduled go at once.
  if (!on) {
    await ref
        .read(notificationServiceProvider)
        .syncSpecialMornings(const <SpecialMorning>[]);
  }
}

/// The next own days that have something special, with what to say about it. All
/// of it is known long before, so they come without the app being opened.
List<SpecialMorning> specialMornings(DayFacts facts, FactChoice choice,
    Iterable<EventModel> events, DateTime today) {
  final Map<DateTime, SpecialMorning> found = <DateTime, SpecialMorning>{};
  for (final MyDay mine in myDays(
      events, today, DateTime(today.year + 1, today.month, today.day))) {
    if (found.length == NotificationService.maxSpecialMornings) break;
    if (found.containsKey(mine.day)) continue;
    final DayFact? fact = facts
        .on(mine.day, choice: choice)
        .where((DayFact fact) =>
            fact.weight >= 3 && !isAbout(fact, mine.event.title))
        .firstOrNull;
    if (fact == null) continue;
    found[mine.day] = (
      day: mine.day,
      eventId: mine.event.id,
      title: whoseDay(mine.event, mine.day, label: mine.label),
      body: fact.kind == FactKind.person
          ? 'You share this day with ${nameIn(fact)}.'
          : '${fact.title}${fact.title.endsWith('!') ? '' : '.'} '
              '${fact.text}',
    );
  }
  return found.values.toList();
}

/// Keeps the notifications for special mornings up to date while it is listened
/// to. Does nothing until the user turns them on.
final Provider<void> specialMorningSyncProvider = Provider<void>((Ref ref) {
  if (!ref.watch(notificationsOnProvider) ||
      !ref.watch(specialMorningsOnProvider)) {
    return;
  }
  final DayFacts facts = ref.watch(dayFactsProvider);
  // Not read yet: what is scheduled stays.
  if (facts is NoFacts) return;
  ref
      .read(notificationServiceProvider)
      .syncSpecialMornings(specialMornings(facts, ref.watch(factChoiceProvider),
          ref.watch(ownEventsProvider), ref.watch(todayProvider)))
      .ignore();
});
