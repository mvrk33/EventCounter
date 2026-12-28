import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/scenes_art.dart';
import 'package:event_counter/features/looks/views/scenes_views.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// Totals, insights, exact counts and best streaks in the look Scenes.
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
  LookData data({List<Insight>? shown, EventModel? next}) => LookData(
        today: today,
        next: next ?? star,
        coming: <EventModel>[event('Rome', 500)],
        past: <EventModel>[past],
        habits: <HabitModel>[read, walk, water],
        insights: shown ?? insights,
        eventCount: 12,
        thisWeek: 3,
      );

  late _Actions actions;
  setUp(() => actions = _Actions());

  Future<void> show(
    WidgetTester tester,
    List<Widget> Function(BuildContext context) slivers, {
    Size size = const Size(390, 1400),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppLook.scenes.theme(brightness),
      home: Scaffold(
        body: Builder(
            builder: (BuildContext context) =>
                CustomScrollView(slivers: slivers(context))),
      ),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> showToday(WidgetTester tester, LookData data) => show(
      tester, (BuildContext c) => const ScenesViews().today(c, data, actions));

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
    ('narrow', const Size(320, 640), 1),
    ('landscape', const Size(640, 320), 1),
    ('large text', const Size(320, 640), 2),
  ]) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets('nothing is cut off: $name, ${brightness.name}',
          (WidgetTester tester) async {
        for (final List<Widget> Function(BuildContext) slivers
            in <List<Widget> Function(BuildContext)>[
          (BuildContext c) => const ScenesViews().today(c, data(), actions),
          (BuildContext c) => const ScenesViews().habits(c, data(), actions),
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
  void toggleHabit(HabitModel habit) {}

  @override
  void addEvent() {}

  @override
  void addHabit() {}

  @override
  void search() {}
}
