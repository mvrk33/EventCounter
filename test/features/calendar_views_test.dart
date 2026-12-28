import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/views/calendar_views.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// The main screens of the Calendar look: summaries, insights, the lists of
/// events in their layouts, and the habits.
void main() {
  const CalendarViews views = CalendarViews();
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);

  final EventModel trip = EventModel.fromMap(<String, dynamic>{
    'id': 'trip',
    'title': 'A summer trip to Copenhagen with the whole family',
    'date':
        DateTime(now.year + 1, now.month + 2, now.day + 3).toIso8601String(),
    'countUnit': 'years',
  });
  final EventModel old = EventModel.fromMap(<String, dynamic>{
    'id': 'old',
    'title': 'Quit smoking',
    'date': ago(400).toIso8601String(),
    'mode': 'countup',
  });
  final HabitModel read = habit('read', checkIns: <DateTime>[
    for (int i = 0; i < 5; i++) ago(i),
    for (int i = 10; i < 22; i++) ago(i),
  ]).copyWith(title: 'Read twenty pages');
  final HabitModel walk = habit('walk', checkIns: <DateTime>[ago(4), ago(5)])
      .copyWith(title: 'Walk');
  final HabitModel swim = habit('swim').copyWith(title: 'Swim');

  final List<Insight> insights = <Insight>[
    Insight(InsightKind.comingUp,
        title: 'The day we met in Copenhagen',
        subtitle: 'In 3 days',
        emoji: '💕',
        event: trip),
    const Insight(InsightKind.busyDay,
        title: '3 events on Sat 9 Jan', subtitle: 'Mark your calendar'),
    Insight(InsightKind.momentum,
        title: '5-day streak',
        subtitle: 'Keep it up with Read twenty pages!',
        emoji: '📚',
        habit: read),
    Insight(InsightKind.milestone,
        title: '400 days since',
        subtitle: 'Quit smoking',
        emoji: '🎉',
        event: old),
    const Insight(InsightKind.balance,
        title: 'Focusing on Anniversary',
        subtitle: "That's 8 of your 12 events"),
  ];

  LookData data({
    List<Insight> insights = const <Insight>[],
    bool fiveWeeks = false,
  }) =>
      LookData(
        today: today,
        next: trip,
        coming: <EventModel>[trip.copyWith(id: 'other', title: 'Exam')],
        past: <EventModel>[old],
        habits: <HabitModel>[read, walk, swim],
        insights: insights,
        eventCount: 12,
        thisWeek: 3,
        fiveWeeks: fiveWeeks,
      );

  EventModel event(String title, int days,
          {String category = 'Travel', bool isPinned = false}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': ago(-days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': category,
        'isPinned': isPinned,
      });
  final EventModel rounded = event('Moved to Hyderabad', -1890)
      .copyWith(countUnit: EventCountUnit.years);

  LookData board({
    LookLayout layout = LookLayout.list,
    EventSort sort = EventSort.nearest,
    String? category,
  }) =>
      lookDataOf(
        <DatedEvent>[
          for (final EventModel e in <EventModel>[
            event('Star', 1),
            event('Pinned trip', 2, isPinned: true),
            event('Dentist', 3, category: 'Other'),
            event('Concert', 40),
            event('A long weekend in Copenhagen with the whole family', 50),
            rounded,
            event('Quit smoking', -400, category: 'Health', isPinned: true),
          ])
            (event: e, next: eventDate(e)),
        ],
        today,
        habits: const <HabitModel>[],
        insights: const <Insight>[],
        layout: layout,
        sort: sort,
        category: category,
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

  Future<void> show(
    WidgetTester tester,
    List<Widget> Function(BuildContext context) slivers, {
    Size size = const Size(1200, 1200),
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
        theme: AppLook.calendar.theme(brightness),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) =>
                CustomScrollView(slivers: slivers(context)),
          ),
        ),
      ),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('says how many events there are', (WidgetTester tester) async {
    await show(tester, (BuildContext c) => views.today(c, data(), actions));
    expect(find.text('12 events · 3 this week'), findsOneWidget);

    await show(
      tester,
      (BuildContext c) => views.today(
        c,
        LookData(
          today: today,
          next: null,
          coming: const <EventModel>[],
          past: const <EventModel>[],
          habits: const <HabitModel>[],
        ),
        actions,
      ),
    );
    expect(find.textContaining('event'), findsOneWidget,
        reason: 'only the button');
  });

  testWidgets('the insights are between the star and the list, and open',
      (WidgetTester tester) async {
    await show(tester,
        (BuildContext c) => views.today(c, data(insights: insights), actions));
    for (final Insight insight in insights) {
      expect(find.text(insight.title), findsOneWidget);
      expect(find.text(insight.subtitle), findsAtLeast(1));
    }
    final double top = tester.getTopLeft(find.text('5-day streak')).dy;
    expect(
        top,
        greaterThan(
            tester.getBottomLeft(find.text(EventCount.exactly(trip)!)).dy));
    expect(top, lessThan(tester.getTopLeft(find.text('Coming up')).dy));

    await tester.tap(find.text('400 days since'));
    await tester.tap(find.text('5-day streak'));
    await tester.tap(find.text('3 events on Sat 9 Jan'));
    await tester.tap(find.text('The day we met in Copenhagen'));
    expect(actions.opened, <String>['old', 'read', 'trip']);
  });

  testWidgets('the cards grow with the text, also where Android bends its size',
      (WidgetTester tester) async {
    await show(
      tester,
      (BuildContext c) => <Widget>[
        MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: const _BentTextScaler()),
          child: Builder(
            builder: (BuildContext c) => SliverMainAxisGroup(
                slivers: views.today(c, data(insights: insights), actions)),
          ),
        ),
      ],
    );
    final Finder card = find.ancestor(
        of: find.text('400 days since'), matching: find.byType(InkWell));
    expect(tester.getSize(card.first).width, 228 * 2);
  });

  testWidgets('without insights there is no empty row',
      (WidgetTester tester) async {
    await show(tester, (BuildContext c) => views.today(c, data(), actions));
    expect(
        find.byWidgetPredicate((Widget w) =>
            w is Scrollable && w.axisDirection == AxisDirection.right),
        findsNothing);
  });

  testWidgets('screen readers hear an insight at once, and if it opens',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester,
        (BuildContext c) => views.today(c, data(insights: insights), actions));
    expect(
      tester.getSemantics(find.text('400 days since')),
      isSemantics(
          label: '400 days since\nQuit smoking',
          isButton: true,
          hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.text('3 events on Sat 9 Jan')),
      isSemantics(
          label: '3 events on Sat 9 Jan\nMark your calendar',
          isButton: false,
          hasTapAction: false),
    );
    expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(3));
    semantics.dispose();
  });

  testWidgets('the star shows its count to the day, the event page does not',
      (WidgetTester tester) async {
    final String exactly = EventCount.exactly(trip)!;
    expect(exactly, startsWith('1 year '));
    await show(tester, (BuildContext c) => views.today(c, data(), actions));
    expect(find.text(exactly), findsOneWidget);

    // It is among the details there.
    await show(
      tester,
      (BuildContext c) => <Widget>[
        SliverToBoxAdapter(
          child: views.eventHeader(c, trip,
              back: const SizedBox(), actions: const <Widget>[]),
        ),
      ],
    );
    expect(find.text(trip.title), findsOneWidget);
    expect(find.text(exactly), findsNothing);
  });

  testWidgets('the habits page sums up, and shows the best streaks',
      (WidgetTester tester) async {
    await show(tester, (BuildContext c) => views.habits(c, data(), actions));
    expect(find.text('1 of 3 done today · 1 on a streak'), findsOneWidget);
    expect(find.text('5-day streak · best 12'), findsOneWidget);
    expect(find.text('Start again today · best 2'), findsOneWidget);
    expect(find.text('Start today'), findsOneWidget);
  });

  testWidgets('the events are in groups, with their number',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester, (BuildContext c) => views.today(c, board(), actions));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final List<String> order = <String>[
      'Star',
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
    for (int i = 1; i < order.length; i++) {
      expect(top(order[i]), greaterThan(top(order[i - 1])), reason: order[i]);
    }
    for (final (String title, String label) in <(String, String)>[
      ('Pinned', 'Pinned, 2 events'),
      ('This week', 'This week, 1 event'),
      ('Later', 'Later, 2 events'),
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(label: label, isHeader: true),
          reason: title);
    }
    semantics.dispose();
  });

  testWidgets('another order is one list, below the large event',
      (WidgetTester tester) async {
    await show(
        tester,
        (BuildContext c) =>
            views.today(c, board(sort: EventSort.titleAz), actions));
    expect(find.text('Title A–Z'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Pinned'), findsNothing);
    expect(find.text('Star'), findsNWidgets(2));
  });

  testWidgets('says in which category nothing is coming up',
      (WidgetTester tester) async {
    await show(tester,
        (BuildContext c) => views.today(c, board(category: 'Health'), actions));
    expect(find.text('Nothing coming up in Health'), findsOneWidget);
    expect(find.text('Quit smoking'), findsOneWidget);
    expect(find.text('Concert'), findsNothing);

    // Also if all that is over is pinned.
    await show(
      tester,
      (BuildContext c) => views.today(
        c,
        LookData(
          today: today,
          next: null,
          pinned: <EventModel>[old],
          coming: const <EventModel>[],
          past: const <EventModel>[],
          habits: const <HabitModel>[],
        ),
        actions,
      ),
    );
    expect(find.text('Nothing coming up'), findsOneWidget);
  });

  /// The row or card around a title.
  Finder around(String title) =>
      find.ancestor(of: find.text(title), matching: find.byType(InkWell)).first;

  testWidgets('rows are lower in the compact list, and all of them open',
      (WidgetTester tester) async {
    final Map<LookLayout, double> heights = <LookLayout, double>{};
    for (final LookLayout layout in LookLayout.values) {
      await show(tester,
          (BuildContext c) => views.today(c, board(layout: layout), actions),
          size: const Size(390, 2400));
      heights[layout] = tester.getSize(around('Concert')).height;
      actions.opened.clear();
      await tester.tap(find.text('Concert'));
      await tester.tap(find.text('Moved to Hyderabad'));
      expect(actions.opened, <String>['Concert', 'Moved to Hyderabad']);
    }
    expect(heights[LookLayout.compact],
        lessThan(heights[LookLayout.list]! * 0.75));
    expect(heights[LookLayout.compact], greaterThanOrEqualTo(48));
    expect(heights[LookLayout.cards],
        greaterThan(heights[LookLayout.list]! * 1.5));
  });

  for (final (Size size, double textScale, int columns)
      in <(Size, double, int)>[
    (const Size(320, 2400), 1, 2),
    (const Size(390, 2400), 1, 2),
    (const Size(640, 2400), 1, 3),
    (const Size(1280, 2400), 1, 6),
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
            LookData(
              today: today,
              next: event('Star', 1),
              coming: <EventModel>[
                for (int i = 0; i < 13; i++) event('Hike $i', 40 + i),
              ],
              past: const <EventModel>[],
              habits: const <HabitModel>[],
              layout: LookLayout.cards,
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
      // One that is alone in the last row is as wide as the others.
      expect(tester.getSize(around('Hike 12')).width,
          moreOrLessEquals(tester.getSize(around('Hike 0')).width));
    });
  }

  testWidgets('category, exact count and pin are with every event',
      (WidgetTester tester) async {
    final String date = shortDate(eventDate(rounded));
    final String exactly = EventCount.exactly(rounded)!;
    final String pinned = shortDate(ago(-2));
    for (final (LookLayout layout, List<String> texts)
        in <(LookLayout, List<String>)>[
      (
        LookLayout.list,
        <String>['$date · Travel · $exactly', '$pinned · Travel · pinned'],
      ),
      (
        LookLayout.compact,
        <String>['$date · Travel', '$pinned · Travel · pinned'],
      ),
      (
        LookLayout.cards,
        <String>['$date · Travel · $exactly', '$pinned · Travel'],
      ),
    ]) {
      await show(tester,
          (BuildContext c) => views.today(c, board(layout: layout), actions));
      for (final String text in <String>[...texts, shortDate(ago(-3))]) {
        expect(find.text(text), findsOneWidget, reason: '${layout.name} $text');
      }
      expect(find.byIcon(Icons.push_pin_rounded),
          layout == LookLayout.cards ? findsNWidgets(2) : findsNothing);
    }
  });

  testWidgets('the bar stays in view, the filter scrolls away',
      (WidgetTester tester) async {
    await show(
        tester,
        (BuildContext c) => views.today(c, board(), actions,
            notice: const Text('The notice'), tools: tools),
        size: const Size(390, 600));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('The bar'),
        greaterThan(tester.getBottomLeft(find.byTooltip('Reminders')).dy));
    expect(top('The filter'), greaterThan(top('The bar')));
    // It brings its own space at the sides.
    expect(tester.getTopLeft(find.text('The filter')).dx, 0);
    expect(top('The notice'), greaterThan(top('The filter')));
    expect(top('Star'), greaterThan(top('The notice')));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pump();
    expect(top('The bar'), 4);
    expect(find.text('The filter').hitTestable(), findsNothing);
    final Finder ground = find
        .ancestor(of: find.text('The bar'), matching: find.byType(Material))
        .first;
    expect(tester.widget<Material>(ground).color,
        AppLook.calendar.theme(Brightness.light).scaffoldBackgroundColor);
    expect(tester.getRect(ground), const Rect.fromLTWH(0, 0, 390, 60));
  });

  testWidgets('only what can be seen is built', (WidgetTester tester) async {
    for (final LookLayout layout in LookLayout.values) {
      await show(
        tester,
        (BuildContext c) => views.today(
            c,
            LookData(
              today: today,
              next: event('Star', 1),
              coming: <EventModel>[
                for (int i = 0; i < 500; i++) event('Hike $i', 40 + i),
              ],
              past: const <EventModel>[],
              habits: const <HabitModel>[],
              layout: layout,
            ),
            actions),
        size: const Size(390, 800),
      );
      expect(find.textContaining('Hike').evaluate().length,
          inInclusiveRange(1, 30),
          reason: layout.name);
    }
  });

  testWidgets('both pages lead to the reminders', (WidgetTester tester) async {
    await show(tester, (BuildContext c) => views.today(c, data(), actions));
    await tester.tap(find.byTooltip('Reminders'));
    await show(tester, (BuildContext c) => views.habits(c, data(), actions));
    await tester.tap(find.byTooltip('Reminders'));
    expect(actions.opened, <String>['reminders', 'reminders']);
  });

  testWidgets('the habits switch between one week and five',
      (WidgetTester tester) async {
    await show(tester, (BuildContext c) => views.habits(c, data(), actions));
    expect(find.byType(HabitWeeks), findsNothing);
    await tester.tap(find.byTooltip('Show five weeks'));
    expect(actions.opened, <String>['five weeks']);

    await show(tester,
        (BuildContext c) => views.habits(c, data(fiveWeeks: true), actions));
    expect(find.byType(HabitWeeks), findsNWidgets(3));
    await tester.tap(find.byTooltip('Show one week'));
    expect(actions.opened, <String>['five weeks', 'five weeks']);

    await show(
      tester,
      (BuildContext c) => views.habits(
          c,
          LookData(
            today: today,
            next: null,
            coming: const <EventModel>[],
            past: const <EventModel>[],
            habits: const <HabitModel>[],
          ),
          actions),
    );
    expect(find.byTooltip('Show five weeks'), findsNothing);
    expect(find.byTooltip('Reminders'), findsOneWidget);
  });

  testWidgets('today is marked in the week', (WidgetTester tester) async {
    await show(tester, (BuildContext c) => views.habits(c, data(), actions));
    final Color ink = views.style(Brightness.light).ink;
    final Finder marked = find.byWidgetPredicate((Widget w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).border?.top.color == ink);
    expect(marked, findsNWidgets(3));
    final Finder days =
        find.ancestor(of: marked.first, matching: find.byType(Row));
    // It is the last of the seven.
    expect(tester.getTopRight(marked.first).dx,
        closeTo(tester.getTopRight(days.first).dx, 3));
  });

  testWidgets('a tap opens a habit, but for the tick and the menu',
      (WidgetTester tester) async {
    for (final bool fiveWeeks in <bool>[false, true]) {
      actions.opened.clear();
      await show(
          tester,
          (BuildContext c) =>
              views.habits(c, data(fiveWeeks: fiveWeeks), actions),
          size: const Size(390, 1200));
      await tester.tap(find.text('Read twenty pages'));
      // On the days.
      final Rect row = tester.getRect(around('Read twenty pages'));
      await tester.tapAt(row.bottomCenter - const Offset(0, 40));
      await tester.tapAt(row.topLeft + const Offset(4, 4));
      expect(actions.opened, <String>['read', 'read', 'read']);

      actions.opened.clear();
      await tester.tap(find.byIcon(Icons.check_rounded));
      expect(actions.opened, <String>['tick read']);

      await tester.tap(find.byTooltip('Options for Read twenty pages'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(actions.opened, <String>['tick read']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('screen readers find the habit, its tick and its menu',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await show(tester,
        (BuildContext c) => views.habits(c, data(fiveWeeks: true), actions));
    final SemanticsFinder habit = find.semantics.byPredicate(
        (SemanticsNode node) =>
            node.label.contains('Read twenty pages\n5-day streak') &&
            node.getSemanticsData().hasAction(SemanticsAction.tap));
    expect(habit, findsOne);
    tester.semantics.tap(habit);
    expect(actions.opened, <String>['read']);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Read twenty pages, done today')),
      isSemantics(
          label: 'Read twenty pages, done today',
          isButton: true,
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true),
    );
    expect(find.byTooltip('Options for Walk'), findsOneWidget);
    semantics.dispose();
  });

  test('all text can be read', () {
    double contrast(Color a, Color b) {
      final List<double> light = <double>[
        a.computeLuminance() + 0.05,
        b.computeLuminance() + 0.05,
      ]..sort();
      return light.last / light.first;
    }

    for (final Brightness brightness in Brightness.values) {
      final LookStyle style = views.style(brightness);
      for (final Color text in <Color>[style.ink, style.dim]) {
        for (final Color behind in <Color>[
          style.ground,
          style.card,
          style.soft
        ]) {
          expect(contrast(text, behind), greaterThan(4.5));
        }
      }
    }
    // The pin on the band of a card.
    for (final int color in <int>[0xFFFFEB3B, 0xFF6A45B0, 0xFFFFFFFF]) {
      expect(
          contrast(
              Colors.white, readableEventColor(trip.copyWith(color: color))),
          greaterThanOrEqualTo(4.5));
    }
  });

  for (final Brightness brightness in Brightness.values) {
    for (final (String page, List<Widget> Function(BuildContext) slivers)
        in <(String, List<Widget> Function(BuildContext))>[
      for (final LookLayout layout in LookLayout.values)
        (
          layout.name,
          (BuildContext c) => views.today(c, board(layout: layout), actions),
        ),
      ('habits', (BuildContext c) => views.habits(c, data(), actions)),
    ]) {
      testWidgets('${brightness.name}: $page has large targets with a name',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await show(tester, slivers,
            size: const Size(390, 1600), brightness: brightness);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }
  }

  for (final (String phone, Size size, double textScale)
      in <(String, Size, double)>[
    ('narrow phone', const Size(320, 600), 1),
    ('landscape', const Size(640, 320), 1),
    ('large text', const Size(320, 600), 2),
    ('landscape with large text', const Size(640, 320), 2),
    ('tablet', const Size(1280, 800), 1),
  ]) {
    for (final Brightness brightness in Brightness.values) {
      // With one card, and with several side by side.
      for (final int count in <int>[1, 5]) {
        testWidgets(
            '${brightness.name}: today with $count insights fits: $phone',
            (WidgetTester tester) async {
          await _expectFits(
            tester,
            () => show(
              tester,
              (BuildContext c) => views.today(
                  c,
                  data(insights: insights.reversed.take(count).toList()),
                  actions,
                  tools: tools),
              size: size,
              textScale: textScale,
              brightness: brightness,
            ),
          );
        });
      }

      for (final LookLayout layout in LookLayout.values) {
        testWidgets('${brightness.name}: ${layout.name} fits: $phone',
            (WidgetTester tester) async {
          await _expectFits(
            tester,
            () => show(
                tester,
                (BuildContext c) => views
                    .today(c, board(layout: layout), actions, tools: tools),
                size: size,
                textScale: textScale,
                brightness: brightness),
          );
        });
      }

      for (final bool fiveWeeks in <bool>[false, true]) {
        testWidgets(
            '${brightness.name}: habits with ${fiveWeeks ? 'five weeks' : 'one week'} '
            'fit: $phone', (WidgetTester tester) async {
          await _expectFits(
            tester,
            () => show(
                tester,
                (BuildContext c) =>
                    views.habits(c, data(fiveWeeks: fiveWeeks), actions),
                size: size,
                textScale: textScale,
                brightness: brightness),
          );
        });
      }
    }
  }
}

/// Fails if something overflows or a text is cut off, anywhere on the page.
Future<void> _expectFits(
    WidgetTester tester, Future<void> Function() show) async {
  final Set<String> problems = <String>{};
  final FlutterExceptionHandler? report = FlutterError.onError;
  FlutterError.onError =
      (FlutterErrorDetails details) => problems.add('${details.exception}');
  void checkText() {
    for (final RenderParagraph text
        in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
      if (!text.hasSize || text.size.isEmpty) continue;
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

/// Doubles small text and leaves large text as it is, as Android 14 does.
class _BentTextScaler extends TextScaler {
  const _BentTextScaler();

  @override
  double scale(double fontSize) => fontSize < 20 ? fontSize * 2 : fontSize;

  @override
  double get textScaleFactor => 2;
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
  void addEvent() {}

  @override
  void addHabit() {}

  @override
  void search() {}

  @override
  void openReminders() => opened.add('reminders');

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
