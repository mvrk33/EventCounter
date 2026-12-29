import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/services/care_reminders.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final TestDefaultBinaryMessenger messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const MethodChannel channel = MethodChannel('event_counter/app');
  final Map<String, dynamic> examples = jsonDecode(
      File('test/features/care/care_reminders.json')
          .readAsStringSync()) as Map<String, dynamic>;
  final CareReminders care = CareReminders();
  late List<MethodCall> calls;
  late Map<String, Object?> answers;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls = <MethodCall>[];
    answers = <String, Object?>{};
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      final Object? answer = answers[call.method];
      if (answer is Exception) throw answer;
      return answer;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  Future<void> tell(String method) => messenger.handlePlatformMessage(
      channel.name, channel.codec.encodeMethodCall(MethodCall(method)), null);

  test('a plan has the form that Kotlin reads', () async {
    final CareReminderPlan plan = CareReminderPlan(
      tasks: <CareReminderTask>[
        CareReminderTask(
          id: 'vitamins',
          title: 'Vitamin D',
          emoji: '💊',
          folder: 'Health',
          again: CareAgain.halfHour,
          over: DateTime(2027, 1, 7, 8),
        ),
        CareReminderTask(
          id: 'nails',
          title: 'A secret',
          emoji: '💅',
          isHidden: true,
          folder: 'Health',
          again: CareAgain.daily,
          repeat: CareReminderRepeat(
            every: 3,
            unit: CareUnit.weeks,
            until: DateTime(2027, 12, 31),
          ),
        ),
        const CareReminderTask(
          id: 'drops',
          title: 'Eye drops',
          repeat: CareReminderRepeat(
            every: 8,
            unit: CareUnit.hours,
            minute: 0,
            hasTime: true,
          ),
        ),
      ],
      reminders: <CareReminder>[
        CareReminder(
            taskId: 'vitamins',
            slot: '202612280800',
            at: DateTime(2026, 12, 28, 8, 0, 30)),
        CareReminder(
            taskId: 'drops',
            slot: 'h29971440',
            at: DateTime.utc(2026, 12, 26, 12)),
        CareReminder(
            taskId: 'nails', slot: '20261229', at: DateTime(2026, 12, 29, 9)),
        CareReminder(
            taskId: 'vitamins',
            slot: '202612290800',
            at: DateTime(2026, 12, 29, 8)),
      ],
      end: DateTime(2027, 2, 26, 9),
    );
    expect(await care.sendPlan(plan), isTrue);
    expect(calls.single.method, 'setCarePlan');
    final String sent = calls.single.arguments as String;
    expect(jsonDecode(sent), examples['plan']);
    expect(sent, isNot(contains('secret')));
  });

  test('too many reminders are cut off, and the end says so', () {
    CareReminderPlan plan(DateTime? end) => CareReminderPlan(
          reminders: <CareReminder>[
            for (int i = 1600; i > 0; i--)
              CareReminder(
                  taskId: 'a', slot: '$i', at: DateTime(2027, 1, 1, 0, i)),
          ],
          end: end,
        );
    for (final DateTime? end in <DateTime?>[null, DateTime(2028)]) {
      final Map<String, dynamic> json = plan(end).toJson();
      final List<dynamic> kept = json['reminders'] as List<dynamic>;
      expect(kept, hasLength(1500));
      expect((kept.last as Map<String, dynamic>)['slot'], '1500');
      expect(json['end'], '2027-01-02T01:00');
    }
    expect(plan(DateTime(2027)).toJson()['end'], '2027-01-01T00:00');
    expect(const CareReminderPlan().toJson(), <String, dynamic>{
      'tasks': <String, dynamic>{},
      'reminders': <dynamic>[],
    });
  });

  test('only the ticks that were read are confirmed', () async {
    answers['readCareInbox'] = <String>[
      '{"id":"1798444800000-ab12","task":"nails","slot":"20261228",'
          '"action":"done","at":1798444800000}',
      '{"id":"1798444800001-x9y8","task":"drops","slot":"h29971440",'
          '"action":"skip","at":1798444800001}',
    ];
    final List<CareTick> ticks = (await care.readInbox())!;
    expect(ticks.map((CareTick t) => t.taskId), <String>['nails', 'drops']);
    expect(ticks.map((CareTick t) => t.isSkipped), <bool>[false, true]);
    expect(ticks.first.slot, '20261228');
    expect(ticks.first.at.millisecondsSinceEpoch, 1798444800000);

    expect(await care.confirm(ticks), isTrue);
    expect(calls.last.method, 'confirmCareInbox');
    expect(calls.last.arguments,
        <String>['1798444800000-ab12', '1798444800001-x9y8']);
    calls.clear();
    expect(await care.confirm(<CareTick>[]), isTrue);
    expect(calls, isEmpty);
  });

  test('a failure on the Android side does not stop the app', () async {
    for (final String method in <String>[
      'readCareInbox',
      'confirmCareInbox',
      'setCarePlan',
      'canSetExactAlarms',
      'openExactAlarmSettings',
    ]) {
      answers[method] = PlatformException(code: 'care');
    }
    expect(await care.readInbox(), isNull);
    expect(
        await care.confirm(<CareTick>[
          CareTick(
              id: 'a',
              taskId: 'b',
              slot: 'c',
              isSkipped: false,
              at: DateTime(2027)),
        ]),
        isFalse);
    expect(await care.sendPlan(const CareReminderPlan()), isFalse);
    expect(await care.canBeExact(), isTrue);
    expect(await care.openExactSettings(), isFalse);
  });

  test('a tapped notification opens its task, at the start and later', () async {
    final List<String> opened = <String>[];
    int changes = 0;
    answers['takeOpenedCareTask'] = 'nails';
    final List<String> openedEvents = <String>[];
    answers['takeOpenedEvent'] = 'birthday';
    answers['takeNewEvent'] = 'dentist 5 jan';
    final List<String> typed = <String>[];
    await care.start(
        onInboxChanged: () => changes++,
        onNewEvent: typed.add,
        onOpenTask: opened.add,
        onOpenEvent: openedEvents.add);
    expect(opened, <String>['nails']);
    expect(typed, <String>['dentist 5 jan']);

    answers['takeOpenedCareTask'] = 'drops';
    await tell('careTaskOpened');
    expect(opened, <String>['nails', 'drops']);
    answers['takeOpenedCareTask'] = null;
    await tell('careTaskOpened');
    expect(opened, hasLength(2));

    // The same for the widget of an event.
    expect(openedEvents, <String>['birthday']);
    answers['takeOpenedEvent'] = 'trip';
    await tell('eventOpened');
    expect(openedEvents, <String>['birthday', 'trip']);

    expect(changes, 0);
    await tell('careInboxChanged');
    expect(changes, 1);
  });

  test('exact alarms are asked about and allowed on a page of Android',
      () async {
    answers['canSetExactAlarms'] = false;
    answers['openExactAlarmSettings'] = true;
    expect(await care.canBeExact(), isFalse);
    expect(await care.openExactSettings(), isTrue);
  });

  test('nothing happens on other phones', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await care.start(
        onInboxChanged: () {}, onOpenTask: (_) {}, onOpenEvent: (_) {});
    expect(care.isSupported, isFalse);
    expect(await care.readInbox(), isNull);
    expect(await care.sendPlan(const CareReminderPlan()), isFalse);
    expect(await care.canBeExact(), isTrue);
    expect(await care.openExactSettings(), isFalse);
    expect(calls, isEmpty);
  });
}
