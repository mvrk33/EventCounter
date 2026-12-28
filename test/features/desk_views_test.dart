import 'dart:io';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/pages/look_parts.dart';
import 'package:event_counter/features/looks/views/desk_art.dart';
import 'package:event_counter/features/looks/views/desk_views.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// The pages of the look Classic: the desk with its clocks. The clocks
/// themselves are tested in desk_art_test.dart.
void main() {
  const DeskViews views = DeskViews();
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);

  EventModel event(String title, int days,
          {String category = 'Travel', bool isPinned = false}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': ago(-days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': category,
        'isPinned': isPinned,
        'emoji': '🏝️',
      });
  final EventModel star = event('Star', 1);
  final EventModel old = event('Quit smoking', -400, category: 'Health');
  final EventModel rounded = event('Moved to Hyderabad', -1890)
      .copyWith(countUnit: EventCountUnit.years);

  final HabitModel read = habit('read', checkIns: <DateTime>[
    for (int i = 0; i < 5; i++) ago(i),
    for (int i = 10; i < 22; i++) ago(i),
  ]).copyWith(title: 'Read twenty pages');
  final HabitModel walk = habit('walk', checkIns: <DateTime>[ago(4), ago(5)])
      .copyWith(title: 'Walk');
  final HabitModel swim = habit('swim').copyWith(title: 'Swim');

  final List<Insight> insights = <Insight>[
    const Insight(InsightKind.busyDay,
        title: '3 events on Sat 9 Jan', subtitle: 'Mark your calendar'),
    Insight(InsightKind.momentum,
        title: '5-day streak',
        subtitle: 'Keep it up with Read twenty pages!',
        emoji: '📚',
        habit: read),
    Insight(InsightKind.milestone,
        title: '400 days since', subtitle: 'My habit', emoji: '🎉', event: old),
  ];

  LookData board({
    LookLayout layout = LookLayout.list,
    EventSort sort = EventSort.nearest,
    String? category,
    List<HabitModel>? habits,
    List<Insight> insights = const <Insight>[],
    List<EventModel>? events,
    bool fiveWeeks = false,
  }) =>
      lookDataOf(
        <DatedEvent>[
          for (final EventModel e in events ??
              <EventModel>[
                star,
                event('Pinned trip', 2, isPinned: true),
                event('Dentist', 3, category: 'Other'),
                event('Concert', 40),
                event('A long weekend in Copenhagen with the whole family', 50),
                rounded,
                old.copyWith(isPinned: true),
              ])
            (event: e, next: eventDate(e)),
        ],
        today,
        habits: habits ?? <HabitModel>[read, walk, swim],
        insights: insights,
        layout: layout,
        sort: sort,
        category: category,
        fiveWeeks: fiveWeeks,
      );

  const LookTools tools = LookTools(
    bar: SizedBox(height: 48, child: Text('The bar')),
    filter: SizedBox(height: 48, child: Text('The filter')),
  );

  setUpAll(() async {
    // The real font: the one for tests is much wider.
    final File icons =
        Directory('${_flutterRoot()}/bin/cache/artifacts/material_fonts')
            .listSync()
            .whereType<File>()
            .firstWhere((File f) =>
                f.path.toLowerCase().endsWith('materialicons-regular.otf'));
    await (FontLoader('MaterialIcons')
          ..addFont(
              icons.readAsBytes().then((Uint8List b) => b.buffer.asByteData())))
        .load();
  });

  late _Actions actions;
  setUp(() => actions = _Actions());

  Future<void> showPage(
    WidgetTester tester,
    Widget Function(BuildContext context) page, {
    Size size = const Size(412, 2400),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppLook.classic.theme(brightness),
        themeAnimationStyle: AnimationStyle.noAnimation,
        home: Builder(builder: page),
      ),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> show(
    WidgetTester tester,
    List<Widget> Function(BuildContext context) slivers, {
    Size size = const Size(412, 2400),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) =>
      showPage(
        tester,
        (BuildContext context) =>
            Scaffold(body: CustomScrollView(slivers: slivers(context))),
        size: size,
        textScale: textScale,
        brightness: brightness,
      );

  DeskEyes eyes(WidgetTester tester) =>
      tester.widget<ClockWithEyes>(find.byType(ClockWithEyes).first).eyes;

  /// The row or card around a title.
  Finder around(String title) => find
      .ancestor(of: find.textContaining(title), matching: find.byType(DeskTap))
      .first;

  group('the board', () {
    test('greets with the words that Classic always had', () {
      expect(<String>[
        for (final int hour in <int>[0, 4, 5, 11, 12, 16, 17, 23])
          deskGreeting(hour),
      ], <String>[
        'Late hours.', 'Late hours.', 'Rise & shine.', 'Rise & shine.', //
        'Keep going.', 'Keep going.', 'Wind down.', 'Wind down.', //
      ]);
    });

    testWidgets('begins with the day, the time and the next event',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await show(tester, (BuildContext c) => views.today(c, board(), actions));
      expect(find.text(DateFormat('EEEE d MMM').format(today)), findsOneWidget);
      expect(find.text(deskGreeting(DateTime.now().hour)), findsOneWidget);
      expect(find.text('7 events · 3 this week'), findsOneWidget);
      expect(find.byType(LiveClock), findsOneWidget);
      final Finder clock = find.byType(LargeClock);
      expect(tester.widget<LargeClock>(clock).event, star);
      expect(tester.getSemantics(clock),
          isSemantics(label: spokenEvent(star), isButton: true));
      await tester.tap(clock);
      expect(actions.opened, <String>['Star']);
      semantics.dispose();
    });

    testWidgets('explains itself on a first start',
        (WidgetTester tester) async {
      LookData empty({List<EventModel> pinned = const <EventModel>[]}) =>
          LookData(
            today: today,
            next: null,
            pinned: pinned,
            coming: const <EventModel>[],
            past: const <EventModel>[],
            habits: const <HabitModel>[],
            eventCount: pinned.length,
          );
      await show(tester, (BuildContext c) => views.today(c, empty(), actions));
      expect(find.byType(LargeClock), findsNothing);
      expect(eyes(tester), DeskEyes.down);
      expect(find.text('What are you looking forward to?'), findsOneWidget);
      expect(find.textContaining('this week'), findsNothing);
      await tester.tap(find.text('Add an event'));
      expect(actions.opened, <String>['add']);

      // There are events, but all of them are over.
      await show(
          tester,
          (BuildContext c) =>
              views.today(c, empty(pinned: <EventModel>[old]), actions));
      expect(find.text('Nothing coming up'), findsOneWidget);
      expect(find.text('Add an event'), findsNothing);
      expect(find.text('Quit smoking'), findsOneWidget);
      await show(
          tester,
          (BuildContext c) =>
              views.today(c, board(category: 'Health'), actions));
      expect(find.text('Nothing coming up in Health'), findsOneWidget);
    });

    testWidgets('has everything in its order', (WidgetTester tester) async {
      List<Widget> slivers(BuildContext c) =>
          views.today(c, board(insights: insights), actions,
              tools: tools, notice: const Text('The notice'));
      double top(Finder finder) => tester.getTopLeft(finder.first).dy;
      final Map<String, Finder> parts = <String, Finder>{
        'clock': find.byType(LargeClock),
        'notice': find.text('The notice'),
        'bar': find.text('The bar'),
        'filter': find.text('The filter'),
        'habits': find.byType(HabitFlap),
        'note': find.text('5-day streak'),
        'first group': find.text('Pinned'),
        'second group': find.text('This week'),
      };
      List<String> order() => parts.keys.toList()
        ..sort(
            (String a, String b) => top(parts[a]!).compareTo(top(parts[b]!)));

      await show(tester, slivers);
      expect(order().take(4), <String>['clock', 'notice', 'bar', 'filter']);
      expect(order().skip(4).toSet(), <String>{
        'habits', 'note', 'first group', 'second group', //
      });
      expect(top(parts['note']!), lessThan(top(parts['first group']!)));
      expect(top(parts['filter']!), greaterThan(top(parts['bar']!) + 40));

      // On a phone that is turned, the first events come before the habits, and
      // the categories stand beside the search.
      await show(tester, slivers, size: const Size(900, 470));
      expect(top(parts['filter']!), closeTo(top(parts['bar']!), 1));
      expect(top(parts['habits']!), greaterThan(top(parts['first group']!)));
      expect(top(parts['habits']!), lessThan(top(parts['second group']!)));
    });

    testWidgets('the events are in groups, with their number',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await show(tester, (BuildContext c) => views.today(c, board(), actions));
      double top(String text) =>
          tester.getTopLeft(find.textContaining(text).first).dy;
      final List<String> order = <String>[
        'Pinned',
        'Pinned trip',
        'Quit smoking',
        'This week',
        'Dentist',
        'Later',
        'Concert',
        'Days since',
        'Moved to Hyderabad',
      ];
      for (int i = 2; i < order.length; i++) {
        expect(top(order[i]), greaterThan(top(order[i - 1])), reason: order[i]);
      }
      for (final String label in <String>[
        'Pinned, 2 events',
        'This week, 1 event',
        'Later, 2 events',
      ]) {
        expect(tester.getSemantics(find.bySemanticsLabel(label)),
            isSemantics(label: label, isHeader: true));
      }
      semantics.dispose();

      await show(
          tester,
          (BuildContext c) =>
              views.today(c, board(sort: EventSort.titleAz), actions));
      expect(find.text('Title A–Z'), findsOneWidget);
      expect(find.text('Pinned'), findsNothing);
      expect(find.text('Star'), findsNWidgets(2));
    });

    testWidgets('the clock with eyes stands at the end of a longer list',
        (WidgetTester tester) async {
      Finder atTheEnd() => find.byWidgetPredicate(
          (Widget w) => w is ClockWithEyes && w.eyes == DeskEyes.up);
      for (final (int count, Matcher found) in <(int, Matcher)>[
        (4, findsNothing),
        (5, findsOneWidget),
      ]) {
        await show(
            tester,
            (BuildContext c) => views.today(
                c,
                board(events: <EventModel>[
                  // The first one is the large clock.
                  for (int i = 0; i < count; i++) event('Hike $i', 9 + i),
                ]),
                actions));
        expect(atTheEnd(), found);
      }
    });

    testWidgets('a line shows that something is below the search',
        (WidgetTester tester) async {
      tester.view.padding = const FakeViewPadding(top: 48);
      await show(
          tester,
          (BuildContext c) =>
              views.today(c, board(insights: insights), actions, tools: tools),
          size: const Size(412, 700));
      bool hasLine() =>
          (tester
                  .widget<DecoratedBox>(find
                      .ancestor(
                          of: find.text('The bar'),
                          matching: find.byWidgetPredicate((Widget w) =>
                              w is DecoratedBox &&
                              w.position == DecorationPosition.foreground))
                      .first)
                  .decoration as BoxDecoration)
              .border !=
          null;
      final Finder bar = find
          .ancestor(of: find.text('The bar'), matching: find.byType(Material))
          .first;
      final double height = tester.getSize(bar).height;
      expect(hasLine(), isFalse);
      final Offset start = tester.getTopLeft(find.text('The bar'));
      final ScrollPosition position =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      // Just below the status bar, nothing is under it yet.
      position.jumpTo(start.dy - 24 - 10);
      await tester.pump();
      expect(tester.getTopLeft(find.text('The bar')).dy, closeTo(34, 0.5));
      expect(hasLine(), isFalse);
      position.jumpTo(position.pixels + 30);
      await tester.pump();
      expect(tester.getTopLeft(find.text('The bar')).dy, closeTo(34, 0.5));
      expect(hasLine(), isTrue);
      expect(tester.getSize(bar).height, height);
      position.jumpTo(0);
      await tester.pump();
      expect(hasLine(), isFalse);
    });
  });

  group('events', () {
    testWidgets('open in every layout, and are one sentence to hear',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final Map<LookLayout, double> heights = <LookLayout, double>{};
      for (final LookLayout layout in LookLayout.values) {
        await show(tester,
            (BuildContext c) => views.today(c, board(layout: layout), actions));
        heights[layout] = tester.getSize(around('Concert')).height;
        actions.opened.clear();
        await tester.tap(find.text('Concert'));
        await tester.tapAt(tester.getTopLeft(around('Moved to Hyderabad')) +
            const Offset(40, 40));
        expect(actions.opened, <String>['Concert', 'Moved to Hyderabad']);
        final String exact = EventCount.exactly(rounded)!;
        for (final String label in <String>[
          'Concert, 40 days to go, ${longDate(ago(-40))}, Travel',
          'Dentist, 3 days to go, ${longDate(ago(-3))}',
          'Quit smoking, 400 days since, ${longDate(ago(400))}, Health, pinned',
          'Moved to Hyderabad, ${EventCount.of(rounded).sentence}, $exact, '
              '${longDate(ago(1890))}, Travel',
        ]) {
          expect(tester.getSemantics(find.bySemanticsLabel(label)),
              isSemantics(label: label, isButton: true, hasTapAction: true),
              reason: layout.name);
        }
      }
      expect(heights[LookLayout.list], closeTo(88.5, 1));
      expect(heights[LookLayout.compact], closeTo(54, 1));
      expect(heights[LookLayout.cards], closeTo(159.5, 1));
      semantics.dispose();
    });

    testWidgets('say what each layout has room for',
        (WidgetTester tester) async {
      final String exact = EventCount.exactly(rounded)!;
      final String date = shortDate(ago(1890));
      for (final (LookLayout layout, String text) in <(LookLayout, String)>[
        (LookLayout.list, '$date · Travel · $exact'),
        (LookLayout.compact, '${EventCount.of(rounded).phrase} · $date'),
        (LookLayout.cards, exact),
      ]) {
        await show(tester,
            (BuildContext c) => views.today(c, board(layout: layout), actions));
        expect(find.text(text), findsOneWidget, reason: layout.name);
      }
    });

    for (final (Size size, double textScale, int columns)
        in <(Size, double, int)>[
      (const Size(320, 2400), 1, 1),
      (const Size(360, 2400), 1, 2),
      (const Size(412, 2400), 1, 2),
      (const Size(412, 2400), 1.3, 2),
      (const Size(640, 2400), 1, 3),
      (const Size(1280, 2400), 1, 5),
      (const Size(320, 8000), 2, 1),
      (const Size(640, 8000), 2, 2),
    ]) {
      testWidgets(
          '$columns cards side by side: ${size.width.round()} wide, '
          'text x$textScale', (WidgetTester tester) async {
        await show(
          tester,
          (BuildContext c) => views.today(
              c,
              board(
                layout: LookLayout.cards,
                habits: <HabitModel>[],
                events: <EventModel>[
                  star,
                  for (int i = 0; i < 13; i++) event('Hike $i', 40 + i),
                ],
              ),
              actions),
          size: size,
          textScale: textScale,
        );
        final Offset first = tester.getTopLeft(around('Hike 0'));
        int beside = 1;
        while (tester.getTopLeft(around('Hike $beside')).dy == first.dy) {
          beside++;
        }
        expect(beside, columns);
        // The clocks of a row do not touch each other.
        if (columns > 1) {
          expect(
              tester
                  .getTopRight(find.descendant(
                      of: around('Hike 0'), matching: find.byType(SmallClock)))
                  .dx,
              lessThan(tester.getTopLeft(around('Hike 1')).dx - 20));
        }
      });
    }

    testWidgets('stand in two columns where there is room',
        (WidgetTester tester) async {
      for (final LookLayout layout in <LookLayout>[
        LookLayout.list,
        LookLayout.compact,
      ]) {
        await show(
            tester,
            (BuildContext c) => views.today(
                c,
                board(layout: layout, events: <EventModel>[
                  star,
                  for (int i = 0; i < 3; i++) event('Hike $i', 40 + i),
                ]),
                actions),
            size: const Size(1280, 1600));
        final Rect first = tester.getRect(around('Hike 0'));
        final Rect second = tester.getRect(around('Hike 1'));
        final Rect alone = tester.getRect(around('Hike 2'));
        expect(second.left, closeTo(first.right + 24, 0.1));
        expect(second.bottom, closeTo(first.bottom, 0.1));
        // At most 1000 with the space at the sides.
        expect((alone.left, alone.right), (160, 1120));
        expect(alone.top, greaterThan(first.top));
      }
    });
  });

  group('habits and notes on the board', () {
    testWidgets('are ticked and opened', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await show(
          tester,
          (BuildContext c) =>
              views.today(c, board(insights: insights), actions),
          size: const Size(1200, 1600));
      expect(eyes(tester), DeskEyes.sideways);
      expect(find.text('1 of 3\ndone'), findsOneWidget);
      expect(find.bySemanticsLabel('1 of 3 done'), findsOneWidget);
      await tester.tap(find.byType(HabitFlap).at(1));
      await tester.tap(find.text('5-day streak'));
      await tester.tap(find.text('400 days since'));
      await tester.tap(find.text('3 events on Sat 9 Jan'));
      expect(actions.opened, <String>['tick walk', 'read', 'Quit smoking']);
      // Only what opens has an arrow and is a button.
      expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(2));
      expect(
          tester.getSemantics(find.text('400 days since')),
          isSemantics(
              label: '400 days since\nMy habit',
              isButton: true,
              hasTapAction: true));
      expect(
          tester.getSemantics(find.text('3 events on Sat 9 Jan')),
          isSemantics(
              label: '3 events on Sat 9 Jan\nMark your calendar',
              isButton: false,
              hasTapAction: false));
      semantics.dispose();
    });

    testWidgets('the clock smiles when all are done',
        (WidgetTester tester) async {
      await show(
          tester,
          (BuildContext c) =>
              views.today(c, board(habits: <HabitModel>[read]), actions));
      expect(eyes(tester), DeskEyes.smiling);
      await show(
          tester,
          (BuildContext c) =>
              views.habits(c, board(habits: <HabitModel>[read]), actions));
      expect(eyes(tester), DeskEyes.smiling);
    });

    testWidgets('there is no empty row without them',
        (WidgetTester tester) async {
      await show(
          tester,
          (BuildContext c) =>
              views.today(c, board(habits: <HabitModel>[]), actions));
      expect(
          find.byWidgetPredicate((Widget w) =>
              w is Scrollable && w.axisDirection == AxisDirection.right),
          findsNothing);
    });
  });

  group('the page of the habits', () {
    testWidgets('sums up, and shows the streaks', (WidgetTester tester) async {
      await show(tester, (BuildContext c) => views.habits(c, board(), actions));
      expect(find.text('1 of 3 done today · 1 on a streak'), findsOneWidget);
      expect(find.text('best 12'), findsOneWidget);
      expect(find.text('Start again today · best 2'), findsOneWidget);
      expect(find.text('Start today'), findsOneWidget);
      expect(eyes(tester), DeskEyes.down);
      expect(
          tester
              .widgetList<ClockPair>(find.byType(ClockPair))
              .map((ClockPair pair) => pair.face.number),
          <String>['5', '0', '0']);
      // The oldest day first, today last.
      expect(tester.widgetList<HabitDays>(find.byType(HabitDays)).first.done,
          <bool>[false, false, true, true, true, true, true]);
      expect(find.byType(HabitWeeks), findsNothing);

      await tester.tap(find.byTooltip('Show five weeks'));
      expect(actions.opened, <String>['five weeks']);
      await show(tester,
          (BuildContext c) => views.habits(c, board(fiveWeeks: true), actions));
      expect(find.byTooltip('Show one week'), findsOneWidget);
      final HabitWeeks weeks =
          tester.widget<HabitWeeks>(find.byType(HabitWeeks).first);
      // As on the clock beside it.
      expect(weeks.color, ClockColors.of(read.color, Brightness.light).body);
    });

    testWidgets('five weeks end today, below the right weekday',
        (WidgetTester tester) async {
      await show(tester,
          (BuildContext c) => views.habits(c, board(fiveWeeks: true), actions));
      final List<String> shown = tester
          .widgetList<Text>(find.descendant(
              of: find.byType(HabitWeeks).first, matching: find.byType(Text)))
          .map((Text text) => text.data!)
          .toList();
      expect(shown, hasLength(7 + 35));
      for (int column = 0; column < 7; column++) {
        expect(DateFormat('EEEE').format(ago(6 - column)),
            startsWith(shown[column]));
        expect(shown[35 + column], '${ago(6 - column).day}');
      }
    });

    testWidgets('asks for a first one', (WidgetTester tester) async {
      await show(
          tester,
          (BuildContext c) =>
              views.habits(c, board(habits: <HabitModel>[]), actions));
      expect(
          find.text('Small things you want to do every day.'), findsOneWidget);
      expect(find.byTooltip('Show five weeks'), findsNothing);
      await tester.tap(find.text('Add a habit'));
      expect(actions.opened, <String>['add habit']);
    });

    testWidgets('a tap opens a habit, but for the tick and the menu',
        (WidgetTester tester) async {
      // With the name beside the clock, and below it.
      for (final double width in <double>[412, 320]) {
        for (final bool fiveWeeks in <bool>[false, true]) {
          actions.opened.clear();
          await show(
              tester,
              (BuildContext c) =>
                  views.habits(c, board(fiveWeeks: fiveWeeks), actions),
              size: Size(width, 1600));
          final Rect row = tester.getRect(around('Read twenty pages'));
          await tester.tap(find.text('Read twenty pages'));
          await tester.tapAt(row.bottomCenter - const Offset(0, 40));
          await tester.tapAt(row.topLeft + const Offset(4, 4));
          expect(actions.opened, <String>['read', 'read', 'read']);

          actions.opened.clear();
          await tester.tap(find.byType(HabitTick).first);
          expect(actions.opened, <String>['tick read']);
          final Finder menu = find.byTooltip('Options for Read twenty pages');
          // To the right edge of what can be tapped.
          await tester.tapAt(tester.getCenter(menu) + const Offset(20, 0));
          await tester.pumpAndSettle();
          expect(find.text('Edit'), findsOneWidget);
          expect(find.text('Delete'), findsOneWidget);
          expect(actions.opened, <String>['tick read']);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('screen readers find a habit, its tick and its menu',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await show(tester,
          (BuildContext c) => views.habits(c, board(fiveWeeks: true), actions));
      final SemanticsFinder habit = find.semantics.byPredicate((SemanticsNode
              node) =>
          node.label.startsWith('Read twenty pages, 5 days in a row, best 12\n'
              'Done on 17 of the last 35 days') &&
          node.getSemanticsData().hasAction(SemanticsAction.tap));
      expect(habit, findsOne);
      tester.semantics.tap(habit);
      expect(actions.opened, <String>['read']);
      expect(
          find.bySemanticsLabel(RegExp('^Swim, Start today')), findsOneWidget);
      expect(
          tester.getSemantics(
              find.bySemanticsLabel('Read twenty pages, done today')),
          isSemantics(
              hasCheckedState: true, isChecked: true, hasTapAction: true));
      expect(find.byTooltip('Options for Walk'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('the tops of the pages', () {
    testWidgets('the clock closes its eyes while reminders are off',
        (WidgetTester tester) async {
      for (final (bool isOff, DeskEyes expected) in <(bool, DeskEyes)>[
        (false, DeskEyes.straight),
        (true, DeskEyes.closed),
      ]) {
        await showPage(
            tester,
            (BuildContext c) => Scaffold(
                    body: Column(children: <Widget>[
                  views.pageHeader(c, LookPage.reminders,
                      title: 'Reminders',
                      subtitle: 'All of them',
                      back: isOff ? const Text('Back') : null,
                      isOff: isOff),
                ])));
        expect(eyes(tester), expected);
        expect(find.text('All of them'), findsOneWidget);
        expect(find.text('Back'), isOff ? findsOneWidget : findsNothing);
      }
    });

    testWidgets('the form shows the event as it is being written',
        (WidgetTester tester) async {
      Future<ClockPair> shown(EventModel draft) async {
        await showPage(
            tester,
            (BuildContext c) => Scaffold(
                    body: Column(children: <Widget>[
                  views.formHeader(c, draft, close: const Text('Close')),
                ])));
        return tester.widget<ClockPair>(find.byType(ClockPair));
      }

      ClockPair clock = await shown(star.copyWith(id: ''));
      expect(find.text('New event'), findsOneWidget);
      expect((clock.face.number, clock.face.words), ('1', 'day to go'));
      clock = await shown(rounded.copyWith(emoji: '🏡'));
      expect(find.text('Edit event'), findsOneWidget);
      expect((clock.face.words, clock.emoji), ('years since', '🏡'));
    });

    testWidgets('the page of an event leaves the exact count to its details',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final String exact = EventCount.exactly(rounded)!;
      await showPage(
          tester,
          (BuildContext c) => Scaffold(
                  body: Column(children: <Widget>[
                views.eventHeader(c, rounded,
                    back: const Text('Back'),
                    actions: const <Widget>[Text('Edit')]),
              ])));
      expect(find.text('Moved to Hyderabad'), findsOneWidget);
      expect(find.text(exact), findsNothing);
      expect(tester.getSemantics(find.byType(LargeClock)),
          isSemantics(isHeader: true, isButton: false));
      semantics.dispose();

      await show(
          tester,
          (BuildContext c) => views.today(
              c,
              board(events: <EventModel>[
                event('Far', 800).copyWith(countUnit: EventCountUnit.years)
              ]),
              actions));
      expect(find.textContaining('2 years 2 months'), findsOneWidget);
    });
  });

  group('the bar', () {
    Future<List<int>> showBar(WidgetTester tester, int tab,
        {Size size = const Size(412, 915), double textScale = 1}) async {
      final List<int> chosen = <int>[];
      await showPage(
        tester,
        (BuildContext c) => Scaffold(
          bottomNavigationBar: views.navBar(c,
              tab: tab,
              onTab: chosen.add,
              onAdd: () => actions.opened.add('plus')),
        ),
        size: size,
        textScale: textScale,
      );
      return chosen;
    }

    testWidgets('leads to the four pages, and adds what the page shows',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final List<int> chosen = await showBar(tester, 1);
      const List<String> labels = <String>[
        'Board', 'Habits', 'Reminders', 'Settings', //
      ];
      for (final String label in labels) {
        await tester.tap(find.text(label));
        expect(
            tester.getSemantics(find.text(label)),
            isSemantics(
                label: label,
                isButton: true,
                isSelected: label == 'Habits',
                hasTapAction: true));
      }
      expect(chosen, <int>[0, 1, 2, 3]);
      await tester.tap(find.bySemanticsLabel('Add a habit'));
      expect(actions.opened, <String>['plus']);
      await showBar(tester, 0);
      expect(find.bySemanticsLabel('Add an event'), findsOneWidget);
      semantics.dispose();
    });

    for (final (Size size, double textScale, double height)
        in <(Size, double, double)>[
      (const Size(412, 915), 1, 80),
      (const Size(320, 600), 1, 79),
      (const Size(320, 600), 2, 79),
      (const Size(640, 320), 1, 51.5),
      (const Size(640, 320), 2, 51.5),
      (const Size(1280, 800), 1, 80),
    ]) {
      testWidgets('is ${height.round()} high: $size, text x$textScale',
          (WidgetTester tester) async {
        await showBar(tester, 3, size: size, textScale: textScale);
        expect(tester.takeException(), isNull);
        final Rect board = tester.getRect(find.text('Board'));
        final Rect settings = tester.getRect(find.text('Settings'));
        expect(size.height - tester.getTopLeft(find.byType(SafeArea).last).dy,
            closeTo(height, 2.5));
        expect(settings.right, lessThanOrEqualTo(size.width));
        // No word is smaller than the others.
        expect(tester.getRect(find.text('Reminders')).height, board.height);
        // Not across the whole of a tablet.
        expect(settings.right - board.left, lessThan(880));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      });
    }
  });

  testWidgets('a result of the search says when, and opens',
      (WidgetTester tester) async {
    int opened = 0;
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showPage(
        tester,
        (BuildContext c) => Scaffold(
                body: Column(children: <Widget>[
              views.searchRow(
                  c, old, 'Long ago, 400 days since', () => opened++),
              views.emptyPicture(c),
            ])));
    await tester.tap(find.text('Long ago, 400 days since'));
    expect(opened, 1);
    expect(find.bySemanticsLabel(spokenEvent(old)), findsOneWidget);
    expect(eyes(tester), DeskEyes.sideways);
    semantics.dispose();
  });

  testWidgets('its picture can be shown in the other looks',
      (WidgetTester tester) async {
    await tester.pumpWidget(
        MaterialApp(home: Center(child: Builder(builder: views.thumbnail))));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(DeskThumbnail)), const Size(110, 180));
    expect(find.text('46'), findsOneWidget);
  });

  test('the settings of the old Classic are taken over once', () async {
    final Box<dynamic> settings =
        await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: Uint8List(0));
    addTearDown(Hive.close);
    LookLayout layout() {
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            lookProvider.overrideWith((_) => AppLook.classic)
          ]);
      addTearDown(container.dispose);
      return container.read(lookLayoutProvider);
    }

    for (final (Map<String, String> before, LookLayout after)
        in <(Map<String, String>, LookLayout)>[
      (<String, String>{}, LookLayout.list),
      (
        <String, String>{
          'home_card_view_v1': 'comfortable',
          'board_view_mode_v1': 'list'
        },
        LookLayout.list
      ),
      (<String, String>{'home_card_view_v1': 'compact'}, LookLayout.compact),
      (<String, String>{'board_view_mode_v1': 'grid'}, LookLayout.cards),
      // The grid did not follow the setting of the list.
      (
        <String, String>{
          'home_card_view_v1': 'compact',
          'board_view_mode_v1': 'grid'
        },
        LookLayout.cards
      ),
    ]) {
      await settings.clear();
      await settings.putAll(before);
      await keepClassicLayout(settings);
      expect(layout(), after, reason: '$before');
      expect(settings.containsKey('board_view_mode_v1'), isFalse);
      // What is chosen afterwards stays.
      await settings.put('look_layout_classic', 'list');
      await keepClassicLayout(settings);
      expect(layout(), LookLayout.list);
    }
  });

  test('all text can be read, also on the wall', () {
    double contrast(Color a, Color b) {
      final List<double> light = <double>[
        a.computeLuminance() + 0.05,
        b.computeLuminance() + 0.05,
      ]..sort();
      return light.last / light.first;
    }

    for (final Brightness brightness in Brightness.values) {
      final LookStyle style = views.style(brightness);
      final DeskColors desk =
          brightness == Brightness.dark ? DeskColors.dark : DeskColors.light;
      for (final Color behind in <Color>[
        style.ground,
        style.card,
        style.soft,
        desk.wall,
      ]) {
        for (final Color text in <Color>[style.ink, style.dim, style.link]) {
          expect(contrast(text, behind), greaterThan(4.5));
        }
        expect(contrast(style.fieldLine!, behind), greaterThan(3));
      }
      expect(contrast(style.onAccent, style.accent), greaterThan(4.5));
      expect(contrast(style.error!, style.ground), greaterThan(4.5));
    }
  });

  for (final Brightness brightness in Brightness.values) {
    for (final (String page, List<Widget> Function(BuildContext) slivers)
        in <(String, List<Widget> Function(BuildContext))>[
      for (final LookLayout layout in LookLayout.values)
        (
          layout.name,
          (BuildContext c) => views.today(
              c, board(layout: layout, insights: insights), actions),
        ),
      ('habits', (BuildContext c) => views.habits(c, board(), actions)),
    ]) {
      testWidgets('${brightness.name}: $page has large targets with a name',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        for (final double width in <double>[320, 412]) {
          await show(tester, slivers,
              size: Size(width, 1600), brightness: brightness);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }
        semantics.dispose();
      });
    }
  }

  for (final (String phone, Size size, double textScale)
      in <(String, Size, double)>[
    ('narrow phone', const Size(320, 600), 1),
    ('usual phone with larger text', const Size(393, 851), 1.3),
    ('landscape', const Size(640, 320), 1),
    ('large text', const Size(320, 600), 2),
    ('landscape with large text', const Size(640, 320), 2),
    ('split screen', const Size(360, 400), 1),
    ('tablet', const Size(1280, 800), 1),
    ('tablet with large text', const Size(1280, 800), 2),
  ]) {
    for (final (String page, List<Widget> Function(BuildContext) slivers)
        in <(String, List<Widget> Function(BuildContext))>[
      for (final LookLayout layout in LookLayout.values)
        (
          layout.name,
          (BuildContext c) => views.today(
              c, board(layout: layout, insights: insights), actions,
              tools: tools),
        ),
      (
        'first start',
        (BuildContext c) => views.today(
            c, board(events: <EventModel>[], habits: <HabitModel>[]), actions),
      ),
      ('habits', (BuildContext c) => views.habits(c, board(), actions)),
      (
        'five weeks',
        (BuildContext c) => views.habits(c, board(fiveWeeks: true), actions),
      ),
    ]) {
      testWidgets('$page fits: $phone', (WidgetTester tester) async {
        await _expectFits(tester,
            () => show(tester, slivers, size: size, textScale: textScale));
      });
    }
  }

  testWidgets('no word is broken on a small phone with large text',
      (WidgetTester tester) async {
    for (final LookLayout layout in LookLayout.values) {
      await show(tester,
          (BuildContext c) => views.today(c, board(layout: layout), actions),
          size: const Size(320, 9000), textScale: 2);
      for (final String word in <String>['Hyderabad', 'Copenhagen']) {
        final RenderParagraph text = tester.renderObject(find.descendant(
            of: find.textContaining(word), matching: find.byType(RichText)));
        final int start = text.text.toPlainText().indexOf(word);
        expect(
            text
                .getBoxesForSelection(TextSelection(
                    baseOffset: start, extentOffset: start + word.length))
                .map((TextBox box) => box.top.round())
                .toSet(),
            hasLength(1),
            reason: '$word, ${layout.name}');
      }
    }
    expect(isTight(tester.element(find.byType(CustomScrollView))), isTrue);
  });
}

/// Fails if something overflows or a text is cut off, anywhere on the page. The
/// names in the compact list are shortened on purpose.
Future<void> _expectFits(
    WidgetTester tester, Future<void> Function() show) async {
  final Set<String> problems = <String>{};
  final FlutterExceptionHandler? report = FlutterError.onError;
  FlutterError.onError =
      (FlutterErrorDetails details) => problems.add('${details.exception}');
  void checkText() {
    for (final RenderParagraph text
        in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
      if (!text.hasSize || text.size.isEmpty || text.maxLines == 1) continue;
      if (text.getMaxIntrinsicHeight(text.constraints.maxWidth) >
          text.size.height + 1) {
        problems.add('Cut off: ${text.text.toPlainText()}');
      }
    }
  }

  await show();
  checkText();
  final Finder page = find.byType(CustomScrollView);
  for (int i = 0; i < 8; i++) {
    await tester.drag(page, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 400));
    checkText();
  }
  FlutterError.onError = report;
  expect(problems, isEmpty);
}

class _Actions implements LookActions {
  final List<String> opened = <String>[];

  @override
  void openEvent(EventModel event) => opened.add(event.id);

  @override
  void openHabit(HabitModel habit) => opened.add(habit.id);

  @override
  void toggleHabit(HabitModel habit) => opened.add('tick ${habit.id}');

  @override
  void addEvent() => opened.add('add');

  @override
  void addHabit() => opened.add('add habit');

  @override
  void search() {}

  @override
  void openReminders() {}

  @override
  void toggleFiveWeeks() => opened.add('five weeks');

  @override
  void openFolder(Folder folder) => opened.add(folder.id);

  @override
  void addFolder([FolderKind? kind]) => opened.add('new ${kind?.name}');

  @override
  void refuseFolder(FolderKind kind) => opened.add('no ${kind.name}');
}

String _flutterRoot() =>
    Platform.environment['FLUTTER_ROOT'] ??
    File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
