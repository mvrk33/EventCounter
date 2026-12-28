import 'dart:async';

import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/auth/screens/restore_data_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart';

/// Has a backup, and is busy until the test says otherwise.
class _SlowSync extends TestSync {
  _SlowSync(super.auth);

  final Completer<void> work = Completer<void>();

  @override
  Future<CloudBackupSummary> getCloudBackupSummary() async =>
      const CloudBackupSummary(eventsCount: 1, habitsCount: 0);

  @override
  Future<RestoreResult> restoreAll() async {
    await work.future;
    return const RestoreResult(restored: 1, decryptionFailures: 0);
  }

  @override
  Future<void> startFresh() => work.future;
}

class _OtherUser extends TestUser {
  @override
  String get uid => 'user-2';
}

void main() {
  useClassicApp();

  /// Leaves the screen while it works on [action].
  Future<_SlowSync> leaveDuring(WidgetTester tester, String action) async {
    auth.user = TestUser();
    final _SlowSync slow = _SlowSync(auth);
    sync = slow;
    await showScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                    builder: (_) => const RestoreDataScreen())),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tapText(tester, 'open');
    await tapText(tester, action);
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    expect(find.byType(RestoreDataScreen), findsNothing);
    expect(slow.hasCompletedRestoreScreen, isFalse);
    return slow;
  }

  for (final String action in <String>['Restore backup', 'Start fresh']) {
    testWidgets('"$action" is remembered after leaving the screen',
        (tester) async {
      final _SlowSync slow = await leaveDuring(tester, action);
      slow.work.complete();
      await settleApp(tester);
      expect(tester.takeException(), isNull);
      expect(slow.hasCompletedRestoreScreen, isTrue);
      // Also after starting fresh: what is added next could otherwise not be
      // uploaded before the app is opened again.
      expect(slow.lastSyncedAt, isNotNull);
      await closeApp(tester);
    });

    testWidgets('"$action" does not decide for who signs in meanwhile',
        (tester) async {
      final _SlowSync slow = await leaveDuring(tester, action);
      auth.user = _OtherUser();
      slow.work.complete();
      await settleApp(tester);
      expect(tester.takeException(), isNull);
      expect(slow.hasCompletedRestoreScreen, isFalse);
      expect(slow.lastSyncedAt, isNull);
      await closeApp(tester);
    });
  }
}
