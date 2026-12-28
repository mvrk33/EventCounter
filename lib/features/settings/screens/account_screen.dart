import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../../app/router.dart';
import '../../auth/screens/login_screen.dart';
import '../../auth/screens/restore_data_screen.dart';
import '../../auth/widgets/email_auth_dialog.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_parts.dart';
import '../last_synced.dart';
import '../widgets/delete_account_dialog.dart';
import '../widgets/encryption_dialogs.dart';
import '../widgets/sign_out_dialog.dart';
import '../widgets/sync_paused_banner.dart';

/// Syncs, and asks for what is needed if something pauses it. Null if the user
/// did not want to go on.
Future<bool?> syncOrAsk(BuildContext context, SyncService sync) async {
  if (!await resolveOtherAccount(context, sync)) return null;
  while (true) {
    if (await sync.synchronize()) {
      // The backup is here now, so there is nothing left to ask about it.
      await sync.markRestoreScreenCompleted();
      return true;
    }
    if (!context.mounted || !sync.encryptionStatus.pausesSync) return false;
    if (!await resolveEncryptionPause(context, sync)) return null;
  }
}

/// Syncs and says how it went.
Future<void> syncNow(BuildContext context, SyncService sync) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final bool? synced = await syncOrAsk(context, sync);
  if (synced == null) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(synced
          ? 'Everything is synced.'
          : 'Sync failed. Check your connection and try again.'),
    ),
  );
}

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.read(authServiceProvider);
    final AsyncValue<User?> authState = ref.watch(authStateChangesProvider);
    final sync = ref.read(syncServiceProvider);
    final user = authState.value;
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Account',
      subtitle: user == null ? 'Not signed in' : 'Your cloud backup',
      children: user == null
          ? _signIn(context, auth)
          : <Widget>[
              LookSection(child: _Who(user)),
              LookSection(
                title: 'Backup',
                child: ValueListenableBuilder<Box<dynamic>>(
                  valueListenable:
                      Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
                  builder: (_, __, ___) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SyncRow(sync: sync),
                      // Undoes "Start fresh".
                      if (sync.ignoresOlderCloudData)
                        _ActionRow(
                          icon: Icons.cloud_download_outlined,
                          title: 'Restore older cloud data',
                          subtitle: 'What was there before you started fresh',
                          onTap: () => _restoreOlder(context, sync),
                        ),
                      _ActionRow(
                        icon: Icons.cloud_off_outlined,
                        title: 'Clear cloud backup',
                        subtitle: 'Your phone keeps everything',
                        onTap: () => _confirmClearCloudBackup(context, sync),
                      ),
                    ],
                  ),
                ),
              ),
              LookSection(
                title: 'Leaving',
                isLast: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _ActionRow(
                      icon: Icons.logout_rounded,
                      title: 'Sign out',
                      onTap: () async {
                        // Read up front: signing out closes this screen.
                        final StateController<bool> guestMode =
                            ref.read(guestModeProvider.notifier);
                        if (await askAndSignOut(context, auth, sync)) {
                          guestMode.state = false;
                        }
                      },
                    ),
                    _ActionRow(
                      icon: Icons.delete_outline_rounded,
                      title: 'Delete account',
                      subtitle: 'With its cloud backup, for good',
                      isDangerous: true,
                      onTap: () => showDeleteAccountDialog(context, auth, sync),
                    ),
                  ],
                ),
              ),
            ],
    );
  }

  /// The same ways as on the first page.
  List<Widget> _signIn(BuildContext context, AuthService auth) {
    final bool offersApple = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);
    return <Widget>[
      LookSection(
        title: 'Back up what is on this phone',
        isLast: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('Everything is only on this phone now. Sign in to keep '
                'a copy in the cloud, and to see it on your other devices.'),
            const SizedBox(height: 16),
            _SignInButton(
              icon: const GoogleIcon(),
              label: 'Continue with Google',
              onPressed: () =>
                  _signInAndSync(context: context, auth: auth, useGoogle: true),
            ),
            const SizedBox(height: 8),
            if (offersApple) ...<Widget>[
              _SignInButton(
                icon: const Icon(Icons.apple_rounded, size: 22),
                label: 'Continue with Apple',
                onPressed: () => _signInAndSync(
                    context: context, auth: auth, useGoogle: false),
              ),
              const SizedBox(height: 8),
            ],
            _SignInButton(
              icon: const Icon(Icons.email_outlined, size: 20),
              label: 'Continue with email',
              onPressed: () =>
                  _emailAuthAndSync(context, auth, EmailAuthMode.signIn),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () =>
                  _emailAuthAndSync(context, auth, EmailAuthMode.createAccount),
              child: const Text('Create an account with email'),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _restoreOlder(BuildContext context, SyncService sync) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await sync.stopIgnoringOlderCloudData();
    if (!context.mounted) return;
    final bool? synced = await syncOrAsk(context, sync);
    if (synced == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(synced
            ? 'Older cloud data restored.'
            : 'Could not reach the cloud. The data will return at the next '
                'sync.'),
      ),
    );
  }

  Future<void> _signInAndSync({
    required BuildContext context,
    required AuthService auth,
    required bool useGoogle,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final UserCredential? userCredential = useGoogle
          ? await auth.signInWithGoogle()
          : await auth.signInWithApple();

      if (userCredential == null) {
        if (context.mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Sign-in did not finish.')),
          );
        }
        return;
      }

      if (context.mounted) {
        await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(builder: (_) => const RestoreDataScreen()),
        );
      }
    } catch (e) {
      debugPrint('Signing in failed: $e');
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
              content: Text('Sign-in did not work. Check your connection and '
                  'try again.')),
        );
      }
    }
  }

  Future<void> _emailAuthAndSync(
      BuildContext context, AuthService auth, EmailAuthMode mode) async {
    if (await showEmailAuthDialog(context, auth, mode: mode) &&
        context.mounted) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(builder: (_) => const RestoreDataScreen()),
      );
    }
  }

  Future<void> _confirmClearCloudBackup(
    BuildContext context,
    SyncService sync,
  ) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Clear cloud backup?'),
          content: const Text(
            'This erases everything in the cloud. Your account stays, and so '
            'does everything on your devices.\n\nWhile you are signed in, the '
            'next full sync backs it up again.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Clear backup'),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    if (!context.mounted) {
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool cleared = await sync.clearCloudBackup();
    messenger.showSnackBar(
      SnackBar(
        content: Text(cleared
            ? 'Cloud backup cleared.'
            : 'Could not clear the cloud backup. Please try again.'),
      ),
    );
  }
}

/// Ignores further taps until the action of the first one is done.
mixin _OneAtATime<T extends StatefulWidget> on State<T> {
  bool _isBusy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      await action();
    } finally {
      _isBusy = false;
    }
  }
}

/// Whose account it is.
class _Who extends StatelessWidget {
  const _Who(this.user);

  final User user;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final String name = user.displayName ?? '';
    final String email = user.email ?? '';
    return LookRow(
      leading: AccountPicture(user, radius: 22),
      title: name.isNotEmpty
          ? name
          : email.isNotEmpty
              ? email
              : 'Signed in',
      titleStyle: style.heading(
          textStyle: TextStyle(fontSize: 18, height: 1.2, color: style.ink)),
      subtitle: name.isEmpty || email.isEmpty ? null : email,
    );
  }
}

/// The photo of the account, or the first letter of the name.
class AccountPicture extends StatelessWidget {
  const AccountPicture(this.user, {super.key, required this.radius});

  final User user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String name = user.displayName ?? '';
    final String photo = user.photoURL ?? '';
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: scheme.primaryContainer,
        // Covers the letter once it has loaded, which it cannot offline.
        foregroundImage: photo.isEmpty ? null : NetworkImage(photo),
        onForegroundImageError: photo.isEmpty
            ? null
            : (Object error, _) => debugPrint('No photo: $error'),
        child: name.isEmpty
            ? Icon(Icons.person_outline_rounded,
                size: radius * 1.1, color: scheme.onPrimaryContainer)
            : Text(
                name.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: radius * 0.8,
                  fontWeight: FontWeight.bold,
                  color: scheme.onPrimaryContainer,
                ),
              ),
      ),
    );
  }
}

class _SignInButton extends StatefulWidget {
  const _SignInButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final Widget icon;
  final String label;
  final Future<void> Function() onPressed;

  @override
  State<_SignInButton> createState() => _SignInButtonState();
}

class _SignInButtonState extends State<_SignInButton> with _OneAtATime {
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: () => _run(widget.onPressed),
        icon: widget.icon,
        label: Text(widget.label, textAlign: TextAlign.center),
      );
}

/// Something to do with the account.
class _ActionRow extends StatefulWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.isDangerous = false,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isDangerous;
  final Future<void> Function() onTap;

  @override
  State<_ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends State<_ActionRow> with _OneAtATime {
  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color? red = widget.isDangerous
        ? readableOn(style.box == null ? style.card : style.ground,
            Theme.of(context).colorScheme.error,
            contrast: 4.5)
        : null;
    return LookRow(
      leading: Icon(widget.icon, size: 22, color: red ?? style.dim),
      title: widget.title,
      titleStyle: red == null
          ? null
          : style.body(
              textStyle: TextStyle(
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                  color: red)),
      subtitle: widget.subtitle,
      sign: const Icon(Icons.chevron_right_rounded, size: 22),
      onTap: () => _run(widget.onTap),
    );
  }
}

/// When it was synced last, and a button to do it now.
class SyncRow extends StatefulWidget {
  const SyncRow({super.key, required this.sync, this.isSignedIn = true});

  final SyncService sync;
  final bool isSignedIn;

  @override
  State<SyncRow> createState() => _SyncRowState();
}

class _SyncRowState extends State<SyncRow> with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  bool _isSyncing = false;

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    _turns.repeat();
    try {
      await syncNow(context, widget.sync);
    } finally {
      if (mounted) {
        _turns.stop();
        setState(() => _isSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => LookRow(
        leading: RotationTransition(
          turns: _turns,
          child: Icon(Icons.sync_rounded,
              size: 22, color: LookStyle.of(context).dim),
        ),
        title: 'Sync',
        subtitle: widget.isSignedIn
            ? lastSyncedText(context, widget.sync.lastSyncedAt)
            : 'Sign in to back up what is on this phone',
        trailing: <Widget>[
          LookRowButton(
            label: _isSyncing ? 'Syncing…' : 'Sync now',
            onPressed: widget.isSignedIn && !_isSyncing ? _start : null,
          ),
        ],
      );
}
