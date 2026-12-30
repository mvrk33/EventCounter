import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../looks/pages/event_page.dart';
import '../../money/money_provider.dart';
import '../../money/money_sheet.dart';
import '../day_facts.dart';
import '../great_day_events.dart';

/// Makes an event of [day], or opens the one there is, and plans the money for
/// it in Spendlight if that is on this phone.
class GreatDayActions extends ConsumerWidget {
  const GreatDayActions(this.day, {super.key, this.onDo});

  /// Its day is known.
  final GreatDay day;

  /// Closes what the buttons are on, and does it on the page below.
  final void Function(ValueChanged<BuildContext> what)? onDo;

  Future<void> _plan(BuildContext context, EventModel? event) async {
    final EventModel planned = event ?? await saveGreatDay(context, day);
    if (context.mounted) await showMoneySheet(context, planned);
  }

  void _open(BuildContext context, EventModel event) =>
      Navigator.of(context).push<void>(MaterialPageRoute<void>(
          settings: RouteSettings(name: EventPage.routeOf(event.id)),
          builder: (_) => EventPage(id: event.id)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EventModel? event = ref.watch(addedDaysProvider).of(day);
    final bool hasMoney = ref.watch(moneyProvider).isThere;
    void act(ValueChanged<BuildContext> what) =>
        onDo == null ? what(context) : onDo!(what);
    return OverflowBar(
      spacing: 10,
      overflowSpacing: 8,
      alignment: MainAxisAlignment.center,
      overflowAlignment: OverflowBarAlignment.center,
      children: <Widget>[
        FilledButton(
          onPressed: () => act((BuildContext page) =>
              event == null ? addGreatDay(page, day) : _open(page, event)),
          child: Text(event == null ? 'Add to my events' : 'Open my event'),
        ),
        if (hasMoney)
          OutlinedButton(
            onPressed: () => act((BuildContext page) => _plan(page, event)),
            child: const Text('Plan money'),
          ),
      ],
    );
  }
}
