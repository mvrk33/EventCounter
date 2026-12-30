import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/event_choices.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/habits/widgets/habit_form.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_form_page.dart';
import 'package:event_counter/features/looks/pages/count_in_sheet.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_parts.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:event_counter/features/looks/views/event_row.dart';
import 'package:event_counter/features/looks/views/main_top.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/star_tools.dart';
import 'package:event_counter/features/looks/views/week_strip.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/discover_news.dart';
import 'package:event_counter/features/special/pages/discover_view.dart';
import 'package:event_counter/features/special/widgets/day_star.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';
import 'classic_app.dart';

/// Knows one fact and one great day.
class _Facts extends NoFacts {
  const _Facts({this.weight, this.begins, this.isFestival = false});

  final int? weight;
  final bool isFestival;

  /// In so many days.
  final int? begins;

  @override
  List<DayFact> on(DateTime day,
          {DateTime? begin, FactChoice choice = const FactChoice()}) =>
      <DayFact>[
        if (weight case final int weight)
          DayFact(
              id: 'x', title: 'x', text: 'x',
              kind: isFestival ? FactKind.festival : FactKind.sky,
              picture: 'star', weight: weight), //
      ];

  @override
  List<GreatDay> greatDays(DateTime from, DateTime to,
          {FactChoice choice = const FactChoice()}) =>
      <GreatDay>[
        if (begins case final int days)
          GreatDay(
              id: 'x', series: 'x', name: 'x', text: 'x', picture: 'star',
              kind: FactKind.festival,
              start: DateTime(from.year, from.month, from.day + days)), //
      ];
}

/// The first page: what is seen without scrolling, and what each part opens.
void main() {
  useClassicApp();
  final DateTime now = DateTime.now();
  setUp(() {
    shownStar.value = null;
    DateHelpers.countIn = CountIn.days;
    DateHelpers.countInOf = const <String, CountIn>{};
  });
  tearDown(() {
    DateHelpers.countIn = CountIn.days;
    DateHelpers.countInOf = const <String, CountIn>{};
  });

  EventModel event(String title, DateTime date,
          {String category = 'Travel', bool isPast = false}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': date.toIso8601String(),
        'mode': isPast ? 'countup' : 'countdown',
        'category': category,
        'emoji': '⭐',
        'createdAt': now.toIso8601String(),
      });
  DateTime day(int days) => DateTime(now.year, now.month, now.day + days);

  final List<EventModel> usual = <EventModel>[
    event('Dentist', day(3), category: 'Health'),
    event('Goa', day(5)),
    event('Exam', day(12), category: 'Education'),
    event('Concert', day(17)),
    event('Paris', day(44)),
    event('Rome', day(60)),
  ];

  Future<void> show(WidgetTester tester, List<EventModel> events,
      {AppLook look = AppLook.classic,
      LookLayout? layout,
      CountIn? countIn,
      Size size = const Size(412, 915),
      double textSize = 1,
      List<String> folders = const <String>['dog', 'home', 'trips']}) async {
    await tester.runAsync(() async {
      for (final EventModel event in events) {
        await eventsBox.put(event.id, event);
      }
      for (final String name in folders) {
        await foldersBox.put(name, folder(name));
      }
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      await settings.put(lookSettingKey, look.name);
      if (layout != null) {
        await settings.put('look_layout_${look.name}', layout.name);
      }
      if (countIn != null) await settings.put('count_in', countIn.name);
    });
    tester.platformDispatcher.textScaleFactorTestValue = textSize;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await showScreen(tester, const LookHome(), size: size);
    expect(tester.takeException(), isNull,
        reason: '${look.name} ${layout?.name} $size $textSize');
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settleApp(tester);
    expect(tester.takeException(), isNull);
  }

  Finder button(String label) => find.bySemanticsLabel(label);
  Finder inReel(Finder finder) =>
      find.descendant(of: find.byType(StarReel), matching: finder);

  testWidgets('four events and more are seen at once, with three folders',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[Size(412, 915), Size(390, 844)]) {
      await show(tester, usual, size: size);
      final double bar = tester.getRect(find.byTooltip('Add')).top - 20;
      int seen = 0;
      for (final EventModel e in usual) {
        // In the week or below it.
        final Finder row = find.descendant(
            of: find.byWidgetPredicate(
                (Widget w) => w is WeekStrip || w is MainRow),
            matching: find.bySemanticsLabel(RegExp(e.title)));
        final Finder below = find.descendant(
            of: find.byType(MainRow), matching: find.text(e.title));
        for (final Finder found in <Finder>[row, below]) {
          if (found.evaluate().isNotEmpty &&
              tester.getRect(found.last).bottom + 20 < bar) {
            seen++;
            break;
          }
        }
      }
      expect(seen, greaterThanOrEqualTo(4), reason: '$size');
      expect(tester.getSize(find.byType(FolderRow)).height, lessThan(70));
      await closeApp(tester);
    }
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('the large card is shared, and counted in another unit: '
        '${look.name}', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await show(tester, usual, look: look);
      // Each is a button of its own, beside the card.
      expect(tester.getSemantics(find.byTooltip('Share').first),
          isSemantics(isButton: true, hasTapAction: true));
      expect(tester.getSemantics(inReel(button('Count in')).first),
          isSemantics(isButton: true, hasTapAction: true, value: 'Days'));
      await tapOn(tester, inReel(button('Count in')).first);
      expect(find.byType(EventPage), findsNothing);
      await tapOn(tester, find.text('Exact'));
      await tester.tapAt(const Offset(200, 10));
      await settleApp(tester);
      final ProviderContainer container =
          ProviderScope.containerOf(tester.element(find.byType(LookShell)));
      expect(container.read(countInOfProvider),
          <String, CountIn>{'Dentist': CountIn.exact});
      expect(container.read(countInProvider), CountIn.days);
      await tapOn(tester, find.byTooltip('Share').first);
      expect(tester.widget<SharePage>(find.byType(SharePage)).event.id,
          'Dentist');
      await closeApp(tester);
      semantics.dispose();
    });

    testWidgets('long counts fit everywhere: ${look.name}',
        (WidgetTester tester) async {
      final DateTime far =
          DateTime(now.year + 12, now.month + 8, now.day + 23);
      final DateTime past =
          DateTime(now.year - 12, now.month - 8, now.day - 23);
      final List<EventModel> events = <EventModel>[
        event('A long summer weekend in Copenhagen with everybody', far),
        event('Since then', past, category: 'Health', isPast: true),
      ];
      for (final LookLayout layout in LookLayout.values) {
        for (final (Size size, double textSize) in const <(Size, double)>[
          (Size(320, 2600), 1),
          (Size(320, 4600), 2),
          (Size(390, 1800), 1.3),
          (Size(820, 1180), 1),
          (Size(892, 412), 1),
        ]) {
          await show(tester, events,
              look: look,
              layout: layout,
              countIn: CountIn.exact,
              size: size,
              textSize: textSize);
          await closeApp(tester);
        }
      }
    });
  }

  testWidgets('a card has the same star and Share on both pages',
      (WidgetTester tester) async {
    for (final AppLook look in AppLook.values) {
      for (final double width in <double>[320, 412]) {
        await show(tester, usual, look: look, size: Size(width, 915));
        ProviderScope.containerOf(tester.element(find.byType(LookShell)))
            .read(dayFactsProvider.notifier)
            .state =
        const _Facts(weight: 3, isFestival: true);
        await settleApp(tester);
        Future<void> check(String page) async {
          final String why = '${look.name} $width $page';
          final Rect star = tester.getRect(find.byType(DayStar).first);
          final Rect share = tester.getRect(find.byType(ShareButton).first);
          expect(star.size, const Size(48, 48), reason: why);
          expect(star.right, lessThanOrEqualTo(share.left), reason: why);
          expect(star.overlaps(tester.getRect(find.text('3').first)), isFalse,
              reason: why);
          expect(tester.takeException(), isNull, reason: why);
        }

        await check('main');
        await tapOn(
            tester, inReel(find.bySemanticsLabel(RegExp('^Dentist'))).first);
        expect(find.byType(EventPage), findsOneWidget);
        await check('event');
        await closeApp(tester);
      }
    }
  });

  testWidgets('a milestone counts like its event',
      (WidgetTester tester) async {
    final EventModel wedding = event(
        'Our wedding', day(-600), category: 'Anniversary', isPast: true);
    await show(tester, <EventModel>[wedding]);
    final Milestone thousand = milestoneOf(wedding, '1000 days')!;
    expect(timeTo(wedding, thousand), '400 days');
    DateHelpers.countInOf = <String, CountIn>{'Our wedding': CountIn.exact};
    expect(timeTo(wedding, thousand), startsWith('1 year 1 month'));
    DateHelpers.countIn = CountIn.months;
    DateHelpers.countInOf = const <String, CountIn>{};
    expect(timeTo(wedding, thousand), '13 months');
    // The lists of the main screen say the same.
    DateHelpers.countInOf = <String, CountIn>{'Our wedding': CountIn.exact};
    final EventModel ahead = milestoneEvent(wedding, thousand);
    expect(EventCount.of(ahead).unit, startsWith('year 1 month'));
    DateHelpers.countInOf = <String, CountIn>{
      'Our wedding': CountIn.exact,
      ahead.id: CountIn.days,
    };
    expect(EventCount.of(ahead).sentence, '400 days to go');
    expect(timeTo(wedding, thousand), '400 days');
    await closeApp(tester);
  });

  testWidgets('a milestone opens its own page', (WidgetTester tester) async {
    await show(tester, <EventModel>[
      event('Our wedding', day(-990), category: 'Anniversary', isPast: true),
    ]);
    await tester.tapAt(
        tester.getCenter(inReel(find.textContaining('1000 days')).first));
    await settleApp(tester);
    final MilestonePage page =
        tester.widget<MilestonePage>(find.byType(MilestonePage));
    expect((page.eventId, page.label), ('Our wedding', '1000 days'));
    await closeApp(tester);
  });

  testWidgets('a tap on a number asks for its unit, one on the name opens',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, usual);
    final Finder number = find.ancestor(
        of: find.text('12'), matching: find.byType(NumberTap));
    expect(tester.getSize(number).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(number).width, greaterThanOrEqualTo(48));
    await tapOn(tester, number);
    expect(find.byType(EventPage), findsNothing);
    await tapOn(tester, find.text('Months'));
    await tester.tapAt(const Offset(200, 10));
    await settleApp(tester);
    expect(DateHelpers.countInOf, <String, CountIn>{'Exam': CountIn.months});
    // Whoever cannot see the number has an action for it on the row.
    final SemanticsNode row =
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Exam, 12 days')));
    expect(
        row.getSemanticsData().customSemanticsActionIds!.map(
            (int id) => CustomSemanticsAction.getAction(id)!.label),
        contains('Count in another unit'));
    await tapOn(tester, find.text('Exam').last);
    expect(find.byType(EventPage), findsOneWidget);
    await closeApp(tester);
    semantics.dispose();
  });

  testWidgets('the kinds and the unit are chosen on a sheet',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, usual);
    await tapOn(tester, button('Show'));
    expect(button('All, 6'), findsOneWidget);
    await tapOn(tester, button('Health, 1'));
    expect(tester.getSemantics(button('Health, 1')),
        isSemantics(isSelected: true, isButton: true));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tapOn(tester, find.text('Done'));
    // The only one of its kind is in the large card, and the way back is there.
    expect(find.text('Goa'), findsNothing);
    expect(tester.getSemantics(button('Show')), isSemantics(value: 'Health'));
    await tapOn(tester, button('Show'));
    await tapOn(tester, button('All, 6'));
    await tapOn(tester, find.text('Done'));
    expect(find.text('Goa'), findsWidgets);
    await closeApp(tester);
    semantics.dispose();
  });

  testWidgets('the plus asks what to add, and knows it on other pages',
      (WidgetTester tester) async {
    await show(tester, usual);
    for (final (String name, Type page) in const <(String, Type)>[
      ('An event', EventFormPage),
      ('A reminder', CareFormPage),
      ('A habit', HabitForm),
    ]) {
      await tapOn(tester, find.byTooltip('Add'));
      expect(find.text('A festival or great day'), findsOneWidget);
      await tapOn(tester, find.text(name));
      expect(find.byType(page), findsOneWidget);
      Navigator.of(tester.element(find.byType(page))).pop();
      await settleApp(tester);
    }
    await tapOn(tester, find.text('Habits').last);
    await tapOn(tester, find.byTooltip('Add a habit'));
    expect(find.byType(HabitForm), findsOneWidget);
    Navigator.of(tester.element(find.byType(HabitForm))).pop();
    await settleApp(tester);
    await tapOn(tester, find.text('Reminders').last);
    await tapOn(tester, find.byTooltip('Add a reminder'));
    expect(find.byType(CareFormPage), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('there are two columns where there is room',
      (WidgetTester tester) async {
    for (final AppLook look in AppLook.values) {
      for (final (Size size, bool isWide) in const <(Size, bool)>[
        (Size(740, 900), true),
        (Size(1280, 800), true),
        (Size(892, 412), true),
        (Size(600, 900), false),
      ]) {
        await show(tester, usual, look: look, size: size);
        final Rect card = tester.getRect(find.byType(StarReel));
        final Rect title = tester.getRect(find.text('This week'));
        final String why = '${look.name} $size';
        expect(title.left > card.right, isWide, reason: why);
        expect(title.top > card.center.dy, !isWide, reason: why);
        await closeApp(tester);
      }
    }
  });

  testWidgets('Discover is beside the events, and back leads to them',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    for (final AppLook look in AppLook.values) {
      await show(tester, usual, look: look, size: const Size(412, 700));
      expect(find.byType(DiscoverView, skipOffstage: false), findsNothing);
      await tester.dragFrom(const Offset(200, 500), const Offset(0, -150));
      await settleApp(tester);
      final double at = tester.getRect(find.byType(FolderRow)).top;
      await tapOn(tester, button('Discover'));
      expect(find.byType(DiscoverView, skipOffstage: false), findsOneWidget, reason: look.name);
      expect(tester.getSemantics(button('Discover')),
          isSemantics(isButton: true, isSelected: true, hasTapAction: true));
      await tester.binding.handlePopRoute();
      await settleApp(tester);
      expect(find.byType(DiscoverView, skipOffstage: false), findsNothing);
      // Each keeps its place.
      expect(tester.getRect(find.byType(FolderRow)).top, closeTo(at, 1));
      await closeApp(tester);
    }
    semantics.dispose();
  });

  testWidgets('the titles fit and can be read, also with large text',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    for (final AppLook look in AppLook.values) {
      for (final double textSize in <double>[1, 2]) {
        await show(tester, usual,
            look: look, size: const Size(320, 900), textSize: textSize);
        // With the dot, which needs its place too.
        ProviderScope.containerOf(tester.element(find.byType(LookShell)))
            .read(dayFactsProvider.notifier)
            .state =
        const _Facts(weight: 3, isFestival: true);
        await settleApp(tester);
        expect(tester.takeException(), isNull);
        final Rect discover = tester.getRect(find.text('Discover'));
        expect(discover.right,
            lessThan(tester.getRect(find.byTooltip('Search')).left));
        expect(tester.getSize(button('Discover, new')).height,
            greaterThanOrEqualTo(48));
        final Color ground =
            tester.widget<MainTop>(find.byType(MainTop)).ground;
        expect(
            contrast(
                tester.widget<Text>(find.text('Discover')).style!.color!,
                ground),
            greaterThanOrEqualTo(4.5),
            reason: look.name);
        await closeApp(tester);
      }
    }
    semantics.dispose();
  });

  test('there is news while today is special or a great day is near', () async {
    bool hasNews(DayFacts facts) {
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[dayFactsProvider.overrideWith((_) => facts)]);
      addTearDown(container.dispose);
      return container.read(hasDiscoverNewsProvider);
    }

    expect(hasNews(const NoFacts()), isFalse);
    // The sky of everybody, and what is far away, is no news.
    expect(hasNews(const _Facts(weight: 3)), isFalse);
    expect(hasNews(const _Facts(begins: 4)), isFalse);
    expect(hasNews(const _Facts(begins: -1)), isFalse);
    expect(hasNews(const _Facts(weight: 3, isFestival: true)), isTrue);
  });

  testWidgets('the dot goes when Discover is opened',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, usual);
    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(LookShell)));
    container.read(dayFactsProvider.notifier).state =
        const _Facts(weight: 3, isFestival: true);
    await settleApp(tester);
    await tapOn(tester, button('Discover, new'));
    expect(button('Discover'), findsOneWidget);
    await tapOn(tester, button('Events').first);
    expect(button('Discover, new'), findsNothing);
    expect(Hive.box<dynamic>(HiveBoxes.settings).get('discover_opened_on'),
        '${now.year}-${now.month}-${now.day}');
    await closeApp(tester);
    semantics.dispose();
  });

  testWidgets('the pill of the unit can be read on every colour',
      (WidgetTester tester) async {
    for (final Color card in <Color>[
      const Color(0xFFC8431C), const Color(0xFFA92440), //
      const Color(0xFF0B7A86), const Color(0xFFFFE3B3),
    ]) {
      final Color ink = inkOn(card);
      expect(contrast(ink, UnitButton.groundOn(card, ink)),
          greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('a milestone can have another unit than its event',
      (WidgetTester tester) async {
    final EventModel wedding = event(
        'Our wedding', day(-600), category: 'Anniversary', isPast: true);
    await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings).put(
        'count_in_of', <String, String>{'Our wedding': 'exact', 'gone': 'years'}));
    await show(tester, <EventModel>[wedding]);
    final String id = milestoneEvent(
            wedding, milestonesOf(wedding, day(0)).single)
        .id;
    Future<void> choose(String unit) async {
      showCountInSheet(tester.element(find.byType(LookHome)), eventId: id);
      await settleApp(tester);
      await tapText(tester, unit);
      Navigator.of(tester.element(find.byType(CountInPicker))).pop();
      await settleApp(tester);
    }

    showCountInSheet(tester.element(find.byType(LookHome)), eventId: id);
    await settleApp(tester);
    expect(tester.widget<CountInPicker>(find.byType(CountInPicker)).chosen,
        CountIn.exact);
    Navigator.of(tester.element(find.byType(CountInPicker))).pop();
    await settleApp(tester);
    // All others are in days, but its event is not.
    await choose('Days');
    expect(DateHelpers.countInOf[id], CountIn.days);
    // What was cleaned up meanwhile is not written back.
    await tester.runAsync(() => EventChoices.keepOnly(<String>{'Our wedding'}));
    await choose('Exact');
    expect(DateHelpers.countInOf,
        <String, CountIn>{'Our wedding': CountIn.exact});
    await closeApp(tester);
  });

  testWidgets('the unit can be chosen on a small phone held sideways',
      (WidgetTester tester) async {
    await show(tester, usual, size: const Size(640, 320), textSize: 2);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.resetPadding);
    showCountInSheet(tester.element(find.byType(LookHome)), eventId: 'Exam');
    await settleApp(tester);
    expect(tester.takeException(), isNull);
    await tapText(tester, 'Exact');
    expect(DateHelpers.countInOf, <String, CountIn>{'Exam': CountIn.exact});
    await closeApp(tester);
  });

  test('units and great days go with their events', () async {
    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
    await settings.put('count_in_of', <String, String>{
      'a': 'years', 'a#milestone:1000 days': 'days', 'b': 'years',
      '#care:c': 'months', '#care:d': 'months', '#money:e': 'months', //
    });
    await settings.put('great_day_events', <String, dynamic>{
      'a': <String, String>{'id': 'x'}, 'b': <String, String>{'id': 'y'}, //
    });
    await EventChoices.keepOnly(<String>{'a', 'c'});
    expect((settings.get('count_in_of') as Map<dynamic, dynamic>).keys,
        <String>['a', 'a#milestone:1000 days', '#care:c', '#money:e']);
    expect((settings.get('great_day_events') as Map<dynamic, dynamic>).keys,
        <String>['a']);
    await EventChoices.keepOnly(const <String>{});
    expect(settings.toMap(), isEmpty);
  });
}
