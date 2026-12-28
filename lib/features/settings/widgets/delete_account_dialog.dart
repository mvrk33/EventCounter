import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../core/sync_service.dart';

/// Confirms, then deletes the account and its cloud data.
Future<void> showDeleteAccountDialog(
    BuildContext context, AuthService auth, SyncService sync) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DeleteAccountDialog(
      auth: auth,
      sync: sync,
      onDeleted: () => messenger.showSnackBar(const SnackBar(
          content: Text('Your account and its cloud backup were deleted.'))),
    ),
  );
}

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({
    super.key,
    required this.auth,
    required this.sync,
    required this.onDeleted,
  });

  final AuthService auth;
  final SyncService sync;
  final VoidCallback onDeleted;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final TextEditingController _password = TextEditingController();
  late final bool _needsPassword = widget.auth.confirmsWithPassword;
  bool _removeLocalItems = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_needsPassword && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      if (await widget.auth.confirmIdentity(password: _password.text)) {
        await widget.sync.deleteAccount(
          removeLocalItems: _removeLocalItems,
          deleteUser: widget.auth.deleteUser,
        );
        widget.onDeleted();
        // Being signed out leads to the login screen, which closes this dialog.
        // Closing it as well would then close the login screen.
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
          Navigator.of(context).pop();
        }
        return;
      }
      error = 'Sign in again to confirm that this is your account.';
    } on FirebaseAuthException catch (e) {
      error = switch (e.code) {
        'wrong-password' ||
        'invalid-credential' =>
          'That password is not correct.',
        'user-mismatch' => 'That is a different account. Choose the one you '
            'are signed in with.',
        'network-request-failed' =>
          'The connection was lost, so your account may or may not be '
              'deleted. Check your connection and try again.',
        _ => 'Your account was not deleted: ${e.message ?? e.code}',
      };
    } catch (e) {
      debugPrint('Deleting the account failed: $e');
      error = 'Your account was not deleted. Check your connection and try '
          'again.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Delete account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'This permanently deletes your account and its cloud backup '
                'for all your devices.${_needsPassword ? '' : ' You will be '
                    'asked to sign in once more to confirm.'}',
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _removeLocalItems,
                onChanged: _busy
                    ? null
                    : (bool? value) =>
                        setState(() => _removeLocalItems = value ?? false),
                title: const Text(
                    'Also remove the events, folders, reminders and habits on '
                    'this phone'),
              ),
              if (_needsPassword) ...<Widget>[
                const SizedBox(height: 8),
                TextField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              if (_busy) ...<Widget>[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _delete,
            style: FilledButton.styleFrom(
                backgroundColor: scheme.error, foregroundColor: scheme.onError),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
  }
}
