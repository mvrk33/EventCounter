import 'dart:async';
import 'dart:convert';

import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/care/providers/care_reminders_provider.dart';
import 'package:event_counter/features/care/services/care_reminder_sync.dart';
import 'package:event_counter/features/care/services/care_reminders.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' show careTask, folder;
import '../classic_app.dart';

/// The Kotlin side: an inbox and the last plan.
class _Android {
  final List<Map<String, Object?>> inbox = <Map<String, Object?>>[];

  /// The steps, for example "confirm 1-aaaa".
  final List<String> log = <String>[];
  Map<String, dynamic>? plan;

  /// These methods fail.
  final Set<String> broken = <String>{};

  /// Called in the middle of a step.
  final Map<String, FutureOr<void> Function()> during =
      <String, FutureOr<void> Function()>{};
  String? openedTask;
  String? openedEvent;
  String? openedPage;
  bool canBeExact = true;
  int running = 0;

  void tick(String id, String task, String slot,
          {bool skip = false, bool undo = false}) =>
      inbox.add(<String, Object?>{
        'id': id, 'task': task, 'slot': slot, //
        'action': undo ? 'undo' : skip ? 'skip' : 'done',
        'at': int.parse(id.split('-').first),
      });

  List<String> get slots => <String>[
        for (final dynamic r in plan!['reminders'] as List<dynamic>)
          (r as Map<String, dynamic>)['slot'] as String,
      ];

  Future<Object?> answer(MethodCall call) async {
    switch (call.method) {
      case 'takeOpenedCareTask':
        final String? id = openedTask;
        openedTask = null;
        return id;
      case 'takeOpenedEvent':
        final String? id = openedEvent;
        openedEvent = null;
        return id;
      case 'takeOpenedPage':
        final String? page = openedPage;
        openedPage = null;
        return page;
      case 'canSetExactAlarms':
        return canBeExact;
      case 'readCareInbox' || 'confirmCareInbox' || 'setCarePlan':
        break;
      default:
        return null;
    }
    expectSync(++running, 1, reason: 'Two rounds at once');
    try {
      final List<String> answer = <String>[
        for (final Map<String, Object?> tick in inbox) jsonEncode(tick),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 1));
      await during.remove(call.method)?.call();
      if (broken.contains(call.method)) {
        log.add('${call.method} failed');
        throw PlatformException(code: 'care');
      }
      switch (call.method) {
        case 'readCareInbox':
          log.add('read');
          return answer;
        case 'confirmCareInbox':
          final List<dynamic> ids = call.arguments as List<dynamic>;
          log.add('confirm ${ids.join(' ')}');
          inbox.removeWhere((Map<String, Object?> t) => ids.contains(t['id']));
        case 'setCarePlan':
          log.add('plan');
          plan = jsonDecode(call.arguments as String) as Map<String, dynamic>;
      }
      return null;
    } finally {
      running--;
    }
  }
}

/// Storage that fails for some tasks.
class _Sync extends TestSync {
  _Sync() : super(auth);

  final Set<String> broken = <String>{};
  Completer<void>? waiting;

  @override
  Future<void> syncCare(CareTask task) async {
    if (broken.contains(task.id)) throw Exception('No free storage');
    await waiting?.future;
    await super.syncCare(task);
  }
}

void main() {
  useClassicApp();
  const MethodChannel channel = MethodChannel('event_counter/app');
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger = binding.defaultBinaryMessenger;
  late _Android android;
  late _Sync storage;
  late ProviderContainer container;
  DateTime today = DateTime(2026, 5, 3);

  setUp(() {
    android = _Android();
    storage = _Sync();
    messenger.setMockMethodCallHandler(channel, android.answer);
    container = ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(storage),
      todayProvider.overrideWith((Ref ref) => today),
    ]);
  });

  tearDown(() async {
    container.dispose();
    channel.setMethodCallHandler(null);
    messenger.setMockMethodCallHandler(channel, null);
    // Leaves the front, so that the next test can come back to it.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  Future<void> tell(String method) => messenger.handlePlatformMessage(
      channel.name, channel.codec.encodeMethodCall(MethodCall(method)), null);

  /// Longer than the wait after a change.
  Future<void> wait([int milliseconds = 400]) =>
      Future<void>.delayed(Duration(milliseconds: milliseconds));

  /// Joins the round that is running, or starts one.
  Future<void> round() => container.read(careReminderSyncProvider).run();

  /// Starts the app and forgets what happened until it was ready.
  Future<void> start() async {
    container.read(careReminderSyncProvider);
    await wait();
    android.log.clear();
  }

  String slotOf(CareTask task) {
    final DateTime d = task.start;
    String two(int n) => '$n'.padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}';
  }

  final int ms = DateTime.now().millisecondsSinceEpoch;

  test('a start reads, saves, confirms and plans, in this order', () async {
    final CareTask task = careTask('a');
    await careBox.put('a', task);
    android.tick('$ms-aaaa', 'a', slotOf(task));
    android.during['confirmCareInbox'] = () {
      expect(careBox.get('a')!.log.keys, <String>['$ms-aaaa']);
    };
    container.read(careReminderSyncProvider);
    await wait(100);
    expect(android.log, <String>['read', 'confirm $ms-aaaa', 'plan']);
    expect(careBox.get('a')!.handled[slotOf(task)]!.doneAt,
        DateTime.fromMillisecondsSinceEpoch(ms));
    expect(android.slots, isNot(contains(slotOf(task))));
    // The tick changed the task, which leads to one more round, and no more.
    await wait(800);
    expect(android.log.skip(3), <String>['read', 'plan']);
  });

  test('nothing is confirmed before it is stored', () async {
    final CareTask task = careTask('a');
    await careBox.put('a', task);
    android.tick('$ms-aaaa', 'a', slotOf(task));
    storage.waiting = Completer<void>();
    container.read(careReminderSyncProvider);
    await wait(100);
    expect(android.log, <String>['read']);
    storage.waiting!.complete();
    await wait(100);
    expect(android.log, <String>['read', 'confirm $ms-aaaa', 'plan']);
  });

  test('a tick that comes while a round runs gets one of its own', () async {
    final CareTask task = careTask('a');
    await careBox.put('a', task);
    await start();
    android.during['setCarePlan'] = () {
      android.tick('$ms-bbbb', 'a', slotOf(task), skip: true);
      tell('careInboxChanged');
    };
    await round();
    expect(android.log,
        <String>['read', 'plan', 'read', 'confirm $ms-bbbb', 'plan']);
    expect(careBox.get('a')!.handled[slotOf(task)]!.action,
        CareAction.skipped);
  });

  test('many calls at once make two rounds, one after the other', () async {
    await start();
    await Future.wait(<Future<void>>[for (int i = 0; i < 9; i++) round()]);
    // All of them came before the first round had looked for more.
    expect(android.log.length, lessThanOrEqualTo(4));
    expect(android.log.toSet(), <String>{'read', 'plan'});
    android.log.clear();
    // Right as a round ends.
    await round().then((_) => round());
    expect(android.log, <String>['read', 'plan', 'read', 'plan']);
  });

  test('a change while the plan is on its way is sent after it', () async {
    await start();
    android.during['setCarePlan'] = () => careBox.put('a', careTask('a'));
    await round();
    expect(android.plan!['tasks'], isEmpty);
    await wait();
    expect(android.plan!['tasks'], contains('a'));
  });

  test('without the inbox no plan is sent, and it is tried again', () async {
    await careBox.put('a', careTask('a'));
    android.broken.add('readCareInbox');
    await start();
    expect(android.plan, isNull);
    await round();
    expect(android.log, <String>['readCareInbox failed']);
    android.broken.clear();
    await round();
    expect(android.plan!['tasks'], contains('a'));
  });

  test('if it cannot confirm, the same tick comes again and counts once',
      () async {
    final CareTask task = careTask('a');
    await careBox.put('a', task);
    await start();
    android.broken.add('confirmCareInbox');
    android.tick('$ms-aaaa', 'a', slotOf(task));
    await round();
    expect(android.log, <String>['read', 'confirmCareInbox failed', 'plan']);
    expect(android.slots, isNot(contains(slotOf(task))));
    final CareTask saved = careBox.get('a')!;
    android.broken.clear();
    await round();
    expect(android.inbox, isEmpty);
    expect(careBox.get('a'), same(saved));
    expect(saved.ticksOf(slotOf(task)), hasLength(1));
  });

  test('what a widget takes back is open again, whatever was saved before',
      () async {
    final CareTask task = careTask('a');
    final String slot = slotOf(task);
    await careBox.put('a', task);
    await start();
    android.tick('$ms-aaaa', 'a', slot);
    await round();
    expect(careBox.get('a')!.handled, contains(slot));
    android.tick('${ms + 1}-bbbb', 'a', slot, undo: true);
    await round();
    expect(careBox.get('a')!.handled, isEmpty);
    expect(android.slots, contains(slot));

    // All at once, as the app was closed, and then ticked again.
    android
      ..tick('${ms + 2}-cccc', 'a', slot)
      ..tick('${ms + 3}-dddd', 'a', slot, undo: true)
      ..tick('${ms + 4}-eeee', 'a', slot)
      ..broken.add('confirmCareInbox');
    await round();
    final CareTask saved = careBox.get('a')!;
    expect(saved.handled[slot]!.id, '${ms + 4}-eeee');
    // It comes again and changes nothing.
    android.broken.clear();
    await round();
    expect(android.inbox, isEmpty);
    expect(careBox.get('a'), same(saved));
  });

  test('a tick that cannot be stored stays, and the others do not wait',
      () async {
    for (final String id in <String>['a', 'b']) {
      await careBox.put(id, careTask(id));
    }
    await start();
    final Object? before = android.plan;
    final String slot = slotOf(careBox.get('a')!);
    storage.broken.add('a');
    android
      ..tick('$ms-aaaa', 'a', slot)
      ..tick('$ms-bbbb', 'b', slot);
    await round();
    expect(android.log, <String>['read', 'confirm $ms-bbbb']);
    expect(android.plan, same(before));
    storage.broken.clear();
    await round();
    expect(android.inbox, isEmpty);
    expect(careBox.get('a')!.log, hasLength(1));
    expect(android.log.last, 'plan');
  });

  test('ticks of deleted and unreadable tasks do not hold up the others',
      () async {
    final CareTask task = careTask('a');
    await careBox.put('a', task);
    final CareTask newer = CareTask.fromMap(<String, dynamic>{
      ...careTask('new').toJson(),
      'unit': 'moons',
    });
    await careBox.put('new', newer);
    await start();
    android
      ..tick('$ms-aaaa', 'gone', slotOf(task))
      ..tick('$ms-bbbb', 'new', slotOf(task))
      ..tick('$ms-cccc', 'a', slotOf(task));
    await round();
    expect(android.log,
        <String>['read', 'confirm $ms-aaaa $ms-cccc', 'plan']);
    expect(careBox.get('a')!.log, hasLength(1));
    expect(careBox.get('new'), same(newer));
    expect(careBox.containsKey('gone'), isFalse);

    // This version, or another phone, can read it later on.
    await careBox.put('new', careTask('new'));
    await round();
    expect(android.inbox, isEmpty);
    expect(careBox.get('new')!.log, hasLength(1));
  });

  testWidgets('a round that failed is tried again, later each time',
      (WidgetTester tester) async {
    final CareReminderSync rounds = CareReminderSync(
      reminders: CareReminders(),
      save: (_) async => true,
      plan: () => const CareReminderPlan(),
    );
    android.broken.add('setCarePlan');
    rounds.run().ignore();
    await tester.pump(const Duration(seconds: 1));
    expect(android.log, <String>['read', 'setCarePlan failed']);
    await tester.pump(const Duration(seconds: 28));
    expect(android.log, hasLength(2));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(android.log, hasLength(4));
    await tester.pump(const Duration(seconds: 50));
    expect(android.log, hasLength(4));
    android.broken.clear();
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(android.log.skip(4), <String>['read', 'plan']);
    await tester.pump(const Duration(hours: 2));
    expect(android.log, hasLength(6));

    android.broken.add('readCareInbox');
    rounds.run().ignore();
    await tester.pump(const Duration(seconds: 1));
    rounds.dispose();
    await tester.pump(const Duration(hours: 2));
    expect(android.log, hasLength(7));
  });

  test('a change of a task, a folder or the app lock sends a plan, once',
      () async {
    await start();
    Map<String, dynamic> sent() =>
        (android.plan!['tasks'] as Map<String, dynamic>)['a']
            as Map<String, dynamic>;
    final CareNotifier care = container.read(careProvider.notifier);
    await careBox.put('a', careTask('a'));
    await care.editTask('a', title: 'One');
    await care.editTask('a', title: 'Two', folderId: 'f');
    await wait();
    expect(android.log, <String>['read', 'plan']);
    expect(sent()['title'], 'Two');

    await foldersBox.put('f', folder('f').copyWith(hideNames: true));
    await wait();
    expect((sent()['title'], sent()['hidden']), ('', true));
    await foldersBox.delete('f');
    await wait();
    expect(sent()['hidden'], isFalse);

    await container.read(pinSecurityServiceProvider).setAppLockEnabled(true);
    await wait();
    expect(sent()['hidden'], isTrue);
    await care.deleteTask('a');
    await wait();
    expect(android.plan!['tasks'], isEmpty);
  });

  test('a new day and the return to the front send a plan', () async {
    await start();
    today = DateTime(2026, 5, 4);
    container.invalidate(todayProvider);
    await wait();
    expect(android.log, <String>['read', 'plan']);
    android.log.clear();
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await wait(50);
    expect(android.log, <String>['read', 'plan']);
  });

  test('a change just before the app is left does not wait', () async {
    await start();
    await careBox.put('a', careTask('a'));
    await wait(20);
    expect(android.log, isEmpty);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await wait(50);
    expect(android.plan!['tasks'], contains('a'));
  });

  test('switched off, there are no reminders, but ticks are still saved',
      () async {
    final CareTask task = careTask('a');
    await careBox.put('a', task);
    await start();
    expect(container.read(careRemindersOnProvider), isTrue);
    await container.read(careRemindersOnProvider.notifier).set(false);
    await wait();
    expect(android.plan,
        <String, dynamic>{'tasks': <String, dynamic>{}, 'reminders': <dynamic>[]});
    android.tick('$ms-aaaa', 'a', slotOf(task));
    await round();
    expect(careBox.get('a')!.log, hasLength(1));
    expect(android.inbox, isEmpty);

    container.invalidate(careRemindersOnProvider);
    expect(container.read(careRemindersOnProvider), isFalse);
    await container.read(careRemindersOnProvider.notifier).set(true);
    await wait();
    expect(android.plan!['tasks'], contains('a'));
  });

  test('a tapped notification waits for the app to be unlocked, and opens once',
      () async {
    await container.read(pinSecurityServiceProvider).setAppLockEnabled(true);
    android.openedTask = 'a';
    final List<String?> seen = <String?>[];
    container.listen(
        openedCareTaskProvider, (_, String? id) => seen.add(id));
    await start();
    final OpenedItem opened =
        container.read(openedCareTaskProvider.notifier);
    expect(container.read(openedCareTaskProvider), isNull);
    expect(opened.take(), isNull);
    container.read(appLockedProvider.notifier).state = false;
    await wait(20);
    expect(seen, <String>['a']);
    expect(opened.take(), 'a');
    expect(opened.take(), isNull);

    // Again the same, while the app is open.
    android.openedTask = 'a';
    await tell('careTaskOpened');
    expect(container.read(openedCareTaskProvider), 'a');
    expect(opened.take(), 'a');
    container.read(appLockedProvider.notifier).state = true;
    container.read(appLockedProvider.notifier).state = false;
    expect(container.read(openedCareTaskProvider), isNull);
  });

  test('of a notification and a widget, the one tapped last opens', () async {
    await container.read(pinSecurityServiceProvider).setAppLockEnabled(true);
    android.openedEvent = 'birthday';
    await start();
    expect(container.read(openedEventProvider), isNull);
    final StateController<bool> locked =
        container.read(appLockedProvider.notifier);
    locked.state = false;
    expect(container.read(openedEventProvider), 'birthday');
    locked.state = true;
    // Still locked, the user goes back and taps a notification.
    android.openedTask = 'a';
    await tell('careTaskOpened');
    locked.state = false;
    expect(container.read(openedEventProvider), isNull);
    expect(container.read(openedCareTaskProvider), 'a');

    android.openedEvent = 'trip';
    await tell('eventOpened');
    expect(container.read(openedCareTaskProvider), isNull);
    android.openedPage = 'sky';
    await tell('eventOpened');
    expect(container.read(openedEventProvider), isNull);
    expect(container.read(openedPageProvider), 'sky');
    android.openedEvent = 'trip';
    await tell('eventOpened');
    expect(container.read(openedPageProvider), isNull);
    expect(container.read(openedEventProvider.notifier).take(), 'trip');
    expect(container.read(openedEventProvider), isNull);
  });

  test('exact alarms are asked about again on the return to the front',
      () async {
    android.canBeExact = false;
    container.listen(careExactAlarmsProvider, (_, __) {});
    expect(await container.read(careExactAlarmsProvider.future), isFalse);
    android.canBeExact = true;
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await wait(20);
    expect(await container.read(careExactAlarmsProvider.future), isTrue);
  });
}
