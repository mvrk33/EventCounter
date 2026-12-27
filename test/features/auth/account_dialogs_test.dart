import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/auth/widgets/other_account_choice.dart';
import 'package:event_counter/features/habits/widgets/streak_calendar.dart';
import 'package:event_counter/features/settings/widgets/delete_account_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart';

class _Auth extends FakeAuth {
  @override
  bool get confirmsWithPassword => true;

  @override
  Future<bool> confirmIdentity({String? password}) async {
    if (password != 'right') throw FirebaseAuthException(code: 'wrong-password');
    return true;
  }

  VoidCallback? onDelete;

  @override
  Future<void> deleteUser() async {
    uid = null;
    onDelete?.call();
    // Signing out of Google takes a moment.
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
}

void main() {
  useFakeDevices();

  /// Lets local storage finish, which does not happen in fake time.
  Future<void> wait(WidgetTester tester) async {
    await tester.runAsync(settle);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('deleting needs the right password', (WidgetTester tester) async {
    late Device d;
    final _Auth auth = _Auth();
    await tester.runAsync(() async {
      final Device base = await newDevice(synced: false);
      d = Device(
          auth,
          base.connectivity,
          base.events,
          base.habits,
          base.meta,
          serviceFor(
              auth, base.connectivity, base.events, base.habits, base.meta));
      await d.sync.synchronize();
      await d.sync.syncEvent(event('e1'));
      await settle();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => showDeleteAccountDialog(context, auth, d.sync),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final Finder button = find.widgetWithText(FilledButton, 'Delete account');

    await tester.tap(button);
    await tester.pump();
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(button);
    await wait(tester);
    expect(find.text('That password is not correct.'), findsOneWidget);
    expect((await tester.runAsync(() => cloudEvent('e1')))!['id'], 'e1');

    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(button);
    await wait(tester);
    await wait(tester);
    expect(find.byType(DeleteAccountDialog), findsNothing);
    expect(auth.uid, isNull);
    expect(d.sync.localItemCount, 0);
  });

  testWidgets('deleting ends on the login screen', (WidgetTester tester) async {
    late Device base;
    await tester.runAsync(() async => base = await newDevice(synced: false));
    final _Auth auth = _Auth();
    final SyncService sync = serviceFor(
        auth, base.connectivity, base.events, base.habits, base.meta);
    final ValueNotifier<int> signedOut = ValueNotifier<int>(0);
    auth.onDelete = () => signedOut.value++;
    final GoRouter router = GoRouter(
      initialLocation: '/home',
      refreshListenable: signedOut,
      redirect: (_, GoRouterState state) =>
          auth.uid == null && state.matchedLocation != '/login'
              ? '/login'
              : null,
      routes: <GoRoute>[
        GoRoute(
            path: '/login',
            builder: (_, __) => const Scaffold(body: Text('login'))),
        GoRoute(
          path: '/home',
          builder: (BuildContext context, __) => Scaffold(
            body: TextButton(
              onPressed: () => showDeleteAccountDialog(context, auth, sync),
              child: const Text('open'),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
    // Small steps, so that the work ends while the screens are changing.
    for (int i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('login'), findsOneWidget);
    expect(find.byType(DeleteAccountDialog), findsNothing);
    expect(find.textContaining('were deleted'), findsOneWidget);
  });

  testWidgets('items of another account can be removed',
      (WidgetTester tester) async {
    late Device d;
    await tester.runAsync(() async {
      d = await newDevice();
      await d.sync.syncEvent(event('e1'));
      await settle();
      d.auth.uid = 'user-2';
    });
    bool decided = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: OtherAccountChoice(
          sync: d.sync,
          onDecided: () => decided = true,
          onLater: () {},
        ),
      ),
    ));
    expect(find.textContaining('1 item from'), findsOneWidget);
    await tester.tap(find.text('Remove from this phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await wait(tester);
    expect(decided, isTrue);
    expect(d.events.isEmpty, isTrue);
    expect(d.sync.hasOtherAccountData, isFalse);
  });

  testWidgets('the calendar header names the weekdays of its columns',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: StreakCalendar(checkIns: <DateTime>[]))));
    final List<String> letters = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data!)
        .where((String s) => 'MTWFS'.contains(s))
        .toList();
    expect(letters.length, 7);
    expect(letters.last, 'MTWTFSS'[DateTime.now().weekday - 1]);
  });
}
