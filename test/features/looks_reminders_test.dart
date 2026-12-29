import 'dart:async';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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

/// A phone where the plugin does not answer.
class _Broken extends TestNotifications {
  @override
  Future<bool> hasNotificationPermission() async =>
      throw PlatformException(code: 'broken');
}

Future<void> _comeBack(WidgetTester tester) async {
  for (final AppLifecycleState state in <AppLifecycleState>[
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await settleApp(tester);
}

void main() {
  useClassicApp();

  group('the page of an event', () {
    final Finder notice = find.text('Notifications are off on this phone.');
    final DateTime now = DateTime.now();

    Future<void> show(WidgetTester tester, Map<String, dynamic> event) async {
      await tester.runAsync(() async {
        await Hive.box<dynamic>(HiveBoxes.settings)
            .put(lookSettingKey, AppLook.classic.name);
        await eventsBox.put(
            'e',
            EventModel.fromMap(<String, dynamic>{
              'id': 'e',
              'title': 'Exam',
              'date':
                  DateTime(now.year, now.month, now.day + 9).toIso8601String(),
              ...event,
            }));
      });
      await showScreen(tester, const EventPage(id: 'e'));
    }

    testWidgets('says that notifications are off and can turn them on',
        (WidgetTester tester) async {
      final _Notifications phone = _Notifications()
        ..isAllowed = false
        ..asking = Completer<bool>();
      notifications = phone;
      await show(tester, <String, dynamic>{
        'reminderDays': <int>[1],
      });
      expect(notice, findsOneWidget);
      final int before = phone.reminderSyncs;
      await tester.tap(find.text('Turn on notifications'));
      await settleApp(tester);
      expect(notice, findsOneWidget);
      phone
        ..isAllowed = true
        ..asking!.complete(true);
      await settleApp(tester);
      await closeApp(tester);
      // The reminders of all events were kept back until now.
      expect(phone.reminderSyncs, greaterThan(before));
    });

    testWidgets('looks again when the app returns to the front',
        (WidgetTester tester) async {
      final _Notifications phone = _Notifications();
      notifications = phone;
      await show(tester, <String, dynamic>{'liveNotification': true});
      expect(
          find.textContaining('Shown in your notifications'), findsOneWidget);
      expect(notice, findsNothing);
      phone.isAllowed = false;
      await _comeBack(tester);
      expect(notice, findsOneWidget);
      phone.isAllowed = true;
      await _comeBack(tester);
      expect(notice, findsNothing);
      await closeApp(tester);
    });

    testWidgets('says nothing where nothing would come',
        (WidgetTester tester) async {
      notifications = _Notifications()..isAllowed = false;
      await show(tester, <String, dynamic>{});
      expect(notice, findsNothing);
      await closeApp(tester);
      // Over, so its reminders are as well.
      await show(tester, <String, dynamic>{
        'date': DateTime(now.year, now.month, now.day - 9).toIso8601String(),
        'createdAt': DateTime(2020).toIso8601String(),
        'reminderDays': <int>[1],
      });
      expect(notice, findsNothing);
      await closeApp(tester);
    });

    testWidgets('can be used if the plugin fails', (WidgetTester tester) async {
      notifications = _Broken();
      await show(tester, <String, dynamic>{
        'reminderDays': <int>[1],
      });
      expect(tester.takeException(), isNull);
      expect(find.text('1 day before, at 9:00'), findsOneWidget);
      expect(notice, findsNothing);
      await closeApp(tester);
    });

    testWidgets('and stays usable if asking fails',
        (WidgetTester tester) async {
      notifications = _Notifications()
        ..isAllowed = false
        ..asking = Completer<bool>();
      await show(tester, <String, dynamic>{
        'reminderDays': <int>[1],
      });
      notifications.asking!.future.ignore();
      await tester.tap(find.text('Turn on notifications'));
      notifications.asking!.completeError(PlatformException(code: 'broken'));
      await settleApp(tester);
      expect(tester.takeException(), isNull);
      expect(notice, findsOneWidget);
      await closeApp(tester);
    });
  });

}
