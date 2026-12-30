import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/hive_boxes.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import 'money_link.dart';

final Provider<MoneyLink> moneyLinkProvider =
    Provider<MoneyLink>((Ref ref) => const MoneyLink());

/// What Spendlight shares now. Only in memory: it belongs to the other app.
final NotifierProvider<MoneyNotifier, MoneyState> moneyProvider =
    NotifierProvider<MoneyNotifier, MoneyState>(MoneyNotifier.new);

class MoneyNotifier extends Notifier<MoneyState> {
  bool _isGone = false;

  @override
  MoneyState build() {
    _isGone = false;
    ref.onDispose(() => _isGone = true);
    return const MoneyState();
  }

  /// When the app starts or is opened again, as something may have changed in
  /// Spendlight.
  ///
  /// Gives the name of what was planned there for an event since the last time,
  /// to say so. Null also when several are new, such as after sharing was
  /// switched on.
  Future<String?> refresh() async {
    final MoneyState now = await ref.read(moneyLinkProvider).read();
    if (_isGone || (!now.isThere && !state.isThere)) return null;
    final MoneyState before = state;
    state = now;
    if (!before.shares || !_isAsked) return null;
    final List<String?> added = <String?>[
      for (final MoneyGoal goal in now.goals)
        if (before.goalOf(goal.eventId) == null) goal.name,
      for (final MoneyBudget budget in now.budgets)
        if (before.budgetOf(budget.eventId) == null) budget.name,
    ];
    if (added.isEmpty) return null;
    _isAsked = false;
    return added.length == 1 ? added.single : null;
  }

  /// Something was asked of Spendlight, so that something new comes from there.
  bool _isAsked = false;
  void expect() => _isAsked = true;
}

const String _shownKey = 'spendlight_dates';

/// Whether its dates are listed among the events, once Spendlight shares them.
final StateProvider<bool> showsMoneyDatesProvider = StateProvider<bool>(
    (Ref ref) =>
        !Hive.isBoxOpen(HiveBoxes.settings) ||
        Hive.box<dynamic>(HiveBoxes.settings).get(_shownKey) != false);

Future<void> setShowsMoneyDates(WidgetRef ref, bool on) {
  ref.read(showsMoneyDatesProvider.notifier).state = on;
  return Hive.box<dynamic>(HiveBoxes.settings).put(_shownKey, on);
}

/// The dates to list, as events, the soonest first.
final Provider<List<EventModel>> moneyEventsProvider =
    Provider<List<EventModel>>((Ref ref) {
  if (!ref.watch(showsMoneyDatesProvider)) return const <EventModel>[];
  final DateTime today = ref.watch(todayProvider);
  final MoneyState money = ref.watch(moneyProvider);
  // The event it is for is in the lists itself.
  final Set<String> ofEvents = <String>{
    for (final MoneyGoal goal in money.goals) goal.id,
  };
  return <EventModel>[
    for (final MoneyDate date in money.dates)
      if (!date.day.isBefore(today) && !ofEvents.contains(date.id))
        moneyEvent(date),
  ]..sort((EventModel a, EventModel b) => a.date.compareTo(b.date));
});

/// Runs [ask], and says so if Spendlight does not open.
Future<void> askSpendlight(
    BuildContext context, Future<bool> Function(MoneyLink link) ask) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  final MoneyLink link = container.read(moneyLinkProvider);
  container.read(moneyProvider.notifier).expect();
  if (await ask(link)) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
        const SnackBar(content: Text('Spendlight could not be opened.')));
}
