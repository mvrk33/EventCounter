import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../../core/sync_service.dart';
import '../../auth/change_app_lock.dart';
import '../../events/services/export_service.dart';
import '../../folders/providers/folders_provider.dart';
import '../../looks/look_board.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/care_list_page.dart';
import '../../looks/pages/count_in_sheet.dart';
import '../../looks/pages/folder_form_page.dart';
import '../../looks/pages/folder_order_page.dart';
import '../../looks/pages/look_colours_page.dart';
import '../../looks/pages/look_parts.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';
import '../../special/pages/special_settings_page.dart';
import '../../updates/update_flow.dart';
import '../../updates/update_service.dart';
import '../../widgets/home_screen.dart';
import '../../widgets/widgets_page.dart';
import '../last_synced.dart';
import '../widgets/encryption_dialogs.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/sync_paused_banner.dart';
import 'about_screen.dart';
import 'account_screen.dart';
import 'files_screen.dart';
import 'notification_times_screen.dart';
import 'updates_screen.dart';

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
              picture: 'artist_palette',
              label: 'Look',
              spoken: 'Theme and colours',
              onTap: () => open(const LookColoursPage()),
            ),
            SettingsShortcut(
              picture: 'house',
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
            SettingsTile(
              picture: 'spiral_calendar',
              title: 'Count in',
              subtitle: ref.watch(countInProvider).label,
              onTap: () => showCountInSheet(context),
            ),
            SettingsTile(
              picture: 'bell',
              title: 'Notifications',
              subtitle: 'Events, reminders, habits and the morning',
              onTap: () => open(const NotificationTimesScreen()),
            ),
            if (ref.watch(homeScreenProvider).isSupported)
              SettingsTile(
                picture: 'mobile_phone',
                title: 'Widgets',
                subtitle: 'For your home screen: see them and add them',
                onTap: () => open(const WidgetsPage()),
              ),
            SettingsTile(
              picture: 'sparkles',
              title: 'What makes a day special',
              subtitle: 'Festivals, the sky, people and history',
              onTap: () => open(const SpecialSettingsPage()),
            ),
            if (ref.watch(moneyProvider)
                case MoneyState(isThere: true, :final bool shares))
              if (shares)
                SettingsTile.toggle(
                  picture: 'coin',
                  title: 'Spendlight',
                  subtitle: 'Bills, loans and goals among your events',
                  isOn: ref.watch(showsMoneyDatesProvider),
                  onChanged: (bool on) => setShowsMoneyDates(ref, on),
                )
              else
                SettingsTile(
                  picture: 'coin',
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
              picture: 'locked',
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
              picture: 'inbox_tray',
              title: 'Backup and files',
              subtitle: 'Save, restore, import and export',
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
                picture: 'counterclockwise_arrows_button',
                title: 'Updates',
                value: ref.watch(updateFlowProvider
                        .select((UpdateFlow flow) => flow.update != null))
                    ? 'New version'
                    : version,
                onTap: version == null
                    ? null
                    : () => open(UpdatesScreen(version: version)),
              ),
            SettingsTile(
              picture: 'information',
              title: 'About',
              value: usesGitHub ? null : version,
              onTap: () => open(const AboutScreen()),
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
      if (!await changeAppLock(context, enabled) || !mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(enabled ? 'App lock is on.' : 'App lock is off.')));
    } catch (error) {
      debugPrint('Changing the app lock failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('The app lock could not be changed. Please try '
                'again.')));
      }
    } finally {
      _isChangingLock = false;
    }
  }
}
