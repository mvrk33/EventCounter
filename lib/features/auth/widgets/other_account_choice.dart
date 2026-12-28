import 'package:material_ui/material_ui.dart';

import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';

/// Shown after signing in while this device holds items of another account.
class OtherAccountChoice extends StatefulWidget {
  const OtherAccountChoice({
    super.key,
    required this.sync,
    required this.onDecided,
    required this.onLater,
  });

  final SyncService sync;
  final VoidCallback onDecided;
  final VoidCallback onLater;

  @override
  State<OtherAccountChoice> createState() => _OtherAccountChoiceState();
}

class _OtherAccountChoiceState extends State<OtherAccountChoice> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    await action();
    if (mounted) widget.onDecided();
  }

  Future<void> _remove() async {
    final SyncService sync = widget.sync;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Remove from this phone?'),
        content: Text(
          'This removes ${DateHelpers.plural(sync.otherAccountItemCount, 'item')} '
          'from this phone. '
          '${sync.otherAccountMayHaveUnsyncedChanges ? 'Some of them may not be in the other account\'s cloud backup and would then be lost.' : 'You can only get them back by signing in to the other account.'}',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _run(sync.removeOtherAccountData);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final SyncService sync = widget.sync;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(Icons.people_outline_rounded,
                size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 20),
            Text('Items from another account',
                style: text.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(
              'This phone still has ${DateHelpers.plural(sync.otherAccountItemCount, 'item')} '
              'from an account you used before. Nothing is synced until you '
              'choose what happens to them.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _busy ? null : _remove,
              child: const Text('Remove from this phone'),
            ),
            const SizedBox(height: 6),
            Text(
              sync.otherAccountMayHaveUnsyncedChanges
                  ? 'Some of them may not be in the other account\'s cloud backup.'
                  : 'They were backed up to the other account.',
              style: text.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: _busy ? null : () => _run(sync.adoptOtherAccountData),
              child: const Text('Add to this account'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _busy ? null : widget.onLater,
              child: const Text('Not now'),
            ),
            Text(
              'Items you add until then also go to the other account if you '
              'sign in there again.',
              style: text.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
