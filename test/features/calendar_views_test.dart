import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/calendar_views.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';

/// The summaries, insights and exact counts of the Calendar look.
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

  LookData data({List<Insight> insights = const <Insight>[]}) => LookData(
        today: today,
        next: trip,
        coming: <EventModel>[trip.copyWith(id: 'other', title: 'Exam')],
        past: <EventModel>[old],
        habits: <HabitModel>[read, walk, swim],
        insights: insights,
        eventCount: 12,
        thisWeek: 3,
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
    await tester.pumpWidget(MaterialApp(
      theme: AppLook.calendar.theme(brightness),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) =>
              CustomScrollView(slivers: slivers(context)),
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

  for (final (String phone, Size size, double textScale)
      in <(String, Size, double)>[
    ('narrow phone', const Size(320, 640), 1),
    ('landscape', const Size(720, 340), 1),
    ('large text', const Size(320, 740), 2),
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
                  actions),
              size: size,
              textScale: textScale,
              brightness: brightness,
            ),
          );
        });
      }

      testWidgets('${brightness.name}: habits fit: $phone',
          (WidgetTester tester) async {
        await _expectFits(
          tester,
          () => show(
              tester, (BuildContext c) => views.habits(c, data(), actions),
              size: size, textScale: textScale, brightness: brightness),
        );
      });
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
  void toggleHabit(HabitModel habit) {}

  @override
  void addEvent() {}

  @override
  void addHabit() {}

  @override
  void search() {}
}

String _flutterRoot() =>
    Platform.environment['FLUTTER_ROOT'] ??
    File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
