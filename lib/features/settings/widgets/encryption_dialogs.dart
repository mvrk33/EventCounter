import 'package:material_ui/material_ui.dart';

import '../../../core/sync_service.dart';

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
      if (await showUnlockDialog(context, sync)) await sync.synchronize();
      break;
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
          UnlockResult.unavailable =>
            'Could not reach the cloud. Please try again.',
        };
      },
      onForgot: (BuildContext dialogContext) =>
          _confirmReset(dialogContext, sync),
    ),
  );
  return unlocked ?? false;
}

Future<void> _showSetPassphraseDialog(
  BuildContext context,
  SyncService sync, {
  required bool isChange,
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool? done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PassphraseDialog(
      title: isChange ? 'Change passphrase' : 'Turn on encryption',
      message: isChange
          ? 'Your devices that are already unlocked stay unlocked.'
          : 'Your events and habits will be encrypted before they leave this '
              'device. Nobody can recover a forgotten passphrase, so keep it '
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
        if (await sync.enableEncryption(passphrase)) return null;
        return switch (sync.encryptionStatus) {
          // Active, with some uploads left for the next sync.
          CloudEncryptionStatus.on => null,
          CloudEncryptionStatus.locked =>
            'Encryption is already on for this account. '
                'Cancel, then unlock it with its passphrase.',
          CloudEncryptionStatus.off =>
            'Could not turn on encryption. Check your connection and try again.',
        };
      },
    ),
  );
  if (done == true) {
    messenger.showSnackBar(SnackBar(
      content: Text(isChange ? 'Passphrase changed.' : 'Encryption is on.'),
    ));
  }
}

Future<void> _showManageDialog(BuildContext context, SyncService sync) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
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
    await _showSetPassphraseDialog(context, sync, isChange: true);
  } else if (choice == 'off') {
    messenger.showSnackBar(
        const SnackBar(content: Text('Turning off encryption…')));
    final bool disabled = await sync.disableEncryption();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(disabled
          ? 'Encryption is off.'
          : 'Could not turn off encryption. Please try again.'),
    ));
  }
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
  if (confirmed != true) return false;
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
