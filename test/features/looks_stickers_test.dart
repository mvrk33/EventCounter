import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_tools.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/views/stickers_views.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// What the sticker look says on its main screen and habits page.
void main() {
  const StickersViews views = StickersViews();
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);

  EventModel event(String title, int days,
          [Map<String, dynamic> more = const <String, dynamic>{}]) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        ...more,
      });
  HabitModel made(String title, List<int> daysAgo, {int best = 0}) {
    final HabitModel made = habit(title, checkIns: <DateTime>[
      for (final int d in daysAgo) DateTime(now.year, now.month, now.day - d),
    ]);
    return made.copyWith(
        title: title, longestStreak: best == 0 ? made.longestStreak : best);
  }

  final EventModel exam = event('Final exam', 41);
  final EventModel piano = event('Learning the piano', -500);
  final EventModel wedding = event('Our wedding day in Copenhagen', -2190);
  final HabitModel read = made('Read 20 pages', <int>[0, 1, 2, 3]);
  final HabitModel walk = made('Morning walk', <int>[1, 2, 3], best: 12);
  final HabitModel water = made('Drink water', <int>[4], best: 21);

  final List<Insight> insights = <Insight>[
    Insight(InsightKind.comingUp,
        title: wedding.title,
        subtitle: 'In 2 days',
        emoji: '💍',
        event: wedding),
    const Insight(InsightKind.busyDay,
        title: '2 events on Saturday', subtitle: 'Mark your calendar'),
    Insight(InsightKind.momentum,
        title: '4-day streak',
        subtitle: 'Keep it up with Read 20 pages!',
        emoji: '📚',
        habit: read),
    Insight(InsightKind.milestone,
        title: '500 days since', subtitle: piano.title, event: piano),
    const Insight(InsightKind.balance,
        title: 'Focusing on Anniversary',
        subtitle: "That's 11 of your 18 events"),
  ];

  LookData data({
    EventModel? next,
    List<Insight> insights = const <Insight>[],
    List<HabitModel>? habits,
    List<EventModel> pinned = const <EventModel>[],
    LookLayout layout = LookLayout.cards,
    bool fiveWeeks = false,
  }) =>
      LookData(
        today: today,
        next: next ?? exam,
        coming: <EventModel>[
          for (int i = 0; i < 12; i++) event('Trip $i', 60 + i)
        ],
        past: <EventModel>[piano, wedding],
        habits: habits ?? <HabitModel>[read, walk, water],
        insights: insights,
        eventCount: 15,
        thisWeek: 3,
        pinned: pinned,
        layout: layout,
        fiveWeeks: fiveWeeks,
      );

  late _Taps taps;
  setUp(() => taps = _Taps());

  Future<void> pump(WidgetTester tester, LookData data,
      {bool habits = false,
      Brightness brightness = Brightness.light,
      LookTools? tools,
      Widget? notice}) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppLook.stickers.theme(brightness),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: CustomScrollView(
              key: PageStorageKey<LookPage>(
                  habits ? LookPage.habits : LookPage.today),
              slivers: habits
                  ? views.habits(context, data, taps)
                  : views.today(context, data, taps,
                      notice: notice, tools: tools),
            ),
          ),
        ),
      ),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
  }

  void useScreen(WidgetTester tester, Size size, [double textScale = 1]) {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// The real bar, and more categories than fit next to each other.
  LookTools tools() => LookTools(
        bar: EventToolsBar(onSearch: taps.search, onNewFolder: taps.addFolder),
        filter: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: <Widget>[
            for (int i = 0; i < 12; i++)
              SizedBox(width: 90, height: 48, child: Text('Category $i')),
          ]),
        ),
      );

  testWidgets('says how many events there are', (WidgetTester tester) async {
    await pump(tester, data());
    expect(find.text('15 events · 3 this week'), findsOneWidget);
  });

  testWidgets('says the count of the next event to the day, if that is more',
      (WidgetTester tester) async {
    final String exact = EventCount.exactly(exam)!;
    await pump(tester, data());
    expect(tester.getTopLeft(find.text(exact)).dy,
        greaterThan(tester.getBottomLeft(find.text('41').last).dy));
    expect(tester.getBottomLeft(find.text(exact)).dy,
        lessThan(tester.getTopLeft(find.text(exam.title)).dy));

    await pump(tester, data(next: event('Party', 5)));
    expect(find.text('5'), findsWidgets);
    expect(find.text('5 days'), findsNothing);
  });

  testWidgets('shows what is worth knowing between habits and other events',
      (WidgetTester tester) async {
    useScreen(tester, const Size(2400, 1400));
    await pump(tester, data(insights: insights));
    for (final Insight insight in insights) {
      final Finder title = find.text(insight.title).first;
      expect(title, findsOneWidget);
      expect(find.text(insight.subtitle), findsWidgets);
      expect(tester.getTopLeft(title).dy,
          greaterThan(tester.getBottomLeft(find.text(water.title)).dy));
      expect(tester.getBottomLeft(title).dy,
          lessThan(tester.getTopLeft(find.text('Coming up  12')).dy));
    }
    await tester.tap(find.text('500 days since'));
    await tester.tap(find.text('4-day streak'));
    await tester.tap(find.text('2 events on Saturday'));
    expect(taps.opened, <Object>[piano, read]);

    await pump(tester, data());
    expect(find.byType(SingleChildScrollView), findsNothing);
  });

  testWidgets('a card that is held stays the same one if others change',
      (WidgetTester tester) async {
    useScreen(tester, const Size(2400, 1400));
    final Insight streak = insights[2];
    for (final (List<Insight> then, List<Object> opened)
        in <(List<Insight>, List<Object>)>[
      (insights.sublist(1), <Object>[read]),
      (<Insight>[...insights]..remove(streak), <Object>[]),
    ]) {
      await pump(tester, data(insights: insights));
      final TestGesture finger =
          await tester.startGesture(tester.getCenter(find.text(streak.title)));
      await tester.pump(const Duration(milliseconds: 200));
      await pump(tester, data(insights: then));
      await finger.up();
      await tester.pumpAndSettle();
      expect(taps.opened, opened);
      taps.opened.clear();
    }
  });

  testWidgets('only cards that lead somewhere are buttons',
      (WidgetTester tester) async {
    useScreen(tester, const Size(2400, 1400));
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pump(tester, data(insights: insights));
    for (final Insight insight in insights) {
      final SemanticsData node = find.semantics
          .byLabel('${insight.title}\n${insight.subtitle}')
          .evaluate()
          .single
          .getSemanticsData();
      final bool leads = insight.event != null || insight.habit != null;
      expect(node.flagsCollection.isButton, leads, reason: insight.title);
      expect(node.hasAction(SemanticsAction.tap), leads, reason: insight.title);
      // Those lie flat.
      expect(
          find.ancestor(
              of: find.text(insight.title).first,
              matching: find.byType(InkWell)),
          leads ? findsOneWidget : findsNothing,
          reason: insight.title);
    }
    semantics.dispose();
  });

  testWidgets('the row of cards does not move along with the page',
      (WidgetTester tester) async {
    useScreen(tester, const Size(360, 640));
    await pump(tester, data(insights: insights));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
    await tester.pumpAndSettle();
    await pump(tester, data(insights: insights), habits: true);
    await pump(tester, data(insights: insights));
    final ScrollableState row = tester.state(find.descendant(
        of: find.byType(SingleChildScrollView, skipOffstage: false),
        matching: find.byType(Scrollable, skipOffstage: false),
        skipOffstage: false));
    expect(row.position.pixels, 0);
  });

  testWidgets('sums up the habits and shows the best streaks',
      (WidgetTester tester) async {
    useScreen(tester, const Size(400, 900));
    await pump(tester, data(), habits: true);
    expect(find.text('1 of 3 done today · 2 on a streak'), findsOneWidget);
    expect(find.text('Good start. 2 to go!'), findsOneWidget);
    expect(find.textContaining('of 3 today'), findsNothing);
    expect(find.text('4 days in a row · your best'), findsOneWidget);
    expect(find.text('3 days in a row · best 12'), findsOneWidget);
    expect(find.text('Fresh start today · best 21'), findsOneWidget);
  });

  group('tools', () {
    testWidgets('stand between the header and the large event',
        (WidgetTester tester) async {
      useScreen(tester, const Size(390, 820));
      await pump(tester, data(),
          tools: tools(), notice: const Text('Backup paused'));
      final List<double> tops = <double>[
        for (final String text in <String>[
          'Today',
          '15 events · 3 this week',
          'Search events',
          'Category 0',
          'Backup paused',
          exam.title,
          'Habits',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, <double>[...tops]..sort());
      expect(find.byTooltip('Search events'), findsNothing);

      await tester.tap(find.text('Search events'));
      await tester.tap(find.byTooltip('Reminders'));
      expect(taps.pressed, <String>['search', 'reminders']);
    });

    testWidgets('the bar stays in view, the categories do not',
        (WidgetTester tester) async {
      useScreen(tester, const Size(390, 820));
      await pump(tester, data(), tools: tools());
      final Finder bar = find.byType(EventToolsBar);
      for (int i = 0; i < 2; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(bar).dy, inInclusiveRange(0, 8));
      }
      expect(find.text('Category 0').hitTestable(), findsNothing);
      // The events pass below it, unseen.
      final Material behind = tester.widget(
          find.ancestor(of: bar, matching: find.byType(Material)).first);
      expect(behind.color,
          views.pageColor(tester.element(bar), LookPage.today).withAlpha(255));
      await tester.tap(find.text('Search events'));
      expect(taps.pressed, <String>['search']);
      expect(taps.opened, isEmpty);
    });

    testWidgets('the row of categories does not move along with the page',
        (WidgetTester tester) async {
      useScreen(tester, const Size(390, 820));
      await pump(tester, data(), tools: tools());
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -60));
      await tester.pumpAndSettle();
      await pump(tester, data(), habits: true);
      await pump(tester, data(), tools: tools());
      expect(tester.getTopLeft(find.text('Category 0')).dx, 0);
    });

    testWidgets('are not there without events', (WidgetTester tester) async {
      await pump(tester, data());
      expect(find.text('Search events'), findsNothing);
    });
  });

  testWidgets('says that nothing is ahead in the chosen category',
      (WidgetTester tester) async {
    LookData past(String? category) => LookData(
          today: today,
          next: null,
          coming: const <EventModel>[],
          past: <EventModel>[piano],
          habits: const <HabitModel>[],
          category: category,
          eventCount: 3,
        );
    await pump(tester, past('Travel'));
    expect(find.text('Nothing coming up in Travel'), findsOneWidget);
    await pump(tester, past(null));
    expect(find.text('Nothing coming up'), findsOneWidget);
  });

  testWidgets('groups the events, with how many there are',
      (WidgetTester tester) async {
    useScreen(tester, const Size(1000, 3000));
    final SemanticsHandle semantics = tester.ensureSemantics();
    final EventModel dentist = event('Dentist', 3);
    final EventModel ring = event('Ring', 90, <String, dynamic>{
      'isPinned': true,
    });
    await pump(
        tester,
        LookData(
          today: today,
          next: exam,
          pinned: <EventModel>[ring],
          coming: <EventModel>[dentist, event('Trip', 60), event('Fair', 70)],
          past: <EventModel>[piano, wedding],
          habits: const <HabitModel>[],
          layout: LookLayout.cards,
        ));
    double last = 0;
    for (final (String title, int count, String first)
        in <(String, int, String)>[
      ('Pinned', 1, 'Ring'),
      ('This week', 1, 'Dentist'),
      ('Later', 2, 'Trip'),
      ('Days since', 2, piano.title),
    ]) {
      final double top = tester.getTopLeft(find.text('$title  $count')).dy;
      expect(top, greaterThan(last));
      last = tester.getTopLeft(find.text(first)).dy;
      expect(last, greaterThan(top));
      expect(
          find.semantics
              .byLabel('$title, $count ${count == 1 ? 'event' : 'events'}')
              .evaluate()
              .single
              .getSemanticsData()
              .flagsCollection
              .isHeader,
          isTrue);
    }
    expect(find.bySemanticsLabel('Pinned'), findsNothing);
    expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);

    await pump(
        tester,
        LookData(
          today: today,
          next: exam,
          coming: const <EventModel>[],
          past: const <EventModel>[],
          sorted: <EventModel>[dentist, exam, piano],
          sort: EventSort.titleAz,
          habits: const <HabitModel>[],
        ));
    expect(find.text('${EventSort.titleAz.label}  3'), findsOneWidget);
    expect(find.textContaining('Days since'), findsNothing);
    // Large, and in the list.
    expect(find.text(exam.title), findsNWidgets(2));
    semantics.dispose();
  });

  group('layout', () {
    final EventModel trip = event('Trip to Rome', 800, <String, dynamic>{
      'category': 'Travel',
      'countUnit': 'years',
    });
    final EventModel plain = event('Plain', 30);
    LookData two(LookLayout layout) => LookData(
          today: today,
          next: exam,
          coming: <EventModel>[plain, trip],
          past: const <EventModel>[],
          habits: const <HabitModel>[],
          layout: layout,
        );

    /// The sticker around [title].
    Rect box(WidgetTester tester, String title) => tester.getRect(find
        .ancestor(of: find.text(title), matching: find.byType(InkWell))
        .first);

    test('starts with cards', () {
      expect(views.usualLayout, LookLayout.cards);
    });

    testWidgets('rows take the whole width, compact ones less height',
        (WidgetTester tester) async {
      useScreen(tester, const Size(390, 1400));
      final Map<LookLayout, double> heights = <LookLayout, double>{};
      for (final LookLayout layout in LookLayout.values) {
        await pump(tester, two(layout));
        final Rect first = box(tester, plain.title);
        final Rect second = box(tester, trip.title);
        heights[layout] = first.height;
        expect(first.height, greaterThanOrEqualTo(48));
        if (layout == LookLayout.cards) {
          expect(first.top, second.top);
          expect(first.width, inInclusiveRange(150, 260));
        } else {
          expect(first.left, second.left);
          expect(first.width, greaterThan(330));
        }
        await tester.tap(find.text(trip.title));
        expect(taps.opened, <Object>[trip]);
        taps.opened.clear();
      }
      expect(heights[LookLayout.compact]!,
          lessThan(heights[LookLayout.list]! * 0.75));
    });

    testWidgets('more cards next to each other where there is room',
        (WidgetTester tester) async {
      for (final (Size size, double textScale, int columns)
          in <(Size, double, int)>[
        (const Size(320, 2400), 1, 2),
        (const Size(412, 2400), 1, 2),
        (const Size(640, 2400), 1, 3),
        (const Size(1280, 2400), 1, 5),
        (const Size(320, 4000), 2, 1),
      ]) {
        useScreen(tester, size, textScale);
        await pump(tester, data());
        final double top = box(tester, 'Trip 0').top;
        int inRow = 0;
        while (inRow < 12 && box(tester, 'Trip $inRow').top == top) {
          inRow++;
        }
        expect(inRow, columns, reason: '$size');
        expect(box(tester, 'Trip 0').width, lessThanOrEqualTo(260 * textScale),
            reason: '$size');
      }
    });

    testWidgets('says the category, and the exact count if it is rounded',
        (WidgetTester tester) async {
      useScreen(tester, const Size(900, 1400));
      final String exact = EventCount.exactly(trip)!;
      for (final LookLayout layout in LookLayout.values) {
        await pump(tester, two(layout));
        expect(
            find.textContaining(layout == LookLayout.compact
                ? RegExp(r' · Travel$')
                : ' · Travel · $exact'),
            findsOneWidget,
            reason: layout.label);
        // Neither "Other" nor the same days once more.
        expect(find.textContaining('Other'), findsNothing);
        expect(find.textContaining(EventCount.exactly(plain) ?? 'none'),
            findsNothing);
      }
    });

    testWidgets('only what can be seen is built', (WidgetTester tester) async {
      useScreen(tester, const Size(390, 820));
      for (final LookLayout layout in LookLayout.values) {
        await pump(
            tester,
            LookData(
              today: today,
              next: exam,
              coming: <EventModel>[
                for (int i = 0; i < 500; i++) event('Trip $i', 60 + i)
              ],
              past: const <EventModel>[],
              habits: const <HabitModel>[],
              layout: layout,
            ));
        expect(
            find.textContaining('Trip', skipOffstage: false).evaluate().length,
            inInclusiveRange(4, 40));
      }
    });
  });

  testWidgets('a habit opens, is ticked and has a menu',
      (WidgetTester tester) async {
    useScreen(tester, const Size(390, 1000));
    final SemanticsHandle semantics = tester.ensureSemantics();
    for (final bool fiveWeeks in <bool>[false, true]) {
      await pump(tester, data(fiveWeeks: fiveWeeks), habits: true);
      expect(find.byType(HabitWeeks), fiveWeeks ? findsWidgets : findsNothing);
      expect(find.bySemanticsLabel(RegExp('of the last 35 days')),
          fiveWeeks ? findsWidgets : findsNothing);
      expect(find.text('Today'), fiveWeeks ? findsNothing : findsNWidgets(3));

      // On the days, not only on the name.
      final Finder card = find
          .ancestor(of: find.text(read.title), matching: find.byType(InkWell))
          .first;
      await tester.tapAt(tester.getBottomLeft(card) + const Offset(60, -30));
      expect(taps.opened, <Object>[read]);
      await tester.tap(find.bySemanticsLabel('${read.title}, done today'));
      expect(taps.pressed, <String>['tick ${read.title}']);

      await tester.tap(find.byTooltip('Options for ${read.title}'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tapAt(const Offset(5, 990));
      await tester.pumpAndSettle();
      expect(taps.opened, <Object>[read]);
      taps
        ..opened.clear()
        ..pressed.clear();

      await tester
          .tap(find.byTooltip(fiveWeeks ? 'Show one week' : 'Show five weeks'));
      await tester.tap(find.byTooltip('Reminders'));
      expect(taps.pressed, <String>['five weeks', 'reminders']);
      taps.pressed.clear();
    }
    semantics.dispose();
  });

  testWidgets('without habits there is nothing to sum up',
      (WidgetTester tester) async {
    await pump(tester, data(habits: <HabitModel>[]), habits: true);
    expect(find.textContaining('done today'), findsNothing);
    expect(find.byTooltip('Show five weeks'), findsNothing);
    expect(find.byTooltip('Reminders'), findsOneWidget);
  });

  for (final (String name, Size size, double textScale)
      in <(String, Size, double)>[
    ('narrow phone', const Size(320, 640), 1),
    ('landscape', const Size(720, 340), 1),
    ('narrow phone with large text', const Size(320, 740), 2),
    ('low phone', const Size(320, 600), 1.4),
    ('landscape with large text', const Size(640, 320), 2),
    ('tablet', const Size(1280, 800), 1),
  ]) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets('everything fits: $name, ${brightness.name}',
          (WidgetTester tester) async {
        useScreen(tester, size, textScale);

        /// Text in too small a space is cut off without an error.
        void check() {
          expect(tester.takeException(), isNull);
          for (final RenderParagraph text in tester
              .renderObjectList<RenderParagraph>(find.byType(RichText))) {
            if (!text.hasSize || text.size.isEmpty) continue;
            expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
                lessThanOrEqualTo(text.size.height + 1),
                reason: text.text.toPlainText());
          }
        }

        final EventModel next = event('Grandparents’ anniversary', 700);
        expect(EventCount.exactly(next), isNotNull);
        final List<EventModel> pinned = <EventModel>[
          event('Grandparents’ anniversary', 900, <String, dynamic>{
            'countUnit': 'months',
            'category': 'Anniversary',
            'isPinned': true,
          }),
          event('Learning the piano with a very patient teacher', -19000,
              <String, dynamic>{'category': 'Education', 'isPinned': true}),
        ];
        for (final (LookLayout layout, bool habits) in <(LookLayout, bool)>[
          for (final LookLayout layout in LookLayout.values) (layout, false),
          (LookLayout.list, true),
          (LookLayout.compact, true),
        ]) {
          final LookData all = data(
            next: next,
            insights: insights,
            pinned: pinned,
            layout: layout,
            fiveWeeks: layout == LookLayout.compact,
          );
          await tester.pumpWidget(const SizedBox());
          await pump(tester, all, habits: habits, brightness: brightness);
          check();
          final Finder page = find.byType(CustomScrollView);
          final Finder row = find.byType(SingleChildScrollView);
          for (int i = 0; i < 12; i++) {
            await tester.dragFrom(
                tester.getCenter(page), const Offset(0, -150));
            await tester.pumpAndSettle();
            check();
          }
          if (habits) continue;
          await tester.scrollUntilVisible(row, -100,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          await tester.drag(row, const Offset(-3000, 0), warnIfMissed: false);
          await tester.pumpAndSettle();
          check();
          final Rect last = tester.getRect(find.text(insights.last.title));
          expect(last.left, greaterThanOrEqualTo(0));
          expect(last.right, lessThanOrEqualTo(size.width));
        }
      });
    }
  }

  for (final Brightness brightness in Brightness.values) {
    testWidgets('the small lines can be read: ${brightness.name}',
        (WidgetTester tester) async {
      await pump(tester, data(), brightness: brightness);
      final BuildContext context = tester.element(find.byType(Scaffold));
      final LookStyle style = LookStyle.of(context);
      for (final Color ground in <Color>[
        views.pageColor(context, LookPage.today),
        views.pageColor(context, LookPage.habits),
        style.card,
      ]) {
        final List<double> light = <double>[
          ground.computeLuminance() + 0.05,
          style.dim.computeLuminance() + 0.05,
        ]..sort();
        expect(light.last / light.first, greaterThanOrEqualTo(4.5));
      }
    });
  }
}

class _Taps implements LookActions {
  final List<Object> opened = <Object>[];
  final List<String> pressed = <String>[];

  @override
  void openEvent(EventModel event) => opened.add(event);
  @override
  void openHabit(HabitModel habit) => opened.add(habit);
  @override
  void toggleHabit(HabitModel habit) => pressed.add('tick ${habit.title}');
  @override
  void addEvent() {}
  @override
  void addHabit() {}
  @override
  void search() => pressed.add('search');

  @override
  void openReminders() => pressed.add('reminders');

  @override
  void toggleFiveWeeks() => pressed.add('five weeks');

  @override
  void openFolder(Folder folder) => opened.add(folder.id);

  @override
  void addFolder([FolderKind? kind]) => opened.add('new ${kind?.name}');

  @override
  void refuseFolder(FolderKind kind) => opened.add('no ${kind.name}');
}
