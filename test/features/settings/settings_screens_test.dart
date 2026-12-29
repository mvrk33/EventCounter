import 'dart:async';
import 'dart:io';

import 'package:event_counter/app/app.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/export_service.dart';
import 'package:event_counter/features/looks/pages/folder_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_order_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/settings/screens/account_screen.dart';
import 'package:event_counter/features/settings/screens/files_screen.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:event_counter/features/settings/widgets/settings_tiles.dart';
import 'package:event_counter/features/settings/widgets/sync_paused_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show event, folder;
import '../classic_app.dart';

class _TestExport extends ExportService {
  final Completer<File> exported = Completer<File>();
  final Completer<BackupData?> imported = Completer<BackupData?>();
  int calls = 0;

  @override
  Future<File> exportJson(BackupData data,
      {PinSecurityService? security, String? passphraseForBackup}) {
    calls++;
    return exported.future;
  }

  @override
  Future<BackupData?> importFromPicker(
      {PinSecurityService? security, String? passphraseForRestore}) {
    calls++;
    return imported.future;
  }
}

/// The phone's own prompt, answered by the test.
class _TestPrompt extends LocalAuthPlatform {
  final Completer<bool> answer = Completer<bool>();

  @override
  Future<bool> deviceSupportsBiometrics() async => true;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) =>
      answer.future;
}

class _UserWithPhoto extends TestUser {
  @override
  String? get photoURL => 'https://example.com/photo.png';
}

class _SyncWithBackup extends TestSync {
  _SyncWithBackup(super.auth);

  @override
  Future<CloudBackupSummary> getCloudBackupSummary() async =>
      const CloudBackupSummary(eventsCount: 1, habitsCount: 0);
}

/// Unlocking works, and then the key turns out to be gone if [losesKey].
class _LockedSync extends TestSync {
  _LockedSync(super.auth, {this.losesKey = false}) {
    canSync = false;
  }

  final bool losesKey;

  @override
  CloudEncryptionStatus encryptionStatus = CloudEncryptionStatus.locked;

  @override
  Future<UnlockResult> unlockEncryption(String passphrase) async {
    encryptionStatus = CloudEncryptionStatus.on;
    return UnlockResult.success;
  }

  @override
  Future<bool> synchronize() async {
    if (losesKey && encryptionStatus == CloudEncryptionStatus.on) {
      encryptionStatus = CloudEncryptionStatus.missing;
    }
    return super.synchronize();
  }
}

void main() {
  useClassicApp();

  setUp(() {
    // Without an answer, turning the app lock on would never finish.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('event_counter/app'),
            (MethodCall call) async => null);
  });

  Future<void> addItemOfAnotherAccount() async {
    auth.user = TestUser();
    await eventsBox.put('a', event('a'));
    await Hive.box<dynamic>(HiveBoxes.syncMeta)
        .put('local_owner_uid', 'user-0');
    expect(sync.hasOtherAccountData, isTrue);
  }

  testWidgets('syncing asks about the items of another account',
      (tester) async {
    sync = _SyncWithBackup(auth);
    await addItemOfAnotherAccount();
    await showScreen(tester, const AccountScreen());
    await tapText(tester, 'Sync now');
    expect(find.text('Items from another account'), findsOneWidget);
    await tapText(tester, 'Not now');
    expect(find.byType(SnackBar), findsNothing);
    expect(sync.lastSyncedAt, isNull);

    // The backup can still be put off after deciding about the items.
    await tapText(tester, 'Sync now');
    await tapText(tester, 'Add to this account');
    expect(sync.hasOtherAccountData, isFalse);
    await tapText(tester, 'Not now');
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(sync.lastSyncedAt, isNull);
    await closeApp(tester);
  });

  testWidgets('turning on encryption asks about the items of another account',
      (tester) async {
    await addItemOfAnotherAccount();
    await showScreen(tester, const SettingsScreen());
    await tapText(tester, 'End-to-end encryption');
    expect(find.text('Items from another account'), findsOneWidget);
    await tapText(tester, 'Not now');
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await closeApp(tester);
  });

  Future<void> unlock(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'passphrase');
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await settleApp(tester);
  }

  testWidgets('syncing asks again if something else pauses it', (tester) async {
    auth.user = TestUser();
    sync = _LockedSync(auth, losesKey: true);
    await showScreen(tester, const AccountScreen());
    await tapText(tester, 'Sync now');
    await unlock(tester);
    expect(find.text('The key of your backup is gone'), findsOneWidget);
    await tapText(tester, 'Decide later');
    expect(find.byType(SnackBar), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the banner tells that syncing failed after unlocking',
      (tester) async {
    auth.user = TestUser();
    sync = _LockedSync(auth);
    await showScreen(tester, Scaffold(body: SyncPausedBanner(onClose: () {})));
    await tapText(tester, 'Cloud backup paused');
    await unlock(tester);
    expect(find.text('Could not sync. Check your connection.'), findsOneWidget);
    await closeApp(tester);
  });

  for (final bool works in <bool>[true, false]) {
    testWidgets(
        'the account screen tells that a sync ${works ? 'worked' : 'failed'}',
        (tester) async {
      auth.user = TestUser();
      sync.canSync = works;
      await showScreen(tester, const AccountScreen());
      expect(find.text('Not synced yet'), findsOneWidget);
      await tapText(tester, 'Sync now');
      expect(
          find.text(works
              ? 'Everything is synced.'
              : 'Sync failed. Check your connection and try again.'),
          findsOneWidget);
      expect(find.text('Not synced yet'), works ? findsNothing : findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('a second tap does not sign in twice', (tester) async {
    await showScreen(tester, const AccountScreen());
    await tapText(tester, 'Continue with Google');
    await tapText(tester, 'Continue with Google');
    expect(auth.googleSignIns, 1);
    await closeApp(tester);
  });

  testWidgets('signing out may take longer than its screen lives',
      (tester) async {
    auth.user = TestUser();
    await sync.markRestoreScreenCompleted();
    tester.view
      ..physicalSize = const Size(400, 2800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await showApp(tester, const EventCounterApp());
    await tapText(tester, 'Settings');
    await tapText(tester, 'Cloud backup');
    await tapText(tester, 'Sign out');
    expect(find.byType(AccountScreen), findsNothing);
    auth.googleSignOut.complete();
    await settleApp(tester);
    expect(tester.takeException(), isNull);
    await closeApp(tester);
  });

  group('signing out with items on the phone', () {
    Future<void> start(WidgetTester tester, {bool isSynced = true}) async {
      auth
        ..user = TestUser()
        ..googleSignOut.complete();
      await eventsBox.put('e1', event('e1'));
      await sync.markRestoreScreenCompleted();
      if (isSynced) {
        await Hive.box<dynamic>(HiveBoxes.syncMeta)
            .put('last_synced_at', '2026-12-28T00:00:00Z');
      }
      await showScreen(tester, const AccountScreen());
      await tapText(tester, 'Sign out');
      expect(find.textContaining('This phone has 1 item.'), findsOneWidget);
    }

    testWidgets('can be cancelled', (tester) async {
      await start(tester);
      await tapText(tester, 'Cancel');
      expect((auth.currentUser != null), isTrue);
      expect(eventsBox.length, 1);
      await closeApp(tester);
    });

    testWidgets('keeps them', (tester) async {
      await start(tester);
      await tapText(tester, 'Keep them');
      expect((auth.currentUser != null), isFalse);
      expect(eventsBox.length, 1);
      await closeApp(tester);
    });

    testWidgets('removes them', (tester) async {
      await start(tester);
      await tapText(tester, 'Remove them');
      expect(find.text('Not everything is backed up'), findsNothing);
      expect((auth.currentUser != null), isFalse);
      expect(eventsBox.length, 0);
      await closeApp(tester);
    });

    testWidgets('warns before removing what is not backed up', (tester) async {
      await start(tester, isSynced: false);
      await tapText(tester, 'Remove them');
      expect(find.text('Not everything is backed up'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect((auth.currentUser != null), isTrue);
      expect(eventsBox.length, 1);

      await tapText(tester, 'Sign out');
      await tapText(tester, 'Remove them');
      await tapText(tester, 'Remove anyway');
      expect((auth.currentUser != null), isFalse);
      expect(eventsBox.length, 0);
      await closeApp(tester);
    });
  });

  testWidgets('a name can start with an emoji', (tester) async {
    auth.user = TestUser(displayName: '😀 Raj');
    await showScreen(tester, const AccountScreen());
    expect(find.text('😀'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the first letter stands for a photo that does not load',
      (tester) async {
    auth.user = _UserWithPhoto();
    await showScreen(tester, const AccountScreen());
    expect(find.text('A'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await closeApp(tester);
  });

  testWidgets('a sync elsewhere is seen in the settings that are open',
      (tester) async {
    auth.user = TestUser();
    final _LockedSync locked = _LockedSync(auth)
      ..encryptionStatus = CloudEncryptionStatus.on;
    sync = locked;
    await showScreen(tester, const SettingsScreen());
    expect(find.text('Not synced yet'), findsOneWidget);
    expect(find.text('On'), findsOneWidget);
    // As when the first sync ends, or after one on the page of the account.
    locked.encryptionStatus = CloudEncryptionStatus.locked;
    await Hive.box<dynamic>(HiveBoxes.syncMeta)
        .put('last_synced_at', DateTime.now().toUtc().toIso8601String());
    await settleApp(tester);
    expect(find.text('Paused. It needs your passphrase'), findsOneWidget);
    expect(find.text('Unlock'), findsOneWidget);
    // And that it works again.
    locked.encryptionStatus = CloudEncryptionStatus.on;
    await Hive.box<dynamic>(HiveBoxes.syncMeta).put('any', 1);
    await settleApp(tester);
    expect(find.textContaining('Last synced today'), findsOneWidget);
    expect(find.text('Unlock'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('without an account, what needs one leads to signing in',
      (tester) async {
    for (final String row in <String>[
      'Keep your events safe',
      'End-to-end encryption',
    ]) {
      await showScreen(tester, SettingsScreen(key: UniqueKey()));
      await tapText(tester, row);
      expect(find.byType(AccountScreen), findsOneWidget, reason: row);
      await closeApp(tester);
    }
  });

  testWidgets('the card on top leads to syncing, and then says when',
      (tester) async {
    auth.user = TestUser();
    await sync.markRestoreScreenCompleted();
    await showScreen(tester, const SettingsScreen());
    expect(find.text('Not synced yet'), findsOneWidget);
    // Nothing is safe yet.
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    await tapText(tester, 'Cloud backup');
    await tapText(tester, 'Sync now');
    Navigator.of(tester.element(find.byType(AccountScreen))).pop();
    await settleApp(tester);
    expect(find.byType(AccountScreen), findsNothing);
    expect(find.textContaining('Last synced today'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the card on top says why the backup is paused', (tester) async {
    auth.user = TestUser();
    final _LockedSync locked = _LockedSync(auth);
    sync = locked;
    final Box<dynamic> meta = Hive.box<dynamic>(HiveBoxes.syncMeta);
    await meta.put('last_synced_at', DateTime.now().toUtc().toIso8601String());
    Future<void> expectPaused(String why) async {
      await showScreen(tester, SettingsScreen(key: UniqueKey()));
      expect(
          find.descendant(
              of: find.byType(SettingsCard), matching: find.text(why)),
          findsOneWidget);
      expect(find.textContaining('Last synced'), findsNothing);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      await closeApp(tester);
    }

    await expectPaused('Paused. It needs your passphrase');
    locked.encryptionStatus = CloudEncryptionStatus.missing;
    await expectPaused('Paused. Its key is gone from your account');
    locked.encryptionStatus = CloudEncryptionStatus.off;
    await addItemOfAnotherAccount();
    await expectPaused('Paused. This phone has items from another account');
  });

  testWidgets('folders are ordered, or the first one is made', (tester) async {
    await showScreen(tester, const SettingsScreen());
    await tapText(tester, 'Folders');
    expect(find.byType(FolderFormPage), findsOneWidget);
    expect(find.byType(FolderOrderPage), findsNothing);
    await closeApp(tester);

    await foldersBox.put('f', folder('f', name: 'Trips'));
    await showScreen(tester, SettingsScreen(key: UniqueKey()));
    await tapText(tester, 'Folders');
    expect(find.byType(FolderOrderPage), findsOneWidget);
    expect(find.byType(FolderFormPage), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the files are a page of the settings', (tester) async {
    await eventsBox.put('a', event('a'));
    final _TestExport export = _TestExport();
    await showScreen(tester, SettingsScreen(exportService: export));
    await tapText(tester, 'Backup and files');
    expect(find.text('1 event and 0 habits'), findsOneWidget);
    await tester.tap(find.text('Export a backup'));
    expect(export.calls, 1);
    await closeApp(tester);
  });

  testWidgets('two taps on export open one sheet', (tester) async {
    await eventsBox.put('a', event('a'));
    final _TestExport export = _TestExport();
    await showScreen(tester, FilesScreen(exportService: export));
    await tester.tap(find.text('Export a backup'));
    await tester.tap(find.text('Export a backup'));
    export.exported.complete(File('/x/backup.json'));
    await settleApp(tester);
    expect(export.calls, 1);
    expect(find.text('Export: backup.json'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('any failure of an export or import is told', (tester) async {
    await eventsBox.put('a', event('a'));
    final _TestExport export = _TestExport();
    await showScreen(tester, FilesScreen(exportService: export));
    await tester.tap(find.text('Export a backup'));
    export.exported.completeError(const FileSystemException('No space left'));
    await settleApp(tester);
    expect(find.textContaining('Could not export.'), findsOneWidget);
    // Snack bars come one after another.
    await tester.pump(const Duration(seconds: 5));
    await settleApp(tester);

    await tester.tap(find.text('Import'));
    export.imported.completeError(PlatformException(code: 'denied'));
    await settleApp(tester);
    expect(find.textContaining('Could not import this file.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an import says what it did, and nothing if it was cancelled',
      (tester) async {
    Future<void> import(BackupData? data) async {
      final _TestExport export = _TestExport();
      await showScreen(
          tester, FilesScreen(key: UniqueKey(), exportService: export));
      await tester.tap(find.text('Import'));
      export.imported.complete(data);
      await settleApp(tester);
    }

    await import(null);
    expect(find.byType(SnackBar), findsNothing);

    await import(const BackupData());
    expect(find.text('This file is not a backup of Event Counter.'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settleApp(tester);

    // What was changed since the backup is kept, which must not sound as if the
    // backup had the same.
    final DateTime now = DateTime.now();
    await eventsBox.put('a', event('a', title: 'New'));
    await import(BackupData(events: <EventModel>[
      event('a', title: 'Old')
          .copyWith(updatedAt: now.subtract(const Duration(days: 1))),
    ]));
    expect(eventsBox.get('a')!.title, 'New');
    expect(
        find.text('Nothing to import. What is on this phone is the same or '
            'newer.'),
        findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an import waits with the backup that was put off',
      (tester) async {
    auth.user = TestUser();
    for (final bool hasChosen in <bool>[false, true]) {
      if (hasChosen) await sync.markRestoreScreenCompleted();
      final _TestExport export = _TestExport();
      await showScreen(
          tester, FilesScreen(key: UniqueKey(), exportService: export));
      await tester.tap(find.text('Import'));
      export.imported
          .complete(BackupData(events: <EventModel>[event('a$hasChosen')]));
      await settleApp(tester);
      expect(eventsBox.containsKey('a$hasChosen'), isTrue);
      expect(sync.lastSyncedAt, hasChosen ? isNotNull : isNull);
    }
    await closeApp(tester);
  });

  testWidgets('"Sync now" also answers the question about the backup',
      (tester) async {
    auth.user = TestUser();
    sync.canSync = false;
    await showScreen(tester, const AccountScreen());
    await tapText(tester, 'Sync now');
    expect(sync.hasCompletedRestoreScreen, isFalse);
    sync.canSync = true;
    await tester.pump(const Duration(seconds: 5));
    await settleApp(tester);
    await tapText(tester, 'Sync now');
    expect(sync.hasCompletedRestoreScreen, isTrue);
    await closeApp(tester);
  });

  testWidgets('reminders are not worked out again on every visit',
      (tester) async {
    await showScreen(tester, const LookHome());
    await tapText(tester, 'Reminders');
    await tapText(tester, 'Events');
    final int before = notifications.reminderSyncs;
    await tapText(tester, 'Reminders');
    expect(notifications.reminderSyncs, before);
    await closeApp(tester);
  });

  testWidgets('the app lock can be confirmed after leaving the settings',
      (tester) async {
    final _TestPrompt prompt = _TestPrompt();
    LocalAuthPlatform.instance = prompt;
    await showScreen(tester, const LookHome());
    await tapText(tester, 'Settings');
    await tester.tap(find.text('App lock'));
    await settleApp(tester);
    await tapText(tester, 'Events');
    prompt.answer.complete(true);
    await settleApp(tester);
    expect(tester.takeException(), isNull);
    expect(
        PinSecurityService(settingsBox: Hive.box<dynamic>(HiveBoxes.settings))
            .isAppLockEnabled,
        isTrue);
    await closeApp(tester);
  });
}
