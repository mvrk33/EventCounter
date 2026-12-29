import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/utils/milestones.dart';
import '../looks/look_views.dart';
import '../looks/pages/event_page.dart' show LookSection;
import 'money_link.dart';
import 'money_provider.dart';

/// How long before its day a milestone can be planned from the page of its event,
/// also if something else of it was tapped.
const int _milestoneDays = 30;

/// The money for an event, which Spendlight plans. Nothing without it.
class MoneySection extends ConsumerWidget {
  const MoneySection(
      {super.key, required this.event, this.isOver = false, this.openedAs});

  final EventModel event;

  /// Then only a budget there already is shown: a trip goes on after its first
  /// day, and so does the spending.
  final bool isOver;

  /// The ID of the [milestoneEvent] that was tapped, if it was one.
  final String? openedAs;

  /// What money can be planned for, the one that was tapped or comes first at the
  /// top: the 1000 days of a wedding are another day than its anniversary.
  List<EventModel> _occasions(MoneyState money, DateTime today) {
    final EventModel? milestone =
        nextMilestones(<EventModel>[event], today).firstOrNull;
    final bool hasMilestone = milestone != null &&
        (milestone.id == openedAs ||
            DateHelpers.daysBetween(today, milestone.date) <= _milestoneDays ||
            money.budgetOf(moneyIdOf(milestone)) != null);
    final bool hasOwn = !isOver || money.budgetOf(moneyIdOf(event)) != null;
    final bool isMilestoneFirst = milestone?.id == openedAs ||
        isOver ||
        (openedAs == null &&
            milestone != null &&
            milestone.date.isBefore(moneyDayOf(event)));
    return <EventModel>[
      if (hasMilestone && isMilestoneFirst) milestone,
      if (hasOwn) event,
      if (hasMilestone && !isMilestoneFirst) milestone,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoneyState money = ref.watch(moneyProvider);
    if (!money.isThere) return const SizedBox.shrink();
    final List<EventModel> occasions =
        _occasions(money, DateHelpers.normalizeDay(DateTime.now()));
    if (occasions.isEmpty) return const SizedBox.shrink();
    final LookStyle style = LookStyle.of(context);
    return LookSection(
      title: 'Money',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final (int i, EventModel occasion) in occasions.indexed)
            ...<Widget>[
              if (i > 0) const SizedBox(height: 12),
              // For which day, where it is not that of the page.
              if (occasions.length > 1 || isMilestone(occasion))
                Text(
                  <String>[
                    if (isMilestone(occasion)) occasion.title.split(':').first,
                    longDate(moneyDayOf(occasion)),
                  ].join(', '),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              _Occasion(
                  occasion: occasion,
                  budget: money.budgetOf(moneyIdOf(occasion))),
            ],
          if (occasions.any((EventModel e) =>
              money.budgetOf(moneyIdOf(e)) == null))
            Text('Opens Spendlight with the name and the date.',
                style: TextStyle(fontSize: 14, color: style.dim)),
        ],
      ),
    );
  }
}

/// One day, with its budget or the ways to plan it.
class _Occasion extends StatelessWidget {
  const _Occasion({required this.occasion, required this.budget});

  final EventModel occasion;
  final MoneyBudget? budget;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final MoneyBudget? budget = this.budget;
    final String? text = budget?.text;
    Widget button(IconData icon, String label,
            Future<bool> Function(MoneyLink link) ask) =>
        TextButton.icon(
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 8)),
          onPressed: () => askSpendlight(context, ask),
          icon: Icon(icon),
          label: Text(label),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (text != null) Text(text),
        if (budget?.part case final double part) ...<Widget>[
          const SizedBox(height: 8),
          // The text above says the same.
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: part.clamp(0, 1).toDouble(),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              color: style.accent,
              backgroundColor: style.ink.withValues(alpha: 0.1),
            ),
          ),
        ],
        if (budget != null)
          button(Icons.open_in_new_rounded, 'Open the budget',
              (MoneyLink link) => link.open(budget.id))
        else ...<Widget>[
          button(Icons.account_balance_wallet_outlined, 'Plan the money',
              (MoneyLink link) => link.plan(occasion)),
          if (occasion.category == 'Birthday' ||
              occasion.category == 'Anniversary')
            button(Icons.card_giftcard_rounded, 'Save for a gift',
                (MoneyLink link) => link.saveForGift(occasion)),
        ],
      ],
    );
  }
}
