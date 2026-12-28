import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/stickers_views.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// What the sticker look says on its main screen and habits page.
void main() {
  const StickersViews views = StickersViews();
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);

  EventModel event(String title, int days) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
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
      );

  late _Taps taps;
  setUp(() => taps = _Taps());

  Future<void> pump(WidgetTester tester, LookData data,
      {bool habits = false, Brightness brightness = Brightness.light}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppLook.stickers.theme(brightness),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: CustomScrollView(
            key: PageStorageKey<LookPage>(
                habits ? LookPage.habits : LookPage.today),
            slivers: habits
                ? views.habits(context, data, taps)
                : views.today(context, data, taps),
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
          lessThan(tester.getTopLeft(find.text('More events')).dy));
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
    expect(find.text('4 days in a row'), findsOneWidget);
    expect(find.text('3 days in a row · best 12'), findsOneWidget);
    expect(find.text('Fresh start today · best 21'), findsOneWidget);
  });

  testWidgets('without habits there is nothing to sum up',
      (WidgetTester tester) async {
    await pump(tester, data(habits: <HabitModel>[]), habits: true);
    expect(find.textContaining('done today'), findsNothing);
  });

  for (final (String name, Size size, double textScale)
      in <(String, Size, double)>[
    ('narrow phone', const Size(320, 640), 1),
    ('landscape', const Size(720, 340), 1),
    ('narrow phone with large text', const Size(320, 740), 2),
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
        final LookData all = data(next: next, insights: insights);
        for (final bool habits in <bool>[false, true]) {
          await tester.pumpWidget(const SizedBox());
          await pump(tester, all, habits: habits, brightness: brightness);
          check();
          final Finder page = find.byType(CustomScrollView);
          final Finder row = find.byType(SingleChildScrollView);
          for (int i = 0; i < 8; i++) {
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

  @override
  void openEvent(EventModel event) => opened.add(event);
  @override
  void openHabit(HabitModel habit) => opened.add(habit);
  @override
  void toggleHabit(HabitModel habit) {}
  @override
  void addEvent() {}
  @override
  void addHabit() {}
  @override
  void search() {}
}
