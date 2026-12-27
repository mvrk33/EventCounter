import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';

enum EmailAuthMode { signIn, createAccount, resetPassword }

/// Signs in, creates an account or sends a link to reset the password. Returns
/// true once signed in.
Future<bool> showEmailAuthDialog(
  BuildContext context,
  AuthService auth, {
  EmailAuthMode mode = EmailAuthMode.signIn,
}) async {
  bool signedIn = false;
  await showDialog<void>(
    context: context,
    builder: (_) => EmailAuthDialog(
      auth: auth,
      initialMode: mode,
      onSignedIn: () => signedIn = true,
    ),
  );
  return signedIn;
}

class EmailAuthDialog extends StatefulWidget {
  const EmailAuthDialog({
    super.key,
    required this.auth,
    required this.initialMode,
    required this.onSignedIn,
  });

  final AuthService auth;
  final EmailAuthMode initialMode;
  final VoidCallback onSignedIn;

  @override
  State<EmailAuthDialog> createState() => _EmailAuthDialogState();
}

class _EmailAuthDialogState extends State<EmailAuthDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  late EmailAuthMode _mode = widget.initialMode;
  bool _busy = false;
  bool _resetSent = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _switchTo(EmailAuthMode mode) => setState(() {
        _mode = mode;
        _error = null;
        _resetSent = false;
      });

  Future<void> _submit() async {
    final String email = _email.text.trim();
    if (email.isEmpty ||
        (_mode != EmailAuthMode.resetPassword && _password.text.isEmpty)) {
      setState(() => _error = _mode == EmailAuthMode.resetPassword
          ? 'Enter your email.'
          : 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      switch (_mode) {
        case EmailAuthMode.signIn:
          await widget.auth
              .signInWithEmailPassword(email: email, password: _password.text);
        case EmailAuthMode.createAccount:
          await widget.auth.createAccountWithEmailPassword(
            email: email,
            password: _password.text,
            displayName: _name.text.trim().isEmpty ? null : _name.text.trim(),
          );
        case EmailAuthMode.resetPassword:
          await widget.auth.sendPasswordResetEmail(email);
          _resetSent = true;
      }
      if (!_resetSent) {
        widget.onSignedIn();
        // On the login screen, signing in already leads to another one, which
        // closes this dialog.
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
          Navigator.of(context).pop();
        }
        return;
      }
    } on FirebaseAuthException catch (e) {
      // Whether an address has an account is nobody else's business.
      if (_mode == EmailAuthMode.resetPassword && e.code == 'user-not-found') {
        _resetSent = true;
      } else {
        error = _message(e);
      }
    } catch (e) {
      debugPrint('Email sign-in failed: $e');
      error = 'That did not work. Check your connection and try again.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  static String _message(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => 'That is not a valid email address.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          'The email or password is not correct.',
        'email-already-in-use' =>
          'There is already an account with this email. Sign in instead.',
        'weak-password' => 'Use a password with at least 6 characters.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        'network-request-failed' => 'No connection. Please try again.',
        _ => e.message ?? e.code,
      };

  @override
  Widget build(BuildContext context) {
    final bool isReset = _mode == EmailAuthMode.resetPassword;
    final bool isCreate = _mode == EmailAuthMode.createAccount;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(isReset
            ? 'Reset password'
            : isCreate
                ? 'Create account'
                : 'Sign in with email'),
        content: SingleChildScrollView(
          child: _resetSent
              ? Text(
                  'If there is an account for ${_email.text.trim()}, an email '
                  'with a link to choose a new password is on its way. Look in '
                  'your spam folder too.',
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (isReset) ...<Widget>[
                      const Text(
                          'Enter your email to get a link for choosing a new '
                          'password.'),
                      const SizedBox(height: 12),
                    ],
                    if (isCreate)
                      TextField(
                        controller: _name,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        decoration:
                            const InputDecoration(labelText: 'Name (optional)'),
                      ),
                    if (isCreate) const SizedBox(height: 12),
                    TextField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction:
                          isReset ? TextInputAction.done : TextInputAction.next,
                      onSubmitted: isReset ? (_) => _submit() : null,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    if (!isReset) ...<Widget>[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration:
                            const InputDecoration(labelText: 'Password'),
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                    if (_busy) ...<Widget>[
                      const SizedBox(height: 16),
                      const LinearProgressIndicator(),
                    ],
                    const SizedBox(height: 8),
                    if (_mode == EmailAuthMode.signIn)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _switchTo(EmailAuthMode.resetPassword),
                        child: const Text('Forgot password?'),
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _switchTo(_mode == EmailAuthMode.signIn
                              ? EmailAuthMode.createAccount
                              : EmailAuthMode.signIn),
                      child: Text(_mode == EmailAuthMode.signIn
                          ? 'New here? Create an account'
                          : 'Back to sign in'),
                    ),
                  ],
                ),
        ),
        actions: _resetSent
            ? <Widget>[
                FilledButton(
                  onPressed: () => _switchTo(EmailAuthMode.signIn),
                  child: const Text('OK'),
                ),
              ]
            : <Widget>[
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(isReset
                      ? 'Send link'
                      : isCreate
                          ? 'Create account'
                          : 'Sign in'),
                ),
              ],
      ),
    );
  }
}
