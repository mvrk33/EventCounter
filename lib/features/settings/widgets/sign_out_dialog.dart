import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';

/// Asks what happens to the items on this phone, and signs out. Returns false if
/// the user did not want to.
Future<bool> askAndSignOut(
    BuildContext context, AuthService auth, SyncService sync) async {
  // Read up front: signing out closes the screen.
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  bool remove = false;
  if (sync.localItemCount > 0) {
    final bool? choice = await _askWhatToKeep(context, sync);
    if (choice == null || !context.mounted) return false;
    remove = choice;
    if (remove && sync.mayHaveUnsyncedItems) {
      if (!await _confirmLoss(context)) return false;
    }
  }
  // It first waits for a sync that is running, and may ask the cloud.
  messenger.showSnackBar(const SnackBar(content: Text('Signing out…')));
  final bool hasKey;
  try {
    hasKey =
        await sync.signOut(removeLocalItems: remove, signOut: auth.signOut);
  } finally {
    messenger.hideCurrentSnackBar();
  }
  if (hasKey) {
    messenger.showSnackBar(const SnackBar(
      duration: Duration(seconds: 8),
      content: Text('You are signed out. The key of your encrypted backup is '
          'still on this phone, as the app could not make sure that everything '
          'is backed up.'),
    ));
  }
  return true;
}

/// True to remove them, null to stay signed in.
Future<bool?> _askWhatToKeep(BuildContext context, SyncService sync) {
  final String passphrase = switch (sync.encryptionStatus) {
    CloudEncryptionStatus.off => '',
    _ => '\n\nYou need your passphrase to open your backup again.',
  };
  return showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('Sign out?'),
      content: Text(
        'This phone has ${DateHelpers.plural(sync.localItemCount, 'item')}. If '
        'you keep them, anyone who opens the app here can see them. If you '
        'remove them, you get them back from your backup when you sign in '
        'again.$passphrase',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Remove them'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Keep them'),
        ),
      ],
    ),
  );
}

Future<bool> _confirmLoss(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Not everything is backed up'),
        content: const Text(
          'Some of what is on this phone may not be in your backup yet. If you '
          'remove it now, it is lost. To keep it, cancel and sync first.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white),
            child: const Text('Remove anyway'),
          ),
        ],
      ),
    ) ??
    false;
