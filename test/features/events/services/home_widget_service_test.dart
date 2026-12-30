import 'dart:convert';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/services/home_widget_service.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/fake_phone.dart';

EventModel _event(
  String title,
  DateTime date, [
  EventRecurrence recurrence = EventRecurrence.once,
]) {
  return EventModel(
    id: title,
    title: title,
    date: date,
    category: 'Other',
    color: 0xFF2196F3,
    emoji: '🎉',
    notes: '',
    mode: EventMode.countdown,
    reminderDays: const <int>[],
    countUnit: EventCountUnit.days,
    recurrence: recurrence,
    createdAt: date,
    updatedAt: date,
  );
}

class _Events extends StateNotifier<List<EventModel>>
    implements EventsNotifier {
  _Events(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  final DateTime today = DateTime(2026, 12, 27);

  List<String> schedule(List<EventModel> events) => <String>[
        for (final dynamic e in jsonDecode(
            EventHomeWidgetService.buildSchedule(events, today)) as List)
          '${e['d']} ${e['t']}',
      ];

  test('lists upcoming days soonest first, today included', () {
    expect(
      schedule(<EventModel>[
        _event('later', DateTime(2027, 3, 1)),
        _event('past', DateTime(2020)),
        _event('today', DateTime(2026, 12, 27, 18)),
      ]),
      <String>['2026-12-27 today', '2027-03-01 later'],
    );
  });

  test('of several events on one day, shows the same as the app', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (int count = 5; count <= 120; count += 5) {
      final List<EventModel> events = <EventModel>[
        for (int i = 0; i < count; i++)
          _event('$i', i % 3 == 0 ? DateTime(2020 + i % 5) : DateTime(2027, 1, 1 + i % 4)),
      ];
      final ProviderContainer app = ProviderContainer(overrides: <Override>[
        eventsProvider.overrideWith((_) => _Events(events)),
        todayProvider.overrideWithValue(today),
      ]);
      expect(schedule(events).first.split(' ').last,
          app
              .read(datedEventsProvider)
              .firstWhere((DatedEvent e) => !e.next.isBefore(today))
              .event
              .title,
          reason: '$count events');
      app.dispose();
    }
  });

  test('stores the recurrence, so the widget can move on by itself', () {
    final List<dynamic> list =
        jsonDecode(EventHomeWidgetService.buildSchedule(<EventModel>[
      _event('once', DateTime(2027, 6, 1)),
      _event('monthly', DateTime(2020, 1, 31), EventRecurrence.monthly),
    ], today)) as List<dynamic>;
    expect(list, <Map<String, String>>[
      // The first date, or a 31st would be lost after a shorter month.
      <String, String>{
        'd': '2020-01-31', 't': 'monthly', 'e': '🎉', 'r': 'monthly',
        'i': 'monthly', //
      },
      <String, String>{
        'd': '2027-06-01', 't': 'once', 'e': '🎉', 'r': 'once',
        'i': 'once', //
      },
    ]);
  });

  test('stays small with many events', () {
    final List<String> days = schedule(<EventModel>[
      for (int i = 0; i < 600; i++)
        _event('e$i', DateTime(2028, 12, 31 - i), EventRecurrence.weekly),
    ]);
    // Enough for the coming months, as the app may not be opened for long.
    expect(days, hasLength(500));
    expect(days.first, '2027-05-12 e599');
  });

  test('counts up from the first date where that was chosen', () {
    List<dynamic> own(DateTime date) =>
        jsonDecode(EventHomeWidgetService.buildOwnSchedule(
          <EventModel>[
            _event('job', date, EventRecurrence.yearly)
                .copyWith(mode: EventMode.countup),
          ],
          today,
        )) as List<dynamic>;
    expect(own(DateTime(2020, 5, 1)).single['d'], '2020-05-01');
    // Not as repeating, or it would count down from tomorrow on.
    expect(own(today).single['r'], 'once');

    // For the next event, only the coming date matters.
    expect(
      schedule(<EventModel>[
        _event('birthday', DateTime(1990, 1, 5), EventRecurrence.yearly)
            .copyWith(mode: EventMode.countup),
        _event('trip', DateTime(2027, 6, 1)),
      ]).first,
      '1990-01-05 birthday',
    );
  });

  test('has the card of the app, but not that of an event without a name', () {
    ({int color, String picture}) card(EventModel event) =>
        (color: 0xB53A80, picture: event.title);
    final List<EventModel> events = <EventModel>[
      _event('cake', DateTime(2027, 1, 1)),
      _event('secret', DateTime(2027, 1, 2)),
    ];
    List<dynamic> list({required bool hideNames}) => jsonDecode(
        EventHomeWidgetService.buildSchedule(events, today,
            card: card, hideNames: hideNames)) as List<dynamic>;
    expect(<Object?>[for (final dynamic e in list(hideNames: false)) e['p']],
        <String>['cake', 'secret']);
    expect(list(hideNames: false).first['c'], 0xB53A80);
    final List<dynamic> hidden = list(hideNames: true);
    expect(hidden.first['p'], 'cake');
    expect(hidden.last['p'], isNull);
    expect(hidden.last['c'], isNull);
  });

  test('lists the events to choose from, past ones last', () {
    final List<dynamic> list = jsonDecode(EventHomeWidgetService.buildEventList(
      <EventModel>[
        _event('old', DateTime(2020)),
        _event('recent', DateTime(2026, 12, 1)),
        _event('weekly', DateTime(2026, 1, 1), EventRecurrence.weekly),
        _event('today', today),
      ],
      today,
    )) as List<dynamic>;
    expect(list.map((dynamic e) => e['i']),
        <String>['today', 'weekly', 'recent', 'old']);
    expect(list[1]['s'], hasLength(1));
    expect(list[1]['c'], 0x2196F3);
  });

  test('keeps the most recent event when everything has passed', () {
    expect(
      schedule(<EventModel>[
        _event('old', DateTime(2020)),
        _event('recent', DateTime(2026, 12, 1)),
      ]),
      <String>['2026-12-01 recent'],
    );
    expect(schedule(<EventModel>[]), isEmpty);
  });

  group('placed widgets', () {
    late FakePhone phone;
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      phone = FakePhone(TestWidgetsFlutterBinding.ensureInitialized()
          .defaultBinaryMessenger);
      phone.widgetData.addAll(<String, Object?>{
        'known_widget_ids': '1,2,3,4,5',
        'w_1_event_mode': 'nearest',
        'w_2_event_mode': 'pinned',
        'w_3_event_mode': 'specific',
        'w_3_event_id': 'deleted',
        // From before the id was stored.
        'w_4_event_mode': 'specific',
        'w_4_title': 'Dentist',
      });
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    final DateTime now = DateTime.now();
    final List<EventModel> events = <EventModel>[
      _event('job', DateTime(now.year - 2, now.month, now.day - 9),
              EventRecurrence.yearly)
          .copyWith(mode: EventMode.countup, isPinned: true),
      _event('Dentist', DateTime(now.year, now.month, now.day + 90)),
      _event('Dentist', DateTime(now.year, now.month, now.day + 3))
          .copyWith(id: 'Dentist 2'),
    ];
    List<dynamic> stored(int id) =>
        jsonDecode(phone.widgetData['w_${id}_schedule']! as String)
            as List<dynamic>;

    test('get what belongs to them, saved together', () async {
      await EventHomeWidgetService().pushEvents(events);
      expect(phone.widgetSaves, 1);
      expect(stored(1), hasLength(3));
      // Counts up, as in the app.
      expect(stored(2).single['r'], 'once');
      expect(stored(3), isEmpty);
      // Whichever of the two comes next, and not nothing.
      expect(stored(4), hasLength(2));
      expect(phone.widgetData, isNot(contains('w_4_event_id')));
      expect(phone.widgetData['w_5_title'], 'Dentist');
    });

    test('get the same where the values can only be saved one by one',
        () async {
      await EventHomeWidgetService().pushEvents(events);
      final Map<String, Object?> together = phone.widgetData;
      final FakePhone other = FakePhone(TestWidgetsFlutterBinding.instance
          .defaultBinaryMessenger)
        ..canSaveTogether = false;
      other.widgetData['known_widget_ids'] = '1,2,3,4,5';
      for (final int id in <int>[1, 2, 3, 4]) {
        other.widgetData['w_${id}_event_mode'] =
            together['w_${id}_event_mode'];
      }
      other.widgetData['w_3_event_id'] = 'deleted';
      other.widgetData['w_4_title'] = 'Dentist';
      await EventHomeWidgetService().pushEvents(events);
      expect(other.widgetData, together);
    });

    test('that are only a list stay one', () async {
      phone.widgetData['w_1_event_mode'] = 'list';
      await EventHomeWidgetService().pushEvents(events);
      expect(phone.widgetData['w_1_event_mode'], 'list');
      expect(stored(1), hasLength(3));
    });

    test('show the next event if that was chosen, whatever an old version had',
        () async {
      // Versions up to 1.2.0 had one choice for all widgets.
      phone.widgetData['wcfg_event_mode'] = 'pinned';
      await EventHomeWidgetService().pushEvents(events);
      expect(stored(1).first['i'], 'Dentist 2');
      expect(phone.widgetData['w_1_event_mode'], 'nearest');
      expect(stored(2).single['i'], 'job');
      // Not set up by itself.
      expect(stored(5).single['i'], 'job');
      expect(phone.widgetData['w_5_event_mode'], 'pinned');
      // What "Next event" shows until the app runs again.
      expect(jsonDecode(phone.widgetData['w_schedule']! as String), hasLength(3));
    });

    test('only know the name of the current event while the app is locked',
        () async {
      await EventHomeWidgetService(hideEventList: () => true)
          .pushEvents(events);
      expect(stored(1).map((dynamic e) => e['t']), <String>['Dentist', '', '']);
      expect(phone.widgetData, isNot(contains('w_events')));
    });

    test('only know the name of the current pinned event as well', () async {
      await EventHomeWidgetService(hideEventList: () => true)
          .pushEvents(<EventModel>[
        for (final int days in <int>[9, 3])
          _event('T$days', DateTime(now.year, now.month, now.day + days))
              .copyWith(isPinned: true),
      ]);
      expect(stored(2).map((dynamic e) => e['t']), <String>['T3', '']);
    });
  });

  group('a widget of a milestone', () {
    final DateTime now = DateTime.now();
    DateTime inDays(int days) =>
        DateTime(now.year, now.month, now.day + days);
    final EventModel wedding = _event('Our wedding', inDays(-997))
        .copyWith(id: 'w', createdAt: inDays(-990), mode: EventMode.countup);
    List<String> shown(Object? schedule) => <String>[
          for (final dynamic e in jsonDecode(schedule! as String) as List<dynamic>)
            e['t'] as String,
        ];
    late FakePhone phone;
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      phone = FakePhone(TestWidgetsFlutterBinding.ensureInitialized()
          .defaultBinaryMessenger);
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    Future<void> add(EventModel event, String label) =>
        EventHomeWidgetService().pushPendingEventWidget(
          event: event,
          milestone: milestoneOf(event, label),
          transparent: false,
          bgColor: const Color(0xFF000000),
          textColor: const Color(0xFFFFFFFF),
          showEmoji: true,
          showTitle: true,
          countUnit: 'days',
        );

    test('counts to it, and then to the next one', () async {
      await add(wedding, '2000 days');
      expect(phone.widgetData[WidgetKeys.pendingEventId],
          'w#milestone:2000 days');
      // Not to those that come before it.
      expect(shown(phone.widgetData[WidgetKeys.pendingSchedule]),
          <String>['2000 days: Our wedding', '6 years: Our wedding',
            '7 years: Our wedding', '8 years: Our wedding']);
      expect(phone.widgetData['pending_w_count_num'], 1003);
    });

    test('goes on when it is over, and follows its event', () async {
      phone.widgetData.addAll(<String, Object?>{
        'known_widget_ids': '1',
        'w_1_event_mode': 'specific',
        'w_1_event_id': 'w#milestone:500 days',
      });
      Future<List<String>> after(List<EventModel> events) async {
        await EventHomeWidgetService().pushEvents(events);
        return shown(phone.widgetData['w_1_schedule']);
      }

      expect((await after(<EventModel>[wedding])).first,
          '1000 days: Our wedding');
      expect(phone.widgetData['w_1_event_id'], 'w#milestone:500 days');
      expect(
          (await after(<EventModel>[wedding.copyWith(date: inDays(-400))])).first,
          '500 days: Our wedding');
      expect(await after(<EventModel>[]), isEmpty);
    });

    test('the next birthday is the event itself', () async {
      final DateTime born = inDays(6);
      final EventModel mum = _event('Mum',
              DateTime(born.year - 60, born.month, born.day),
              EventRecurrence.yearly)
          .copyWith(createdAt: now);
      await add(mum, '60 years');
      expect(shown(phone.widgetData[WidgetKeys.pendingSchedule]),
          <String>['Mum']);
      expect(phone.widgetData[WidgetKeys.pendingEventId],
          'Mum#milestone:60 years');
    });

    test('counts down to the next year of what counts up', () async {
      DateTime yearsAgo(int years, int days) {
        final DateTime day = inDays(days);
        return DateTime(day.year - years, day.month, day.day);
      }

      final EventModel yearly = wedding.copyWith(
          date: yearsAgo(3, 100), recurrence: EventRecurrence.yearly);
      await add(yearly, '3 years');
      expect(phone.widgetData['pending_w_count_num'], 100);
      expect(phone.widgetData['pending_w_count_dir'], 'left');
      phone.widgetData.addAll(<String, Object?>{
        'known_widget_ids': '1',
        'w_1_event_mode': 'specific',
        'w_1_event_id': phone.widgetData[WidgetKeys.pendingEventId],
      });
      Future<(String, String)> after(DateTime date) async {
        await EventHomeWidgetService()
            .pushEvents(<EventModel>[yearly.copyWith(date: date)]);
        final dynamic first = (jsonDecode(
            phone.widgetData['w_1_schedule']! as String) as List<dynamic>).first;
        return (first['t'] as String, first['r'] as String);
      }

      // More than a year ahead, the next one, and over.
      expect(await after(yearsAgo(1, 100)), ('3 years: Our wedding', 'once'));
      expect(await after(yearsAgo(3, 100)), ('Our wedding', 'yearly'));
      expect(await after(yearsAgo(3, -1)), ('Our wedding', 'yearly'));
      expect(phone.widgetData['w_1_event_id'], 'w#milestone:3 years');
    });

    test('a widget without an id gets that of its event', () async {
      phone.widgetData.addAll(<String, Object?>{
        'known_widget_ids': '1',
        'w_1_event_mode': 'specific',
        'w_1_title': 'Our wedding',
      });
      await EventHomeWidgetService().pushEvents(<EventModel>[wedding]);
      expect(phone.widgetData['w_1_event_id'], 'w');
    });
  });

  test('a widget that counts up knows on which day a year is full', () {
    final EventModel leap = _event(
            'leap', DateTime(2004, 2, 29), EventRecurrence.yearly)
        .copyWith(mode: EventMode.countup);
    String repeats(EventModel event) =>
        (jsonDecode(EventHomeWidgetService.buildOwnSchedule(
                <EventModel>[event], today)) as List<dynamic>)
            .single['r'] as String;
    expect(repeats(leap), 'once');
    expect(repeats(leap.withLeapDay(inMarch: true)), 'onceMarch');
  });
}
