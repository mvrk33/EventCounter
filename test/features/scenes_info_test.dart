import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/views/scenes_art.dart';
import 'package:event_counter/features/looks/views/scenes_views.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// Totals, insights, exact counts, groups, layouts and habits in the look
/// Scenes.
void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);

  EventModel event(String title, int days, {String category = 'Travel'}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': category,
        'emoji': '✈️',
      });
  HabitModel made(String title, List<int> daysAgo) =>
      habit(title, checkIns: <DateTime>[
        for (final int d in daysAgo)
          DateTime(now.year, now.month, now.day - d, 12),
      ]).copyWith(title: title);

  final EventModel star = event('A long journey to Copenhagen', 427);
  final EventModel past = event('Wedding day of my sister', -3287);
  final HabitModel read =
      made('Read twenty pages of a book', <int>[0, 1, 2, 4, 5, 6, 7, 8]);
  final HabitModel walk = made('Walk', <int>[3, 4, 5, 6]);
  final HabitModel water = made('Water', <int>[0]);
  final List<Insight> insights = <Insight>[
    Insight(InsightKind.comingUp,
        title: past.title, subtitle: 'In 3 days', emoji: '💍', event: past),
    const Insight(InsightKind.busyDay,
        title: '2 events on Wednesday', subtitle: 'Mark your calendar'),
    Insight(InsightKind.momentum,
        title: '3-day streak',
        subtitle: 'Keep it up with ${read.title}!',
        emoji: read.emoji,
        habit: read),
    Insight(InsightKind.milestone,
        title: '300 days since', subtitle: 'Paris', emoji: '🎉', event: past),
    const Insight(InsightKind.balance,
        title: 'Focusing on Travel', subtitle: "That's 8 of your 12 events"),
  ];
  final EventModel exam =
      event('Final exam', 41, category: 'Education').copyWith(isPinned: true);
  final EventModel moved = event('Moved to Hyderabad', -1890, category: 'Home')
      .copyWith(isPinned: true, countUnit: EventCountUnit.years);
  LookData data({
    List<Insight>? shown,
    EventModel? next,
    List<EventModel> pinned = const <EventModel>[],
    List<EventModel>? coming,
    LookLayout layout = LookLayout.list,
    bool fiveWeeks = false,
  }) =>
      LookData(
        today: today,
        next: next ?? star,
        pinned: pinned,
        coming: coming ?? <EventModel>[event('Rome', 500)],
        past: <EventModel>[past],
        habits: <HabitModel>[read, walk, water],
        insights: shown ?? insights,
        eventCount: 12,
        thisWeek: 3,
        layout: layout,
        fiveWeeks: fiveWeeks,
      );

  /// All kinds of events and nothing above them.
  LookData manyEvents(LookLayout layout) => data(
        shown: const <Insight>[],
        pinned: <EventModel>[exam, moved],
        coming: <EventModel>[
          event('Dinner', 2, category: 'Other'),
          for (int i = 0; i < 6; i++) event('Hike $i', 60 + i),
        ],
        layout: layout,
      );

  late _Actions actions;
  setUp(() => actions = _Actions());

  Future<void> show(
    WidgetTester tester,
    List<Widget> Function(BuildContext context) slivers, {
    Size size = const Size(390, 1400),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    double statusBar = 0,
  }) async {
    tester.view.padding = FakeViewPadding(top: statusBar * 2);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // For the menus of the habits.
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppLook.scenes.theme(brightness),
        home: Scaffold(
          body: Builder(
              builder: (BuildContext context) =>
                  CustomScrollView(slivers: slivers(context))),
        ),
      ),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> showToday(WidgetTester tester, LookData data) => show(
      tester, (BuildContext c) => const ScenesViews().today(c, data, actions));

  const LookTools tools = LookTools(
    bar: SizedBox(height: 50, child: Text('The bar')),
    filter: SizedBox(height: 50, child: Text('The filter')),
  );

  Finder text(String part) => find.textContaining(part, findRichText: true);

  /// A number and its unit stay on one line.
  Finder exactText(EventModel event) => find.text(
      EventCount.exactly(event)!.replaceAll(RegExp(r'(?<=\d) '), '\u00A0'));

  testWidgets('one line has the date of today and the totals',
      (WidgetTester tester) async {
    await showToday(tester, data());
    expect(find.text('${shortDate(today)} · 12 events · 3 this week'),
        findsOneWidget);
    await showToday(
        tester,
        LookData(
            today: today,
            next: null,
            coming: const <EventModel>[],
            past: const <EventModel>[],
            habits: const <HabitModel>[]));
    expect(find.text(shortDate(today)), findsOneWidget);
  });

  testWidgets('insights stand between the habits and the coming events',
      (WidgetTester tester) async {
    await showToday(tester, data());
    double top(String part) => tester.getTopLeft(text(part).last).dy;
    expect(top('3-day streak'), greaterThan(top('Water')));
    expect(top('3-day streak'), lessThan(top('Coming up')));
    for (final Insight insight in insights) {
      expect(text(insight.title), findsAtLeast(1));
      expect(text(insight.subtitle), findsAtLeast(1));
    }
    await showToday(tester, data(shown: const <Insight>[]));
    expect(text('3-day streak'), findsNothing);
    expect(find.byKey(const PageStorageKey<String>('insights')), findsNothing);
  });

  testWidgets('insights open what they are about, and only those are buttons',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showToday(tester, data());
    for (final Insight insight in insights) {
      final Finder card =
          find.bySemanticsLabel('${insight.title}, ${insight.subtitle}');
      await tester.ensureVisible(card);
      await tester.pump();
      final bool opens = insight.event != null || insight.habit != null;
      final SemanticsData node = tester.getSemantics(card).getSemanticsData();
      expect(node.flagsCollection.isButton, opens, reason: insight.title);
      expect(node.hasAction(SemanticsAction.tap), opens, reason: insight.title);
      expect(
          find.descendant(
              of: card, matching: find.byIcon(Icons.chevron_right_rounded)),
          opens ? findsOneWidget : findsNothing,
          reason: insight.title);
      actions.opened.clear();
      await tester.tap(card);
      expect(actions.opened, <Object?>[
        if (opens) insight.event ?? insight.habit,
      ]);
    }
    semantics.dispose();
  });

  testWidgets(
      'the star says the count to the day, but the page of the event '
      'leaves it to its details', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final String exact = EventCount.exactly(star)!;
    await showToday(tester, data());
    expect(exactText(star), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('427 days to go, $exact, ')),
        findsOneWidget);
    await showToday(tester, data(next: event('Soon', 5)));
    expect(find.text('5 days'), findsNothing);
    await show(
        tester,
        (BuildContext c) => <Widget>[
              SliverToBoxAdapter(
                child: const ScenesViews().eventHeader(c, star,
                    back: const BackButton(), actions: const <Widget>[]),
              ),
            ]);
    expect(find.text('427'), findsOneWidget);
    expect(exactText(star), findsNothing);
    semantics.dispose();
  });

  testWidgets('a long exact count stays clear of the picture on the right',
      (WidgetTester tester) async {
    final EventModel far = event('Dog show', 1063);
    for (final (double width, double textScale) in <(double, double)>[
      (320, 1),
      (320, 2),
      (360, 1),
      (360, 1.3),
      (390, 2),
    ]) {
      await show(
          tester,
          (BuildContext c) =>
              const ScenesViews().today(c, data(next: far), actions),
          size: Size(width, 800),
          textScale: textScale);
      final RenderParagraph shown = tester.renderObject(
          find.descendant(of: exactText(far), matching: find.byType(RichText)));
      expect(tester.takeException(), isNull);
      expect(shown.localToGlobal(shown.size.bottomRight(Offset.zero)).dx,
          lessThanOrEqualTo(width * 0.6 + 1),
          reason: '$width wide, text size $textScale');
    }
  });

  testWidgets('habits show how many are on a streak, and their best one',
      (WidgetTester tester) async {
    await show(tester,
        (BuildContext c) => const ScenesViews().habits(c, data(), actions));
    expect(find.text('2 of 3 done today · 2 on a streak'), findsOneWidget);
    expect(find.text('3 days in a row · best 5', findRichText: true),
        findsOneWidget);
    expect(find.text('Start a new streak today · best 4'), findsOneWidget);
    expect(find.text('1 day in a row', findRichText: true), findsOneWidget);
  });

  testWidgets('events stand in groups that say how many they have',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showToday(tester, manyEvents(LookLayout.compact));
    double last = 0;
    for (final (String title, int count) in <(String, int)>[
      ('Pinned', 2),
      ('This week', 1),
      ('Later', 6),
      ('Days since', 1),
    ]) {
      final Finder heading = text('$title  $count');
      final double top = tester.getTopLeft(heading).dy;
      expect(top, greaterThan(last), reason: title);
      last = top;
      final SemanticsData spoken = tester
          .getSemantics(find.bySemanticsLabel(
              '$title, $count ${count == 1 ? 'event' : 'events'}'))
          .getSemanticsData();
      expect(spoken.flagsCollection.isHeader, isTrue, reason: title);
    }
    semantics.dispose();
  });

  testWidgets('another order is one group', (WidgetTester tester) async {
    await showToday(
        tester,
        LookData(
          today: today,
          next: star,
          coming: <EventModel>[exam],
          past: <EventModel>[past],
          sorted: <EventModel>[exam, star, past],
          sort: EventSort.titleAz,
          habits: const <HabitModel>[],
          eventCount: 3,
        ));
    expect(text('${EventSort.titleAz.label}  3'), findsOneWidget);
    expect(text('Days since'), findsNothing);
    double top(EventModel e) => tester.getTopLeft(text(e.title).last).dy;
    expect(top(exam), lessThan(top(star)));
    expect(top(star), lessThan(top(past)));
  });

  testWidgets('a row says all about an event, a compact one the category',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    for (final LookLayout layout in LookLayout.values) {
      await showToday(tester, manyEvents(layout));
      final String exact = EventCount.exactly(moved)!;
      // Numbers do not break from what they count.
      final Finder details = find.byWidgetPredicate((Widget w) =>
          w is Text &&
          (w.data ?? '')
              .replaceAll('\u00A0', ' ')
              .startsWith('${shortDate(eventDate(moved))} · Home'));
      expect(details, findsOneWidget, reason: layout.name);
      expect(
          tester.widget<Text>(details).data!.replaceAll('\u00A0', ' '),
          layout == LookLayout.compact
              ? isNot(contains(exact))
              : endsWith(exact),
          reason: layout.name);
      expect(
          find.descendant(
              of: find.ancestor(of: details, matching: find.byType(Row)).first,
              matching: find.byIcon(Icons.push_pin_rounded)),
          findsOneWidget,
          reason: layout.name);
      // Nothing is said of the category "Other".
      expect(find.textContaining('Other'), findsNothing);
      final Finder row = find.bySemanticsLabel('Moved to Hyderabad, '
          '${EventCount.of(moved).sentence}, $exact, '
          '${longDate(eventDate(moved))}, Home, pinned');
      expect(row, findsOneWidget, reason: layout.name);
      tester.semantics
          .tap(find.semantics.byLabel(RegExp('^Moved to Hyderabad, ')));
      expect(actions.opened, <Object>[moved], reason: layout.name);
      actions.opened.clear();
    }
    semantics.dispose();
  });

  testWidgets('rows and the large scene say whether it is ahead or over',
      (WidgetTester tester) async {
    await showToday(
        tester,
        data(next: event('Soon', 5), pinned: <EventModel>[
          exam,
          moved,
        ]));
    // The large one and the row of the exam.
    expect(find.text('days\nto go'), findsNWidgets(3));
    expect(find.text('years\nsince'), findsOneWidget);
    await showToday(tester, data());
    expect(find.text('days to go'), findsOneWidget);
  });

  testWidgets('compact rows are smaller, but not too small for a finger',
      (WidgetTester tester) async {
    double height() => tester
        .getSize(find
            .ancestor(of: text('Hike 3').last, matching: find.byType(InkWell))
            .first)
        .height;
    await showToday(tester, manyEvents(LookLayout.list));
    final double usual = height();
    await showToday(tester, manyEvents(LookLayout.compact));
    expect(height(), lessThan(usual * 0.8));
    expect(height(), greaterThanOrEqualTo(48));
  });

  testWidgets('cards share the width and grow with the text',
      (WidgetTester tester) async {
    for (final (Size size, double textScale, int columns)
        in <(Size, double, int)>[
      (const Size(320, 3000), 1, 2),
      (const Size(390, 3000), 1, 2),
      (const Size(640, 3000), 1, 3),
      (const Size(1280, 3000), 1, 6),
      (const Size(320, 6000), 2, 1),
      (const Size(640, 6000), 2, 2),
    ]) {
      await show(
          tester,
          (BuildContext c) => const ScenesViews()
              .today(c, manyEvents(LookLayout.cards), actions),
          size: size,
          textScale: textScale);
      final List<Rect> cards = <Rect>[
        for (int i = 0; i < 6; i++)
          tester.getRect(find
              .ancestor(of: text('Hike $i').last, matching: find.byType(Stack))
              .first),
      ];
      final String reason = '$size, text size $textScale';
      expect(
          cards.where((Rect r) => r.top == cards.first.top), hasLength(columns),
          reason: reason);
      expect(cards.first.width, inInclusiveRange(125, 290), reason: reason);
      expect(cards.first.right, lessThan(size.width), reason: reason);
    }
    await tester.tapAt(tester.getCenter(text('Hike 5').last));
    expect((actions.opened.single as EventModel).title, 'Hike 5');
  });

  testWidgets('hundreds of events are only built when they are seen',
      (WidgetTester tester) async {
    for (final LookLayout layout in LookLayout.values) {
      await showToday(
          tester,
          data(coming: <EventModel>[
            for (int i = 0; i < 500; i++) event('Hike $i', 60 + i),
          ], layout: layout));
      expect(text('Hike').evaluate().length, inInclusiveRange(9, 60),
          reason: layout.name);
    }
  });

  testWidgets('the bar stays below the clock while the events scroll',
      (WidgetTester tester) async {
    for (final double statusBar in <double>[0, 34]) {
      // The bar has the colour of the scene that is shown.
      Color ground(Finder part, Type type) {
        final Widget widget = tester
            .widget(find.ancestor(of: part, matching: find.byType(type)).first);
        return widget is Material
            ? widget.color!
            : ((widget as DecoratedSliver).decoration as BoxDecoration).color!;
      }

      final Finder bar = find.text('The bar');
      final Finder filter = find.text('The filter');
      await show(
          tester,
          (BuildContext c) => const ScenesViews().today(
              c,
              data(coming: <EventModel>[
                for (int i = 0; i < 40; i++)
                  event('${i.isEven ? 'Hike' : 'Dinner'} $i', 500 + i),
              ]),
              actions,
              notice: const Text('The notice'),
              tools: tools),
          size: const Size(390, 700),
          statusBar: statusBar);
      double top(Finder part) => tester.getTopLeft(part).dy;
      expect(top(bar), greaterThan(top(text('· 12 events'))));
      expect(top(filter), greaterThan(top(bar)));
      expect(top(find.text('The notice')), greaterThan(top(filter)));
      expect(top(text('Water')), greaterThan(top(find.text('The notice'))));

      // Another scene, with another colour.
      final Color before = ground(bar, Material);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
      await tester.pumpAndSettle();
      expect(ground(bar, Material), isNot(before));
      expect(ground(bar, Material), ground(bar, DecoratedSliver));

      for (int i = 0; i < 12; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();
        // 4 above it are for its edge.
        expect(top(bar), statusBar + 4, reason: 'after $i');
        expect(bar.hitTestable(), findsOneWidget);
      }
      expect(filter, findsNothing);
      expect(ground(bar, Material).a, 1);
      expect(tester.takeException(), isNull);
      // The next one starts at the top again.
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('without events there is no bar, but the reminders are there',
      (WidgetTester tester) async {
    await showToday(
        tester,
        LookData(
            today: today,
            next: null,
            coming: const <EventModel>[],
            past: const <EventModel>[],
            habits: const <HabitModel>[]));
    expect(find.byType(PinnedHeaderSliver), findsNothing);
    expect(text('What are you looking forward to?'), findsOneWidget);
    await tester.tap(find.byTooltip('Reminders'));
    expect(actions.opened, <Object>['reminders']);
  });

  testWidgets('says what has nothing coming up', (WidgetTester tester) async {
    for (final (String? category, String said) in <(String?, String)>[
      (null, 'Nothing coming up'),
      ('Travel', 'Nothing coming up in Travel'),
    ]) {
      await showToday(
          tester,
          LookData(
              today: today,
              next: null,
              // A past one that is pinned is an event, too.
              pinned: <EventModel>[moved],
              coming: const <EventModel>[],
              past: const <EventModel>[],
              category: category,
              habits: const <HabitModel>[],
              eventCount: 5));
      expect(find.text(said), findsOneWidget);
      expect(text('Pinned  1'), findsOneWidget);
    }
  });

  testWidgets('pinned events are among the scenes to swipe through',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showToday(
        tester,
        data(pinned: <EventModel>[
          exam,
          moved,
        ], coming: <EventModel>[
          for (int i = 0; i < 20; i++) event('Hike $i', 60 + i),
        ]));
    final List<String> scenes = <String>[];
    for (int i = 0; i < 8; i++) {
      scenes.add(tester
          .getSemantics(find.descendant(
              of: find.byType(PageView),
              matching: find.bySemanticsLabel(RegExp(' to go, '))))
          .label
          .split(',')
          .first);
      await tester.tap(find.bySemanticsLabel('Next event'));
      await tester.pumpAndSettle();
    }
    expect(scenes, <String>[
      star.title, exam.title, for (int i = 0; i < 6; i++) 'Hike $i', //
    ]);
    // After the last one the first comes again.
    expect(find.bySemanticsLabel(RegExp('^${star.title}, ')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a habit opens wherever it is touched, except its buttons',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    for (final bool fiveWeeks in <bool>[false, true]) {
      await show(
          tester,
          (BuildContext c) => const ScenesViews()
              .habits(c, data(fiveWeeks: fiveWeeks), actions));
      final Rect menu =
          tester.getRect(find.byTooltip('Options for ${walk.title}'));
      // Below the menu are the suns or the weeks.
      for (final Offset at in <Offset>[
        tester.getCenter(text('Start a new streak').first),
        menu.bottomCenter + const Offset(0, 30),
        menu.bottomCenter + const Offset(-200, 90),
      ]) {
        await tester.tapAt(at);
        expect(actions.opened, <Object>[walk], reason: '$at');
        actions.opened.clear();
      }
      await tester.tap(find.bySemanticsLabel('Walk, done today'));
      expect(actions.opened, <Object>['tick Walk']);
      actions.opened.clear();
      tester.semantics.tap(find.semantics.byPredicate((SemanticsNode node) =>
          node.label.contains('Walk\n') &&
          node.getSemanticsData().hasAction(SemanticsAction.tap)));
      expect(actions.opened, <Object>[walk]);
      actions.opened.clear();
      await tester.tap(find.byTooltip('Options for ${walk.title}'));
      await tester.pumpAndSettle();
      expect(actions.opened, isEmpty);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
    }
    semantics.dispose();
  });

  testWidgets('habits show one week or five', (WidgetTester tester) async {
    Future<void> showHabits(LookData data) => show(tester,
        (BuildContext c) => const ScenesViews().habits(c, data, actions));
    await showHabits(data());
    expect(find.text('Today'), findsNWidgets(3));
    expect(find.byType(HabitWeeks), findsNothing);
    await tester.tap(find.byTooltip('Show five weeks'));
    await tester.tap(find.byTooltip('Reminders'));
    expect(actions.opened, <Object>['weeks', 'reminders']);

    await showHabits(data(fiveWeeks: true));
    expect(find.text('Today'), findsNothing);
    expect(find.byType(HabitWeeks), findsNWidgets(3));
    expect(find.byTooltip('Show one week'), findsOneWidget);

    await showHabits(LookData(
        today: today,
        next: null,
        coming: const <EventModel>[],
        past: const <EventModel>[],
        habits: const <HabitModel>[]));
    expect(find.byTooltip('Show five weeks'), findsNothing);
    expect(find.byTooltip('Reminders'), findsOneWidget);
  });

  test('the colours of every scene are easy to read', () {
    for (final Brightness brightness in Brightness.values) {
      final LookStyle style = const ScenesViews().style(brightness);
      for (final Scene scene in Scene.values) {
        for (int seed = 0; seed < 12; seed++) {
          final SceneColors colors =
              SceneColors.of(scene, seed, night: brightness == Brightness.dark);
          for (final (Color front, Color back) in <(Color, Color)>[
            (style.dim, colors.tint),
            (style.ink, colors.tint),
            (style.dim, colors.card),
            (style.ink, colors.card),
            (colors.ink, colors.sky),
            (colors.onGround, colors.ground),
          ]) {
            expect(_contrast(front, back), greaterThanOrEqualTo(4.5),
                reason: '$scene ${brightness.name} $front on $back');
          }
          // Icons need less.
          expect(_contrast(colors.deep, colors.card), greaterThanOrEqualTo(3),
              reason: '$scene ${brightness.name}');
        }
      }
    }
  });

  for (final (String name, Size size, double textScale)
      in <(String, Size, double)>[
    ('narrow', const Size(320, 600), 1),
    ('landscape', const Size(640, 320), 1),
    ('large text', const Size(320, 600), 2),
    ('landscape with large text', const Size(640, 320), 2),
    ('tablet', const Size(1280, 800), 1),
  ]) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets('nothing is cut off: $name, ${brightness.name}',
          (WidgetTester tester) async {
        for (final List<Widget> Function(BuildContext) slivers
            in <List<Widget> Function(BuildContext)>[
          (BuildContext c) => const ScenesViews().today(c, data(), actions),
          for (final LookLayout layout in LookLayout.values)
            (BuildContext c) => const ScenesViews().today(
                c,
                data(shown: const <Insight>[], pinned: <EventModel>[
                  exam,
                  moved,
                  // Far away, with a name that needs all the room there is.
                  event('A summer trip to Copenhagen with the whole family',
                          123456)
                      .copyWith(isPinned: true),
                ], layout: layout),
                actions),
          for (final bool fiveWeeks in <bool>[false, true])
            (BuildContext c) => const ScenesViews()
                .habits(c, data(fiveWeeks: fiveWeeks), actions),
        ]) {
          await show(tester, slivers,
              size: size, textScale: textScale, brightness: brightness);
          for (int i = 0; i < 5; i++) {
            expect(tester.takeException(), isNull);
            for (final RenderParagraph text in tester
                .renderObjectList<RenderParagraph>(find.byType(RichText))) {
              if (!text.hasSize || text.size.isEmpty) continue;
              expect(text.getMaxIntrinsicHeight(text.constraints.maxWidth),
                  lessThanOrEqualTo(text.size.height + 1),
                  reason: 'Cut off: ${text.text.toPlainText()}');
            }
            await tester.dragFrom(Offset(size.width / 2, size.height * 0.6),
                const Offset(0, -250));
            await tester.pump(const Duration(milliseconds: 400));
          }
        }
      });
    }
  }
}

double _contrast(Color a, Color b) {
  final double x = a.computeLuminance() + 0.05;
  final double y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

class _Actions implements LookActions {
  final List<Object> opened = <Object>[];

  @override
  void openEvent(EventModel event) => opened.add(event);

  @override
  void openHabit(HabitModel habit) => opened.add(habit);

  @override
  void toggleHabit(HabitModel habit) => opened.add('tick ${habit.title}');

  @override
  void addEvent() {}

  @override
  void addHabit() {}

  @override
  void search() {}

  @override
  void openReminders() => opened.add('reminders');

  @override
  void toggleFiveWeeks() => opened.add('weeks');

  @override
  void openFolder(Folder folder) => opened.add(folder.id);

  @override
  void addFolder([FolderKind? kind]) => opened.add('new ${kind?.name}');

  @override
  void refuseFolder(FolderKind kind) => opened.add('no ${kind.name}');
}
