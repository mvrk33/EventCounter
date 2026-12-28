import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth_service.dart';
import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../settings/widgets/encryption_dialogs.dart';
import '../widgets/other_account_choice.dart';

class RestoreDataScreen extends ConsumerStatefulWidget {
  const RestoreDataScreen({super.key});

  @override
  ConsumerState<RestoreDataScreen> createState() => _RestoreDataScreenState();
}

class _RestoreDataScreenState extends ConsumerState<RestoreDataScreen> {
  bool _askAboutOtherAccount = false;
  bool _skip = false;
  bool _isRestoring = false;
  bool _decryptionFailed = false;
  late Future<CloudBackupSummary> _backupSummaryFuture;

  // Read up front: this screen can be gone by the time a restore finishes.
  late final AuthService _auth;
  late final SyncService _sync;
  late final String? _uid;

  @override
  void initState() {
    super.initState();
    _auth = ref.read(authServiceProvider);
    _sync = ref.read(syncServiceProvider);
    _uid = _auth.currentUser?.uid;
    _start();
  }

  void _start() {
    _askAboutOtherAccount = _sync.hasOtherAccountData;
    if (_askAboutOtherAccount) return;
    if (_sync.hasCompletedRestoreScreen) {
      // Signed in again: nothing to ask, just sync and continue.
      _skip = true;
      _backupSummaryFuture = Future<CloudBackupSummary>.value(
          const CloudBackupSummary(eventsCount: 0, habitsCount: 0));
      WidgetsBinding.instance.addPostFrameCallback((_) => _finishAndSync());
      return;
    }
    _backupSummaryFuture = _sync.getCloudBackupSummary();
  }

  /// After leaving this screen, someone else may have signed in.
  bool get _isSameUser => _auth.currentUser?.uid == _uid;

  void _finishFlow() {
    // Mark restore screen as completed for this user (industry standard: show only once)
    if (_isSameUser) _sync.markRestoreScreenCompleted();
    _leave();
  }

  /// Finishes and uploads what is on this device.
  void _finishAndSync() {
    if (_isSameUser) unawaited(_sync.synchronize());
    _finishFlow();
  }

  void _retrySummary() {
    setState(() {
      _backupSummaryFuture = _sync.getCloudBackupSummary();
    });
  }

  /// Without marking the screen as completed, it is shown again next time.
  void _leave() {
    if (!mounted) return;

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
      return;
    }
    context.go('/home');
  }

  Future<bool> _confirmStartFresh(SyncService sync) async {
    final int items = sync.localItemCount;
    final CloudBackupSummary summary = await _backupSummaryFuture;
    if (items == 0 && !summary.failed) return true;
    if (!mounted) return false;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Start fresh?'),
        content: Text(
          '${items == 0 ? '' : 'This removes ${DateHelpers.plural(items, 'item')} from this device. '}'
          'Any cloud backup is kept but will not be downloaded here, unless '
          'you choose "Restore older cloud data" on the Account screen.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Start fresh'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final sync = _sync;
    final user = _auth.currentUser;

    if (_askAboutOtherAccount) {
      return Scaffold(
        body: SafeArea(
          child: OtherAccountChoice(
            sync: sync,
            onDecided: () => setState(_start),
            onLater: _leave,
          ),
        ),
      );
    }

    if (_skip) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: SafeArea(
        // Centred, and scrolls where the screen is too small.
        child: CustomScrollView(
          slivers: <Widget>[
            SliverPadding(
              padding: const EdgeInsets.all(24),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Spacer(),
                    CircleAvatar(
                      radius: 48,
                      backgroundImage:
                          user?.photoURL != null && user!.photoURL!.isNotEmpty
                              ? NetworkImage(user.photoURL!)
                              : null,
                      child: user?.photoURL == null || user!.photoURL!.isEmpty
                          ? const Icon(Icons.person, size: 48)
                          : null,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      user?.displayName ?? 'Welcome',
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      user?.email ?? '',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),

                    // ── Decryption failure banner ──────────────────────────────
                    if (_decryptionFailed) ...[
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: Colors.red.withValues(alpha: 0.4)),
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.lock_outline_rounded,
                                    color: Colors.red.shade300, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Cannot decrypt backup',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: Colors.red.shade300,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Your cloud backup was encrypted with a key that only existed on '
                              'the previous install. After reinstalling, that key is gone and '
                              'those events cannot be recovered from cloud.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Colors.red.shade200,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Going forward, your new data will sync normally. '
                              'To protect future backups across reinstalls, export as CSV '
                              'or use "Export as JSON" (now saved as plain JSON).',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Colors.red.shade100
                                        .withValues(alpha: 0.8),
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _finishFlow,
                        child: const Text('Start fresh (data already gone)'),
                      ),
                    ] else ...[
                      // ── Normal backup summary + restore ────────────────────
                      FutureBuilder<CloudBackupSummary>(
                        future: _backupSummaryFuture,
                        builder: (BuildContext context,
                            AsyncSnapshot<CloudBackupSummary> snapshot) {
                          final bool loading = snapshot.connectionState ==
                              ConnectionState.waiting;
                          final CloudBackupSummary summary = snapshot.data ??
                              const CloudBackupSummary(
                                  eventsCount: 0, habitsCount: 0);

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                                ),
                                padding: const EdgeInsets.all(16),
                                child: loading
                                    ? const Center(
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            summary.failed
                                                ? '☁️ Could not check for a backup'
                                                : summary.hasBackup
                                                    ? '☁️ Cloud backup found'
                                                    : '☁️ No cloud backup found',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w600),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            summary.failed
                                                ? 'Check your connection and try again.'
                                                : '${DateHelpers.plural(summary.eventsCount, 'event')} • '
                                                    '${DateHelpers.plural(summary.habitsCount, 'habit')}'
                                                    '${summary.foldersCount == 0 ? '' : ' • ${DateHelpers.plural(summary.foldersCount, 'folder')}'}'
                                                    '${summary.careCount == 0 ? '' : ' • ${DateHelpers.plural(summary.careCount, 'care task')}'}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium,
                                          ),
                                          if (!summary.hasBackup &&
                                              !summary.failed) ...<Widget>[
                                            const SizedBox(height: 4),
                                            Text(
                                              'No backup data exists in cloud for this account yet.',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall,
                                            ),
                                          ],
                                        ],
                                      ),
                              ),
                              const SizedBox(height: 24),
                              FilledButton.icon(
                                onPressed: _isRestoring || loading
                                    ? null
                                    : summary.failed
                                        ? _retrySummary
                                        : !summary.hasBackup
                                            ? _finishAndSync
                                            : () async {
                                                final ScaffoldMessengerState
                                                    messenger =
                                                    ScaffoldMessenger.of(
                                                        context);
                                                setState(
                                                    () => _isRestoring = true);
                                                try {
                                                  await sync
                                                      .stopIgnoringOlderCloudData();
                                                  RestoreResult result =
                                                      await sync.restoreAll();
                                                  if (result.locked) {
                                                    if (!context.mounted ||
                                                        !await resolveEncryptionPause(
                                                            context, sync)) {
                                                      return;
                                                    }
                                                    result =
                                                        await sync.restoreAll();
                                                  }
                                                  if (result.failed) {
                                                    messenger.showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                            'Could not reach your backup. Please try again.'),
                                                      ),
                                                    );
                                                  } else if (result
                                                      .isDecryptionFailure) {
                                                    if (mounted) {
                                                      setState(() =>
                                                          _decryptionFailed =
                                                              true);
                                                    }
                                                  } else {
                                                    _finishAndSync();
                                                  }
                                                } finally {
                                                  if (mounted) {
                                                    setState(() =>
                                                        _isRestoring = false);
                                                  }
                                                }
                                              },
                                icon: _isRestoring
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : Icon(summary.failed
                                        ? Icons.refresh_rounded
                                        : summary.hasBackup
                                            ? Icons.cloud_download_outlined
                                            : Icons.arrow_forward_rounded),
                                label: Text(
                                  _isRestoring
                                      ? 'Restoring...'
                                      : summary.failed
                                          ? 'Try again'
                                          : summary.hasBackup
                                              ? 'Restore backup'
                                              : 'Continue',
                                ),
                              ),
                              if (!loading &&
                                  (summary.failed ||
                                      summary.hasBackup)) ...<Widget>[
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: _isRestoring ? null : _leave,
                                  child: const Text('Not now'),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (!_decryptionFailed)
                      OutlinedButton(
                        onPressed: _isRestoring
                            ? null
                            : () async {
                                if (!await _confirmStartFresh(sync) ||
                                    !mounted) {
                                  return;
                                }
                                setState(() => _isRestoring = true);
                                await sync.startFresh();
                                _finishFlow();
                              },
                        child: const Text('Start fresh'),
                      ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
