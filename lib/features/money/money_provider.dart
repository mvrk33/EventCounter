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
  Future<void> refresh() async {
    final MoneyState now = await ref.read(moneyLinkProvider).read();
    if (_isGone || (!now.isThere && !state.isThere)) return;
    state = now;
  }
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
  return <EventModel>[
    for (final MoneyDate date in ref.watch(moneyProvider).dates)
      if (!date.day.isBefore(today)) moneyEvent(date),
  ]..sort((EventModel a, EventModel b) => a.date.compareTo(b.date));
});

/// Runs [ask], and says so if Spendlight does not open.
Future<void> askSpendlight(
    BuildContext context, Future<bool> Function(MoneyLink link) ask) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final MoneyLink link =
      ProviderScope.containerOf(context, listen: false).read(moneyLinkProvider);
  if (await ask(link)) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
        const SnackBar(content: Text('Spendlight could not be opened.')));
}
