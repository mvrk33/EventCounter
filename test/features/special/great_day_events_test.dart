import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/great_day_events.dart';
import 'package:event_counter/features/special/my_days.dart';
import 'package:event_counter/features/special/pages/discover_view.dart';
import 'package:event_counter/features/special/pages/great_day_page.dart';
import 'package:event_counter/features/special/pages/plan_visit_page.dart';
import 'package:event_counter/features/special/pages/pushkaralu_page.dart';
import 'package:event_counter/features/special/special_mornings.dart';
import 'package:event_counter/features/special/waiting_days.dart';
import 'package:event_counter/features/special/widgets/special_parts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart';
import 'fake_facts.dart';
import 'special_app.dart';

const Widget _discover =
    Scaffold(body: CustomScrollView(slivers: <Widget>[DiscoverView()]));

/// The same facts, with [day] in place of the one with its id.
FakeFacts _with(GreatDay day) {
  final FakeFacts facts = FakeFacts();
  facts.days
    ..removeWhere((GreatDay g) => g.id == day.id)
    ..add(day)
    ..sort((GreatDay a, GreatDay b) => a.start.compareTo(b.start));
  return facts;
}

void main() {
  useClassicApp();

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await tester.tap(what);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await settleApp(tester);
  }

  testWidgets('a great day whose day is not known is waited for, and is no event',
      (WidgetTester tester) async {
    final FakeFacts facts = FakeFacts();
    final GreatDay krishna = facts.greatDay('pushkaralu-krishna-2028')!;
    ProviderContainer app =
        await showSpecial(tester, GreatDayPage(krishna), facts: facts);
    expect(find.text('Plan a visit'), findsNothing);
    expect(find.text('Add'), findsNothing);
    await tap(tester, find.text('Tell me when the day is known'));
    expect(eventsBox.values, isEmpty);
    expect(find.text('Waiting'), findsOneWidget);
    expect(app.read(waitedForProvider), <String>{krishna.id});

    // With the months only, also after a new start.
    app = await showSpecial(tester, _discover, facts: facts);
    expect(find.text('Waiting for the day'), findsOneWidget);
    expect(find.text('Krishna Pushkaralu'), findsOneWidget);
    expect(find.textContaining('July or August 2028, expected',
        findRichText: true), findsOneWidget);
    expect(find.byType(FoundDayNotice), findsNothing);

    // Newer facts bring the day.
    app.read(dayFactsProvider.notifier).state = _with(river('krishna',
        'Krishna', DateTime(2028, 7, 22), DateTime(2028, 8, 2),
        isExact: true));
    await settleApp(tester);
    expect(find.text('Waiting for the day'), findsNothing);
    expect(
        find.text('22 July to 2 August 2028. Make it an event?',
            findRichText: true),
        findsOneWidget);
    await tap(
        tester, find.text('The day of Krishna Pushkaralu is known now.'));
    final EventModel event = eventsBox.values.single;
    expect(event.date, DateTime(2028, 7, 22));
    expect(event.lastDay, DateTime(2028, 8, 2));
    expect(event.reminderDays, <int>[0, 1]);
    expect(find.byType(FoundDayNotice), findsNothing);
    expect(app.read(waitedForProvider), isEmpty);
    await closeApp(tester);
  });

  testWidgets('waiting can be stopped, on every page',
      (WidgetTester tester) async {
    final FakeFacts facts = FakeFacts();
    final ProviderContainer app = await showSpecial(
        tester,
        Scaffold(
            body: ListView(children: <Widget>[
              GreatDayCard(
                    facts.greatDay('kumbh-haridwar-full-2033')!),
            ])),
        facts: facts);
    await tap(tester, find.text('Tell me'));
    expect(app.read(waitedDaysProvider).single.day.name,
        'Haridwar, full Kumbh');
    await tap(tester, find.text('Waiting'));
    expect(app.read(waitedForProvider), isEmpty);

    await showSpecial(tester, const PushkaraluPage(),
        facts: facts, size: const Size(400, 1600));
    final Rect wheel = tester.getRect(find.byType(RiverWheel));
    await tester.tapAt(wheel.bottomCenter - const Offset(0, 25));
    await settleApp(tester);
    expect(find.text('About Kaveri'), findsOneWidget);
    expect(find.text('Plan a visit'), findsNothing);
    expect(find.text('Tell me when the day is known'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('one that has begun is added with its span',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    DateTime day(int n) => DateTime(now.year, now.month, now.day + n);
    final GreatDay ongoing = great('kumbh-now', 'Ongoing Kumbh', day(-10),
        end: day(80), place: 'Haridwar', everyYears: 12);
    await showSpecial(tester, Scaffold(body: GreatDayCard(ongoing)));
    await tap(tester, find.text('Add'));
    final EventModel event = eventsBox.values.single;
    expect((event.date, event.lastDay), (day(-10), day(80)));

    // For somebody who goes on one of its days.
    await tester.runAsync(eventsBox.clear);
    await showSpecial(tester, PlanVisitPage(ongoing),
        size: const Size(400, 1600));
    expect(find.text('Remind me early'), findsNothing);
    await tapText(tester, 'When do you go?');
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    final DateTime visit = DateTime(now.year, now.month + 1, 15);
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await settleApp(tester);
    expect(find.text('Remind me early'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    final EventModel planned = eventsBox.values.single;
    expect(planned.date, visit);
    expect(planned.lastDay, isNull);
    expect(planned.reminderDays, <int>[0, 7]);
    await closeApp(tester);
  });

  testWidgets('who keeps the old date is asked again about a third one',
      (WidgetTester tester) async {
    final EventModel eid = eventOn('Eid al-Fitr', DateTime(2027, 3, 9));
    await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
            .put('great_day_events', <String, dynamic>{
          eid.id: <String, String>{
            'id': 'eid-al-fitr-2027',
            'day': '2027-03-09',
            'note': '',
          },
        }));
    ProviderContainer app =
        await showSpecial(tester, _discover, events: <EventModel>[eid]);
    await tap(tester, find.byTooltip('Keep the old date'));
    app = await showSpecial(tester, _discover);
    expect(app.read(movedDaysProvider), isEmpty);
    app.read(dayFactsProvider.notifier).state =
        _with(great('eid-al-fitr', 'Eid al-Fitr', DateTime(2027, 3, 11)));
    await settleApp(tester);
    expect(app.read(movedDaysProvider).single.day.start, DateTime(2027, 3, 11));
    // Nothing is asked where only the month is known.
    app.read(dayFactsProvider.notifier).state = _with(great(
        'eid-al-fitr', 'Eid al-Fitr', DateTime(2027, 3),
        end: DateTime(2027, 3, 31), isExact: false));
    expect(app.read(movedDaysProvider), isEmpty);
    await closeApp(tester);
  });

  testWidgets('a great day that was added does not meet itself',
      (WidgetTester tester) async {
    final FakeFacts facts = FakeFacts(more: <GreatDay>[
      great('gudi-padwa', 'Gudi Padwa', DateTime(2027, 4, 7)),
    ]);
    final EventModel ugadi = eventOn('Ugadi', DateTime(2027, 4, 7));
    final ProviderContainer app = await showSpecial(tester, _discover,
        facts: facts,
        events: <EventModel>[
          ugadi,
          ourWedding(),
          eventOn('Christmas', DateTime(2020, 12, 25),
              recurrence: EventRecurrence.yearly),
        ]);
    expect(
        <String>[
          for (final Meeting m in app.read(meetingsProvider))
            '${m.great.name}: ${m.mine.event.title}',
        ],
        <String>['Ugadi: Our wedding', 'Gudi Padwa: Our wedding']);
    expect(
        specialMornings(facts, const FactChoice(),
                app.read(ownEventsProvider), drawnDay)
            .map((m) => m.title),
        <String>['Your 3rd wedding anniversary']);
    await closeApp(tester);
  });

  /// The real one: a stay of weeks, of which one goes on one day.
  GreatDay nashik(DateTime first, DateTime last) => GreatDay(
      id: 'kumbh-nashik-2027',
      series: 'kumbh-nashik',
      name: 'Nashik, Simhastha',
      start: first,
      end: last,
      text: 'Great baths.',
      picture: 'sunrise_over_mountains',
      kind: FactKind.festival,
      everyYears: 12);

  Future<ProviderContainer> plan(WidgetTester tester, GreatDay day,
          {List<EventModel> events = const <EventModel>[]}) =>
      showSpecial(tester, PlanVisitPage(day),
          facts: _with(day), events: events, size: const Size(400, 1600));

  Future<ProviderContainer> visitOn17August(
      WidgetTester tester, GreatDay day) async {
    final ProviderContainer app = await plan(tester, day);
    await tester.runAsync(() => saveGreatDay(
        tester.element(find.byType(PlanVisitPage)), day,
        visit: DateTime(2027, 8, 17),
        reminderDays: const <int>[0, 7, 14],
        checklist: const <String>['Ask the family', 'Buy shoes']));
    await settleApp(tester);
    return app;
  }

  testWidgets('a visit is told of when its festival is on other days',
      (WidgetTester tester) async {
    final GreatDay day = nashik(DateTime(2027, 8, 2), DateTime(2027, 9, 11));
    ProviderContainer app = await visitOn17August(tester, day);
    // It is still on one of the days.
    app = await showSpecial(tester, _discover,
        facts: _with(nashik(DateTime(2027, 8, 10), DateTime(2027, 9, 20))));
    expect(app.read(movedDaysProvider), isEmpty);
    // By hand to another day of it, which is a visit all the same.
    await tester.runAsync(() => app.read(eventsProvider.notifier).updateEvent(
        eventsBox.values.single.copyWith(date: DateTime(2027, 8, 18))));
    app.read(dayFactsProvider.notifier).state =
        _with(nashik(DateTime(2027, 9, 2), DateTime(2027, 10, 11)));
    await settleApp(tester);
    expect(app.read(movedDaysProvider), hasLength(1));

    await tapText(tester, 'Nashik, Simhastha has another date now.');
    await tapText(tester, 'Choose a day');
    await tester.tap(find.text('15'));
    await tap(tester, find.text('OK'));
    final EventModel event = eventsBox.values.single;
    expect((event.date, event.lastDay), (DateTime(2027, 9, 15), null));
    expect(event.notes, contains('2 September to 11 October 2027'));
    expect(app.read(movedDaysProvider), isEmpty);
    await closeApp(tester);
  });

  testWidgets('the plan of a visit shows what was planned, and saves what it shows',
      (WidgetTester tester) async {
    final GreatDay day = nashik(DateTime(2027, 8, 2), DateTime(2027, 9, 11));
    await visitOn17August(tester, day);
    await plan(tester, day);
    expect(find.text('Tuesday 17 August 2027'), findsWidgets);
    await tapText(tester, '2 months before');
    await tapText(tester, 'A week before');
    await tapText(tester, 'Ask the family');
    await tapText(tester, 'Book the train');
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    EventModel event = eventsBox.values.single;
    expect(event.date, DateTime(2027, 8, 17));
    // Two weeks and the shoes are the user's own.
    expect(event.reminderDays, <int>[0, 14, 60]);
    expect(event.checklist, <String>['Buy shoes', 'Book the train']);

    // Back to all of its days.
    await plan(tester, day);
    await tap(tester, find.byTooltip('All its days'));
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    event = eventsBox.values.single;
    expect((event.date, event.lastDay),
        (DateTime(2027, 8, 2), DateTime(2027, 9, 11)));
    await closeApp(tester);
  });

  testWidgets('a visit of an event that was there already is still known',
      (WidgetTester tester) async {
    final GreatDay day = nashik(DateTime(2027, 8, 2), DateTime(2027, 9, 11));
    final EventModel own = eventOn(day.name, day.start);
    final ProviderContainer app =
        await plan(tester, day, events: <EventModel>[own]);
    await tester.runAsync(() => saveGreatDay(
        tester.element(find.byType(PlanVisitPage)), day,
        visit: DateTime(2027, 8, 17)));
    expect(app.read(addedDaysProvider).of(day)?.id, own.id);
    expect(eventsBox.values.single.notes, isEmpty);
    await closeApp(tester);
  });

  testWidgets('waiting goes on for the same one of a series, in another year',
      (WidgetTester tester) async {
    GreatDay haridwar(String name, DateTime start, {bool isExact = true}) =>
        great('kumbh-haridwar', name, start,
            end: DateTime(start.year, 4, 20), isExact: isExact);
    final GreatDay half = haridwar('Ardh Kumbh', DateTime(2027, 1, 14));
    Future<ProviderContainer> show(List<GreatDay> more) async {
      final FakeFacts facts = FakeFacts();
      facts.days
        ..removeWhere((GreatDay g) => g.series == 'kumbh-haridwar')
        ..addAll(<GreatDay>[half, ...more]);
      final ProviderContainer app =
          await showSpecial(tester, _discover, facts: facts);
      await tester
          .runAsync(() => setWaitedFor(app, 'kumbh-haridwar-2033', true));
      await settleApp(tester);
      return app;
    }

    ProviderContainer app = await show(<GreatDay>[
      haridwar('Full Kumbh', DateTime(2034), isExact: false),
    ]);
    expect(app.read(foundDaysProvider), isEmpty);
    expect(app.read(waitedDaysProvider).single.day.name, 'Full Kumbh');
    app = await show(<GreatDay>[haridwar('Full Kumbh', DateTime(2034, 1, 14))]);
    expect(app.read(foundDaysProvider).single.day.name, 'Full Kumbh');
    app = await show(const <GreatDay>[]);
    expect(app.read(foundDaysProvider), isEmpty);
    await closeApp(tester);
  });
}
