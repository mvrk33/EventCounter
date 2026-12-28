import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../looks/pages/look_parts.dart';

/// Says that items in the cloud were left out because they are not encrypted, and
/// lets the user take them. See [SyncService.unprotectedCount].
class UnprotectedItemsBanner extends ConsumerWidget {
  const UnprotectedItemsBanner(
      {super.key, required this.count, required this.onClose});

  final int count;
  final VoidCallback onClose;

  Future<void> _ask(BuildContext context, SyncService sync) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool? takes = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Items without encryption'),
        content: Text(
          '${DateHelpers.plural(count, 'item')} in your cloud backup '
          '${count == 1 ? 'is' : 'are'} not encrypted with your passphrase, so '
          '${count == 1 ? 'it was' : 'they were'} left out.\n\n'
          'An older version of the app can cause this. If you have other phones, '
          'update the app there and open it first.\n\n'
          'Someone who knows the password of your account could also have put '
          'them there. Items you add can replace those on this phone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Leave out'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Add them'),
          ),
        ],
      ),
    );
    if (takes == null) return;
    if (!takes) return onClose();
    final bool isDone = await sync.takeUnprotectedItems();
    messenger.showSnackBar(SnackBar(
        content: Text(isDone
            ? 'Added and encrypted.'
            : 'Could not add them. They are added with the next sync.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => LookNotice(
        icon: Icons.no_encryption_outlined,
        title: '${DateHelpers.plural(count, 'item')} left out',
        text: 'Not encrypted in your backup. Tap to choose',
        onTap: () => _ask(context, ref.read(syncServiceProvider)),
        onClose: onClose,
      );
}
