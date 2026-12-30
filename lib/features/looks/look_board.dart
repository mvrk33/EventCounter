import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import '../../shared/utils/date_helpers.dart';
import '../care/providers/care_provider.dart';
import '../care/care_status.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/providers/insights_provider.dart';
import '../events/services/event_choices.dart';
import '../events/utils/milestones.dart';
import '../folders/models/folder.dart';
import '../folders/providers/folder_offers_provider.dart';
import '../folders/providers/folder_summaries_provider.dart';
import '../folders/providers/folders_provider.dart';
import '../habits/providers/habits_provider.dart';
import '../money/money_provider.dart';
import '../special/day_facts.dart';
import '../special/great_day_events.dart';
import '../special/great_day_words.dart';
import 'look.dart';
import 'look_views.dart';
import 'main_days.dart';

const String _fiveWeeksKey = 'look_habits_five_weeks';

/// Every look has its own, as each has another usual one.
String _layoutKey(AppLook look) => 'look_layout_${look.name}';

dynamic _saved(String key) => Hive.isBoxOpen(HiveBoxes.settings)
    ? Hive.box<dynamic>(HiveBoxes.settings).get(key)
    : null;

final StateProvider<LookLayout> lookLayoutProvider =
    StateProvider<LookLayout>((Ref ref) {
  final AppLook look = ref.watch(lookProvider);
  return LookLayout.values.asNameMap()[_saved(_layoutKey(look))] ??
      look.views.usualLayout;
});

/// The looks of version 1.5.0 that are gone. Whoever had one gets Classic, with
/// the layout they had chosen.
const List<String> _oldLooks = <String>['calendar', 'scenes', 'stickers'];

/// Takes over what older versions have saved, once.
Future<void> keepOldLook(Box<dynamic> settings) async {
  final String key = _layoutKey(AppLook.classic);
  // Until version 1.4.3 Classic had its own settings for this.
  const String modeKey = 'board_view_mode_v1';
  const String cardsKey = 'home_card_view_v1';
  // The grid did not follow the setting for the list.
  final LookLayout? layout = settings.get(modeKey) == 'grid'
      ? LookLayout.cards
      : settings.get(cardsKey) == 'compact'
          ? LookLayout.compact
          : null;
  if (layout != null && !settings.containsKey(key)) {
    await settings.put(key, layout.name);
  }
  await settings.deleteAll(<String>[modeKey, cardsKey]);

  final dynamic look = settings.get(lookSettingKey);
  if (_oldLooks.contains(look)) {
    final dynamic chosen = settings.get('look_layout_$look');
    if (chosen != null) await settings.put(key, chosen);
    // Last, so that a start that is interrupted here does it all again.
    await settings.put(lookSettingKey, AppLook.classic.name);
  }
}

Future<void> setLookLayout(WidgetRef ref, LookLayout layout) {
  ref.read(lookLayoutProvider.notifier).state = layout;
  return Hive.box<dynamic>(HiveBoxes.settings)
      .put(_layoutKey(ref.read(lookProvider)), layout.name);
}

final StateProvider<bool> fiveWeeksProvider =
    StateProvider<bool>((Ref ref) => _saved(_fiveWeeksKey) == true);

Future<void> setFiveWeeks(WidgetRef ref, bool on) {
  ref.read(fiveWeeksProvider.notifier).state = on;
  return Hive.box<dynamic>(HiveBoxes.settings).put(_fiveWeeksKey, on);
}

/// Until version 1.9.0: whether everything is counted in months and years.
const String _inMonthsKey = 'count_in_months';
const String _countInKey = 'count_in';

/// How everything is counted.
final StateProvider<CountIn> countInProvider = StateProvider<CountIn>(
    (Ref ref) => DateHelpers.countIn =
        CountIn.values.asNameMap()[_saved(_countInKey)] ??
            (_saved(_inMonthsKey) == true ? CountIn.years : CountIn.days));

Future<void> setCountIn(WidgetRef ref, CountIn countIn) {
  // At once, before anything is drawn.
  DateHelpers.countIn = countIn;
  ref.read(countInProvider.notifier).state = countIn;
  return Hive.box<dynamic>(HiveBoxes.settings).put(_countInKey, countIn.name);
}

/// The events that are counted in another way than the others, by their id. Only
/// on this phone.
final StateProvider<Map<String, CountIn>> countInOfProvider =
    StateProvider<Map<String, CountIn>>(
        (Ref ref) => DateHelpers.countInOf = _savedCountInOf());

Map<String, CountIn> _savedCountInOf() {
  final dynamic saved = _saved(EventChoices.countInKey);
  return <String, CountIn>{
    if (saved is Map)
      for (final MapEntry<dynamic, dynamic> e in saved.entries)
        if (CountIn.values.asNameMap()[e.value] case final CountIn countIn)
          '${e.key}': countIn,
  };
}

/// Null for the one of all events, or for a milestone the one of its event.
Future<void> setCountInOf(WidgetRef ref, String eventId, CountIn? countIn) {
  // As it is saved: those of deleted events are gone there.
  final Map<String, CountIn> all = _savedCountInOf()..remove(eventId);
  final CountIn usual =
      all[savedEventId(eventId)] ?? ref.read(countInProvider);
  if (countIn != null && countIn != usual) all[eventId] = countIn;
  DateHelpers.countInOf = all;
  ref.read(countInOfProvider.notifier).state = all;
  return Hive.box<dynamic>(HiveBoxes.settings).put(EventChoices.countInKey,
      <String, String>{for (final e in all.entries) e.key: e.value.name});
}

/// Whether everything is counted in something else than days.
final Provider<bool> countsInMonthsProvider = Provider<bool>(
    (Ref ref) => ref.watch(countInProvider) != CountIn.days);

Future<void> setCountsInMonths(WidgetRef ref, bool on) =>
    setCountIn(ref, on ? CountIn.years : CountIn.days);

const String _birthdaysKey = 'birthdays_once_refused';

/// Whether the user may still be asked about [birthdaysOverProvider].
final StateProvider<bool> asksForBirthdaysProvider =
    StateProvider<bool>((Ref ref) => _saved(_birthdaysKey) != true);

Future<void> stopAskingForBirthdays(WidgetRef ref) {
  ref.read(asksForBirthdaysProvider.notifier).state = false;
  return Hive.box<dynamic>(HiveBoxes.settings).put(_birthdaysKey, true);
}

/// The birthdays that do not repeat and are over, most likely because they were
/// made with the day of birth. They are only listed among the days since.
final Provider<List<EventModel>> birthdaysOverProvider =
    Provider<List<EventModel>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  final Map<String, Folder> folders = ref.watch(eventFoldersProvider);
  return <EventModel>[
    for (final (:EventModel event, :DateTime next)
        in ref.watch(datedEventsProvider))
      if (event.recurrence == EventRecurrence.once &&
          next.isBefore(today) &&
          (event.category == 'Birthday' ||
              folders[event.id]?.kind == FolderKind.birthdays))
        event,
  ];
});

/// The categories of all events, in the order of the form, with unknown ones
/// from a backup at the end.
final Provider<List<String>> usedCategoriesProvider =
    Provider<List<String>>((Ref ref) => usedCategories(<String>[
          for (final DatedEvent e in ref.watch(datedEventsProvider))
            e.event.category,
        ]));

/// The chosen category, or null for all. The last event of the chosen one may
/// be gone by now.
final Provider<String?> lookCategoryProvider = Provider<String?>((Ref ref) {
  final String category = ref.watch(
      eventFiltersProvider.select((EventFilters filters) => filters.category));
  final List<String> used = ref.watch(usedCategoriesProvider);
  return used.length > 1 && used.contains(category) ? category : null;
});

const String _careMark = '#care:';

/// The ID of the reminder if [eventId] is one of [othersAheadProvider].
String? careIdIn(String eventId) => eventId.startsWith(_careMark)
    ? eventId.substring(_careMark.length)
    : null;

/// What else comes up, as events that are never saved: the next time of
/// reminders, and dates from Spendlight. By date.
final Provider<List<EventModel>> othersAheadProvider =
    Provider<List<EventModel>>((Ref ref) => <EventModel>[
          ...ref.watch(moneyEventsProvider),
          ...ref.watch(remindersAheadProvider),
        ]..sort((EventModel a, EventModel b) => a.date.compareTo(b.date)));

/// Only the reminders of [othersAheadProvider].
final Provider<List<EventModel>> remindersAheadProvider =
    Provider<List<EventModel>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  return <EventModel>[
    for (final DatedCare item in ref.watch(datedCareProvider))
      // What is due stands above the events already, and what comes every day
      // would only fill the list.
      if (item.status.state == CareState.upcoming && item.task.isSeldom)
        if (item.status.slot case final CareSlot slot
            when !DateHelpers.normalizeDay(slot.at).isBefore(today))
          EventModel(
            id: '$_careMark${item.task.id}',
            title: item.task.title,
            date: DateHelpers.normalizeDay(slot.at),
            category: 'Other',
            color: item.task.color,
            emoji: item.task.emoji,
            notes: '',
            mode: EventMode.countdown,
            reminderDays: const <int>[],
            countUnit: EventCountUnit.days,
            createdAt: item.task.createdAt,
            updatedAt: item.task.createdAt,
          ),
  ]..sort((EventModel a, EventModel b) => a.date.compareTo(b.date));
});

/// The great festivals and sights of the next seven days, without those that are
/// events of the user already.
final Provider<List<GreatDay>> weekGreatDaysProvider =
    Provider<List<GreatDay>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  final DayFacts facts = ref.watch(dayFactsProvider);
  final FactChoice choice = ref.watch(factChoiceProvider);
  final AddedDays added = ref.watch(addedDaysProvider);
  final List<GreatDay> found = <GreatDay>[];
  for (int i = 0; i < weekLength; i++) {
    final DateTime day = DateTime(today.year, today.month, today.day + i);
    for (final DayFact fact in facts.on(day, choice: choice)) {
      if (fact.weight < 3 ||
          // Not people and history. New Year is a day of the world.
          fact.kind != FactKind.festival &&
              fact.kind != FactKind.sky &&
              fact.kind != FactKind.worldDay) {
        continue;
      }
      final GreatDay great = greatDayOf(facts, fact, day);
      if (added.of(great) == null) found.add(great);
    }
  }
  return found;
});

/// What the main screen shows: the events and habits as the user wants them.
final Provider<LookData> boardDataProvider =
    Provider<LookData>((Ref ref) => lookDataOf(
          ref.watch(datedEventsProvider),
          ref.watch(todayProvider),
          milestones: ref.watch(milestonesAheadProvider),
          habits: ref.watch(habitsProvider),
          insights: ref.watch(insightsProvider),
          category: ref.watch(lookCategoryProvider),
          categories: ref.watch(usedCategoriesProvider),
          sort: ref.watch(eventFiltersProvider
              .select((EventFilters filters) => filters.sort)),
          layout: ref.watch(lookLayoutProvider),
          fiveWeeks: ref.watch(fiveWeeksProvider),
          countsInMonths: ref.watch(countsInMonthsProvider),
          countIn: ref.watch(countInProvider),
          countInOf: ref.watch(countInOfProvider),
          others: ref.watch(othersAheadProvider),
          great: ref.watch(weekGreatDaysProvider),
          folders: ref.watch(folderSummariesProvider),
          care: ref.watch(datedCareProvider),
          // One question at a time.
          offer: ref.watch(folderOffersProvider).firstOrNull,
          birthdaysOver: ref.watch(asksForBirthdaysProvider)
              ? ref.watch(birthdaysOverProvider).length
              : 0,
        ));

/// The events in the folder with this id, as its page shows them.
final AutoDisposeProviderFamily<List<EventGroup>, String> folderGroupsProvider =
    Provider.autoDispose.family<List<EventGroup>, String>(
        (Ref ref, String folderId) => folderGroups(
            ref.watch(folderContentsProvider(folderId)),
            ref.watch(todayProvider)));
