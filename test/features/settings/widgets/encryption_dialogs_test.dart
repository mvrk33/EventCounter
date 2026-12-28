import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/settings/widgets/encryption_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSync extends Fake implements SyncService {
  _FakeSync(this.encryptionStatus);

  @override
  CloudEncryptionStatus encryptionStatus;
  String? enabledWith;
  int resets = 0;
  bool canSync = true;

  /// Thrown when encryption is turned on.
  Object? enableError;
  UnlockResult? unlockResult;

  /// What the status turns out to be when the cloud is asked.
  CloudEncryptionStatus? statusInCloud;

  @override
  bool get hasOtherAccountData => false;

  @override
  Future<bool> synchronize() async => canSync;
  int disabled = 0;

  @override
  late bool canPutKeyBack = !itemsWereMoved;

  @override
  bool itemsWereMoved = false;

  @override
  Future<bool> disableEncryption() async {
    disabled++;
    encryptionStatus = CloudEncryptionStatus.off;
    return true;
  }

  @override
  Future<bool> enableEncryption(String passphrase) async {
    enabledWith = passphrase;
    encryptionStatus = statusInCloud ?? CloudEncryptionStatus.on;
    if (enableError != null) throw enableError!;
    return encryptionStatus == CloudEncryptionStatus.on;
  }

  @override
  Future<UnlockResult> unlockEncryption(String passphrase) async {
    encryptionStatus = statusInCloud ?? encryptionStatus;
    return unlockResult ??
        (passphrase == 'right'
            ? UnlockResult.success
            : UnlockResult.wrongPassphrase);
  }

  @override
  Future<bool> resetEncryption() async {
    resets++;
    encryptionStatus = CloudEncryptionStatus.off;
    return true;
  }
}

void main() {
  Future<void> open(WidgetTester tester,
      Future<Object?> Function(BuildContext context) show) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => show(context),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('turning on requires a long passphrase typed twice',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.off);
    await open(tester, (BuildContext c) => showEncryptionDialog(c, sync));
    final Finder submit = find.widgetWithText(FilledButton, 'Turn on');

    await tester.enterText(find.byType(TextField).first, 'short');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Use at least 12 characters.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'long enough one');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('The passphrases do not match.'), findsOneWidget);
    expect(sync.enabledWith, isNull);

    await tester.enterText(find.byType(TextField).last, 'long enough one');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(sync.enabledWith, 'long enough one');
    expect(find.text('Encryption is on.'), findsOneWidget);
  });

  testWidgets('unlock reports a wrong passphrase, then succeeds',
      (WidgetTester tester) async {
    bool? unlocked;
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.locked);
    await open(tester,
        (BuildContext c) async => unlocked = await showUnlockDialog(c, sync));

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('That passphrase is not correct.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await tester.pumpAndSettle();
    expect(unlocked, isTrue);
  });

  Future<void> turnOn(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, 'long enough one');
    await tester.enterText(find.byType(TextField).last, 'long enough one');
    await tester.tap(find.widgetWithText(FilledButton, 'Turn on'));
    await tester.pumpAndSettle();
  }

  testWidgets('unlocking explains that the key is gone',
      (WidgetTester tester) async {
    bool? unlocked;
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.locked)
      ..canPutKeyBack = false
      ..statusInCloud = CloudEncryptionStatus.missing
      ..unlockResult = UnlockResult.unavailable;
    await open(tester,
        (BuildContext c) async => unlocked = await showUnlockDialog(c, sync));
    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not reach the cloud'), findsNothing);
    expect(find.text('The key of your backup is gone'), findsOneWidget);
    await tester.tap(find.text('Decide later'));
    await tester.pumpAndSettle();
    expect(unlocked, isFalse);
  });

  testWidgets('unlocking without a connection can be tried again',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.locked)
      ..unlockResult = UnlockResult.unavailable;
    await open(tester, (BuildContext c) => showUnlockDialog(c, sync));
    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Could not reach the cloud. Please try again.'),
        findsOneWidget);
  });

  testWidgets('a sync that fails after unlocking is told',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.locked)
      ..statusInCloud = CloudEncryptionStatus.on
      ..canSync = false;
    await open(tester, (BuildContext c) => showEncryptionDialog(c, sync));
    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await tester.pumpAndSettle();
    expect(
        find.text('Could not sync. Check your connection.'), findsOneWidget);
  });

  testWidgets('a passphrase that was not stored is not called valid',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.off)
      ..enableError = StateError('not stored');
    await open(tester, (BuildContext c) => showEncryptionDialog(c, sync));
    await turnOn(tester);
    expect(find.textContaining('this passphrase could not be saved'),
        findsOneWidget);
    expect(find.textContaining('Encryption is on.'), findsNothing);
  });

  testWidgets('turning on does not blame the connection for a missing key',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.off)
      ..canPutKeyBack = false
      ..statusInCloud = CloudEncryptionStatus.missing;
    await open(tester, (BuildContext c) => showEncryptionDialog(c, sync));
    await turnOn(tester);
    expect(find.textContaining('Check your connection'), findsNothing);
    expect(find.textContaining('The encryption key is gone'), findsOneWidget);
  });

  testWidgets('turning off asks for confirmation',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.on);
    await open(tester, (BuildContext c) => showEncryptionDialog(c, sync));
    await tester.tap(find.text('Turn off encryption'));
    await tester.pumpAndSettle();
    expect(sync.disabled, 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off'));
    await tester.pumpAndSettle();
    expect(sync.disabled, 1);
  });

  testWidgets('a key that went missing can be put back',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.missing);
    bool? canSync;
    await open(tester,
        (BuildContext c) async => canSync = await resolveEncryptionPause(c, sync));
    await tester.tap(find.text('Turn on again'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'long enough one');
    await tester.enterText(find.byType(TextField).last, 'long enough one');
    await tester.tap(find.widgetWithText(FilledButton, 'Turn on'));
    await tester.pumpAndSettle();
    expect(sync.enabledWith, 'long enough one');
    expect(canSync, isTrue);
  });

  testWidgets('items from an encrypted account can be encrypted here',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.missing)
      ..itemsWereMoved = true;
    await open(tester, (BuildContext c) => showEncryptionDialog(c, sync));
    expect(find.text('Encrypt these items here too?'), findsOneWidget);
    await tester.tap(find.text('Turn on encryption'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('forgotten passphrase erases only after confirmation',
      (WidgetTester tester) async {
    final _FakeSync sync = _FakeSync(CloudEncryptionStatus.locked);
    await open(tester, (BuildContext c) => showUnlockDialog(c, sync));

    await tester.tap(find.text('Forgot passphrase?'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
    await tester.pumpAndSettle();
    expect(sync.resets, 0);

    await tester.tap(find.text('Forgot passphrase?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erase backup'));
    await tester.pumpAndSettle();
    expect(sync.resets, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
