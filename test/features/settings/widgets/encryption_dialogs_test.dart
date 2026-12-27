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

  @override
  Future<bool> enableEncryption(String passphrase) async {
    enabledWith = passphrase;
    encryptionStatus = CloudEncryptionStatus.on;
    return true;
  }

  @override
  Future<UnlockResult> unlockEncryption(String passphrase) async =>
      passphrase == 'right'
          ? UnlockResult.success
          : UnlockResult.wrongPassphrase;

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
