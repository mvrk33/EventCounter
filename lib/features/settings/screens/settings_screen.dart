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
import '../../folders/providers/folders_provider.dart';
import '../../habits/providers/habits_provider.dart';
import '../../looks/look.dart';
import '../../updates/update_dialog.dart';
import '../../updates/update_service.dart';
import '../../looks/look_picker.dart';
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
      folders: ref.watch(foldersProvider),
    );
    final String? version = ref.watch(_appVersionProvider).valueOrNull;
    final bool usesGitHub =
        ref.watch(usesGitHubUpdatesProvider).valueOrNull ?? false;
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    final scheme = Theme.of(context).colorScheme;
    final user = authState.value;
    final bool isSignedIn = user != null;

    final bool isClassic = ref.watch(lookProvider).views == null;
    return Scaffold(
      // The other looks have a page colour of their own.
      backgroundColor: isClassic ? null : Colors.transparent,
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
                                  fontWeight:
                                      isClassic ? FontWeight.w900 : null,
                                  letterSpacing: isClassic ? -1 : null,
                                ),
                          ),
                          Text(
                            'Preferences & account management',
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
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // ── Profile card ───────────────────────────────────────
                    Container(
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
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.1),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const AccountScreen()),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: scheme.primary
                                          .withValues(alpha: 0.2)),
                                ),
                                child: CircleAvatar(
                                  radius: 30,
                                  backgroundColor: scheme.primaryContainer,
                                  backgroundImage: user?.photoURL != null &&
                                          user!.photoURL!.isNotEmpty
                                      ? NetworkImage(user.photoURL!)
                                      : null,
                                  child: user?.photoURL == null ||
                                          user!.photoURL!.isEmpty
                                      ? Text(
                                          user?.displayName?.isNotEmpty == true
                                              ? user!
                                                  .displayName!.characters.first
                                                  .toUpperCase()
                                              : '👤',
                                          style: TextStyle(
                                            fontSize:
                                                user?.displayName?.isNotEmpty ==
                                                        true
                                                    ? 24
                                                    : 26,
                                            fontWeight: FontWeight.bold,
                                            color: scheme.onPrimaryContainer,
                                            fontFamily: 'sans-serif',
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      user?.displayName ?? 'Guest User',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            color: scheme.onSurface,
                                            fontWeight: isClassic
                                                ? FontWeight.w800
                                                : null,
                                            letterSpacing: -0.5,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isSignedIn
                                          ? user.email ?? 'Signed in'
                                          : 'Local only — tap to sign in',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: scheme.onSurface
                                                .withValues(alpha: 0.65),
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.arrow_forward_ios_rounded,
                                  size: 16,
                                  color:
                                      scheme.onSurface.withValues(alpha: 0.65)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    const _SectionHeader(label: 'CLOUD SYNC'),
                    const SizedBox(height: 12),
                    _SettingsGroup(
                      children: <Widget>[
                        _SettingsRow(
                          icon: Icons.sync_rounded,
                          iconColor: const Color(0xFF43A047),
                          title: 'Cloud Synchronization',
                          subtitle: syncService.lastSyncedAt != null
                              ? 'Last: ${_formatDate(syncService.lastSyncedAt!)}'
                              : 'Keep your data backed up and in sync',
                        ),
                        _SettingsDivider(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                          child: _buildSyncNowButton(
                            scheme: scheme,
                            isSignedIn: isSignedIn,
                            syncService: syncService,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    const _SectionHeader(label: 'LOOK'),
                    const SizedBox(height: 12),
                    _SettingsGroup(
                      children: <Widget>[
                        const LookPicker(),
                        _SettingsDivider(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Row(
                            children: <Widget>[
                              _IconBox(
                                icon: Icons.palette_rounded,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Light or dark',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                              SegmentedButton<ThemeMode>(
                                selected: <ThemeMode>{mode},
                                onSelectionChanged: (Set<ThemeMode> value) {
                                  ref.read(themeModeProvider.notifier).state =
                                      value.first;
                                  Hive.box<dynamic>(HiveBoxes.settings)
                                      .put(_themeModeKey, value.first.name);
                                },
                                segments: const <ButtonSegment<ThemeMode>>[
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.light,
                                    icon: Icon(Icons.light_mode_rounded,
                                        size: 16),
                                  ),
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.system,
                                    icon: Icon(Icons.brightness_auto_rounded,
                                        size: 16),
                                  ),
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.dark,
                                    icon:
                                        Icon(Icons.dark_mode_rounded, size: 16),
                                  ),
                                ],
                                showSelectedIcon: false,
                                style: SegmentedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // The classic design has a tab for these.
                    if (!isClassic) ...<Widget>[
                      const _SectionHeader(label: 'REMINDERS'),
                      const SizedBox(height: 12),
                      const _SettingsGroup(
                        children: <Widget>[_RemindersRow()],
                      ),
                      const SizedBox(height: 24),
                    ],
                    const _SectionHeader(label: 'DATA MANAGEMENT'),
                    const SizedBox(height: 12),
                    _SettingsGroup(
                      children: <Widget>[
                        _SettingsRow(
                          icon: Icons.upload_file_rounded,
                          iconColor: const Color(0xFF1E88E5),
                          title: 'Export as JSON',
                          subtitle: _describeBackup(
                              backup.events.length,
                              backup.habits.length, backup.folders.length),
                          trailing: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: backup.isEmpty
                                ? null
                                : () => _export(() => _exportService
                                    .exportJson(backup, security: pinSecurity)),
                            child: const Text('Export'),
                          ),
                        ),
                        _SettingsDivider(),
                        _SettingsRow(
                          icon: Icons.table_chart_rounded,
                          iconColor: const Color(0xFF00897B),
                          title: 'Export as CSV',
                          subtitle: 'For spreadsheets',
                          trailing: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: backup.isEmpty
                                ? null
                                : () => _export(
                                    () => _exportService.exportCsv(backup)),
                            child: const Text('Export'),
                          ),
                        ),
                        _SettingsDivider(),
                        _SettingsRow(
                          icon: Icons.download_rounded,
                          iconColor: const Color(0xFFE53935),
                          title: 'Import backup',
                          subtitle: 'JSON or CSV files',
                          trailing: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _import(syncService, pinSecurity),
                            child: const Text('Import'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    const _SectionHeader(label: 'SECURITY'),
                    const SizedBox(height: 12),
                    _SettingsGroup(
                      children: <Widget>[
                        _SettingsRow(
                          icon: Icons.lock_rounded,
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
                              : OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  onPressed: () async {
                                    if (await resolveOtherAccount(
                                            context, syncService) &&
                                        context.mounted) {
                                      await showEncryptionDialog(
                                          context, syncService);
                                    }
                                    if (mounted) setState(() {});
                                  },
                                  child: Text(
                                      switch (syncService.encryptionStatus) {
                                    CloudEncryptionStatus.off => 'Turn on',
                                    CloudEncryptionStatus.on => 'Manage',
                                    CloudEncryptionStatus.locked => 'Unlock',
                                    CloudEncryptionStatus.missing => 'Decide',
                                  }),
                                ),
                        ),
                        _SettingsDivider(),
                        _SettingsRow(
                          icon: Icons.fingerprint_rounded,
                          iconColor: const Color(0xFF1565C0),
                          title: 'Biometric Lock',
                          subtitle: 'Locks the app. Widgets and notifications '
                              'can still show event names',
                          trailing: Transform.scale(
                            scale: 0.8,
                            child: Switch(
                              value: pinSecurity.isAppLockEnabled,
                              onChanged: (bool value) => _setAppLock(value),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    const _SectionHeader(label: 'ABOUT'),
                    const SizedBox(height: 12),
                    _SettingsGroup(
                      children: <Widget>[
                        _SettingsRow(
                          icon: Icons.info_outline_rounded,
                          iconColor: scheme.primary,
                          title: 'Version',
                          subtitle: version == null
                              ? 'Event Counter'
                              : 'Event Counter v$version',
                          trailing: !usesGitHub
                              ? null
                              : OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  onPressed: _isLookingForUpdate
                                      ? null
                                      : _lookForUpdate,
                                  child: const Text('Check now'),
                                ),
                        ),
                        _SettingsDivider(),
                        if (usesGitHub) ...<Widget>[
                          _SettingsRow(
                            icon: Icons.system_update_rounded,
                            iconColor: const Color(0xFF2E7D32),
                            title: 'Look for updates',
                            subtitle: 'Asks GitHub about once a day',
                            trailing: Transform.scale(
                              scale: 0.8,
                              child: Switch(
                                value: ref
                                    .read(updateServiceProvider)
                                    .isAutomatic,
                                onChanged: (bool on) async {
                                  await ref
                                      .read(updateServiceProvider)
                                      .setAutomatic(on);
                                  if (mounted) setState(() {});
                                },
                              ),
                            ),
                          ),
                          _SettingsDivider(),
                        ],
                        InkWell(
                          onTap: () => openLink(context, privacyPolicyUrl),
                          child: _SettingsRow(
                            icon: Icons.privacy_tip_outlined,
                            iconColor: const Color(0xFF00796B),
                            title: 'Privacy policy',
                            subtitle: 'What data the app uses',
                            trailing: Icon(Icons.arrow_outward_rounded,
                                size: 14,
                                color:
                                    scheme.onSurface.withValues(alpha: 0.65)),
                          ),
                        ),
                        _SettingsDivider(),
                        InkWell(
                          onTap: _openGithub,
                          child: _SettingsRow(
                            icon: Icons.code_rounded,
                            iconColor: const Color(0xFF37474F),
                            title: 'Open Source',
                            subtitle: 'View on GitHub',
                            trailing: Icon(Icons.arrow_outward_rounded,
                                size: 14,
                                color:
                                    scheme.onSurface.withValues(alpha: 0.65)),
                          ),
                        ),
                        _SettingsDivider(),
                        InkWell(
                          onTap: _handleDeveloperTap,
                          onLongPress: _openGithub,
                          child: _SettingsRow(
                            icon: Icons.auto_awesome_rounded,
                            iconColor: Colors.amber,
                            title: 'Developer',
                            subtitle: 'Venkata Rajesh Murala',
                            trailing: Icon(Icons.favorite_rounded,
                                size: 14,
                                color: Colors.red.withValues(alpha: 0.4)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 48),
                  ],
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
    final FoldersNotifier foldersNotifier = ref.read(foldersProvider.notifier);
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
      // First, so that events are never shown outside of their folder.
      final int folders = await foldersNotifier.importFolders(imported.folders);
      final int events = await eventsNotifier.importEvents(imported.events);
      final int habits = await habitsNotifier.importHabits(imported.habits);
      unawaited(syncService.synchronize());
      messenger.showSnackBar(
        SnackBar(
          content: Text(
              '${events + habits + folders == 0 ? 'Everything in this backup is already here.' : 'Imported ${_describeBackup(events, habits, folders)}.'}$leftOut'),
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

  Widget _buildSyncNowButton({
    required ColorScheme scheme,
    required bool isSignedIn,
    required SyncService syncService,
  }) {
    final bool isDisabled = !isSignedIn || _isSyncingNow;
    final Color borderColor = _isSyncingNow
        ? scheme.primary
        : scheme.outlineVariant.withValues(alpha: 0.35);

    return GestureDetector(
      onTap: isDisabled ? null : () => _runSyncNow(syncService),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Column(
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                RotationTransition(
                  turns: _syncRotationController,
                  child: Icon(
                    Icons.sync_rounded,
                    size: 20,
                    color: !isSignedIn
                        ? scheme.onSurface.withValues(alpha: 0.65)
                        : _isSyncingNow
                            ? scheme.primary
                            : scheme.onSurface,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _isSyncingNow ? 'Syncing...' : 'Sync Now',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: !isSignedIn
                            ? scheme.onSurface.withValues(alpha: 0.65)
                            : _isSyncingNow
                                ? scheme.primary
                                : scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
            if (_isSyncingNow) ...<Widget>[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 4,
                  backgroundColor: scheme.primary.withValues(alpha: 0.12),
                  color: scheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _describeBackup(int events, int habits, int folders) {
    final String eventsText = DateHelpers.plural(events, 'event');
    final String habitsText = DateHelpers.plural(habits, 'habit');
    return folders == 0
        ? '$eventsText and $habitsText'
        : '$eventsText, $habitsText and ${DateHelpers.plural(folders, 'folder')}';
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: <Widget>[
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.primary.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
          ),
        ],
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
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
      child: Column(children: children),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Divider(
      indent: 56,
      endIndent: 0,
      height: 1,
      color:
          Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          _IconBox(icon: icon, color: iconColor),
          const SizedBox(width: 12),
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
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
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
    return InkWell(
      onTap: _open,
      child: _SettingsRow(
        icon: Icons.notifications_rounded,
        iconColor: Theme.of(context).colorScheme.primary,
        title: 'Reminders',
        subtitle: _summary,
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }
}

// End of file
