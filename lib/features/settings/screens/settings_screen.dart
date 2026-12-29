import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../../shared/utils/links.dart';
import '../../care/providers/care_provider.dart';
import '../../events/providers/events_provider.dart';
import '../../events/services/export_service.dart';
import '../../folders/providers/folders_provider.dart';
import '../../habits/providers/habits_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_colours_page.dart';
import '../../looks/pages/look_parts.dart';
import '../../updates/update_dialog.dart';
import '../../updates/update_service.dart';
import '../widgets/encryption_dialogs.dart';
import '../widgets/sync_paused_banner.dart';
import 'account_screen.dart';

typedef ShareFilesCallback = Future<void> Function(List<XFile> files);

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

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final ExportService _exportService;
  late final ShareFilesCallback _shareFiles;

  /// A second tap would open a second file picker or sheet.
  bool _isMovingData = false;

  bool _isLookingForUpdate = false;

  UpdateService get _updates => ref.read(updateServiceProvider);

  Future<void> _lookForUpdate() async {
    setState(() => _isLookingForUpdate = true);
    try {
      await checkForUpdate(context, _updates);
    } finally {
      if (mounted) setState(() => _isLookingForUpdate = false);
    }
  }

  /// A second prompt would fail and lock the app behind the first one.
  bool _isChangingLock = false;

  static const String _developerUrl = 'https://github.com/mvrk33';
  static const String _sourceUrl = '$_developerUrl/EventCounter';

  @override
  void initState() {
    super.initState();
    _exportService = widget.exportService ?? const ExportService();
    _shareFiles = widget.shareFiles ??
        (List<XFile> files) =>
            SharePlus.instance.share(ShareParams(files: files));
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<User?> authState = ref.watch(authStateChangesProvider);
    final SyncService syncService = ref.read(syncServiceProvider);
    final BackupData backup = BackupData(
      events: ref.watch(eventsProvider),
      habits: ref.watch(habitsProvider),
      folders: ref.watch(foldersProvider),
      care: ref.watch(careProvider),
    );
    final String? version = ref.watch(_appVersionProvider).valueOrNull;
    final bool usesGitHub =
        ref.watch(usesGitHubUpdatesProvider).valueOrNull ?? false;
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    final user = authState.value;
    final bool isSignedIn = user != null;

    final List<Widget> groups = <Widget>[
      _ProfileCard(user: user),
      _SettingsGroup(
        title: 'Cloud backup',
        children: <Widget>[
          _whenSyncChanges(
              () => SyncRow(sync: syncService, isSignedIn: isSignedIn)),
        ],
      ),
      const LookColoursRow(),
      _SettingsGroup(
        title: 'Your data',
        children: <Widget>[
          _SettingsRow(
            icon: Icons.download_rounded,
            title: 'Export as JSON',
            subtitle: _describeBackup(backup.events.length,
                backup.habits.length, backup.folders.length, backup.care.length),
            trailing: LookRowButton(
              label: 'Export',
              onPressed: backup.isEmpty
                  ? null
                  : () => _export(() =>
                      _exportService.exportJson(backup, security: pinSecurity)),
            ),
          ),
          _SettingsRow(
            icon: Icons.table_chart_outlined,
            title: 'Export as CSV',
            subtitle: 'For spreadsheets',
            trailing: LookRowButton(
              label: 'Export',
              onPressed: backup.isEmpty
                  ? null
                  : () => _export(() => _exportService.exportCsv(backup)),
            ),
          ),
          _SettingsRow(
            icon: Icons.upload_rounded,
            title: 'Import backup',
            subtitle: 'JSON or CSV files',
            trailing: LookRowButton(
              label: 'Import',
              onPressed: () => _import(syncService, pinSecurity),
            ),
          ),
        ],
      ),
      _SettingsGroup(
        title: 'Security',
        children: <Widget>[
          _whenSyncChanges(
            () => _SettingsRow(
              icon: Icons.lock_outline_rounded,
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
                  : LookRowButton(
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
          ),
          _SettingsRow(
            icon: Icons.fingerprint_rounded,
            title: 'App lock',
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
            title: 'Version',
            subtitle:
                version == null ? 'Event Counter' : 'Event Counter v$version',
            trailing: !usesGitHub
                ? null
                : LookRowButton(
                    label: 'Check now',
                    onPressed: _isLookingForUpdate ? null : _lookForUpdate,
                  ),
          ),
          if (usesGitHub)
            _SettingsRow(
              icon: Icons.system_update_alt_rounded,
              title: 'Look for updates',
              subtitle: 'Asks GitHub about once a day',
              trailing: ValueListenableBuilder<Box<dynamic>>(
                valueListenable: _updates.automaticChanges,
                builder: (_, __, ___) => Switch(
                  value: _updates.isAutomatic,
                  onChanged: (bool on) => _updates.setAutomatic(on),
                ),
              ),
            ),
          _SettingsRow(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy policy',
            subtitle: 'What data the app uses',
            sign: const Icon(Icons.chevron_right_rounded, size: 22),
            onTap: () => openLink(context, privacyPolicyUrl),
          ),
          _SettingsRow(
            icon: Icons.code_rounded,
            title: 'Source code',
            subtitle: 'View on GitHub',
            sign: const Icon(Icons.arrow_outward_rounded, size: 18),
            onTap: () => openLink(context, _sourceUrl),
          ),
          _SettingsRow(
            icon: Icons.person_outline_rounded,
            title: 'Developer',
            subtitle: 'Venkata Rajesh Murala',
            sign: const Icon(Icons.arrow_outward_rounded, size: 18),
            onTap: () => openLink(context, _developerUrl),
          ),
        ],
      ),
    ];
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Settings',
      subtitle: 'Account, backup and safety',
      children: groups,
    );
  }

  /// A sync can end, or stop for want of the passphrase, while this is open.
  Widget _whenSyncChanges(Widget Function() build) =>
      ValueListenableBuilder<Box<dynamic>>(
        valueListenable: Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
        builder: (_, __, ___) => build(),
      );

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
    final CareNotifier careNotifier = ref.read(careProvider.notifier);
    try {
      final BackupData? imported =
          await _exportService.importFromPicker(security: pinSecurity);
      if (imported == null) return;
      final String leftOut = imported.unreadable == 0
          ? ''
          : ' ${DateHelpers.plural(imported.unreadable, 'item')} left out '
              'because they could not be read. If you edited the '
              'file, keep dates like 2026-12-31.';
      if (imported.isEmpty) {
        messenger.showSnackBar(SnackBar(
            content: Text(leftOut.isNotEmpty
                ? 'Nothing imported.$leftOut'
                : 'This file is not a backup of Event Counter.')));
        return;
      }
      // First, so that events are never shown outside of their folder.
      final int folders = await foldersNotifier.importFolders(imported.folders);
      final int events = await eventsNotifier.importEvents(imported.events);
      final int care = await careNotifier.importTasks(imported.care);
      final int habits = await habitsNotifier.importHabits(imported.habits);
      // Otherwise it is uploaded once the user has said what happens to the
      // backup in the cloud.
      if (syncService.hasCompletedRestoreScreen) {
        unawaited(syncService.synchronize());
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
              '${events + habits + folders + care == 0 ? 'Nothing to import. What is on this phone is the same or newer.' : 'Imported ${_describeBackup(events, habits, folders, care)}.'}$leftOut'),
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

  String _describeBackup(int events, int habits, int folders, int care) {
    final List<String> parts = <String>[
      DateHelpers.plural(events, 'event'),
      DateHelpers.plural(habits, 'habit'),
      if (folders > 0) DateHelpers.plural(folders, 'folder'),
      if (care > 0) DateHelpers.plural(care, 'reminder'),
    ];
    return '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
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
                    'Set up a screen lock in the settings of your phone first.')),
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
                Text(enabled ? 'App lock is on.' : 'App lock is off.')),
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
    } catch (e) {
      debugPrint('Saving the backup failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save the file. Try again, or choose '
                'another place.')));
      }
    }
  }
}

// ── Helper widgets ──────────────────────────────────────────────────────────

/// Who is signed in, and the way to the account.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final User? user;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final User? user = this.user;
    return LookSection(
      child: LookRow(
        leading: user == null
            ? Icon(Icons.person_outline_rounded, size: 22, color: style.dim)
            : AccountPicture(user, radius: 20),
        title: user?.displayName ?? user?.email ?? 'Not signed in',
        titleStyle: style.heading(
            textStyle: TextStyle(fontSize: 18, height: 1.2, color: style.ink)),
        subtitle: user == null
            ? 'Everything is only on this phone. Tap to sign in'
            : user.displayName == null ? 'Signed in' : user.email ?? 'Signed in',
        sign: Icon(Icons.chevron_right_rounded, size: 24, color: style.ink),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AccountScreen())),
      ),
    );
  }
}

/// A titled part of the settings.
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
    return LookSection(
      title: title,
      isLast: isLast,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// A [LookRow] with one button or switch.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.sign,
    this.onTap,
  });

  final IconData? icon;

  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// Says what a tap on the row does.
  final Icon? sign;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LookRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: <Widget>[if (trailing case final Widget trailing) trailing],
      sign: sign,
      onTap: onTap,
    );
  }
}
