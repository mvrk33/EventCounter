import 'dart:convert';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/main_days.dart';
import 'package:event_counter/features/looks/pages/care_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:event_counter/features/money/money_link.dart';
import 'package:event_counter/features/money/money_provider.dart';
import 'package:event_counter/features/money/money_sheet.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart' as fake;
import '../classic_app.dart';

void main() {
  useClassicApp();
  final DateTime now = DateTime.now();
  DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
  String text(DateTime day) => day.toIso8601String().substring(0, 10);

  /// What Spendlight answers, or null if it is not there.
  Map<String, Object?>? answer;
  late List<Map<Object?, Object?>> asked;
  bool opens = true;

  setUp(() {
    answer = null;
    opens = true;
    asked = <Map<Object?, Object?>>[];
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('event_counter/app'),
            (MethodCall call) async {
      if (call.method == 'readSpendlight') return answer;
      if (call.method == 'askSpendlight') {
        asked.add(call.arguments as Map<Object?, Object?>);
        return opens;
      }
      return null;
    });
  });

  Map<String, Object?> shared(
          {List<Object?> dates = const <Object?>[],
          List<Object?> budgets = const <Object?>[],
          List<Object?> goals = const <Object?>[]}) =>
      <String, Object?>{
        'shares': true,
        'json': jsonEncode(<String, Object?>{
          'version': 1,
          'dates': dates,
          'budgets': budgets,
          'goals': goals,
        }),
      };

  EventModel event(String title, int days,
          {String category = 'Travel',
          EventRecurrence recurrence = EventRecurrence.once}) =>
      fake.event(title, title: title).copyWith(
            date: inDays(days),
            category: category,
            recurrence: recurrence,
            createdAt: DateTime(2020),
          );

  test('reads what is shared, and leaves out what it cannot read', () {
    final MoneyState money = MoneyState.fromPhone(shared(dates: <Object?>[
      <String, Object?>{
        'id': 'bill:1',
        'kind': 'bill',
        'name': ' Rent ',
        'day': '2027-01-01',
        'amount': '₹12,000',
        'later': true,
      },
      <String, Object?>{
        'id': 'loan:1',
        'kind': 'loan',
        'name': 'Car',
        'day': '2028-02-05',
      },
      <String, Object?>{'id': 'x', 'kind': 'tax', 'name': 'T', 'day': '2027-01-01'},
      <String, Object?>{'id': 'x', 'kind': 'bill', 'name': 'T', 'day': '2027-02-31'},
      <String, Object?>{'id': 'x', 'kind': 'bill', 'name': '', 'day': '2027-01-01'},
      <String, Object?>{'id': 7, 'kind': 'bill', 'name': 'T', 'day': '2027-01-01'},
      <String, Object?>{'id': 'x', 'kind': 'bill', 'name': 'T', 'day': '2027-13-05'},
      'nonsense',
    ], budgets: <Object?>[
      <String, Object?>{
        'id': 'occasion:1',
        'eventId': 'goa',
        'planned': '₹50,000',
        'spent': '₹18,000',
        'part': 0.36,
      },
      <String, Object?>{'id': 'occasion:2', 'eventId': 'b', 'part': 'much'},
    ]));
    expect(money.dates.map((MoneyDate d) => d.title),
        <String>['Rent, ₹12,000', 'Car ends']);
    expect(money.budgetOf('goa')!.text, '₹18,000 of ₹50,000 spent');
    expect(money.budgetOf('b')!.text, isNull);
    expect(money.budgetOf('b')!.part, isNull);
    expect(money.budgetOf('c'), isNull);

    expect(MoneyState.fromPhone(null).isThere, isFalse);
    for (final String? json in <String?>[null, '', '[]', '{"dates":3}', '7']) {
      final MoneyState state = MoneyState.fromPhone(
          <String, Object?>{'shares': true, 'json': json});
      expect(state.isThere, isTrue);
      expect(state.dates, isEmpty);
    }
    // Nothing is taken that was not allowed.
    expect(
        MoneyState.fromPhone(<String, Object?>{
          'shares': false,
          'json': '{"dates":[{"id":"a","kind":"bill","name":"R",'
              '"day":"2027-01-01"}]}',
        }).dates,
        isEmpty);
  });

  test('a long name is not cut within an emoji', () {
    final MoneyState money = MoneyState.fromPhone(shared(dates: <Object?>[
      <String, Object?>{
        'id': 'a',
        'kind': 'bill',
        'name': '${'a' * 199}😀😀',
        'day': '2027-01-01',
      },
    ]));
    expect(money.dates.single.name, '${'a' * 199}😀');
  });

  test('says what kind of occasion an event is', () {
    String kind(String title, [String category = 'Other']) =>
        occasionKindOf(event(title, 5, category: category));
    expect(kind('Our wedding'), 'wedding');
    expect(kind('Wedding anniversary', 'Anniversary'), 'party');
    expect(kind('Diwali'), 'festival');
    expect(kind('Goa', 'Travel'), 'trip');
    expect(kind('Amma', 'Birthday'), 'party');
    expect(kind('Exam', 'Education'), 'other');
  });

  test('an event that repeats has a budget for each time', () {
    final EventModel once = event('Goa', 5);
    expect(moneyIdOf(once), once.id);
    final EventModel yearly = event('Amma', -400,
        category: 'Birthday', recurrence: EventRecurrence.yearly);
    expect(moneyIdOf(yearly), '${yearly.id}@${moneyDayOf(yearly).year}');
    // Still the same when its day is corrected.
    final EventModel moved =
        yearly.copyWith(date: DateTime(now.year - 2, 7, 10));
    expect(moneyIdOf(moved),
        moneyIdOf(moved.copyWith(date: DateTime(now.year - 2, 7, 12))));
    expect(moneyDayOf(yearly).isBefore(inDays(0)), isFalse);
  });

  Future<ProviderContainer> show(WidgetTester tester, dynamic page,
      {List<EventModel> events = const <EventModel>[],
      List<CareTask> care = const <CareTask>[]}) async {
    await tester.runAsync(() async {
      for (final EventModel e in events) {
        await eventsBox.put(e.id, e);
      }
      for (final CareTask t in care) {
        await careBox.put(t.id, t);
      }
    });
    await showScreen(tester, page, size: const Size(412, 2400));
    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byWidget(page)));
    await container.read(moneyProvider.notifier).refresh();
    await settleApp(tester);
    expect(tester.takeException(), isNull);
    return container;
  }

  testWidgets('dates are listed among the events, but never large or saved',
      (WidgetTester tester) async {
    answer = shared(dates: <Object?>[
      <String, Object?>{
        'id': 'bill:1',
        'kind': 'bill',
        'name': 'Rent',
        'day': text(inDays(2)),
      },
      <String, Object?>{
        'id': 'bill:0',
        'kind': 'bill',
        'name': 'Old bill',
        'day': text(inDays(-1)),
      },
    ]);
    final ProviderContainer container = await show(tester, const LookHome(),
        events: <EventModel>[event('Exam', 1), event('Goa', 5)]);
    final LookData data = container.read(boardDataProvider);
    expect(<String>[
      for (final WeekDay day in data.week)
        for (final EventModel e in day.events) e.title,
    ], <String>['Exam', 'Rent', 'Goa']);
    expect(data.large.map((EventModel e) => e.title), <String>['Exam', 'Goa']);
    expect(data.eventCount, 2);
    expect(eventsBox.length, 2);

    await tester.tap(find.bySemanticsLabel(RegExp('Rent')));
    await settleApp(tester);
    expect(asked, <Object>[
      <String, String>{'what': 'open', 'id': 'bill:1'}
    ]);

    container.read(showsMoneyDatesProvider.notifier).state = false;
    expect(container.read(boardDataProvider).others, isEmpty);
    await closeApp(tester);
  });

  testWidgets('without Spendlight there is no word of money',
      (WidgetTester tester) async {
    await show(tester, const EventPage(id: 'Goa'),
        events: <EventModel>[event('Goa', 5)]);
    expect(find.text('Money'), findsNothing);
    await closeApp(tester);
  });

  Future<void> openSheet(WidgetTester tester) => tapText(tester, 'Plan money');

  testWidgets('money is planned for an event', (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const EventPage(id: 'Goa'),
        events: <EventModel>[event('Goa', 5)]);
    expect(find.text('Not planned'), findsOneWidget);
    await openSheet(tester);
    await tapText(tester, 'Budget');
    expect(asked.single, <String, String>{
      'what': 'occasion',
      'name': 'Goa',
      'day': text(inDays(5)),
      'kind': 'trip',
      'eventId': 'Goa',
    });
    await openSheet(tester);
    await tapText(tester, 'Spending');
    expect(asked.last, <String, String>{
      'what': 'expense',
      'name': 'Goa',
      'eventId': 'Goa',
    });
    opens = false;
    await openSheet(tester);
    await tapText(tester, 'Budget');
    expect(find.text('Spendlight could not be opened.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a birthday can be saved for', (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const EventPage(id: 'Amma'),
        events: <EventModel>[event('Amma', 40, category: 'Birthday')]);
    await openSheet(tester);
    await tapText(tester, 'Gift');
    expect(asked.single, <String, String>{
      'what': 'goal',
      'name': 'Gift: Amma',
      'day': text(inDays(40)),
      'eventId': 'Amma',
    });
    await closeApp(tester);
  });

  testWidgets('a gift for a milestone is seen there, and not offered again',
      (WidgetTester tester) async {
    answer = shared();
    final EventModel married = event('Married', -997, category: 'Anniversary');
    final ProviderContainer container = await show(
        tester, const MilestonePage(eventId: 'Married', label: '1000 days'),
        events: <EventModel>[married]);
    await openSheet(tester);
    await tapText(tester, 'Gift');
    expect(asked.single['eventId'], 'Married#milestone:1000 days');
    // It is saved in Spendlight, and this app is opened again.
    answer = shared(dates: <Object?>[
      <String, Object?>{
        'id': 'goal:1',
        'kind': 'goal',
        'name': 'Gift: 1000 days',
        'day': text(inDays(3)),
      },
    ], goals: <Object?>[
      <String, Object?>{
        'id': 'goal:1',
        'eventId': 'Married#milestone:1000 days',
        'name': 'Gift: 1000 days',
        'planned': '₹3,000',
        'saved': '₹500',
        'now': '₹2,500',
        'part': 0.16,
      },
    ]);
    expect(await container.read(moneyProvider.notifier).refresh(),
        'Gift: 1000 days');
    // Only said once.
    expect(await container.read(moneyProvider.notifier).refresh(), isNull);
    // The event is in the lists already.
    expect(container.read(moneyEventsProvider), isEmpty);
    await settleApp(tester);
    expect(find.text('Plan money'), findsNothing);
    await tapText(tester, '₹500 of ₹3,000 saved');
    expect(find.text('₹500 of ₹3,000 saved, ₹2,500 more this month'),
        findsOneWidget);
    expect(find.text('Gift'), findsNothing);
    await tapText(tester, 'Open the gift');
    expect(asked.last, <String, String>{'what': 'open', 'id': 'goal:1'});
    await closeApp(tester);
  });

  testWidgets('it says where to allow that plans are seen here',
      (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const EventPage(id: 'Goa'),
        events: <EventModel>[event('Goa', 5)]);
    await openSheet(tester);
    await tapText(tester, 'See it here as well');
    expect(asked.single, <String, String>{'what': 'open', 'id': 'sharing'});
    await closeApp(tester);
  });

  testWidgets('nobody saves for a gift for a death',
      (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const EventPage(id: 'Dad died'), events: <EventModel>[
      event('Dad died', -400,
          category: 'Other', recurrence: EventRecurrence.yearly),
    ]);
    await openSheet(tester);
    expect(find.text('Budget'), findsOneWidget);
    expect(find.text('Gift'), findsNothing);
    await closeApp(tester);
    // Nor for another hard time.
    await show(tester, const EventPage(id: "Dad's cancer surgery"),
        events: <EventModel>[
          event("Dad's cancer surgery", 5, category: 'Health'),
        ]);
    await openSheet(tester);
    expect(find.text('Budget'), findsOneWidget);
    expect(find.text('Gift'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('no word of the sheet is broken', (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (double width, double text) in <(double, double)>[
      (320, 1.15), (360, 1.3), (320, 2), //
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await show(tester, const EventPage(id: 'Our wedding'),
          events: <EventModel>[
            event('Our wedding', -999,
                    category: 'Anniversary', recurrence: EventRecurrence.yearly)
                .copyWith(mode: EventMode.countup, createdAt: now),
          ]);
      tester.view
        ..physicalSize = Size(width, 1600)
        ..devicePixelRatio = 1;
      await settleApp(tester);
      await openSheet(tester);
      for (final String words in <String>['Spending', '3rd anniversary']) {
        final RenderParagraph paragraph =
            tester.renderObject<RenderParagraph>(find.text(words).last);
        for (final RegExpMatch word in RegExp(r'\S+').allMatches(words)) {
          expect(
              paragraph
                  .getBoxesForSelection(TextSelection(
                      baseOffset: word.start, extentOffset: word.end))
                  .map((TextBox box) => box.top)
                  .toSet(),
              hasLength(1),
              reason: '${word[0]} at $width x $text');
        }
      }
      await closeApp(tester);
    }
  });

  testWidgets('the page of an event shows its budget',
      (WidgetTester tester) async {
    answer = shared(budgets: <Object?>[
      <String, Object?>{
        'id': 'occasion:1',
        'eventId': 'Goa',
        'planned': '₹50,000',
        'spent': '₹60,000',
        'part': 1.2,
      },
    ]);
    await show(tester, const EventPage(id: 'Goa'),
        events: <EventModel>[event('Goa', 5)]);
    await tapText(tester, '₹60,000 spent');
    expect(find.text('₹60,000 of ₹50,000 spent'), findsOneWidget);
    expect(find.text('Budget'), findsNothing);
    await tapText(tester, 'Open the budget');
    expect(asked.single, <String, String>{'what': 'open', 'id': 'occasion:1'});
    await closeApp(tester);
  });

  testWidgets('a trip that has begun keeps its budget',
      (WidgetTester tester) async {
    answer = shared(budgets: <Object?>[
      <String, Object?>{'id': 'occasion:1', 'eventId': 'Goa', 'spent': '₹10'},
    ]);
    await show(tester, const EventPage(id: 'Goa'),
        events: <EventModel>[event('Goa', -1), event('Exam', -1)]);
    expect(find.text('₹10 spent'), findsOneWidget);
    await closeApp(tester);
    await show(tester, const EventPage(id: 'Exam'));
    expect(find.text('Money'), findsNothing);
    expect(find.text('Plan money'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a milestone is planned for its own day, not the anniversary',
      (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    // Its 1000 days are tomorrow, and the anniversary much later.
    final EventModel wedding = event('Our wedding', -999,
            category: 'Anniversary', recurrence: EventRecurrence.yearly)
        .copyWith(mode: EventMode.countup, createdAt: now);
    await show(tester, const LookHome(), events: <EventModel>[wedding]);
    await tapText(tester, '1000 days: Our wedding');
    expect(find.byType(MilestonePage), findsOneWidget);
    await openSheet(tester);
    await tapText(tester, 'Budget');
    expect(asked.last, <String, String>{
      'what': 'occasion',
      'name': '1000 days: Our wedding',
      'day': text(inDays(1)),
      'kind': 'wedding',
      'eventId': 'Our wedding#milestone:1000 days',
    });
    await openSheet(tester);
    await tapText(tester, 'Gift');
    expect(asked.last['day'], text(inDays(1)));
    // The anniversary stands beside it, with its own day.
    await openSheet(tester);
    await tapText(tester, '3rd anniversary');
    await tapText(tester, 'Budget');
    expect(asked.last['name'], 'Our wedding');
    expect(asked.last['day'], text(moneyDayOf(wedding)));
    await closeApp(tester);
  });

  test('money is for what is ahead, what was opened first', () {
    const MoneyState none = MoneyState(isThere: true);
    List<String> names(EventModel e, [String? openedAs]) => <String>[
          for (final EventModel o in moneyOccasions(e, none, openedAs: openedAs))
            occasionName(o, e),
        ];
    final EventModel once = event('Married', -902, category: 'Anniversary');
    expect(names(once), <String>['1000 days', '3 years']);
    expect(names(once, 'Married#milestone:2000 days').first, '2000 days');
    // One that is over is nothing to plan for.
    expect(names(once, 'Married#milestone:500 days').first, '1000 days');
    final DateTime born = inDays(6);
    final EventModel mum = event("Mum's birthday", 0,
            category: 'Birthday', recurrence: EventRecurrence.yearly)
        .copyWith(
            id: 'mum', date: DateTime(born.year - 60, born.month, born.day));
    expect(names(mum), <String>['Turns 60', '22,000 days']);
    // Her 60 years are the birthday itself, with one budget.
    expect(
        moneyOccasions(mum, none, openedAs: 'mum#milestone:60 years').first.id,
        'mum');
    expect(names(event('Exam', -2)), isEmpty);
  });

  test('a budget is found however far away its milestone is', () {
    final EventModel wedding = event('Our wedding', -997,
            category: 'Anniversary')
        .copyWith(id: 'w', createdAt: now);
    List<String> ids(List<String> budgets) => <String>[
          for (final EventModel o in moneyOccasions(
              wedding,
              MoneyState(isThere: true, budgets: <MoneyBudget>[
                for (final String id in budgets)
                  MoneyBudget(id: 'b$id', eventId: id),
              ])))
            o.id,
        ];
    expect(ids(<String>['w#milestone:1500 days']),
        contains('w#milestone:1500 days'));
    // Once each, and neither what is over nor what belongs to another event.
    expect(
        ids(<String>[
          'w#milestone:1000 days',
          'w#milestone:500 days',
          'x#milestone:1500 days',
          'w#milestone:nonsense',
        ]),
        ids(<String>[]));
  });

  group('the budget of a', () {
    DateTime yearsAgo(int years, int days) {
      final DateTime day = inDays(days);
      return DateTime(day.year - years, day.month, day.day);
    }

    MoneyState withBudget(String id) => MoneyState(
        isThere: true,
        budgets: <MoneyBudget>[MoneyBudget(id: 'b', eventId: id)]);
    // The names of those that have it.
    List<String> found(EventModel e, String id, [String? openedAs]) => <String>[
          for (final EventModel o
              in moneyOccasions(e, withBudget(id), openedAs: openedAs))
            if (budgetFor(o, e, withBudget(id)) != null) occasionName(o, e),
        ];
    final EventModel wedding = event('Our wedding', 0,
            category: 'Anniversary', recurrence: EventRecurrence.yearly)
        .copyWith(
            id: 'w',
            date: yearsAgo(3, 100),
            mode: EventMode.countup,
            createdAt: now);
    const String milestone = 'w#milestone:3 years';

    test('year made while it was far away is found when it is the next', () {
      expect(found(wedding, milestone), <String>['3rd anniversary']);
      expect(found(wedding, milestone, milestone),
          <String>['3rd anniversary']);
      expect(found(wedding, 'w#milestone:4 years'), <String>['4 years']);
    });

    test('day that is just over is still found', () {
      final EventModel once =
          wedding.copyWith(recurrence: EventRecurrence.once);
      const String days = 'w#milestone:1000 days';
      final EventModel yesterday = once.copyWith(date: inDays(-1001));
      expect(found(yesterday, days), <String>['1000 days']);
      // What is ahead comes first.
      expect(moneyOccasions(yesterday, withBudget(days)).last.id, days);
      expect(moneyOccasions(yesterday, withBudget('x')).map((EventModel e) => e.id),
          isNot(contains(days)));
      // Much later only from its own page.
      final EventModel later = once.copyWith(date: inDays(-1200));
      expect(found(later, days), isEmpty);
      expect(found(later, days, days), <String>['1000 days']);
    });

    test('year that is just over is still found', () {
      final EventModel over = wedding.copyWith(date: yearsAgo(3, -1));
      final String id = 'w@${inDays(-1).year}';
      expect(found(over, id), <String>['3rd anniversary']);
      expect(found(over, milestone), <String>['3 years']);
      // Once, also from the page of the milestone.
      expect(found(over, id, milestone), <String>['3 years']);
      final EventModel old = wedding.copyWith(date: yearsAgo(3, -90));
      expect(found(old, 'w@${inDays(-90).year}'), isEmpty);
      // One without milestones, and what comes back sooner.
      final EventModel party = event('Party', -3,
          recurrence: EventRecurrence.weekly).copyWith(id: 'p');
      expect(found(party, moneyIdOf(party, on: inDays(-3))), <String>['Party']);
    });
  });

  testWidgets('the page of a milestone leads to its budget after the day',
      (WidgetTester tester) async {
    answer = shared(budgets: <Object?>[
      <String, Object?>{
        'id': 'occasion:1',
        'eventId': 'Married#milestone:1000 days',
        'spent': '₹10',
      },
    ]);
    final List<EventModel> events = <EventModel>[
      event('Married', -1001, category: 'Anniversary')
    ];
    await show(tester, const EventPage(id: 'Married'), events: events);
    // The sheet begins with the one the page speaks of.
    await tapText(tester, '₹10 spent');
    await tapText(tester, 'Open the budget');
    expect(asked.single, <String, String>{'what': 'open', 'id': 'occasion:1'});
    await closeApp(tester);
    await show(tester, const MilestonePage(eventId: 'Married', label: '1000 days'),
        events: events);
    await tapText(tester, '₹10 spent');
    expect(find.text('Open the budget'), findsOneWidget);
    await closeApp(tester);
    await show(tester, const MilestonePage(eventId: 'Married', label: '500 days'),
        events: events);
    expect(find.text('Plan money'), findsNothing);
    await closeApp(tester);
  });

  CareTask task(String id, String unit, int every, DateTime start) =>
      fake.careTask(id).copyWith(
        title: id,
        every: every,
        unit: CareUnit.values.byName(unit),
        start: start,
        times: const <int>[],
      );

  testWidgets('reminders that come seldom are listed too',
      (WidgetTester tester) async {
    final ProviderContainer container = await show(tester, const LookHome(),
        events: <EventModel>[
          event('Exam', 1)
        ],
        care: <CareTask>[
          task('Vet', 'months', 6, inDays(3)),
          task('Pill', 'days', 1, inDays(2)),
        ]);
    expect(
        <String>[
          for (final WeekDay day in container.read(boardDataProvider).week)
            for (final EventModel e in day.events) e.title,
        ],
        <String>['Exam', 'Vet']);
    await tester.tap(find.bySemanticsLabel(RegExp('Vet, reminder')));
    await settleApp(tester);
    expect(find.byType(CarePage), findsOneWidget);
    expect(asked, isEmpty);
    await closeApp(tester);
  });

  testWidgets('the cost of a reminder can be noted when it is done',
      (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const LookHome(), care: <CareTask>[
      task('Vet', 'months', 6, inDays(0)),
    ]);
    await tapText(tester, 'Done');
    await tapText(tester, 'Add the expense');
    expect(asked.single, <String, String>{'what': 'expense', 'name': 'Vet'});
    await closeApp(tester);
    expect(Hive.box<dynamic>(HiveBoxes.settings).keys,
        isNot(contains('spendlight')));
  });
}
