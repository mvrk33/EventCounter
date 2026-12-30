import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:event_counter/features/live/live_notifications.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart' hide event;
import '../../core/fake_phone.dart';

void main() {
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();
  useFakeDevices();
  late FakePhone phone;
  late NotificationService service;

  setUpAll(() => Hive.openBox<dynamic>(HiveBoxes.settings, bytes: Uint8List(0)));

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    phone = FakePhone(binding.defaultBinaryMessenger);
    service = NotificationService();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  EventModel event(String title, int daysFromNow,
      {String recurrence = 'once',
      List<int> reminderDays = const <int>[0],
      String mode = 'countdown',
      bool live = false}) {
    final DateTime now = DateTime.now();
    return EventModel.fromMap(<String, dynamic>{
      'id': title,
      'title': title,
      'emoji': '*',
      'date': DateTime(now.year, now.month, now.day + daysFromNow),
      'recurrence': recurrence,
      'reminderDays': reminderDays,
      'mode': mode,
      'liveNotification': live,
    });
  }

  test('a refusal is not followed by a second question', () async {
    phone.areNotificationsAllowed = false;
    expect(await service.requestPermissions(), isFalse);
    expect(phone.questions, 1);
    expect(phone.openedSettings, 0);
  });

  test('before Android 13 only the settings can allow notifications', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('event_counter/app'),
        (MethodCall call) async =>
            call.method == 'canAskForNotifications' ? false : null);
    expect(await service.requestPermissions(), isTrue);
    phone.areNotificationsAllowed = false;
    expect(await service.requestPermissions(openSettings: false), isFalse);
    expect(phone.openedSettings, 0);
    expect(await service.requestPermissions(), isFalse);
    expect(phone.openedSettings, 1);
    expect(phone.questions, 0);
  });

  test('reminders of deleted events go, even while notifications are off',
      () async {
    await service.syncEventReminders(<EventModel>[event('a', 9), event('b', 9)]);
    phone.areNotificationsAllowed = false;
    await service.syncEventReminders(<EventModel>[event('b', 9), event('c', 9)]);
    expect(phone.titles(phone.scheduled), <String>['* b']);
  });

  test('nothing of an event comes while its reminders are switched off',
      () async {
    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
    final List<EventModel> events = <EventModel>[event('a', 9)];
    await service.syncEventReminders(events);
    expect(phone.scheduled, isNotEmpty);
    await settings.put(NotificationService.eventRemindersKey, false);
    addTearDown(() => settings.delete(NotificationService.eventRemindersKey));
    await service.syncEventReminders(events);
    expect(phone.scheduled, isEmpty);
    await service.showLiveEventNotification(<EventModel>[
      event('today', 0, reminderDays: <int>[1]),
    ]);
    expect(phone.showing, isEmpty);
    await settings.put(NotificationService.eventRemindersKey, true);
    await service.syncEventReminders(events);
    expect(phone.titles(phone.scheduled), <String>['* a']);
  });

  test('events, milestones and everything can be switched off by themselves',
      () async {
    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
    addTearDown(settings.clear);
    final DateTime now = DateTime.now();
    final List<EventModel> events = <EventModel>[
      event('trip', 9),
      event('Our wedding', -997, mode: 'countup')
          .copyWith(createdAt: DateTime(now.year, now.month, now.day - 900)),
    ];
    Future<List<String>> planned(Map<String, bool> switches) async {
      await settings.putAll(switches);
      await service.syncEventReminders(events);
      await service.scheduleDailyReminders();
      return <String>[
        for (final Object? title in phone.titles(phone.scheduled))
          for (final String kind in <String>[
            'trip', '1000 days', 'Habit reminder', 'Good morning', //
          ])
            if ('$title'.contains(kind)) kind,
      ];
    }

    await service.setHabitReminder(20 * 60);
    await service.setMorningReminder(true);
    const String all = NotificationService.allKey;
    const String ofEvents = NotificationService.eventRemindersKey;
    const String ofMilestones = NotificationService.milestoneRemindersKey;
    const List<String> daily = <String>['Habit reminder', 'Good morning'];
    expect(await planned(<String, bool>{}),
        unorderedEquals(<String>['trip', '1000 days', ...daily]));
    expect(await planned(<String, bool>{ofMilestones: false}),
        unorderedEquals(<String>['trip', ...daily]));
    expect(await planned(<String, bool>{ofMilestones: true, ofEvents: false}),
        unorderedEquals(<String>['1000 days', ...daily]));
    expect(await planned(<String, bool>{ofEvents: true, all: false}), isEmpty);
    // A pause forgets nothing.
    expect(service.habitReminderMinute, 20 * 60);
    expect(await planned(<String, bool>{all: true}),
        unorderedEquals(<String>['trip', '1000 days', ...daily]));
  });

  test('a reminder that has come goes with its event, or if it is changed',
      () async {
    final EventModel dentist = event('dentist', 1, reminderDays: <int>[1, 0]);
    // Its first reminder came this morning, or will today.
    final DateTime now = DateTime.now();
    Future<void> deliver() async {
      phone.showing.clear();
      final EventReminder reminder = eventReminders(
          dentist, 1, DateTime(now.year, now.month, now.day)).single;
      phone.showing[reminder.id] = <String, Object?>{
        'id': reminder.id,
        'title': reminder.title,
        'platformSpecifics': <String, Object?>{
          'channelId': 'event_counter_events',
        },
      };
      // Something else that is showing.
      phone.showing[7] = <String, Object?>{
        'id': 7,
        'title': 'Vitamin D',
        'platformSpecifics': <String, Object?>{
          'channelId': 'event_counter_care',
        },
      };
    }

    // Before 9:00 it cannot have come yet.
    if (now.hour >= 9) {
      await deliver();
      await service.syncEventReminders(<EventModel>[dentist]);
      expect(phone.titles(phone.showing), <String>['* dentist', 'Vitamin D']);
    }
    for (final List<EventModel> events in <List<EventModel>>[
      <EventModel>[],
      <EventModel>[dentist.copyWith(title: 'Doctor')],
      <EventModel>[dentist.copyWith(date: DateTime(now.year + 1))],
    ]) {
      await deliver();
      await service.syncEventReminders(events);
      expect(phone.titles(phone.showing), <String>['Vitamin D']);
    }
  });

  test('special mornings are kept apart from the reminders of events',
      () async {
    final DateTime now = DateTime.now();
    SpecialMorning morning(int days, String title) => (
          day: DateTime(now.year, now.month, now.day + days),
          title: title,
          body: 'It is Ugadi.',
          eventId: 'e',
        );
    await service.syncSpecialMornings(<SpecialMorning>[
      for (int i = 1; i <= 8; i++) morning(i * 9, 'day $i'),
    ]);
    expect(phone.titles(phone.scheduled),
        hasLength(NotificationService.maxSpecialMornings));
    // The sync of the events leaves them alone.
    await service.syncEventReminders(<EventModel>[event('b', 9)]);
    expect(phone.titles(phone.scheduled),
        hasLength(NotificationService.maxSpecialMornings + 1));
    await service.syncSpecialMornings(<SpecialMorning>[
      morning(18, 'day 2'),
      morning(20, 'new'),
    ]);
    expect(phone.titles(phone.scheduled),
        unorderedEquals(<String>['* b', 'day 2', 'new']));
    await service.syncSpecialMornings(const <SpecialMorning>[]);
    expect(phone.titles(phone.scheduled), <String>['* b']);
  });

  group('special mornings', () {
    final DateTime now = DateTime.now();
    final List<SpecialMorning> mornings = <SpecialMorning>[
      (
        day: DateTime(now.year, now.month, now.day + 9),
        title: 'Aarav turns 6',
        body: 'It is Ugadi.',
        eventId: 'aarav',
      ),
    ];

    test('get their alarms again although no event has a reminder', () async {
      await service.syncSpecialMornings(mornings);
      expect(phone.rearms, 0);
      // The app is started again, in either order.
      for (final bool eventsFirst in <bool>[true, false]) {
        phone.rearms = 0;
        service = NotificationService();
        if (eventsFirst) await service.syncEventReminders(<EventModel>[]);
        await service.syncSpecialMornings(mornings);
        await service.syncEventReminders(<EventModel>[]);
        expect(phone.rearms, 1);
        expect(phone.titles(phone.scheduled), <String>['Aarav turns 6']);
      }
    });

    test('come back if the phone has dropped them meanwhile', () async {
      await service.syncSpecialMornings(mornings);
      service = NotificationService();
      await service.syncSpecialMornings(mornings);
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('event_counter/app'), (MethodCall call) async {
        if (call.method == 'rearmNotifications') phone.scheduled.clear();
        return call.method == 'timeZone' ? 'Asia/Kolkata' : null;
      });
      await service.syncEventReminders(<EventModel>[]);
      expect(phone.titles(phone.scheduled), <String>['Aarav turns 6']);
    });

    test('are scheduled as soon as notifications are allowed', () async {
      phone.areNotificationsAllowed = false;
      await service.syncEventReminders(<EventModel>[]);
      await service.syncSpecialMornings(mornings);
      expect(phone.scheduled, isEmpty);
      phone.areNotificationsAllowed = true;
      expect(await service.checkPhoneSettings(), isTrue);
      // This is what the app does then.
      await service.syncEventReminders(<EventModel>[]);
      expect(phone.titles(phone.scheduled), <String>['Aarav turns 6']);
      // Those that were switched off stay away.
      await service.syncSpecialMornings(const <SpecialMorning>[]);
      phone.areNotificationsAllowed = false;
      await service.syncEventReminders(<EventModel>[]);
      phone.areNotificationsAllowed = true;
      await service.syncEventReminders(<EventModel>[]);
      expect(phone.scheduled, isEmpty);
    });
  });

  test('a tap tells what the notification is about', () async {
    final DateTime now = DateTime.now();
    final EventModel wedding = event('Our wedding', -997, mode: 'countup')
        .copyWith(createdAt: DateTime(now.year, now.month, now.day - 900));
    await service.syncEventReminders(<EventModel>[event('trip', 9), wedding]);
    final DateTime day = DateTime(now.year, now.month, now.day + 9);
    await service.syncSpecialMornings(<SpecialMorning>[
      (day: day, title: 'Aarav | turns 6', body: 'Ugadi.', eventId: 'aarav'),
    ]);
    String payloadOf(String title) => phone.scheduled.values
        .firstWhere((Map<dynamic, dynamic> n) => '${n['title']}'.contains(title))[
            'payload'] as String;
    final List<TappedItem> tapped = <TappedItem>[];
    // One has started the app.
    phone.launchPayload = payloadOf('trip');
    service = NotificationService();
    await service.listenToTaps(tapped.add);
    expect(tapped, <TappedItem>[(id: 'trip', day: null)]);
    tapped.clear();
    for (final String? payload in <String?>[
      payloadOf('1000 days'),
      payloadOf('Aarav'),
      // Of an older version, and one that comes every day.
      '2026-12-30|2026-12-30T03:30:00.000Z|trip', 'daily', '', null, //
    ]) {
      await binding.defaultBinaryMessenger.handlePlatformMessage(
          'dexterous.com/flutter/local_notifications',
          const StandardMethodCodec().encodeMethodCall(
              MethodCall('didReceiveNotificationResponse', <String, Object?>{
            'notificationId': 1,
            'notificationResponseType': 0,
            'payload': payload,
          })),
          (_) {});
    }
    expect(tapped, <TappedItem>[
      (id: 'Our wedding#milestone:1000 days', day: null),
      (id: 'aarav', day: day),
    ]);
  });

  test('reminders are at a time of the clock in the time zone of the phone',
      () async {
    final EventModel trip = event('trip', 9);
    await service.syncEventReminders(<EventModel>[trip]);
    await service.setHabitReminder(20 * 60 + 5);
    expect(phone.scheduled, hasLength(2));
    final Map<dynamic, dynamic> reminder = phone.scheduled.values.first;
    final String day = trip.date.toIso8601String().substring(0, 10);
    expect(reminder['timeZoneName'], 'Asia/Kolkata');
    expect(reminder['scheduledDateTime'], '${day}T09:00:00');
    // As EventReminders.kt reads it.
    expect(reminder['payload'], startsWith('$day|'));
    final Map<dynamic, dynamic> daily = phone.scheduled.values.last;
    expect(daily['timeZoneName'], 'Asia/Kolkata');
    expect(daily['scheduledDateTime'], endsWith('T20:05:00'));
    expect(daily['payload'], 'daily');

    // Not known: the same moment in UTC.
    phone.scheduled.clear();
    phone.timeZone = null;
    await service.syncEventReminders(<EventModel>[trip]);
    final DateTime at = DateTime(trip.date.year, trip.date.month, trip.date.day, 9);
    expect(phone.scheduled.values.single['timeZoneName'], 'Etc/UTC');
    expect(phone.scheduled.values.single['scheduledDateTime'],
        at.toUtc().toIso8601String().substring(0, 19));
  });

  testWidgets('without habits there is no reminder to check them in',
      (WidgetTester tester) async {
    final Device device = await newDevice(synced: false);
    await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: Uint8List(0));
    final ProviderContainer container =
        ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(device.sync),
      notificationServiceProvider.overrideWithValue(service),
    ]);
    final Box<HabitModel> box = Hive.box<HabitModel>(HiveBoxes.habits);
    container.read(habitsProvider);
    Future<int> reminders() async {
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      return phone.scheduled.length;
    }

    await service.setHabitReminder(20 * 60);
    expect(await reminders(), 0);
    await box.put('a', HabitModel.fromMap(<String, dynamic>{'id': 'a'}));
    expect(await reminders(), 1);
    await box.put('b', HabitModel.fromMap(<String, dynamic>{'id': 'b'}));
    await box.delete('a');
    expect(await reminders(), 1);
    await box.delete('b');
    expect(await reminders(), 0);
    // Nor does the next start of the app bring it back.
    await service.scheduleDailyReminders();
    expect(await reminders(), 0);
    expect(service.habitReminderMinute, 20 * 60);

    container.dispose();
    await box.close();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the habit reminder stays away for the day once all are checked',
      (WidgetTester tester) async {
    final Device device = await newDevice(synced: false);
    final Box<HabitModel> box = await Hive.openBox<HabitModel>(
        HiveBoxes.habits,
        bytes: Uint8List(0));
    final ProviderContainer container =
        ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(device.sync),
      notificationServiceProvider.overrideWithValue(service),
    ]);
    final DateTime now = DateTime.now();
    HabitModel habit(String id, {bool isDone = false}) =>
        HabitModel.fromMap(<String, dynamic>{
          'id': id,
          'checkIns': <DateTime>[if (isDone) now],
        });
    String day(int by) => DateTime(now.year, now.month, now.day + by)
        .toIso8601String()
        .substring(0, 10);
    Future<String> next() async {
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final Map<dynamic, dynamic> daily = phone.scheduled.values.single;
      // Still comes every day after that.
      expect(daily['matchDateTimeComponents'], isNotNull);
      return (daily['scheduledDateTime'] as String).substring(0, 10);
    }

    container.read(habitsProvider);
    // The last minute of the day is always to come.
    await service.setHabitReminder(24 * 60 - 1);
    await box.put('a', habit('a'));
    await box.put('b', habit('b'));
    expect(await next(), day(0));
    await box.put('a', habit('a', isDone: true));
    expect(await next(), day(0));
    phone.showing[999001] = <String, Object?>{'id': 999001};
    await box.put('b', habit('b', isDone: true));
    expect(await next(), day(1));
    expect(phone.showing, isEmpty);
    // Nor does the next start of the app bring it back.
    await service.scheduleDailyReminders();
    expect(await next(), day(1));
    // Taken back, or one more to do.
    await box.put('b', habit('b'));
    expect(await next(), day(0));
    await box.delete('b');
    expect(await next(), day(1));
    await box.put('c', habit('c'));
    expect(await next(), day(0));
    // Checked and unchecked faster than the phone answers.
    await box.put('c', habit('c', isDone: true));
    await tester.pump(const Duration(milliseconds: 1));
    await box.put('c', habit('c'));
    expect(await next(), day(0));

    container.dispose();
    await box.close();
    debugDefaultTargetPlatformOverride = null;
  });

  test('the alert for today ends with the day', () async {
    await service.showLiveEventNotification(
        <EventModel>[event('party', 0, reminderDays: <int>[1])]);
    final int millis = phone
        .showing.values.single['platformSpecifics']['timeoutAfter'] as int;
    expect(millis, inInclusiveRange(1, const Duration(hours: 25).inMilliseconds));
  });

  test('one bad event does not stop the reminders of the others', () async {
    phone.brokenTitle = '* broken';
    await service.syncEventReminders(<EventModel>[
      event('huge', 9, reminderDays: <int>[1 << 62, -(1 << 62), 400, -1]),
      event('broken', 3),
      event('good', 9),
    ]);
    expect(phone.titles(phone.scheduled), <String>['* good']);
  });

  test('a reminder more than a year ahead is kept', () async {
    await service.syncEventReminders(<EventModel>[
      event('trip', 4000, reminderDays: <int>[400, 3660, 3661]),
    ]);
    expect(phone.scheduled, hasLength(2));
  });

  test('more rounds of repeating events only take what others leave', () async {
    final EventModel weekly = event('weekly', 1, recurrence: 'weekly');
    await service.syncEventReminders(<EventModel>[weekly]);
    expect(phone.scheduled.length, 26);

    // As many as there is room for, all later than most of the weekly ones.
    await service.syncEventReminders(<EventModel>[
      weekly,
      for (int i = 0; i < 195; i++) event('$i', 300 + i),
    ]);
    expect(
        <String>{for (final Object? t in phone.titles(phone.scheduled)) '$t'}
            .length,
        196);
  });

  test('repeating events do not fill the list with later rounds', () async {
    // None of them is due today, which would depend on the time of the test.
    EventModel weekly(int i) =>
        event('$i', i, recurrence: 'weekly', reminderDays: <int>[0, 1, 7]);
    await service.syncEventReminders(<EventModel>[
      for (int i = 2; i <= 4; i++) weekly(i),
    ]);
    // 45 that always come, and what is left of 50.
    expect(phone.scheduled, hasLength(50));

    await service.syncEventReminders(<EventModel>[
      for (int i = 2; i <= 5; i++) weekly(i),
    ]);
    expect(phone.scheduled, hasLength(60));
  });

  test('Android shows the live progress by itself, and the app only clears up',
      () async {
    final EventModel trip = event('trip', 3, live: true);
    int asked = 0;
    service.onLiveProgress = () => asked++;
    await service.showLiveEventNotification(<EventModel>[trip]);
    expect(phone.showing, isEmpty);
    expect(asked, 1);
    // Where nothing counts while the app is closed, it says what stays true.
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    expect(progressText(trip, today),
        contains('${DateTime(now.year, now.month, now.day + 3).year}'));
    // Counts up from the first date, as in the app.
    expect(
        progressText(
            event('job', -400, recurrence: 'yearly', mode: 'countup'), today),
        startsWith('Since '));
  });

  test('the live notification of a day takes the place of the others', () async {
    final List<EventModel> events = <EventModel>[
      event('trip', 3, live: true),
      event('party', 0, reminderDays: <int>[1], live: true),
      event('wedding', -100, live: true),
      event('exam', 0, reminderDays: <int>[1]),
    ];
    await service.showLiveEventNotification(events);
    expect(phone.titles(phone.showing),
        <String>['* exam is today!']);
    // Started for a milestone, and for one that is not shown by itself.
    service.liveDays = const LiveDays(
        running: <String>{'wedding'}, ended: <String>{'exam'});
    await service.showLiveEventNotification(events);
    expect(phone.titles(phone.showing), isEmpty);
  });

  testWidgets('allowing notifications in the settings brings them all',
      (WidgetTester tester) async {
    phone.areNotificationsAllowed = false;
    final Device device = await newDevice(synced: false);
    final Box<EventModel> box = await Hive.openBox<EventModel>(HiveBoxes.events,
        bytes: Uint8List(0));
    await box.put('trip', event('trip', 3, live: true));
    final ProviderContainer container =
        ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(device.sync),
      pinSecurityServiceProvider
          .overrideWithValue(PinSecurityService(settingsBox: null)),
    ]);
    container.read(eventsProvider);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final int before = phone.scheduled.length;

    phone.areNotificationsAllowed = true;
    <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    container.dispose();
    await tester.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
    expect(before, 0);
    expect(phone.titles(phone.scheduled), <String>['* trip']);
  });
}
