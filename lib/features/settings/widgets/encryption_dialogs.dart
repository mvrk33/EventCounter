import 'package:material_ui/material_ui.dart';

import '../../../core/sync_service.dart';
import '../../auth/confirm_screen_lock.dart';

const int _minPassphraseLength = 12;

/// Opens the dialog that fits the current encryption state.
Future<void> showEncryptionDialog(
    BuildContext context, SyncService sync) async {
  switch (sync.encryptionStatus) {
    case CloudEncryptionStatus.off:
      await _showSetPassphraseDialog(context, sync, isChange: false);
      break;
    case CloudEncryptionStatus.on:
      await _showManageDialog(context, sync);
      break;
    case CloudEncryptionStatus.locked:
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      if (await showUnlockDialog(context, sync)) {
        await syncAgain(messenger, sync);
      }
      break;
    case CloudEncryptionStatus.missing:
      await _showMissingDialog(context, sync);
      break;
  }
}

/// Asks for what is needed to sync again while encryption pauses it. Returns
/// whether that is possible now.
Future<bool> resolveEncryptionPause(
    BuildContext context, SyncService sync) async {
  if (sync.encryptionStatus == CloudEncryptionStatus.missing) {
    await _showMissingDialog(context, sync);
    return !sync.encryptionStatus.pausesSync;
  }
  return showUnlockDialog(context, sync);
}

/// Syncs after a pause, and says if that did not work.
Future<void> syncAgain(
    ScaffoldMessengerState messenger, SyncService sync) async {
  // Another pause is shown where this one was.
  if (await sync.synchronize() || sync.encryptionStatus.pausesSync) return;
  messenger.showSnackBar(SnackBar(
      content: Text(
          syncFailure(sync) ?? 'Could not sync. Check your connection.')));
}

/// Why the last sync failed, if it was not for want of a connection.
String? syncFailure(SyncService sync) => switch (sync.tooLargeTitle) {
      null => null,
      final String title =>
        '"$title" is too long to be backed up. Everything else is synced.',
    };

/// Never goes on by itself: whoever removed the key from the cloud could
/// otherwise have the backup uploaded in a readable form.
Future<void> _showMissingDialog(BuildContext context, SyncService sync) async {
  final bool wereMoved = sync.itemsWereMoved;
  final bool canTurnOn = wereMoved || sync.canPutKeyBack;
  final String? choice = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(wereMoved
          ? 'Encrypt these items here too?'
          : canTurnOn
              ? 'Your backup is no longer encrypted'
              : 'The key of your backup is gone'),
      content: SingleChildScrollView(
        child: Text(
          wereMoved
              ? 'The items on this phone were end-to-end encrypted in the account '
                  'you used before. This account is not encrypted. Nothing is '
                  'uploaded until you decide.'
              : canTurnOn
                  ? 'The encryption key is gone from your account. This happens '
                      'if you turned encryption off or erased the backup on '
                      'another device. Nothing is uploaded until you decide.\n\n'
                      'If that was not you, turn encryption on again and change '
                      'the password of your account.'
                  : 'Your backup is encrypted, but its key is gone from your '
                      'account. If another device still opens it, turn '
                      'encryption on again there first, and change the password '
                      'of your account if you did not do this.\n\n'
                      'If you go on without, this phone cannot read the older '
                      'items.',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Decide later'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop('off'),
          child: const Text('Go on without'),
        ),
        if (canTurnOn)
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('on'),
            child: Text(wereMoved ? 'Turn on encryption' : 'Turn on again'),
          ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (choice == 'on') {
    await _showSetPassphraseDialog(context, sync, isChange: false);
  } else if (choice == 'off') {
    await _turnOff(context, sync);
  }
}

/// Asks for the passphrase. Returns true once this device can sync again.
Future<bool> showUnlockDialog(BuildContext context, SyncService sync) async {
  final bool? unlocked = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PassphraseDialog(
      title: 'Unlock your backup',
      message: 'Your cloud backup is end-to-end encrypted. '
          'Enter your passphrase to use it on this device.',
      actionLabel: 'Unlock',
      confirm: false,
      onSubmit: (String passphrase) async {
        return switch (await sync.unlockEncryption(passphrase)) {
          UnlockResult.success => null,
          UnlockResult.wrongPassphrase => 'That passphrase is not correct.',
          // Without a key there is nothing to unlock.
          UnlockResult.unavailable =>
            sync.encryptionStatus == CloudEncryptionStatus.missing
                ? null
                : 'Could not reach the cloud. Please try again.',
        };
      },
      onForgot: (BuildContext dialogContext) =>
          _confirmReset(dialogContext, sync),
    ),
  );
  if (unlocked != true) return false;
  if (sync.encryptionStatus == CloudEncryptionStatus.missing) {
    if (context.mounted) await _showMissingDialog(context, sync);
    return !sync.encryptionStatus.pausesSync;
  }
  return true;
}

Future<void> _showSetPassphraseDialog(
  BuildContext context,
  SyncService sync, {
  required bool isChange,
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  bool isComplete = true;
  final bool? done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PassphraseDialog(
      title: isChange ? 'Change passphrase' : 'Turn on encryption',
      message: isChange
          ? 'Your devices that are already unlocked stay unlocked. If someone '
              'else knows the old passphrase, turn encryption off and on again '
              'instead: that also replaces the key.'
          : 'Your events, folders, reminders and habits will be encrypted '
              'before they leave this device. Nobody can recover a forgotten passphrase, so keep it '
              'somewhere safe. Update the app on your other devices first. They '
              'stop syncing until you enter the passphrase there.',
      actionLabel: isChange ? 'Change' : 'Turn on',
      confirm: true,
      onSubmit: (String passphrase) async {
        if (isChange) {
          return await sync.changeEncryptionPassphrase(passphrase)
              ? null
              : 'Could not change the passphrase. Please try again.';
        }
        try {
          isComplete = await sync.enableEncryption(passphrase);
        } catch (_) {
          return 'Encryption is already on, but this passphrase could not be '
              'saved. Check your connection and try again.';
        }
        if (isComplete) return null;
        return switch (sync.encryptionStatus) {
          // Active, with some uploads left for the next sync.
          CloudEncryptionStatus.on => null,
          CloudEncryptionStatus.locked =>
            'Encryption is already on for this account. '
                'Cancel, then unlock it with its passphrase.',
          CloudEncryptionStatus.missing
              when !sync.canPutKeyBack && !sync.itemsWereMoved =>
            'The encryption key is gone from your account. '
                'Cancel, then choose what to do.',
          CloudEncryptionStatus.off ||
          CloudEncryptionStatus.missing =>
            'Could not turn on encryption. Check your connection and try again.',
        };
      },
    ),
  );
  if (done == true) {
    messenger.showSnackBar(SnackBar(
      content: Text(isChange
          ? 'Passphrase changed.'
          : isComplete
              ? 'Encryption is on.'
              : 'Encryption is on. Some items are still being encrypted, so '
                  'keep the app open and online for a moment.'),
    ));
  }
}

Future<void> _showManageDialog(BuildContext context, SyncService sync) async {
  final String? choice = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => SimpleDialog(
      title: const Text('End-to-end encryption'),
      children: <Widget>[
        SimpleDialogOption(
          onPressed: () => Navigator.of(dialogContext).pop('change'),
          child: const Text('Change passphrase'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.of(dialogContext).pop('off'),
          child: const Text('Turn off encryption'),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (choice == 'change') {
    if (!await confirmScreenLock(
            context, 'Confirm your identity to change the passphrase') ||
        !context.mounted) {
      return;
    }
    await _showSetPassphraseDialog(context, sync, isChange: true);
  } else if (choice == 'off') {
    await _turnOff(context, sync);
  }
}

Future<void> _turnOff(BuildContext context, SyncService sync) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('Turn off encryption?'),
      content: const Text(
        'Your cloud backup is uploaded again without your passphrase. The '
        'developer of this app could then technically read it.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Turn off'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  if (!await confirmScreenLock(
      context, 'Confirm your identity to turn off encryption')) {
    return;
  }
  messenger
      .showSnackBar(const SnackBar(content: Text('Turning off encryption…')));
  final bool disabled = await sync.disableEncryption();
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(disabled
        ? 'Encryption is off.'
        : 'Could not turn off encryption. Please try again.'),
  ));
}

/// Returns true if the encrypted backup was erased and replaced.
Future<bool> _confirmReset(BuildContext context, SyncService sync) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('Erase the encrypted backup?'),
      content: const Text(
        'Without the passphrase the cloud backup cannot be read. This '
        'permanently erases it, turns encryption off and uploads only what is '
        'on this device.\n\nIf another device is still unlocked, cancel and '
        'change the passphrase there instead.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Erase backup'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  if (!await confirmScreenLock(
      context, 'Confirm your identity to erase the backup')) {
    return false;
  }
  await sync.resetEncryption();
  final bool reset = sync.encryptionStatus != CloudEncryptionStatus.locked;
  if (!reset) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not erase the backup. Please try again.')));
  }
  return reset;
}

class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.confirm,
    required this.onSubmit,
    this.onForgot,
  });

  final String title;
  final String message;
  final String actionLabel;

  /// Whether a new passphrase is being chosen and must be typed twice.
  final bool confirm;

  /// Returns an error message, or null on success.
  final Future<String?> Function(String passphrase) onSubmit;
  final Future<bool> Function(BuildContext context)? onForgot;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final TextEditingController _passphrase = TextEditingController();
  final TextEditingController _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final String passphrase = _passphrase.text;
    String? error;
    if (widget.confirm && passphrase.length < _minPassphraseLength) {
      error = 'Use at least $_minPassphraseLength characters.';
    } else if (widget.confirm && passphrase != _repeat.text) {
      error = 'The passphrases do not match.';
    } else if (passphrase.isEmpty) {
      error = 'Enter your passphrase.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    await _run(() => widget.onSubmit(passphrase));
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final String? error = await action();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(widget.message),
              const SizedBox(height: 16),
              _field(_passphrase, 'Passphrase'),
              if (widget.confirm) ...<Widget>[
                const SizedBox(height: 12),
                _field(_repeat, 'Repeat passphrase'),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_busy) ...<Widget>[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
              if (widget.onForgot != null)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final NavigatorState navigator =
                              Navigator.of(context);
                          if (await widget.onForgot!(context) && mounted) {
                            navigator.pop(true);
                          }
                        },
                  child: const Text('Forgot passphrase?'),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(widget.actionLabel),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      enabled: !_busy,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label),
    );
  }
}
