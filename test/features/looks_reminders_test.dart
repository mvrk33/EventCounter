import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'classic_app.dart';

class _Notifications extends TestNotifications {
  bool isAllowed = true;

  @override
  int? habitReminderMinute = 20 * 60;

  @override
  bool isMorningReminderOn = false;

  @override
  Future<bool> hasNotificationPermission() async => isAllowed;
}

void main() {
  useClassicApp();

  testWidgets('the settings say how the reminders are set',
      (WidgetTester tester) async {
    final _Notifications phone = _Notifications();
    notifications = phone;
    await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
        .put(lookSettingKey, AppLook.calendar.name));
    await showScreen(tester, const SettingsScreen());
    expect(find.text('Habits at 8:00 PM, mornings off'), findsOneWidget);

    await tester.tap(find.text('Reminders'));
    await settleApp(tester);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    phone
      ..habitReminderMinute = null
      ..isMorningReminderOn = true;
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    expect(find.text('Habits off, mornings at 8:00 AM'), findsOneWidget);

    // Turned off in the settings of the phone.
    phone.isAllowed = false;
    for (final AppLifecycleState state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settleApp(tester);
    expect(find.text('Notifications are off'), findsOneWidget);
  });

  for (final AppLook look in <AppLook>[
    AppLook.calendar,
    AppLook.scenes,
    AppLook.stickers,
  ]) {
    testWidgets('the row fits on a small phone with large text: ${look.name}',
        (WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      notifications = _Notifications()
        ..habitReminderMinute = 22 * 60 + 30
        ..isMorningReminderOn = true;
      await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
          .put(lookSettingKey, look.name));
      // The wide letters used until the fonts are there would not fit.
      look.theme(Brightness.light);
      await tester.runAsync(GoogleFonts.pendingFonts);
      await showScreen(tester, const SettingsScreen(),
          size: const Size(320, 6000));
      expect(tester.takeException(), isNull);
      final RenderParagraph text = tester.renderObject(
          find.text('Habits at 10:30 PM, mornings at 8:00 AM'));
      expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
          lessThanOrEqualTo(text.size.height + 1));
    });
  }
}
