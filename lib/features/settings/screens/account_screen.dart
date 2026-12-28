import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../../app/router.dart';
import '../../care/models/care_task.dart';
import '../../events/models/event_model.dart';
import '../../folders/models/folder.dart';
import '../../habits/models/habit_model.dart';
import '../../auth/screens/restore_data_screen.dart';
import '../../auth/widgets/email_auth_dialog.dart';
import '../widgets/delete_account_dialog.dart';
import '../widgets/encryption_dialogs.dart';
import '../widgets/sign_out_dialog.dart';
import '../widgets/sync_paused_banner.dart';

/// Syncs, and asks for what is needed if something pauses it. Null if the user
/// did not want to go on.
Future<bool?> syncOrAsk(BuildContext context, SyncService sync) async {
  if (!await resolveOtherAccount(context, sync)) return null;
  while (true) {
    if (await sync.synchronize()) return true;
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
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool supportsAppleSignIn =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Account'),
        centerTitle: false,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: <Widget>[
          // ── Profile Section ────────────────────────────────────────────────
          if (user != null)
            _ProfileCard(
              user: user,
              scheme: scheme,
              isDark: isDark,
            )
          else
            _GuestCard(scheme: scheme, isDark: isDark),
          const SizedBox(height: 28),

          // ── Cloud Storage Info ─────────────────────────────────────────────
          _SectionLabel(label: 'CLOUD STORAGE', scheme: scheme),
          const SizedBox(height: 12),
          ValueListenableBuilder<Box<dynamic>>(
            valueListenable: Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
            builder: (_, __, ___) => _InfoCard(
              icon: Icons.history_rounded,
              label: 'Last Synced',
              value: sync.lastSyncedAt?.toLocal().toString().split('.').first ?? 'Never',
              scheme: scheme,
              isDark: isDark,
            ),
          ),
          const SizedBox(height: 8),
          _InfoCard(
            icon: Icons.data_usage_rounded,
            label: 'Storage Usage',
            value: _estimateStorage(),
            scheme: scheme,
            isDark: isDark,
          ),
          const SizedBox(height: 28),

          // ── Actions Section ────────────────────────────────────────────────
          if (user != null) ...[
            _SectionLabel(label: 'ACTIONS', scheme: scheme),
            const SizedBox(height: 12),
            _SyncButton(
              scheme: scheme,
              isDark: isDark,
              sync: sync,
            ),
            _RestoreOlderDataButton(
              sync: sync,
              scheme: scheme,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            _ActionButton(
              icon: Icons.cloud_off_outlined,
              label: 'Clear Cloud Backup',
              onTap: () => _confirmClearCloudBackup(context, sync),
              scheme: scheme,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            _ActionButton(
              icon: Icons.logout_rounded,
              label: 'Sign Out',
              onTap: () async {
                // Read up front: signing out closes this screen.
                final StateController<bool> guestMode =
                    ref.read(guestModeProvider.notifier);
                if (await askAndSignOut(context, auth, sync)) {
                  guestMode.state = false;
                }
              },
              scheme: scheme,
              isDark: isDark,
              isDestructive: false,
            ),
            const SizedBox(height: 28),
          ] else ...[
            // ── Sign In Options ─────────────────────────────────────────────
            _SectionLabel(label: 'GET STARTED', scheme: scheme),
            const SizedBox(height: 12),
            _PrimaryActionButton(
              icon: Icons.g_mobiledata_rounded,
              label: 'Sign in with Google',
              onTap: () => _signInAndSync(
                context: context,
                auth: auth,
                useGoogle: true,
              ),
              scheme: scheme,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            if (supportsAppleSignIn) ...[
              _ActionButton(
                icon: Icons.apple_rounded,
                label: 'Sign in with Apple',
                onTap: () => _signInAndSync(
                  context: context,
                  auth: auth,
                  useGoogle: false,
                ),
                scheme: scheme,
                isDark: isDark,
              ),
              const SizedBox(height: 8),
            ],
            _ActionButton(
              icon: Icons.email_outlined,
              label: 'Sign in with Email',
              onTap: () =>
                  _emailAuthAndSync(context, auth, EmailAuthMode.signIn),
              scheme: scheme,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            _ActionButton(
              icon: Icons.person_add_alt_1_rounded,
              label: 'Create Account',
              onTap: () => _emailAuthAndSync(
                  context, auth, EmailAuthMode.createAccount),
              scheme: scheme,
              isDark: isDark,
            ),
            const SizedBox(height: 28),
          ],

          // ── Danger Zone ─────────────────────────────────────────────────────
          if (user != null) ...[
            _SectionLabel(label: 'DANGER ZONE', scheme: scheme),
            const SizedBox(height: 12),
            _ActionButton(
              icon: Icons.delete_outline_rounded,
              label: 'Delete Account Permanently',
              onTap: () => showDeleteAccountDialog(context, auth, sync),
              scheme: scheme,
              isDark: isDark,
              isDestructive: true,
            ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );

  }

  String _estimateStorage() {
    // Each box only opens with the type it holds.
    int itemsIn<T>(String name) =>
        Hive.isBoxOpen(name) ? Hive.box<T>(name).length : 0;
    final int bytes = 512 *
        (itemsIn<EventModel>(HiveBoxes.events) +
            itemsIn<HabitModel>(HiveBoxes.habits) +
            itemsIn<Folder>(HiveBoxes.folders) +
            itemsIn<CareTask>(HiveBoxes.care) +
            itemsIn<dynamic>(HiveBoxes.settings) +
            itemsIn<dynamic>(HiveBoxes.syncMeta));
    final double kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB';
    }
    return '${(kb / 1024).toStringAsFixed(2)} MB';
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
            const SnackBar(content: Text('Sign-in cancelled.')),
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
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Sign-in failed: $e')),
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
            'This erases the events and habits in the cloud. Your account and '
            'the items on your devices stay.\n\nWhile you are signed in, the '
            'next full sync backs them up again.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Clear cloud data'),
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

// ── Helper Widgets ─────────────────────────────────────────────────────────

/// Profile card for authenticated users
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.user,
    required this.scheme,
    required this.isDark,
  });

  final User user;
  final ColorScheme scheme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surface.withValues(alpha: 0.6)
            : Colors.white.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? scheme.primary.withValues(alpha: 0.15)
              : scheme.primary.withValues(alpha: 0.1),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: isDark ? 0.1 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
        backgroundBlendMode: BlendMode.overlay,
      ),
      child: Row(
        children: [
          // Avatar
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: scheme.primary,
                width: 2,
              ),
            ),
            child: CircleAvatar(
              radius: 40,
              backgroundColor: scheme.primaryContainer,
              backgroundImage: user.photoURL == null || user.photoURL!.isEmpty
                  ? null
                  : NetworkImage(user.photoURL!),
              child: user.photoURL == null || user.photoURL!.isEmpty
                  ? Icon(Icons.person, size: 40, color: scheme.primary)
                  : null,
            ),
          ),
          const SizedBox(width: 16),
          // User info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName ?? 'Account User',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  user.email ?? 'No email',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (user.emailVerified) const SizedBox(height: 8),
                if (user.emailVerified) Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, size: 14, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text(
                        'Verified',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Guest mode card for unauthenticated users
class _GuestCard extends StatelessWidget {
  const _GuestCard({
    required this.scheme,
    required this.isDark,
  });

  final ColorScheme scheme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surface.withValues(alpha: 0.5)
            : Colors.white.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? scheme.surfaceContainerHighest.withValues(alpha: 0.2)
              : scheme.outline.withValues(alpha: 0.12),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.secondary.withValues(alpha: isDark ? 0.08 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.person_outline, size: 28, color: scheme.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Guest Mode',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Sign in to sync your data across devices',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Section label for grouping content
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.label,
    required this.scheme,
  });

  final String label;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

/// Information card showing storage and sync info
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.scheme,
    required this.isDark,
  });

  final IconData icon;
  final String label;
  final String value;
  final ColorScheme scheme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surface.withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? scheme.outline.withValues(alpha: 0.15)
              : scheme.outline.withValues(alpha: 0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: isDark ? 0.05 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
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

/// Primary action button (usually for important actions)
class _PrimaryActionButton extends StatefulWidget {
  const _PrimaryActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.scheme,
    required this.isDark,
  });

  final IconData icon;
  final String label;
  final Future<void> Function() onTap;
  final ColorScheme scheme;
  final bool isDark;

  @override
  State<_PrimaryActionButton> createState() => _PrimaryActionButtonState();
}

class _PrimaryActionButtonState extends State<_PrimaryActionButton>
    with _OneAtATime {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        _run(widget.onTap);
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: widget.scheme.primary,
          borderRadius: BorderRadius.circular(16),
          boxShadow: _isPressed
              ? [
                  BoxShadow(
                    color: widget.scheme.primary.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [
                  BoxShadow(
                    color: widget.scheme.primary.withValues(alpha: 0.15),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          children: [
            Icon(widget.icon, size: 22, color: widget.scheme.onPrimary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                widget.label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: widget.scheme.onPrimary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            Icon(Icons.arrow_forward_rounded, size: 20, color: widget.scheme.onPrimary),
          ],
        ),
      ),
    );
  }
}

/// Secondary action button
class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.scheme,
    required this.isDark,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final Future<void> Function() onTap;
  final ColorScheme scheme;
  final bool isDark;
  final bool isDestructive;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> with _OneAtATime {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final Color fgColor = widget.isDestructive
        ? widget.scheme.error
        : widget.scheme.onSurface;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        _run(widget.onTap);
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: widget.isDark
              ? widget.scheme.surface.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: widget.isDestructive
                ? widget.scheme.error.withValues(alpha: 0.2)
                : widget.scheme.primary.withValues(alpha: 0.15),
            width: 1.5,
          ),
          boxShadow: _isPressed
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                  ),
                ]
              : [
                  BoxShadow(
                    color: (widget.isDestructive ? widget.scheme.error : widget.scheme.primary)
                        .withValues(alpha: widget.isDark ? 0.04 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          children: [
            Icon(widget.icon, size: 22, color: fgColor),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                widget.label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: fgColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, size: 20, color: fgColor.withValues(alpha: 0.5)),
          ],
        ),
      ),
    );
  }
}

/// Undoes "Start fresh". Only visible while older cloud data is being ignored.
class _RestoreOlderDataButton extends StatefulWidget {
  const _RestoreOlderDataButton({
    required this.sync,
    required this.scheme,
    required this.isDark,
  });

  final SyncService sync;
  final ColorScheme scheme;
  final bool isDark;

  @override
  State<_RestoreOlderDataButton> createState() =>
      _RestoreOlderDataButtonState();
}

class _RestoreOlderDataButtonState extends State<_RestoreOlderDataButton> {
  Future<void> _restore() async {
    final SyncService sync = widget.sync;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await sync.stopIgnoringOlderCloudData();
    if (!mounted) return;
    final bool? synced = await syncOrAsk(context, sync);
    if (synced == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(synced
            ? 'Older cloud data restored.'
            : 'Could not reach the cloud. The data will return at the next sync.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Box<dynamic>>(
      valueListenable: Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
      builder: (_, __, ___) => !widget.sync.ignoresOlderCloudData
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _ActionButton(
                icon: Icons.cloud_download_outlined,
                label: 'Restore older cloud data',
                onTap: _restore,
                scheme: widget.scheme,
                isDark: widget.isDark,
              ),
            ),
    );
  }
}

/// Sync button with progress bar and animated sync logo
class _SyncButton extends StatefulWidget {
  const _SyncButton({
    required this.scheme,
    required this.isDark,
    required this.sync,
  });

  final ColorScheme scheme;
  final bool isDark;
  final SyncService sync;

  @override
  State<_SyncButton> createState() => _SyncButtonState();
}

class _SyncButtonState extends State<_SyncButton> with SingleTickerProviderStateMixin {
  late AnimationController _rotationController;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  Future<void> _startSync() async {
    if (_isSyncing) return;

    setState(() => _isSyncing = true);
    _rotationController.repeat();

    try {
      await syncNow(context, widget.sync);
    } finally {
      if (mounted) {
        _rotationController.stop();
        setState(() => _isSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _isSyncing ? null : _startSync,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: widget.isDark
              ? widget.scheme.surface.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isSyncing
                ? widget.scheme.primary
                : widget.scheme.primary.withValues(alpha: 0.15),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: widget.scheme.primary
                  .withValues(alpha: widget.isDark ? 0.04 : 0.03),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                // Animated sync icon
                RotationTransition(
                  turns: _rotationController,
                  child: Icon(
                    Icons.sync_rounded,
                    size: 22,
                    color: _isSyncing
                        ? widget.scheme.primary
                        : widget.scheme.onSurface,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _isSyncing ? 'Syncing...' : 'Force Cloud Sync',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: _isSyncing
                              ? widget.scheme.primary
                              : widget.scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: widget.scheme.onSurface
                      .withValues(alpha: _isSyncing ? 0.3 : 0.5),
                ),
              ],
            ),
            // Progress bar
            if (_isSyncing) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 4,
                  backgroundColor:
                      widget.scheme.primary.withValues(alpha: 0.1),
                  color: widget.scheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
