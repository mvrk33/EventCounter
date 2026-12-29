import 'dart:convert';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/money/money_link.dart';
import 'package:event_counter/features/money/money_provider.dart';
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
          List<Object?> budgets = const <Object?>[]}) =>
      <String, Object?>{
        'shares': true,
        'json': jsonEncode(<String, Object?>{
          'version': 1,
          'dates': dates,
          'budgets': budgets,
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
    expect(data.groups.first.events.map((EventModel e) => e.title),
        <String>['Exam', 'Rent', 'Goa']);
    expect(data.large.map((EventModel e) => e.title), <String>['Exam', 'Goa']);
    expect(data.eventCount, 2);
    expect(eventsBox.length, 2);

    await tapText(tester, 'Rent');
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

  testWidgets('money is planned for an event', (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const EventPage(id: 'Goa'),
        events: <EventModel>[event('Goa', 5)]);
    expect(find.text('Save for a gift'), findsNothing);
    await tapText(tester, 'Plan the money');
    expect(asked.single, <String, String>{
      'what': 'occasion',
      'name': 'Goa',
      'day': text(inDays(5)),
      'kind': 'trip',
      'eventId': 'Goa',
    });
    opens = false;
    await tapText(tester, 'Plan the money');
    expect(find.text('Spendlight could not be opened.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a birthday can be saved for', (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    await show(tester, const EventPage(id: 'Amma'),
        events: <EventModel>[event('Amma', 40, category: 'Birthday')]);
    await tapText(tester, 'Save for a gift');
    expect(asked.single, <String, String>{
      'what': 'goal',
      'name': 'Gift: Amma',
      'day': text(inDays(40)),
    });
    await closeApp(tester);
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
    expect(find.text('₹60,000 of ₹50,000 spent'), findsOneWidget);
    expect(find.text('Plan the money'), findsNothing);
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
    await closeApp(tester);
  });

  testWidgets('a milestone is planned for its own day, not the anniversary',
      (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    // Its 1000 days are tomorrow, and the anniversary much later.
    final EventModel wedding = event('Our wedding', -999,
        category: 'Anniversary', recurrence: EventRecurrence.yearly);
    await show(tester, const LookHome(), events: <EventModel>[wedding]);
    await tapText(tester, '1000 days: Our wedding');
    expect(find.byType(EventPage), findsOneWidget);
    await tester.tap(find.text('Plan the money').first);
    await settleApp(tester);
    expect(asked.last, <String, String>{
      'what': 'occasion',
      'name': '1000 days: Our wedding',
      'day': text(inDays(1)),
      'kind': 'wedding',
      'eventId': 'Our wedding#milestone:1000 days',
    });
    await tester.tap(find.text('Save for a gift').first);
    await settleApp(tester);
    expect(asked.last['day'], text(inDays(1)));
    // The anniversary stands below it, with its own day.
    await tester.tap(find.text('Plan the money').last);
    await settleApp(tester);
    expect(asked.last['name'], 'Our wedding');
    expect(asked.last['day'], text(moneyDayOf(wedding)));
    await closeApp(tester);
  });

  testWidgets('a far milestone is only offered if it was tapped',
      (WidgetTester tester) async {
    answer = <String, Object?>{'shares': false};
    final EventModel once = event('Married', -902, category: 'Anniversary');
    await show(tester, const EventPage(id: 'Married'),
        events: <EventModel>[once]);
    expect(find.text('Money'), findsNothing);
    await closeApp(tester);
    await show(
        tester,
        const EventPage(
            id: 'Married', openedAs: 'Married#milestone:1000 days'));
    await tapText(tester, 'Plan the money');
    expect(asked.single['day'], text(inDays(98)));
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
        container
            .read(boardDataProvider)
            .groups
            .first
            .events
            .map((EventModel e) => e.title),
        <String>['Exam', 'Vet']);
    await tapText(tester, 'Vet');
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
