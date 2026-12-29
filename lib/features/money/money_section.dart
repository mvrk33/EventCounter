import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../events/models/event_model.dart';
import '../looks/look_views.dart';
import '../looks/pages/event_page.dart' show LookSection;
import 'money_link.dart';
import 'money_provider.dart';

/// The money for an event, which Spendlight plans. Nothing without it.
class MoneySection extends ConsumerWidget {
  const MoneySection({super.key, required this.event, this.isOver = false});

  final EventModel event;

  /// Then only a budget there already is shown: a trip goes on after its first
  /// day, and so does the spending.
  final bool isOver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoneyState money = ref.watch(moneyProvider);
    if (!money.isThere) return const SizedBox.shrink();
    final LookStyle style = LookStyle.of(context);
    final MoneyBudget? budget = money.budgetOf(moneyIdOf(event));
    if (isOver && budget == null) return const SizedBox.shrink();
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
    return LookSection(
      title: 'Money',
      child: Column(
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
                (MoneyLink link) => link.plan(event)),
            if (event.category == 'Birthday' || event.category == 'Anniversary')
              button(Icons.card_giftcard_rounded, 'Save for a gift',
                  (MoneyLink link) => link.saveForGift(event)),
            Text('Opens Spendlight with the name and the date.',
                style: TextStyle(fontSize: 14, color: style.dim)),
          ],
        ],
      ),
    );
  }
}
