import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth_service.dart';
import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/folder_texts.dart';
import '../../looks/pages/look_parts.dart';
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
          'you choose "Restore older cloud data" on the Account page.',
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

  Future<void> _restore() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _isRestoring = true);
    try {
      await _sync.stopIgnoringOlderCloudData();
      RestoreResult result = await _sync.restoreAll();
      if (result.locked) {
        if (!mounted || !await resolveEncryptionPause(context, _sync)) return;
        result = await _sync.restoreAll();
      }
      if (result.failed) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Could not reach your backup. Please try again.')));
      } else if (result.isDecryptionFailure) {
        if (mounted) setState(() => _decryptionFailed = true);
      } else {
        _finishAndSync();
      }
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _startFresh() async {
    if (!await _confirmStartFresh(_sync) || !mounted) return;
    setState(() => _isRestoring = true);
    await _sync.startFresh();
    // Nothing older comes down. This lets what is added next be uploaded.
    _finishAndSync();
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(style.ground),
      child: Scaffold(
        backgroundColor: style.ground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _askAboutOtherAccount
                  ? OtherAccountChoice(
                      sync: _sync,
                      onDecided: () => setState(_start),
                      onLater: _leave,
                    )
                  : _skip
                      ? const Center(child: CircularProgressIndicator())
                      : _page(_decryptionFailed
                          ? _unreadable()
                          : FutureBuilder<CloudBackupSummary>(
                              future: _backupSummaryFuture,
                              builder: (_,
                                      AsyncSnapshot<CloudBackupSummary>
                                          snapshot) =>
                                  _found(snapshot.connectionState ==
                                          ConnectionState.waiting
                                      ? null
                                      : snapshot.data),
                            )),
            ),
          ),
        ),
      ),
    );
  }

  /// In the middle, and scrolls where the screen is too small.
  Widget _page(Widget child) => CustomScrollView(
        slivers: <Widget>[
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(padding: const EdgeInsets.all(24), child: child),
            ),
          ),
        ],
      );

  /// [summary] is null while it is still being looked for.
  Widget _found(CloudBackupSummary? summary) {
    if (summary == null) {
      return const _Finding(
        icon: Icons.cloud_queue_rounded,
        title: 'Looking for your backup',
        children: <Widget>[Center(child: CircularProgressIndicator())],
      );
    }
    final String account = _auth.currentUser?.email ?? '';
    if (summary.failed) {
      return _Finding(
        icon: Icons.cloud_off_rounded,
        title: 'Could not look for a backup',
        text: 'Check your connection and try again.',
        account: account,
        children: <Widget>[
          _mainButton('Try again', _retrySummary),
          TextButton(onPressed: _leave, child: const Text('Not now')),
        ],
      );
    }
    if (!summary.hasBackup) {
      return _Finding(
        icon: Icons.cloud_done_outlined,
        title: 'No backup yet',
        text: 'From now on, what is on this phone is backed up.',
        account: account,
        children: <Widget>[_mainButton('Continue', _finishAndSync)],
      );
    }
    return _Finding(
      icon: Icons.cloud_download_outlined,
      title: 'Your backup was found',
      text: joined(<String>[
        for (final (int count, String noun) in <(int, String)>[
          (summary.eventsCount, 'event'),
          (summary.habitsCount, 'habit'),
          (summary.foldersCount, 'folder'),
          (summary.careCount, 'reminder'),
        ])
          if (count > 0) DateHelpers.plural(count, noun),
      ]),
      account: account,
      children: <Widget>[
        _mainButton(_isRestoring ? 'Restoring…' : 'Restore backup',
            _isRestoring ? null : _restore),
        TextButton(
          onPressed: _isRestoring ? null : _leave,
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: _isRestoring ? null : _startFresh,
          child: const Text('Start fresh'),
        ),
      ],
    );
  }

  Widget _unreadable() => _Finding(
        icon: Icons.lock_outline_rounded,
        isProblem: true,
        title: 'This backup cannot be opened',
        text: 'Its key was only in the app you had before, and is gone with '
            'it. What you add from now on is backed up as usual.',
        children: <Widget>[_mainButton('Continue without it', _finishAndSync)],
      );

  static Widget _mainButton(String label, VoidCallback? onPressed) =>
      FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        child: Text(label, textAlign: TextAlign.center),
      );
}

/// What is known about the backup, and what can be done.
class _Finding extends StatelessWidget {
  const _Finding({
    required this.icon,
    required this.title,
    this.text,
    this.account = '',
    this.isProblem = false,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String? text;

  /// Whose backup it is.
  final String account;
  final bool isProblem;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme words = Theme.of(context).textTheme;
    final Color red = readableOn(
        style.ground, Theme.of(context).colorScheme.error,
        contrast: 4.5);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Icon(icon, size: 56, color: isProblem ? red : style.dim),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          // Read aloud when it changes.
          liveRegion: true,
          child: Text(title,
              textAlign: TextAlign.center,
              style: words.headlineSmall
                  ?.copyWith(color: isProblem ? red : style.ink)),
        ),
        if (text case final String text) ...<Widget>[
          const SizedBox(height: 8),
          Text(text,
              textAlign: TextAlign.center,
              style: words.bodyLarge?.copyWith(color: style.ink)),
        ],
        if (account.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(account,
              textAlign: TextAlign.center,
              style: words.bodyMedium?.copyWith(color: style.dim)),
        ],
        const SizedBox(height: 28),
        for (final (int i, Widget child) in children.indexed) ...<Widget>[
          if (i > 0) const SizedBox(height: 8),
          child,
        ],
      ],
    );
  }
}
