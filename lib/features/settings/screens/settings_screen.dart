import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/auth_service.dart';
import '../../../core/pin_security_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../../shared/utils/links.dart';
import '../../events/providers/events_provider.dart';
import '../../events/services/export_service.dart';
import '../../habits/providers/habits_provider.dart';
import '../../looks/look.dart';
import '../../looks/look_picker.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_parts.dart';
import '../../updates/update_dialog.dart';
import '../../updates/update_service.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../widgets/encryption_dialogs.dart';
import '../widgets/sync_paused_banner.dart';
import 'account_screen.dart';

typedef ShareFilesCallback = Future<void> Function(List<XFile> files);

final StateProvider<ThemeMode> themeModeProvider =
    StateProvider<ThemeMode>((Ref ref) {
  final dynamic saved = Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings).get(_themeModeKey)
      : null;
  return ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system;
});
const String _themeModeKey = 'theme_mode';

final FutureProvider<String> _appVersionProvider =
    FutureProvider<String>((Ref ref) async {
  return (await PackageInfo.fromPlatform()).version;
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    this.exportService,
    this.shareFiles,
    super.key,
  });

  final ExportService? exportService;
  final ShareFilesCallback? shareFiles;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late final ExportService _exportService;
  late final ShareFilesCallback _shareFiles;
  int _developerTapCount = 0;
  Timer? _developerTapReset;
  bool _isSyncingNow = false;

  /// A second tap would open a second file picker or sheet.
  bool _isMovingData = false;

  bool _isLookingForUpdate = false;

  Future<void> _lookForUpdate() async {
    setState(() => _isLookingForUpdate = true);
    try {
      await checkForUpdate(context, ref.read(updateServiceProvider));
    } finally {
      if (mounted) setState(() => _isLookingForUpdate = false);
    }
  }

  /// A second prompt would fail and lock the app behind the first one.
  bool _isChangingLock = false;
  late final AnimationController _syncRotationController;

  static const String _githubUrl = 'https://github.com/mvrk33';

  @override
  void initState() {
    super.initState();
    _exportService = widget.exportService ?? const ExportService();
    _shareFiles = widget.shareFiles ??
        (List<XFile> files) =>
            SharePlus.instance.share(ShareParams(files: files));
    _syncRotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void dispose() {
    _developerTapReset?.cancel();
    _syncRotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeMode mode = ref.watch(themeModeProvider);
    final AsyncValue<User?> authState = ref.watch(authStateChangesProvider);
    final SyncService syncService = ref.read(syncServiceProvider);
    final BackupData backup = BackupData(
      events: ref.watch(eventsProvider),
      habits: ref.watch(habitsProvider),
    );
    final String? version = ref.watch(_appVersionProvider).valueOrNull;
    final bool usesGitHub =
        ref.watch(usesGitHubUpdatesProvider).valueOrNull ?? false;
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    final scheme = Theme.of(context).colorScheme;
    final user = authState.value;
    final bool isSignedIn = user != null;

    final LookViews? views = ref.watch(lookViewsProvider);
    final List<Widget> groups = <Widget>[
      _ProfileCard(user: user),
      _SettingsGroup(
        title: 'Cloud sync',
        children: <Widget>[
          _SettingsRow(
            icon: Icons.sync_rounded,
            iconColor: const Color(0xFF43A047),
            turns: _syncRotationController,
            title: 'Cloud Synchronization',
            subtitle: syncService.lastSyncedAt != null
                ? 'Last: ${_formatDate(syncService.lastSyncedAt!)}'
                : 'Keep your data backed up and in sync',
            trailing: _RowButton(
              label: _isSyncingNow ? 'Syncing...' : 'Sync Now',
              onPressed: isSignedIn && !_isSyncingNow
                  ? () => _runSyncNow(syncService)
                  : null,
            ),
          ),
        ],
      ),
      _SettingsGroup(
        title: 'Look',
        children: <Widget>[
          const LookPicker(),
          _SettingsRow(
            title: 'Light or dark',
            trailing: _BrightnessChoice(
              mode: mode,
              onChanged: (ThemeMode mode) {
                ref.read(themeModeProvider.notifier).state = mode;
                Hive.box<dynamic>(HiveBoxes.settings)
                    .put(_themeModeKey, mode.name);
              },
            ),
          ),
        ],
      ),
      // The others have a tab for these.
      if (views != null && !views.pages.contains(LookPage.reminders))
        const _SettingsGroup(
          title: 'Reminders',
          children: <Widget>[_RemindersRow()],
        ),
      _SettingsGroup(
        title: 'Data management',
        children: <Widget>[
          _SettingsRow(
            icon: Icons.download_rounded,
            iconColor: const Color(0xFF1E88E5),
            title: 'Export as JSON',
            subtitle:
                _describeBackup(backup.events.length, backup.habits.length),
            trailing: _RowButton(
              label: 'Export',
              onPressed: backup.isEmpty
                  ? null
                  : () => _export(() =>
                      _exportService.exportJson(backup, security: pinSecurity)),
            ),
          ),
          _SettingsRow(
            icon: Icons.table_chart_outlined,
            iconColor: const Color(0xFF00897B),
            title: 'Export as CSV',
            subtitle: 'For spreadsheets',
            trailing: _RowButton(
              label: 'Export',
              onPressed: backup.isEmpty
                  ? null
                  : () => _export(() => _exportService.exportCsv(backup)),
            ),
          ),
          _SettingsRow(
            icon: Icons.upload_rounded,
            iconColor: const Color(0xFFE53935),
            title: 'Import backup',
            subtitle: 'JSON or CSV files',
            trailing: _RowButton(
              label: 'Import',
              onPressed: () => _import(syncService, pinSecurity),
            ),
          ),
        ],
      ),
      _SettingsGroup(
        title: 'Security',
        children: <Widget>[
          _SettingsRow(
            icon: Icons.lock_outline_rounded,
            iconColor: const Color(0xFF5E35B1),
            title: 'End-to-end encryption',
            subtitle: !isSignedIn
                ? 'Sign in to encrypt your cloud backup'
                : switch (syncService.encryptionStatus) {
                    CloudEncryptionStatus.off =>
                      'Lock your cloud backup with a passphrase',
                    CloudEncryptionStatus.on =>
                      'On. Only you can read your cloud backup',
                    CloudEncryptionStatus.locked =>
                      'Enter your passphrase to sync',
                    CloudEncryptionStatus.missing =>
                      'Removed from your account. Sync is paused',
                  },
            trailing: !isSignedIn
                ? null
                : _RowButton(
                    label: switch (syncService.encryptionStatus) {
                      CloudEncryptionStatus.off => 'Turn on',
                      CloudEncryptionStatus.on => 'Manage',
                      CloudEncryptionStatus.locked => 'Unlock',
                      CloudEncryptionStatus.missing => 'Decide',
                    },
                    onPressed: () async {
                      if (await resolveOtherAccount(context, syncService) &&
                          context.mounted) {
                        await showEncryptionDialog(context, syncService);
                      }
                      if (mounted) setState(() {});
                    },
                  ),
          ),
          _SettingsRow(
            icon: Icons.fingerprint_rounded,
            iconColor: const Color(0xFF1565C0),
            title: 'Biometric Lock',
            subtitle: 'Locks the app. Widgets and notifications '
                'can still show event names',
            trailing: Switch(
              value: pinSecurity.isAppLockEnabled,
              onChanged: (bool value) => _setAppLock(value),
            ),
          ),
        ],
      ),
      _SettingsGroup(
        title: 'About',
        isLast: true,
        children: <Widget>[
          _SettingsRow(
            icon: Icons.info_outline_rounded,
            iconColor: scheme.primary,
            title: 'Version',
            subtitle:
                version == null ? 'Event Counter' : 'Event Counter v$version',
            trailing: !usesGitHub
                ? null
                : _RowButton(
                    label: 'Check now',
                    onPressed: _isLookingForUpdate ? null : _lookForUpdate,
                  ),
          ),
          if (usesGitHub)
            _SettingsRow(
              icon: Icons.system_update_alt_rounded,
              iconColor: const Color(0xFF2E7D32),
              title: 'Look for updates',
              subtitle: 'Asks GitHub about once a day',
              trailing: Switch(
                value: ref.read(updateServiceProvider).isAutomatic,
                onChanged: (bool on) async {
                  await ref.read(updateServiceProvider).setAutomatic(on);
                  if (mounted) setState(() {});
                },
              ),
            ),
          _SettingsRow(
            icon: Icons.privacy_tip_outlined,
            iconColor: const Color(0xFF00796B),
            title: 'Privacy policy',
            subtitle: 'What data the app uses',
            sign: const Icon(Icons.chevron_right_rounded, size: 22),
            onTap: () => openLink(context, privacyPolicyUrl),
          ),
          _SettingsRow(
            icon: Icons.code_rounded,
            iconColor: const Color(0xFF37474F),
            title: 'Open Source',
            subtitle: 'View on GitHub',
            sign: const Icon(Icons.arrow_outward_rounded, size: 18),
            onTap: _openGithub,
          ),
          _SettingsRow(
            icon: Icons.auto_awesome_rounded,
            iconColor: Colors.amber,
            title: 'Developer',
            subtitle: 'Venkata Rajesh Murala',
            sign: const Icon(Icons.favorite_rounded, size: 18),
            onTap: _handleDeveloperTap,
            onLongPress: _openGithub,
          ),
        ],
      ),
    ];
    const String subtitle = 'Preferences & account management';
    if (LookStyle.maybeOf(context) != null) {
      return LookSettingsPage(
        page: LookPage.settings,
        title: 'Settings',
        subtitle: subtitle,
        children: groups,
      );
    }
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          // Stays where it is when the look changes.
          key: const PageStorageKey<String>('settings'),
          physics: const BouncingScrollPhysics(),
          slivers: <Widget>[
            // ── Header ────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Settings',
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1,
                                ),
                          ),
                          Text(
                            subtitle,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color:
                                      scheme.onSurface.withValues(alpha: 0.65),
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.settings_outlined,
                          color: scheme.primary, size: 24),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: groups,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(Future<File> Function() write) async {
    if (_isMovingData) return;
    _isMovingData = true;
    try {
      final File file = await write();
      if (mounted) _showExportOptions(context, file);
    } catch (e) {
      _showExportFailed(e);
    } finally {
      _isMovingData = false;
    }
  }

  void _showExportFailed(Object error) {
    debugPrint('Export failed: $error');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not export. Check that the phone has free '
            'storage and try again.')));
  }

  Future<void> _import(
      SyncService syncService, PinSecurityService pinSecurity) async {
    if (_isMovingData) return;
    _isMovingData = true;
    // Read up front: this screen can be gone by the time the picker or the
    // import finishes.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final EventsNotifier eventsNotifier = ref.read(eventsProvider.notifier);
    final HabitsNotifier habitsNotifier = ref.read(habitsProvider.notifier);
    try {
      final BackupData imported =
          await _exportService.importFromPicker(security: pinSecurity);
      final String leftOut = imported.unreadable == 0
          ? ''
          : ' ${DateHelpers.plural(imported.unreadable, 'item')} left out '
              'because they could not be read. If you edited the '
              'file, keep dates like 2026-12-31.';
      if (imported.isEmpty) {
        messenger.showSnackBar(SnackBar(
            content: Text(leftOut.isNotEmpty
                ? 'Nothing imported.$leftOut'
                : 'No backup selected or unsupported format.')));
        return;
      }
      final int events = await eventsNotifier.importEvents(imported.events);
      final int habits = await habitsNotifier.importHabits(imported.habits);
      unawaited(syncService.synchronize());
      messenger.showSnackBar(
        SnackBar(
          content: Text(
              '${events + habits == 0 ? 'Everything in this backup is already here.' : 'Imported ${_describeBackup(events, habits)}.'}$leftOut'),
        ),
      );
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      debugPrint('Import failed: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not import this file. Please try again.')));
    } finally {
      _isMovingData = false;
    }
  }

  Future<void> _runSyncNow(SyncService syncService) async {
    if (_isSyncingNow) {
      return;
    }

    setState(() {
      _isSyncingNow = true;
    });
    _syncRotationController.repeat();

    try {
      await syncNow(context, syncService);
    } finally {
      if (mounted) {
        _syncRotationController.stop();
        setState(() {
          _isSyncingNow = false;
        });
      }
    }
  }

  String _describeBackup(int events, int habits) {
    return '${DateHelpers.plural(events, 'event')} and '
        '${DateHelpers.plural(habits, 'habit')}';
  }

  String _formatDate(DateTime dt) {
    final d = dt.toLocal();
    return '${d.month}/${d.day} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openGithub() => openLink(context, _githubUrl);

  void _handleDeveloperTap() {
    _developerTapReset?.cancel();
    _developerTapReset = Timer(const Duration(seconds: 5), () {
      _developerTapCount = 0;
    });
    _developerTapCount += 1;

    if (_developerTapCount == 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('✨ You are 3 taps away from the matrix...')),
      );
      return;
    }

    if (_developerTapCount >= 7) {
      _developerTapCount = 0;
      _developerTapReset?.cancel();
      _showDeveloperSpecial();
    }
  }

  void _showDeveloperSpecial() {
    final scheme = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: [
            Icon(Icons.terminal_rounded, color: scheme.primary),
            const SizedBox(width: 12),
            const Text('Dev Protocol 101'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Welcome, Architect.',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            _devInfoRow(Icons.fingerprint, 'Environment', 'Production-Gold'),
            _devInfoRow(Icons.code, 'Engine', 'Flutter 3.22.0'),
            _devInfoRow(Icons.storage, 'Local DB', 'Hive v2.0.1'),
            const SizedBox(height: 16),
            Text(
              '“The best way to predict the future is to invent it.”',
              style: TextStyle(
                fontStyle: FontStyle.italic,
                color: scheme.onSurface.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to Reality'),
          ),
          FilledButton.tonal(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content:
                        Text('Haptic feedback calibration initialized...')),
              );
              HapticFeedback.heavyImpact();
            },
            child: const Text('Initiate Pulse'),
          ),
        ],
      ),
    );
  }

  Widget _devInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.grey),
          const SizedBox(width: 8),
          Text('$label:',
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(width: 4),
          Text(value,
              style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
        ],
      ),
    );
  }

  Future<void> _setAppLock(bool enabled) async {
    if (_isChangingLock) return;
    _isChangingLock = true;
    try {
      await _confirmAppLock(enabled);
    } finally {
      _isChangingLock = false;
    }
  }

  Future<void> _confirmAppLock(bool enabled) async {
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    // Read up front: this screen can be gone by the time the user has answered.
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    final LocalAuthentication localAuth = LocalAuthentication();

    // Without a screen lock there is nothing to confirm with. The app lock must
    // still be possible to turn off then, or it would lock its owner out.
    final bool canAuth = (enabled && await localAuth.canCheckBiometrics) ||
        await localAuth.isDeviceSupported();
    if (enabled || canAuth) {
      if (!canAuth) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Your device does not support biometric/PIN authentication.')),
          );
        }
        return;
      }
      // Also for turning it off: the phone may be in someone else's hands.
      final StateController<bool> confirming =
          ref.read(confirmingIdentityProvider.notifier);
      final StateController<bool> locked = ref.read(appLockedProvider.notifier);
      bool confirmed = false;
      confirming.state = true;
      try {
        confirmed = await localAuth.authenticate(
          localizedReason: enabled
              ? 'Confirm your identity to enable app lock'
              : 'Confirm your identity to turn off app lock',
          persistAcrossBackgrounding: true,
        );
        if (!confirmed) return;
      } on LocalAuthException catch (e) {
        final bool cancelled = e.code == LocalAuthExceptionCode.userCanceled ||
            e.code == LocalAuthExceptionCode.systemCanceled;
        if (!cancelled && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Could not confirm your identity. Check that a screen lock is set up.')),
          );
        }
        return;
      } finally {
        confirming.state = false;
        // Locking was held back meanwhile, so the app may have been left.
        if (!enabled && !confirmed) locked.state = true;
      }
    }

    await pinSecurity.setAppLockEnabled(enabled);
    // The widget's list of events is only for an app without a lock.
    events.refreshOutsideViews();
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(enabled ? 'App lock enabled.' : 'App lock disabled.')),
      );
    }
  }

  Future<void> _showExportOptions(BuildContext context, File file) async {
    if (!mounted) return;
    final filename = file.path.split('/').last;
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Export: $filename',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded),
                title: const Text('Share'),
                subtitle: const Text('Send via email, messaging, etc.'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    await _shareFiles(<XFile>[XFile(file.path)]);
                  } catch (e) {
                    _showExportFailed(e);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.save_rounded),
                title: const Text('Save to device'),
                subtitle: const Text('Choose where to save this backup file'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await _saveToDevice(file);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveToDevice(File sourceFile) async {
    try {
      final String filename = sourceFile.path.split('/').last;
      final Uint8List bytes = await sourceFile.readAsBytes();

      final Uri? saved = await FilePicker.saveFile(
        dialogTitle: 'Save backup file',
        fileName: filename,
        bytes: bytes,
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved backup: $filename')),
        );
      }
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: ${e.message ?? e.code}')),
        );
      }
    } on FileSystemException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Save failed (storage access): ${e.message}. Please pick another location.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    }
  }
}

// ── Helper widgets ──────────────────────────────────────────────────────────

/// Who is signed in, and the way to the account.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final User? user;

  Widget _avatar(BuildContext context, double radius) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final User? user = this.user;
    final String name = user?.displayName ?? '';
    final String photo = user?.photoURL ?? '';
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      backgroundImage: photo.isEmpty ? null : NetworkImage(photo),
      child: photo.isNotEmpty
          ? null
          : Text(
              name.isEmpty ? '👤' : name.characters.first.toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: radius * 0.8,
                fontWeight: FontWeight.bold,
                color: scheme.onPrimaryContainer,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final User? user = this.user;
    final String name = user?.displayName ?? 'Guest User';
    final String account = user == null
        ? 'Local only — tap to sign in'
        : user.email ?? 'Signed in';
    void open() => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AccountScreen()));
    if (LookStyle.maybeOf(context) case final LookStyle style) {
      return LookSection(
        child: LookRow(
          leading: user == null
              ? Icon(Icons.person_outline_rounded, size: 32, color: style.dim)
              : _avatar(context, 20),
          title: name,
          titleStyle: style.heading(
              textStyle:
                  TextStyle(fontSize: 18, height: 1.2, color: style.ink)),
          subtitle: account,
          sign: Icon(Icons.chevron_right_rounded, size: 24, color: style.ink),
          onTap: open,
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.1),
            scheme.primary.withValues(alpha: 0.02),
          ],
        ),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: scheme.primary.withValues(alpha: 0.2)),
                ),
                child: _avatar(context, 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.65),
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 16, color: scheme.onSurface.withValues(alpha: 0.65)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A titled part of the settings: a [LookSection], or a card in the old design.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({
    required this.title,
    required this.children,
    this.isLast = false,
  });

  final String title;
  final List<Widget> children;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    if (LookStyle.maybeOf(context) != null) {
      return LookSection(
        title: title,
        isLast: isLast,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.primary.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.30),
              width: 1,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              for (final (int i, Widget child) in children.indexed) ...<Widget>[
                if (i > 0)
                  Divider(
                    indent: 56,
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A [LookRow], or a row with a coloured icon in the old design.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    this.icon,
    this.iconColor = Colors.grey,
    this.turns,
    required this.title,
    this.subtitle,
    this.trailing,
    this.sign,
    this.onTap,
    this.onLongPress,
  });

  final IconData? icon;
  final Color iconColor;

  /// Turns [icon] while something goes on.
  final Animation<double>? turns;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// Says what a tap on the row does.
  final Icon? sign;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? turns = this.turns;
    Widget turning(Widget icon) =>
        turns == null ? icon : RotationTransition(turns: turns, child: icon);
    if (LookStyle.maybeOf(context) case final LookStyle style) {
      return LookRow(
        leading: icon == null
            ? null
            : turning(Icon(icon, size: 22, color: style.dim)),
        title: title,
        subtitle: subtitle,
        trailing: <Widget>[if (trailing case final Widget trailing) trailing],
        sign: sign,
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: turning(Icon(icon, color: iconColor, size: 18)),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.68),
                          ),
                    ),
                ],
              ),
            ),
            if (trailing ?? sign case final Widget end) ...<Widget>[
              const SizedBox(width: 8),
              end,
            ],
          ],
        ),
      ),
    );
  }
}

class _RowButton extends StatelessWidget {
  const _RowButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => LookStyle.maybeOf(context) != null
      ? LookRowButton(label: label, onPressed: onPressed)
      : OutlinedButton(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: onPressed,
          child: Text(label),
        );
}

/// Light, as the phone, or dark.
class _BrightnessChoice extends StatelessWidget {
  const _BrightnessChoice({required this.mode, required this.onChanged});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final LookStyle? style = LookStyle.maybeOf(context);
    return SegmentedButton<ThemeMode>(
      selected: <ThemeMode>{mode},
      onSelectionChanged: (Set<ThemeMode> value) => onChanged(value.first),
      segments: <ButtonSegment<ThemeMode>>[
        for (final (ThemeMode mode, IconData icon, String label)
            in const <(ThemeMode, IconData, String)>[
          (ThemeMode.light, Icons.light_mode_rounded, 'Light'),
          (ThemeMode.system, Icons.brightness_auto_rounded, 'As the phone'),
          (ThemeMode.dark, Icons.dark_mode_rounded, 'Dark'),
        ])
          ButtonSegment<ThemeMode>(
            value: mode,
            icon: Icon(icon, size: style == null ? 16 : 20),
            tooltip: label,
          ),
      ],
      showSelectedIcon: false,
      style: style == null
          ? SegmentedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 4),
            )
          : SegmentedButton.styleFrom(
              // 50 x 48 each. There is no other way to the width.
              visualDensity: const VisualDensity(horizontal: -3.5),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: style.card,
              foregroundColor: style.ink,
              selectedBackgroundColor: style.accent,
              selectedForegroundColor: style.onAccent,
              side: style.edge,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(style.buttonRadius)),
            ),
    );
  }
}

/// Says how the reminders are set, and opens their page.
class _RemindersRow extends ConsumerStatefulWidget {
  const _RemindersRow();

  @override
  ConsumerState<_RemindersRow> createState() => _RemindersRowState();
}

class _RemindersRowState extends ConsumerState<_RemindersRow> {
  late final AppLifecycleListener _listener;
  bool _isAllowed = true;

  @override
  void initState() {
    super.initState();
    // The permission may have been changed in the settings of the phone.
    _listener = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    bool isAllowed = true;
    try {
      isAllowed = await ref
          .read(notificationServiceProvider)
          .hasNotificationPermission();
    } on Exception catch (error) {
      debugPrint('The permission for notifications is not known: $error');
    }
    if (mounted) setState(() => _isAllowed = isAllowed);
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
    );
    if (mounted) await _refresh();
  }

  String get _summary {
    if (!_isAllowed) return 'Notifications are off';
    final NotificationService service = ref.read(notificationServiceProvider);
    String at(int? minute) => minute == null
        ? 'off'
        : 'at ${TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context)}';
    // Not "all off": those of the events are set with each event.
    return 'Habits ${at(service.habitReminderMinute)}, '
        'mornings ${at(service.isMorningReminderOn ? 8 * 60 : null)}';
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsRow(
      icon: Icons.notifications_none_rounded,
      title: 'Daily reminders',
      subtitle: _summary,
      sign: const Icon(Icons.chevron_right_rounded, size: 22),
      onTap: _open,
    );
  }
}
