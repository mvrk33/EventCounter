import 'dart:convert';
import 'dart:io';

import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/providers/care_reminders_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/widgets/home_screen.dart';
import 'package:event_counter/features/widgets/widget_sync.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' show careTask, event, habit;
import '../classic_app.dart';

void main() {
  useClassicApp();
  const MethodChannel channel = MethodChannel('event_counter/app');
  final TestDefaultBinaryMessenger messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final List<Map<String, Object?>> inbox = <Map<String, Object?>>[];
  Map<String, dynamic>? plan;
  bool canConfirm = true;
  bool canTell = true;
  late ProviderContainer container;

  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final String day = today.toIso8601String().substring(0, 10);

  setUp(() {
    inbox.clear();
    plan = null;
    canConfirm = canTell = true;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      switch (call.method) {
        case 'readWidgetInbox':
          return <String>[
            for (final Map<String, Object?> entry in inbox) jsonEncode(entry),
          ];
        case 'confirmWidgetInbox':
          if (!canConfirm) throw PlatformException(code: 'files');
          inbox.removeWhere((Map<String, Object?> e) =>
              (call.arguments as List<dynamic>).contains(e['id']));
        case 'placedWidgets':
          if (!canTell) throw PlatformException(code: 'files');
          return <Object?>[
            for (final String kind in <String>['year', 'due'])
              <Object?, Object?>{'kind': kind, 'choice': <Object?>[]},
          ];
        case 'setWidgetPlan':
          plan = jsonDecode(call.arguments as String) as Map<String, dynamic>;
      }
      return null;
    });
    container = ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(sync),
      notificationServiceProvider.overrideWithValue(notifications),
    ]);
  });
  tearDown(() {
    container.dispose();
    channel.setMethodCallHandler(null);
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> wait() =>
      Future<void>.delayed(const Duration(milliseconds: 400));
  Future<void> round() => container.read(widgetSyncProvider).run();
  HabitModel saved() => habitsBox.get('a')!;
  void tick(String id, {bool done = true, int by = 0}) =>
      inbox.add(<String, Object?>{
        'id': id, 'kind': 'habit', 'habit': 'a', 'day': day, 'done': done, //
        'at': DateTime.now().millisecondsSinceEpoch + by,
      });

  test('the phone gets what it is tested with, and is understood', () {
    final Map<String, dynamic> example = jsonDecode(
        File('test/features/widgets/widget_plan.json')
            .readAsStringSync()) as Map<String, dynamic>;
    final HabitModel read = habit('a').copyWith(
      title: 'Read',
      emoji: '📚',
      color: 0xFF6A63C2,
      checkIns: <DateTime>[
        DateTime(2026, 12, 20),
        DateTime(2026, 12, 28),
        DateTime(2026, 12, 29),
      ],
      dayLog: <String, int>{'2026-12-20': 5, '2026-12-29': 1000},
    );
    final Map<String, dynamic> sent = jsonDecode(jsonEncode(widgetPlan(
      habits: <HabitModel>[read],
      today: DateTime(2026, 12, 30),
      isAppLocked: false,
      accent: 0xB4400F,
      tint: const Tint(210, 80),
      reminders: const <EventModel>[],
      events: <EventModel>[
        event('w', title: 'Our wedding').copyWith(
            date: DateTime(2024, 4, 4),
            emoji: '💍',
            createdAt: DateTime(2024, 5, 4)),
      ],
    ))) as Map<String, dynamic>;
    // More milestones follow, for when the app is not opened.
    expect(sent['rows'], hasLength(3));
    (sent['rows'] as List<dynamic>)
      ..removeWhere((dynamic row) => row['a'] != '1000 days')
      ..single['n'] = 0
      ..single['c'] = 11084864;
    // The colour follows the accent.
    (sent['habits'] as List<dynamic>).single['color'] = 6972354;
    expect(sent, example['plan']);

    final HabitTick tick =
        WidgetEntry.fromJson(example['tick'] as Map<String, dynamic>)
            as HabitTick;
    expect(tick.on(read).isCheckedOn(DateTime(2026, 12, 30)), isTrue);
  });

  test('events and the choice of Days or Months are sent', () async {
    container.read(widgetSyncProvider);
    await wait();
    expect(plan!['rows'], isEmpty);
    expect(plan!['unit'], 'days');
    await eventsBox.put('e', event('e', title: 'Party'));
    await wait();
    expect((plan!['rows'] as List<dynamic>).single['t'], 'Party');
    container.read(countInProvider.notifier).state = CountIn.years;
    await wait();
    expect(plan!['unit'], 'years');
    // Each of them is sent, not only that it is not days.
    container.read(countInProvider.notifier).state = CountIn.months;
    await wait();
    expect(plan!['unit'], 'months');
    container.read(countInProvider.notifier).state = CountIn.exact;
    await wait();
    expect(plan!['unit'], 'years');
    expect((plan!['rows'] as List<dynamic>).single, isNot(contains('k')));
    // One with a unit of its own.
    container.read(countInOfProvider.notifier).state = <String, CountIn>{
      'e': CountIn.months,
    };
    await wait();
    expect((plan!['rows'] as List<dynamic>).single['k'], 'months');
    container.read(countInProvider.notifier).state = CountIn.days;
    await container.read(pinSecurityServiceProvider).setAppLockEnabled(true);
    await wait();
    expect(jsonEncode(plan!['rows']), isNot(contains('Party')));
  });

  test('the boards of the widgets on the home screen are sent', () async {
    canTell = false;
    await round();
    // It tries again later, and Android goes on with what it has.
    expect(plan, isNull);
    canTell = true;
    await round();
    final Map<String, dynamic> boards = plan!['boards'] as Map<String, dynamic>;
    final Map<String, dynamic> moon = boards['moon'] as Map<String, dynamic>;
    expect((moon['days'] as Map<String, dynamic>).keys.elementAt(1), day);
    // Android draws it alone.
    expect(boards, isNot(contains('year')));
  });

  test('a new reminder reaches its widget at once', () async {
    container.read(widgetSyncProvider);
    await wait();
    Map<String, dynamic> tasks() => ((plan!['boards']
        as Map<String, dynamic>)['due'] as Map<String, dynamic>)['tasks']
        as Map<String, dynamic>;
    expect(tasks(), isEmpty);
    await careBox.put('a', careTask('a', title: 'Tablets'));
    await wait();
    expect((tasks()['a'] as Map<String, dynamic>)['t'], 'Tablets');
  });

  test('a tick reaches the habit once, with its time', () async {
    await habitsBox.put('a', habit('a'));
    tick('1');
    canConfirm = false;
    await round();
    expect(saved().isCheckedOn(today), isTrue);
    expect(saved().dayLog[day], inbox.single['at']);
    final DateTime updated = saved().updatedAt;
    // It comes again, as it could not be confirmed.
    await round();
    expect(saved().updatedAt, updated);
    // Taken back in the app meanwhile.
    await container.read(habitsProvider.notifier).toggleDay(saved(), today);
    canConfirm = true;
    await round();
    expect(saved().isCheckedOn(today), isFalse);
    expect(inbox, isEmpty);
    expect((plan!['habits'] as List<dynamic>).single['done'], isEmpty);
  });

  test('a tick that was taken back at once leaves the day open', () async {
    await habitsBox.put('a', habit('a'));
    tick('1');
    tick('2', done: false, by: 1);
    await round();
    expect(saved().isCheckedOn(today), isFalse);
    expect(saved().dayLog[day], isNegative);
    tick('3', by: 2);
    await round();
    expect(saved().isCheckedOn(today), isTrue);
  });

  test('a tick of a deleted habit does nothing', () async {
    tick('1');
    await round();
    expect(inbox, isEmpty);
    expect(habitsBox, isEmpty);
  });

  test('a new event is saved once, also if it is deleted in between', () async {
    final EventModel party = event('party', title: 'Party');
    inbox.add(<String, Object?>{
      'id': 'party', 'kind': 'event', 'event': party.toJson(), //
      'reminders': <Object?>[],
    });
    canConfirm = false;
    await round();
    expect(eventsBox.get('party')!.title, 'Party');
    await container.read(eventsProvider.notifier).deleteEvent('party');
    canConfirm = true;
    await round();
    expect(eventsBox, isEmpty);
    expect(inbox, isEmpty);
  });

  test('what cannot be saved stays, and no plan is sent', () async {
    inbox.add(<String, Object?>{
      'id': 'party', 'kind': 'event', //
      'event': event('party').toJson(),
    });
    sync.saveError = Exception('No free storage');
    await round();
    // The round at the start may have followed already.
    if (eventsBox.isEmpty) expect(inbox, hasLength(1));
    await round();
    expect(eventsBox, hasLength(1));
    expect(inbox, isEmpty);
  });

  test('a widget is heard while the app is open', () async {
    await habitsBox.put('a', habit('a'));
    container.read(careReminderSyncProvider);
    container.read(widgetSyncProvider);
    await wait();
    tick('1');
    await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('widgetChanged')),
        null);
    await wait();
    expect(saved().isCheckedOn(today), isTrue);
  });

  test('the lock takes the names away, and a new accent changes the colours',
      () async {
    await habitsBox.put('a', habit('a').copyWith(title: 'Secret'));
    await round();
    await wait();
    final Map<String, dynamic> before = plan!;
    expect(jsonEncode(before), contains('Secret'));
    container
        .read(lookColoursProvider.notifier)
        .change((LookColours now) => now.withAccent(const Tint(210, 100)));
    await wait();
    expect(plan!['hue'], 210);
    expect(plan!['accent'], isNot(before['accent']));
    await container.read(pinSecurityServiceProvider).setAppLockEnabled(true);
    await wait();
    expect(plan!['hidden'], isTrue);
    expect((plan!['habits'] as List<dynamic>).single.keys,
        unorderedEquals(<String>['id', 'done', 'log']));
  });
}
