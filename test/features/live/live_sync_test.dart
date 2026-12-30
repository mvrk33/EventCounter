import 'dart:convert';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/providers/care_reminders_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:event_counter/features/live/live_notifications.dart';
import 'package:event_counter/features/live/live_provider.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/notifications/notifications_allowed.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart' show event;
import '../classic_app.dart';

/// The Kotlin side, as far as the app sees it.
class _Android {
  final List<Map<String, Object?>> inbox = <Map<String, Object?>>[];
  final List<String> log = <String>[];
  final Set<String> broken = <String>{};
  final Set<String> running = <String>{};
  final Set<String> ended = <String>{};
  List<dynamic> cards = <dynamic>[];
  List<dynamic> keeps = <dynamic>[];
  bool canShow = true;
  bool isPromotionOff = false;

  void tick(String id, String event, String item) => inbox.add(
      <String, Object?>{'id': id, 'event': event, 'item': item, 'at': 1});

  Future<Object?> answer(MethodCall call) async {
    if (call.method == 'isLivePromotionOff') return isPromotionOff;
    if (!call.method.contains('Live')) return null;
    log.add(call.method);
    if (broken.contains(call.method)) throw PlatformException(code: 'live');
    switch (call.method) {
      case 'readLiveInbox':
        return <String>[
          for (final Map<String, Object?> tick in inbox) jsonEncode(tick),
        ];
      case 'confirmLiveInbox':
        inbox.removeWhere((Map<String, Object?> t) =>
            (call.arguments as List<dynamic>).contains(t['id']));
        return null;
      case 'setLiveCards':
        final Map<String, dynamic> sent =
            jsonDecode(call.arguments as String) as Map<String, dynamic>;
        cards = sent['cards'] as List<dynamic>;
        keeps = sent['keeps'] as List<dynamic>;
      case 'startLive':
        if (canShow && cards.any((dynamic c) => c['id'] == call.arguments)) {
          running.add(call.arguments as String);
        }
      case 'endLive':
        running.remove(call.arguments);
        ended.add(call.arguments as String);
    }
    return <String, List<String>>{
      'running': running.toList(),
      'ended': ended.toList(),
    };
  }
}

class _Notifications extends TestNotifications {
  bool isAllowed = true;
  bool agrees = false;

  @override
  Future<bool> hasNotificationPermission() async => isAllowed;

  @override
  Future<bool> requestPermissions({bool openSettings = true}) async =>
      isAllowed = agrees;
}

void main() {
  useClassicApp();
  const MethodChannel channel = MethodChannel('event_counter/app');
  final TestDefaultBinaryMessenger messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late _Android android;

  setUp(() {
    android = _Android();
    messenger.setMockMethodCallHandler(channel, android.answer);
  });
  tearDown(() {
    channel.setMethodCallHandler(null);
    messenger.setMockMethodCallHandler(channel, null);
  });

  EventModel party(
          {List<String> items = const <String>['Cake', 'Candles'],
          List<String> done = const <String>[]}) =>
      event('party', title: 'Party')
          .copyWith(checklist: items, checklistDone: done);

  group('the sync', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: <Override>[
        syncServiceProvider.overrideWithValue(sync),
        notificationServiceProvider.overrideWithValue(notifications),
      ]);
      addTearDown(container.dispose);
    });

    Future<void> wait([int milliseconds = 400]) =>
        Future<void>.delayed(Duration(milliseconds: milliseconds));
    List<String> done() => eventsBox.get('party')!.checklistDone;

    test('a tick reaches the event like one in the app, and only once',
        () async {
      final EventModel before = party();
      await eventsBox.put('party', before);
      android.tick('1', 'party', 'Cake');
      android.broken.add('confirmLiveInbox');
      final LiveSync live = container.read(liveSyncProvider);
      await wait();
      expect(done(), <String>['Cake']);
      expect(eventsBox.get('party')!.updatedAt.isAfter(before.updatedAt),
          isTrue);
      // The app knows it, so the new cards do as well.
      expect(android.cards.single['items'][0],
          <String, dynamic>{'text': 'Cake', 'done': true});

      // Taken back in the app before it could be confirmed.
      await container
          .read(eventsProvider.notifier)
          .toggleChecklistItem(before, 'Cake');
      android.broken.clear();
      await live.run();
      expect(done(), isEmpty);
      expect(android.inbox, isEmpty);
    });

    test('a tick of what is done, renamed or deleted changes nothing',
        () async {
      final EventModel before = party(done: <String>['Cake']);
      await eventsBox.put('party', before);
      android
        ..tick('1', 'party', 'Cake')
        ..tick('2', 'party', 'Old name')
        ..tick('3', 'gone', 'Cake');
      container.read(liveSyncProvider);
      await wait();
      expect(android.inbox, isEmpty);
      expect(done(), <String>['Cake']);
      expect(eventsBox.get('party')!.updatedAt, before.updatedAt);
      expect(eventsBox.length, 1);
    });

    test('a tick that cannot be saved stays, and no cards are sent', () async {
      await eventsBox.put('party', party());
      android.tick('1', 'party', 'Cake');
      sync.saveError = Exception('No free storage');
      final LiveSync live = container.read(liveSyncProvider);
      await wait();
      expect(android.inbox, hasLength(1));
      expect(android.log, isNot(contains('setLiveCards')));
      await live.run();
      expect(done(), <String>['Cake']);
      expect(android.inbox, isEmpty);
    });

    test('a button that is pressed while the app is open is taken over',
        () async {
      await eventsBox.put('party', party());
      container.read(careReminderSyncProvider);
      container.read(liveSyncProvider);
      await wait();
      android.tick('1', 'party', 'Candles');
      await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(const MethodCall('liveChanged')),
          null);
      await wait();
      expect(done(), <String>['Candles']);
    });

    test('changes of events and the app lock are sent', () async {
      container.read(liveSyncProvider);
      await wait();
      expect(android.cards, isEmpty);
      await eventsBox.put('party', party());
      await wait();
      expect(android.cards.single['title'], 'Today: Party');
      await container.read(pinSecurityServiceProvider).setAppLockEnabled(true);
      await wait();
      expect(android.cards.single['title'], '');
      expect(android.cards.single['items'], isEmpty);
      await eventsBox.delete('party');
      await wait();
      expect(android.cards, isEmpty);
    });

    test('the ordinary ones follow the switch for all notifications', () async {
      await eventsBox.put('party', party().copyWith(liveNotification: true));
      container.read(liveSyncProvider);
      await wait();
      expect(android.keeps.single['look']['name'], 'Party');
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put(NotificationService.allKey, false);
      notifications.onLiveProgress!();
      await wait();
      expect(android.keeps, isEmpty);
    });

    test('they have the colours the user chose', () async {
      await eventsBox.put('party', party());
      container.read(liveSyncProvider);
      await wait();
      final Object? before = android.cards.single['look']['color'];
      container.read(lookColoursProvider.notifier).change(
          (LookColours now) => LookColours(accent: const Tint(200, 70)));
      await wait();
      expect(android.cards.single['look']['color'], isNot(before));
    });
  });

  test('nothing comes by itself while all notifications are off', () async {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(sync),
      notificationServiceProvider.overrideWithValue(notifications),
    ]);
    addTearDown(container.dispose);
    await eventsBox.put('party', party().copyWith(liveNotification: true));
    container.read(liveSyncProvider);
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 400));
    await wait();
    expect(android.cards.map((dynamic c) => c['auto']), everyElement(isTrue));
    expect(android.keeps, isNotEmpty);
    android.running.add('party');
    await container.read(notificationsOnProvider.notifier).set(false);
    await wait();
    // Still there, so that today does not count as ended by Android.
    expect(android.cards, isNotEmpty);
    expect(android.cards.map((dynamic c) => c['auto']), everyElement(isFalse));
    expect(android.keeps, isEmpty);
    // Started by hand, it goes as well.
    expect(android.running, isEmpty);
    await container.read(notificationsOnProvider.notifier).set(true);
    await wait();
    expect(android.cards.map((dynamic c) => c['auto']), everyElement(isTrue));
  });

  group('the page of an event', () {
    late _Notifications phone;
    setUp(() => notifications = phone = _Notifications());

    Future<void> show(WidgetTester tester, EventModel event,
        {double textScale = 1, Size size = const Size(400, 2800)}) async {
      await tester.runAsync(() => eventsBox.put('party', event));
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await showScreen(tester, const EventPage(id: 'party'), size: size);
    }

    testWidgets('keeps it in view, and stops', (WidgetTester tester) async {
      await show(tester, party());
      expect(find.textContaining('tick the checklist there'), findsOneWidget);
      await tapText(tester, 'Keep it in view');
      expect(android.running, <String>{'party'});
      expect(phone.liveDays.running, <String>{'party'});
      expect(find.text('Keep it in view'), findsNothing);
      expect(find.text('Show it at the top of the screen too'), findsNothing);
      await tapText(tester, 'Stop showing it');
      expect(android.running, isEmpty);
      expect(find.text('Keep it in view'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('has nothing about it on other days',
        (WidgetTester tester) async {
      final DateTime now = DateTime.now();
      await show(
          tester,
          party().copyWith(
              date: DateTime(now.year, now.month, now.day + 1)));
      expect(find.text('Keep it in view'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('asks for notifications first', (WidgetTester tester) async {
      phone.isAllowed = false;
      await show(tester, party(items: <String>[]));
      await tapText(tester, 'Keep it in view');
      expect(android.running, isEmpty);
      expect(find.text('Notifications are off on this phone.'), findsOneWidget);
      phone.agrees = true;
      await tapText(tester, 'Keep it in view');
      expect(android.running, <String>{'party'});
      expect(find.text('Notifications are off on this phone.'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('offers to turn all on before it keeps it in view',
        (WidgetTester tester) async {
      await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
          .put(NotificationService.allKey, false));
      await show(tester, party(items: <String>[]));
      expect(find.text('Keep it in view'), findsNothing);
      expect(find.text('All notifications of the app are off on this phone.'),
          findsOneWidget);
      await tapText(tester, 'Turn them on');
      await tapText(tester, 'Keep it in view');
      expect(android.running, <String>{'party'});
      await closeApp(tester);
    });

    testWidgets('says so if the phone does not show it',
        (WidgetTester tester) async {
      android.canShow = false;
      await show(tester, party());
      await tapText(tester, 'Keep it in view');
      expect(find.textContaining('It could not be shown'), findsOneWidget);
      expect(find.text('Keep it in view'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('fits a small screen with large text, and offers the setting',
        (WidgetTester tester) async {
      android
        ..running.add('party')
        ..isPromotionOff = true;
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('security_app_lock_enabled_v1', true);
      await show(tester, party(),
          textScale: 2, size: const Size(320, 6000));
      await tapText(tester, 'Keep it in view');
      expect(find.text('Show it at the top of the screen too'), findsOneWidget);
      expect(find.textContaining('does not say which event'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeApp(tester);
    });
  });

  test('two equal answers of the phone are the same', () {
    expect(const LiveDays(running: <String>{'a'}, ended: <String>{'b'}),
        LiveDays(running: <String>{'a'}.toSet(), ended: <String>{'b'}));
    expect(const LiveDays(), isNot(const LiveDays(ended: <String>{'b'})));
  });
}
