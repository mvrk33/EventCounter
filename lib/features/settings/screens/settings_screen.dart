import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../../core/sync_service.dart';
import '../../events/providers/events_provider.dart';
import '../../events/services/export_service.dart';
import '../../folders/providers/folders_provider.dart';
import '../../looks/look_board.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/care_list_page.dart';
import '../../looks/pages/folder_form_page.dart';
import '../../looks/pages/folder_order_page.dart';
import '../../looks/pages/look_colours_page.dart';
import '../../looks/pages/look_parts.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';
import '../../updates/update_dialog.dart';
import '../../updates/update_service.dart';
import '../last_synced.dart';
import '../widgets/encryption_dialogs.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/sync_paused_banner.dart';
import 'about_screen.dart';
import 'account_screen.dart';
import 'files_screen.dart';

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

  @override
  Widget build(BuildContext context) {
    final AsyncValue<User?> authState = ref.watch(authStateChangesProvider);
    final SyncService syncService = ref.read(syncServiceProvider);
    final String? version = ref.watch(_appVersionProvider).valueOrNull;
    final bool usesGitHub =
        ref.watch(usesGitHubUpdatesProvider).valueOrNull ?? false;
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    final user = authState.value;
    final bool isSignedIn = user != null;

    void open(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    // Why nothing is backed up, or null.
    String? pause() => !SyncPausedBanner.isPaused(syncService)
        ? null
        : syncService.hasOtherAccountData
            ? 'Paused. This phone has items from another account'
            : syncService.encryptionStatus == CloudEncryptionStatus.missing
                ? 'Paused. Its key is gone from your account'
                : 'Paused. It needs your passphrase';
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Settings',
      subtitle: 'Backup, look and safety',
      children: <Widget>[
        _whenSyncChanges(
          () => SettingsCard(
            picture: 'cloud',
            title: isSignedIn ? 'Cloud backup' : 'Keep your events safe',
            subtitle: !isSignedIn
                ? 'Everything is only on this phone. Sign in to back it up'
                : pause() ?? lastSyncedText(context, syncService.lastSyncedAt),
            isDone: isSignedIn &&
                pause() == null &&
                syncService.lastSyncedAt != null,
            onTap: () => open(const AccountScreen()),
          ),
        ),
        SettingsShortcuts(
          children: <SettingsShortcut>[
            SettingsShortcut(
              picture: 'contrast',
              label: 'Look',
              spoken: 'Look and colours',
              onTap: () => open(const LookColoursPage()),
            ),
            SettingsShortcut(
              picture: 'home',
              label: 'Folders',
              // There is nothing to order yet.
              onTap: () => open(ref.read(foldersProvider).isEmpty
                  ? const FolderFormPage()
                  : const FolderOrderPage()),
            ),
            SettingsShortcut(
              picture: 'bell',
              label: 'Reminders',
              spoken: 'All reminders',
              onTap: () => open(const CareListPage()),
            ),
          ],
        ),
        SettingsGroup(
          title: 'Events',
          children: <Widget>[
            SettingsTile.toggle(
              picture: 'calendar',
              title: 'Count in months',
              subtitle: 'And years, instead of days',
              isOn: ref.watch(countsInMonthsProvider),
              onChanged: (bool on) => setCountsInMonths(ref, on),
            ),
            if (ref.watch(moneyProvider)
                case MoneyState(isThere: true, :final bool shares))
              if (shares)
                SettingsTile.toggle(
                  picture: 'wallet',
                  title: 'Spendlight',
                  subtitle: 'Bills, loans and goals among your events',
                  isOn: ref.watch(showsMoneyDatesProvider),
                  onChanged: (bool on) => setShowsMoneyDates(ref, on),
                )
              else
                SettingsTile(
                  picture: 'wallet',
                  title: 'Spendlight',
                  subtitle: 'To see bills here, allow it there: More > '
                      'Event Counter',
                  leavesApp: true,
                  onTap: () => askSpendlight(
                      context, (MoneyLink link) => link.start()),
                ),
          ],
        ),
        SettingsGroup(
          title: 'Privacy and data',
          children: <Widget>[
            SettingsTile.toggle(
              picture: 'lock',
              title: 'App lock',
              subtitle: 'Widgets and notifications can still show event names',
              isOn: pinSecurity.isAppLockEnabled,
              onChanged: _setAppLock,
            ),
            _whenSyncChanges(
              () => SettingsTile(
                picture: 'shield',
                title: 'End-to-end encryption',
                subtitle: !isSignedIn
                    ? 'Sign in to encrypt your cloud backup'
                    : syncService.encryptionStatus.pausesSync
                        ? switch (syncService.encryptionStatus) {
                            CloudEncryptionStatus.missing =>
                              'Removed from your account. Sync is paused',
                            _ => 'Enter your passphrase to sync',
                          }
                        : null,
                value: !isSignedIn
                    ? 'Off'
                    : switch (syncService.encryptionStatus) {
                        CloudEncryptionStatus.off => 'Off',
                        CloudEncryptionStatus.on => 'On',
                        CloudEncryptionStatus.locked => 'Unlock',
                        CloudEncryptionStatus.missing => 'Decide',
                      },
                onTap: !isSignedIn
                    ? () => open(const AccountScreen())
                    : () async {
                        if (await resolveOtherAccount(context, syncService) &&
                            context.mounted) {
                          await showEncryptionDialog(context, syncService);
                        }
                        if (mounted) setState(() {});
                      },
              ),
            ),
            SettingsTile(
              picture: 'download',
              title: 'Backup files',
              subtitle: 'Export and import',
              onTap: () => open(FilesScreen(
                  exportService: widget.exportService,
                  shareFiles: widget.shareFiles)),
            ),
          ],
        ),
        SettingsGroup(
          children: <Widget>[
            if (usesGitHub)
              SettingsTile(
                picture: 'repeat',
                title: 'Updates',
                subtitle: _isLookingForUpdate
                    ? 'Looking for an update…'
                    : 'Check now',
                value: version,
                onTap: _isLookingForUpdate ? null : _lookForUpdate,
              ),
            SettingsTile(
              picture: 'info',
              title: 'About',
              value: usesGitHub ? null : version,
              onTap: () => open(AboutScreen(updates: usesGitHub ? _updates : null)),
            ),
          ],
        ),
        LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 0, 36, 20),
            child: Text(
              'No ads and no tracking. What you enter stays on this phone, '
              'unless you back it up.',
              textAlign: TextAlign.center,
              style: LookStyle.of(context).body(
                  textStyle: TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: LookStyle.of(context).dim)),
            ),
          ),
        ),
      ],
    );
  }

  /// A sync can end, or stop for want of the passphrase, while this is open.
  Widget _whenSyncChanges(Widget Function() build) =>
      ValueListenableBuilder<Box<dynamic>>(
        valueListenable: Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
        builder: (_, __, ___) => build(),
      );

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
}
