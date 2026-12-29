import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../care/care_status.dart';
import '../../care/care_words.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_provider.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';

/// Times of day as the phone shows them.
CareClock careClock(BuildContext context) {
  if (MediaQuery.alwaysUse24HourFormatOf(context)) return clock24;
  final MaterialLocalizations words = MaterialLocalizations.of(context);
  return (int minutes) => words.formatTimeOfDay(
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
}

/// The reminders that were ticked a moment ago, by their id. Another tap would
/// tick the time after that one, which nobody means so soon.
final Provider<Map<String, Timer>> _justTickedProvider =
    Provider<Map<String, Timer>>((Ref ref) {
  final Map<String, Timer> ticked = <String, Timer>{};
  ref.onDispose(() {
    for (final Timer timer in ticked.values) {
      timer.cancel();
    }
  });
  return ticked;
});

/// [text], and a button to note in Spendlight what [task] has cost.
Widget _withExpense(CareTask? task, String text) => task == null
    ? Text(text)
    : Builder(
        builder: (BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(text),
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor:
                    Theme.of(context).snackBarTheme.actionTextColor ??
                        Theme.of(context).colorScheme.inversePrimary,
              ),
              onPressed: () => askSpendlight(
                  context, (MoneyLink link) => link.addExpense(task.title)),
              child: const Text('Add the expense'),
            ),
          ],
        ),
      );

/// Ticks [slot] of [task] as done, or as skipped, and offers to undo that.
Future<void> tickCare(BuildContext context, CareTask task, CareSlot slot,
    {bool isSkipped = false}) async {
  // Outlives the page, which may be closed before the message is.
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  final Map<String, Timer> justTicked = container.read(_justTickedProvider);
  if (justTicked.containsKey(task.id)) return;
  justTicked[task.id] =
      Timer(const Duration(seconds: 1), () => justTicked.remove(task.id));
  unawaited(HapticFeedback.lightImpact());
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final CareClock clock = careClock(context);
  final CareNotifier care = container.read(careProvider.notifier);

  final String? ticked = isSkipped
      ? await care.skip(task.id, slot: slot.name)
      : await care.done(task.id, slot: slot.name);
  // It is gone meanwhile.
  if (ticked == null) return;
  final DateTime now = DateTime.now();
  final CareStatus next = careStatus(
      task.withEntry(isSkipped ? CareAction.skipped : CareAction.done, ticked,
          now: now),
      now);
  // Nobody notes a cost for a pill.
  final bool mayCost = !isSkipped &&
      container.read(moneyProvider).isThere &&
      task.isSeldom;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      duration: Duration(seconds: mayCost ? 8 : 4),
      content: _withExpense(mayCost ? task : null, <String>[
        '${isSkipped ? 'Skipped' : 'Done'}: ${task.title}.',
        next.slot == null
            ? 'That was the last time.'
            : 'Next: ${asPart(careDue(next, now, clock))}.',
      ].join(' ')),
      persist: false,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => care.undo(task.id, slot: ticked),
      ),
    ));
}

/// Takes back what was done about [slot], and offers to keep it after all.
Future<void> untickCare(BuildContext context, CareTask task, String slot) async {
  final CareNotifier care = ProviderScope.containerOf(context, listen: false)
      .read(careProvider.notifier);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final CareEntry? entry = task.handled[slot];
  final List<DateTime> ticks = task.ticksOf(slot);
  if (entry == null || await care.undo(task.id, slot: slot) == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(
          'Taken back: ${task.title}, ${ticks.isEmpty ? 'skipped' : 'done'}.'),
      persist: false,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          if (ticks.isEmpty) {
            await care.skip(task.id, slot: slot, at: entry.doneAt);
          }
          for (final DateTime at in ticks) {
            await care.done(task.id, slot: slot, at: at);
          }
        },
      ),
    ));
}
