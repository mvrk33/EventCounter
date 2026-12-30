import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Brightness;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/events/services/home_widget_service.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart' as fake;

void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  /// Began [ago] days ago, and was written down [madeAgo] days ago.
  EventModel event(String title, int ago,
          {int madeAgo = 0,
          EventRecurrence recurrence = EventRecurrence.once,
          List<int> reminderDays = const <int>[]}) =>
      fake.event(title, title: title).copyWith(
            date: inDays(-ago),
            createdAt: inDays(-madeAgo),
            recurrence: recurrence,
            reminderDays: reminderDays,
            mode: ago > 0 ? EventMode.countup : EventMode.countdown,
          );

  List<String> labels(EventModel e, {int count = 3}) => <String>[
        for (final Milestone m in milestonesOf(e, today, count: count)) m.label,
      ];

  LookData board(List<EventModel> events, {bool withMilestones = true}) =>
      lookDataOf(
        <DatedEvent>[
          for (final EventModel e in events)
            (event: e, next: e.occurrenceOnOrAfter(today)),
        ]..sort(byNextDate),
        today,
        habits: const <HabitModel>[],
        insights: const <Insight>[],
        withMilestones: withMilestones,
      );

  test('counts round days, and years of what does not repeat', () {
    const EventRecurrence yearly = EventRecurrence.yearly;
    expect(labels(event('Us', 10, recurrence: yearly)),
        <String>['100 days', '500 days', '1000 days']);
    expect(labels(event('Us', 100, recurrence: yearly)).first, '100 days');
    expect(labels(event('Us', 101, recurrence: yearly)),
        <String>['500 days', '1000 days', '2000 days']);
    expect(labels(event('Us', 9999, recurrence: yearly), count: 2),
        <String>['10000 days', '11000 days']);
    expect(labels(event('No sugar', 10)),
        <String>['100 days', '1 year', '500 days']);
    final Milestone first = milestonesOf(event('Us', 90), today).single;
    expect(first.day, inDays(10));
  });

  test('knows the last ones that were reached, the latest first', () {
    const EventRecurrence yearly = EventRecurrence.yearly;
    List<String> reached(EventModel e, {int count = 2}) => <String>[
          for (final Milestone m in reachedMilestones(e, today, count: count))
            m.label,
        ];
    expect(reached(event('Us', 50)), isEmpty);
    // On the day itself it is still the next one.
    expect(reached(event('Us', 100)), isEmpty);
    expect(reached(event('Us', 101)), <String>['100 days']);
    expect(reached(event('Us', 996, recurrence: yearly)),
        <String>['500 days', '100 days']);
    expect(reached(event('Us', 996)), <String>['2 years', '500 days']);
    expect(reached(event('Us', 9999, recurrence: yearly)),
        <String>['9000 days', '8000 days']);
    expect(reached(event('Us', 9999)), <String>['27 years', '26 years']);
    expect(reached(event('Us', -5)), isEmpty);
    expect(reached(event('Dentist', 500, madeAgo: 600)), isEmpty);
    for (final Milestone m in reachedMilestones(event('Us', 4321), today,
        count: 6)) {
      expect(m.day.isBefore(today), isTrue);
    }
  });

  test('a milestone has the card of its event, with a medal', () {
    for (final (String title, String emoji) in <(String, String)>[
      ('Our wedding', '💍'), ('Quit smoking', '🚭'), //
      ('Marathon', '🏅'), ('Something', '🦄'),
    ]) {
      final EventModel own = event(title, 990).copyWith(emoji: emoji);
      final EventModel next =
          nextMilestones(<EventModel>[own], today).single;
      for (final Brightness brightness in Brightness.values) {
        final SceneArt of = SceneArt.of(own, brightness);
        final SceneArt shown = SceneArt.of(next, brightness);
        expect(shown.scene, of.scene);
        expect(shown.cardColour, of.cardColour);
        expect(shown.pictures.large, of.pictures.large);
        if (emoji != '🏅') expect(shown.pictures.small1, 'sports_medal');
        expect(of.hasMedal, isFalse);
      }
    }
  });

  test('only what began on its day has milestones', () {
    // Written down in advance, and over now.
    expect(hasMilestones(event('Dentist', 90, madeAgo: 120)), isFalse);
    // The year of the wedding is not known.
    expect(
        hasMilestones(event('Wedding anniversary 28 Feb', 90,
            madeAgo: 120, recurrence: EventRecurrence.yearly)),
        isFalse);
    expect(hasMilestones(event("Anna's wedding", 90, madeAgo: 120)), isFalse);
    expect(hasMilestones(event('Our wedding', 90, madeAgo: 120)), isTrue);
    expect(hasMilestones(event('Quit smoking', 90, madeAgo: 90)), isTrue);
    expect(hasMilestones(event('Rent', 90, recurrence: EventRecurrence.monthly)),
        isFalse);
    expect(milestonesOf(event('Our wedding', -5), today), isEmpty);
  });

  test('the next one is listed by date, large too, and leads to its event', () {
    final EventModel us =
        event('Us', 990, recurrence: EventRecurrence.yearly).copyWith(
            isPinned: true);
    final LookData data =
        board(<EventModel>[us, event('Exam', -5), event('Trip', -20)]);
    expect(data.next?.title, 'Exam');
    expect(<String>[for (final EventModel e in data.ahead) e.title].take(3),
        <String>['Exam', '1000 days: Us', 'Trip']);
    final EventModel shown = data.ahead[1];
    expect(EventCount.of(shown).sentence, '10 days to go');
    expect(shown.id, isNot(us.id));
    expect(savedEventId(shown.id), us.id);
    expect(savedEventId(us.id), us.id);
    // The same people in its picture.
    expect(SceneArt.of(shown, Brightness.light).seed,
        SceneArt.of(us, Brightness.light).seed);
    expect(data.eventCount, 3);

    expect(board(<EventModel>[event('Us', 1000)]).next?.title, '1000 days: Us');
    // However far away.
    expect(board(<EventModel>[event('Us', 60)]).next?.title, '100 days: Us');
    final LookData far = board(<EventModel>[
      event('Us', 2100, recurrence: EventRecurrence.yearly),
    ]);
    expect(<String>[for (final EventModel e in far.ahead) e.title],
        <String>['Us', '3000 days: Us']);
    // Nobody can tell that one waits for "Us": the days since are listed, and
    // the next milestone is written on that row.
    expect(<String>[for (final EventModel e in far.groups.single.events) e.title],
        <String>['Us']);
    // Not for the search.
    expect(board(<EventModel>[us], withMilestones: false).coming, isEmpty);
  });

  test('the large card has a milestone also after many events', () {
    final LookData data = board(<EventModel>[
      for (int i = 1; i <= 12; i++) event('Trip $i', -i),
      event('Us', 700, recurrence: EventRecurrence.yearly)
          .copyWith(title: 'Us'),
    ]);
    expect(data.large, hasLength(9));
    expect(data.large.last.title, '1000 days: Us');
    expect(data.large.where(isMilestone), hasLength(1));
  });

  test('says when only the next day of an anniversary is known', () {
    EventModel yearly(String title, int ago, {int madeAgo = 0}) =>
        event(title, ago, madeAgo: madeAgo, recurrence: EventRecurrence.yearly);
    expect(lacksFirstDay(yearly('Anniversary', -60), today), isTrue);
    expect(lacksFirstDay(yearly('Anniversary', 10, madeAgo: 40), today), isTrue);
    expect(lacksFirstDay(yearly('Anniversary', 800), today), isFalse);
    expect(lacksFirstDay(yearly('Christmas', -60), today), isFalse);
    expect(lacksFirstDay(event('Birthday party', -5), today), isFalse);
  });

  test('those that want reminders are reminded on the day', () {
    final List<EventModel> found = milestonesToRemind(<EventModel>[
      event('Us', 90, reminderDays: const <int>[1, 7]),
      event('Quiet', 90),
    ], now);
    expect(found.first.title, '100 days: Us');
    expect(found.any((EventModel e) => e.title.contains('Quiet')), isFalse);
    final EventReminder reminder =
        eventReminders(found.first, found.first.reminderDays.single, now)
            .single;
    expect(reminder.day, inDays(10));
    expect(reminder.at, DateTime(now.year, now.month, now.day + 10, 9));
  });

  test('a widget with the next event shows it and opens the event', () {
    final List<EventModel> events = <EventModel>[event('Us', 95)];
    final List<dynamic> entries = jsonDecode(EventHomeWidgetService.buildSchedule(
        <EventModel>[...events, ...nextMilestones(events, today)],
        today)) as List<dynamic>;
    expect((entries.first as Map<String, dynamic>)['t'], '100 days: Us');
    expect((entries.first as Map<String, dynamic>)['i'], events.single.id);
  });

  group('the line of time', () {
    EventModel since(String title, DateTime date,
            [EventRecurrence recurrence = EventRecurrence.yearly]) =>
        fake.event(title, title: title).copyWith(
              date: date,
              createdAt: DateTime(2026),
              recurrence: recurrence,
              mode: EventMode.countup,
            );
    List<String> line(EventModel e, DateTime day,
            {int before = 2, int after = 3}) =>
        <String>[
          for (final Milestone m
              in timelineOf(e, day, before: before, after: after))
            '${m.label} ${m.day.toIso8601String().substring(0, 10)}',
        ];
    final DateTime day = DateTime(2026, 12, 30);

    test('has the days and the years of a wedding', () {
      final EventModel wedding = since('Our wedding', DateTime(2024, 4, 7));
      expect(line(wedding, day, after: 4), <String>[
        '500 days 2025-08-20',
        '2 years 2026-04-07',
        '1000 days 2027-01-02',
        '3 years 2027-04-07',
        '4 years 2028-04-07',
        '1500 days 2028-05-16',
      ]);
      expect(
          line(wedding.copyWith(recurrence: EventRecurrence.once), day),
          line(wedding, day));
      // On its day it is still the next one.
      expect(line(wedding, DateTime(2027, 1, 2))[2], startsWith('1000 days'));
    });

    test('of a long life has only the round ones behind it', () {
      final EventModel mum = since("Mum's birthday", DateTime(1967, 1, 5));
      expect(line(mum, day), <String>[
        '50 years 2017-01-05',
        '20000 days 2021-10-08',
        '60 years 2027-01-05',
        '22000 days 2027-03-31',
        '61 years 2028-01-05',
      ]);
      // What was yesterday is not gone at once.
      expect(line(mum, DateTime(2026, 1, 6))[1], '59 years 2026-01-05');
    });

    test('is empty before the beginning, and has no days for a death', () {
      expect(line(since('Married', DateTime(2027, 4, 7)), day), isEmpty);
      expect(
          line(since('Dad passed away', DateTime(2020, 5, 1)), day),
          <String>[
            '5 years 2025-05-01',
            '6 years 2026-05-01',
            '7 years 2027-05-01',
            '8 years 2028-05-01',
            '9 years 2029-05-01',
          ]);
      // Its years would be wrong: it was written down with its last day.
      final EventModel last = since("Tom's birthday", DateTime(2025, 11, 1))
          .copyWith(mode: EventMode.countdown);
      expect(line(last, day).where((String l) => l.contains('year')), isEmpty);
    });

    test('finds one by its label', () {
      final EventModel mum = since("Mum's birthday", DateTime(1967, 1, 5));
      expect(milestoneOf(mum, '60 years'),
          (label: '60 years', day: DateTime(2027, 1, 5)));
      expect(milestoneOf(mum, '1500 days')!.day, DateTime(1971, 2, 13));
      expect(milestoneOf(mum, '1 year')!.label, '1 year');
      for (final String wrong in <String>['', 'days', '0 days', '9 weeks']) {
        expect(milestoneOf(mum, wrong), isNull, reason: wrong);
      }
      expect(
          milestoneOf(since('Dad died', DateTime(2020)), '1000 days'), isNull);
    });
  });

  group('a leap day', () {
    final EventModel ira = fake.event('ira', title: "Ira's birthday").copyWith(
        date: DateTime(2004, 2, 29),
        createdAt: DateTime(2026),
        recurrence: EventRecurrence.yearly);

    test('is on the day the user chose in other years', () {
      final DateTime from = DateTime(2026, 12, 30);
      expect(ira.occurrenceOnOrAfter(from), DateTime(2027, 2, 28));
      final EventModel march = ira.withLeapDay(inMarch: true);
      expect(march.occurrenceOnOrAfter(from), DateTime(2027, 3, 1));
      expect(march.occurrenceOnOrAfter(DateTime(2027, 3, 2)),
          DateTime(2028, 2, 29));
      expect(milestoneOf(march, '23 years')!.day, DateTime(2027, 3, 1));
      expect(march.withLeapDay(inMarch: false).occurrenceOnOrAfter(from),
          DateTime(2027, 2, 28));
      // Another date has no use for it.
      expect(
          march
              .copyWith(date: DateTime(2004, 1, 31))
              .occurrenceOnOrAfter(from),
          DateTime(2027, 1, 31));
    });

    test('keeps the choice in files and for the widgets and reminders', () {
      final EventModel march = ira.withLeapDay(inMarch: true);
      final EventModel read = EventModel.fromJson(
          jsonDecode(jsonEncode(march.toJson())) as Map<String, dynamic>);
      expect(read.isLeapDayInMarch, isTrue);
      expect(EventModel.fromJson(ira.toJson()).isLeapDayInMarch, isFalse);
      expect(EventHomeWidgetService.buildSchedule(<EventModel>[march], today),
          contains('"r":"yearlyMarch"'));
      expect(EventHomeWidgetService.buildSchedule(<EventModel>[ira], today),
          contains('"r":"yearly"'));
      expect(
          eventReminders(march, 1, DateTime(2026, 12, 30)).first.at,
          DateTime(2027, 2, 28, 9));
      // Changed on one phone, while the other changed something else.
      expect(
          ira.copyWith(title: 'Ira').withEdits(ira, march).isLeapDayInMarch,
          isTrue);
    });

    test('has a real birthday only every four years', () {
      expect(
          <String>[
            for (final LeapBirthday b
                in leapBirthdaysOf(ira, DateTime(2026, 12, 30), after: 2))
              '${b.number} ${b.milestone.label} ${b.milestone.day.year}',
          ],
          <String>['4 16 years 2020', '5 20 years 2024', //
            '6 24 years 2028', '7 28 years 2032']);
      expect(
          leapBirthdaysOf(ira.copyWith(date: DateTime(1896, 2, 29)),
                  DateTime(1903), before: 1, after: 1)
              .single
              .number,
          1);
    });
  });

  group('a reminder for one milestone', () {
    final EventModel wedding = event('Our wedding', 997,
        madeAgo: 900, reminderDays: const <int>[0, 7]);
    Milestone of(String label) => milestoneOf(wedding, label)!;
    List<String> reminded(EventModel e) => <String>[
          for (final EventModel m in milestonesToRemind(<EventModel>[e], now))
            milestoneLabel(m)!,
        ];

    test('goes with those of the event until it is chosen', () {
      expect(reminded(wedding), <String>['1000 days', '3 years']);
      expect(remindsOfMilestone(wedding, of('1500 days')), isFalse);
      final EventModel none = wedding.copyWith(reminderDays: const <int>[]);
      expect(reminded(none), isEmpty);
      final EventModel far =
          withMilestoneReminder(none, of('1500 days'), true);
      expect(reminded(far), <String>['1500 days']);
      expect(
          milestonesToRemind(<EventModel>[far], now).single.reminderDays,
          <int>[0]);
    });

    test('is kept in files and in the cloud', () {
      final EventModel off =
          withMilestoneReminder(wedding, of('1000 days'), false);
      expect(off.reminderDays, <int>[0, 7]);
      for (final EventModel read in <EventModel>[
        EventModel.fromMap(
            jsonDecode(jsonEncode(off.toJson())) as Map<String, dynamic>),
        // Something else was edited.
        off.copyWith(title: 'Our great wedding'),
      ]) {
        expect(reminded(read), <String>['3 years']);
      }
    });

    test('is still there after the app was closed', () async {
      final Directory folder = await Directory.systemTemp.createTemp('events');
      addTearDown(() => folder.delete(recursive: true));
      Hive.init(folder.path);
      if (!Hive.isAdapterRegistered(EventModelAdapter().typeId)) {
        Hive.registerAdapter(EventModelAdapter());
      }
      final Box<EventModel> box = await Hive.openBox<EventModel>('saved');
      await box.put(
          'e', withMilestoneReminder(wedding, of('1000 days'), false));
      await box.close();
      final Box<EventModel> again = await Hive.openBox<EventModel>('saved');
      expect(reminded(again.get('e')!), <String>['3 years']);
      await again.close();
    });

    test('can be chosen on two phones at the same time', () {
      final EventModel here =
          withMilestoneReminder(wedding, of('1000 days'), false);
      final EventModel there =
          withMilestoneReminder(wedding, of('1500 days'), true);
      expect(reminded(there.withEdits(wedding, here)),
          <String>['3 years', '1500 days']);
      expect(reminded(there.withEdits(here, wedding)),
          contains('1000 days'));
    });
  });

  test('those that go with the event are the ones that are listed', () {
    for (final EventModel e in <EventModel>[
      for (final EventRecurrence often in <EventRecurrence>[
        EventRecurrence.once,
        EventRecurrence.yearly,
      ])
        for (final String title in <String>['Our wedding', 'Dad died'])
          event(title, 40, recurrence: often, reminderDays: <int>[1]),
    ]) {
      for (final String label in <String>[
        for (final int n in <int>[1, 100, 200, 500, 1000, 1500, 2000, 22000])
          '$n days',
        '1 year', '2 years', '60 years', //
      ]) {
        final Milestone? milestone = milestoneOf(e, label);
        if (milestone == null) continue;
        expect(
            remindsOfMilestone(e, milestone),
            isOwnDay(e, milestone) ||
                milestonesOf(e, milestone.day, count: 3)
                    .any((Milestone m) => m.label == milestone.label),
            reason: '${e.title} ${e.recurrence} $label');
      }
    }
  });
}
