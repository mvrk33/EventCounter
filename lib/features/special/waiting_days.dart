import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/hive_boxes.dart';
import '../events/providers/filtered_events_provider.dart';
import '../looks/pages/look_parts.dart';
import 'day_facts.dart';
import 'great_day_events.dart';
import 'great_day_words.dart';

const String _key = 'great_days_waited_for';

/// The [GreatDay.id] of those whose day is not known yet, and of which the user
/// wants to hear once it is. They are no events, as an event needs a day. Only
/// on this phone.
final StateProvider<Set<String>> waitedForProvider =
    StateProvider<Set<String>>((Ref ref) {
  final dynamic saved = Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings).get(_key)
      : null;
  return <String>{
    if (saved is List)
      for (final dynamic id in saved) '$id',
  };
});

Future<void> setWaitedFor(ProviderContainer app, String id, bool on) async {
  final Set<String> all = app.read(waitedForProvider);
  if (all.contains(id) == on) return;
  final Set<String> ids = <String>{
    for (final String one in all)
      if (one != id) one,
    if (on) id,
  };
  app.read(waitedForProvider.notifier).state = ids;
  await Hive.box<dynamic>(HiveBoxes.settings).put(_key, ids.toList());
}

/// [id] is what the user has chosen, and [day] what is known of it now.
typedef WaitedDay = ({String id, GreatDay day});

/// Those that are not over, by date.
final Provider<List<WaitedDay>> waitedDaysProvider =
    Provider<List<WaitedDay>>((Ref ref) {
  final Set<String> ids = ref.watch(waitedForProvider);
  if (ids.isEmpty) return const <WaitedDay>[];
  final DayFacts facts = ref.watch(dayFactsProvider);
  final DateTime today = ref.watch(todayProvider);
  return <WaitedDay>[
    for (final String id in ids)
      if (facts.greatDay(id) ?? _next(facts, id, today)
          case final GreatDay day when !lastDayOf(day).isBefore(today))
        (id: id, day: day),
  ]..sort((WaitedDay a, WaitedDay b) => a.day.start.compareTo(b.day.start));
});

/// The year is a part of the id, and can turn out to be another one. Not much
/// later or earlier: that is another one of the series, such as the half Kumbh
/// between two full ones.
GreatDay? _next(DayFacts facts, String id, DateTime today) {
  final RegExpMatch? parts = RegExp(r'^(.+)-(\d{4})$').firstMatch(id);
  if (parts == null) return null;
  final int year = int.parse(parts[2]!);
  int away(GreatDay day) => (day.start.year - year).abs();
  GreatDay? nearest;
  for (final GreatDay day in facts.series(parts[1]!)) {
    if (away(day) <= 2 &&
        !lastDayOf(day).isBefore(today) &&
        (nearest == null || away(day) < away(nearest))) {
      nearest = day;
    }
  }
  return nearest;
}

/// Those whose day is known by now, and that are no event yet.
final Provider<List<WaitedDay>> foundDaysProvider =
    Provider<List<WaitedDay>>((Ref ref) {
  final AddedDays added = ref.watch(addedDaysProvider);
  return <WaitedDay>[
    for (final WaitedDay one in ref.watch(waitedDaysProvider))
      if (one.day.isExact && added.of(one.day) == null) one,
  ];
});

/// Offers to make an event, now that the day is known.
class FoundDayNotice extends StatelessWidget {
  const FoundDayNotice(this.found, {super.key});

  final WaitedDay found;

  @override
  Widget build(BuildContext context) {
    final (:String id, :GreatDay day) = found;
    ProviderContainer app() =>
        ProviderScope.containerOf(context, listen: false);
    return LookNotice(
      icon: Icons.event_available_rounded,
      title: 'The day of ${day.name} is known now.',
      text: '${whenOf(day)}. Make it an event?',
      closeLabel: 'No event',
      onTap: () => addGreatDay(context, day, waitedFor: id),
      onClose: () => setWaitedFor(app(), id, false),
    );
  }
}

/// The first thing to say about the great days of the user: one that has moved,
/// or one whose day is known now. Null if there is nothing.
Widget? greatDayNotice(WidgetRef ref) {
  if (ref.watch(movedDaysProvider).firstOrNull case final MovedDay moved) {
    return MovedDayNotice(moved);
  }
  return switch (ref.watch(foundDaysProvider).firstOrNull) {
    final WaitedDay found => FoundDayNotice(found),
    null => null,
  };
}

/// Turns waiting for [day] on or off, with a word about it.
Future<void> toggleWaiting(BuildContext context, GreatDay day) async {
  final ProviderContainer app =
      ProviderScope.containerOf(context, listen: false);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool on = !app.read(waitedForProvider).contains(day.id);
  await setWaitedFor(app, day.id, on);
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(on
          ? 'Once the day of ${day.name} is known, the app offers to make it '
              'an event.'
          : '${day.name} is no longer waited for.'),
      persist: false,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => setWaitedFor(app, day.id, !on),
      ),
    ));
}

/// For a great day whose day is not known, in place of what needs one.
class WaitButton extends ConsumerWidget {
  const WaitButton(this.day, {super.key});

  final GreatDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isOn = ref.watch(waitedForProvider).contains(day.id);
    return isOn
        ? OutlinedButton(
            onPressed: () => toggleWaiting(context, day),
            child: const Text('Stop waiting for the day',
                textAlign: TextAlign.center),
          )
        : FilledButton(
            onPressed: () => toggleWaiting(context, day),
            child: const Text('Tell me when the day is known',
                textAlign: TextAlign.center),
          );
  }
}
