import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/notifications/notifications_allowed.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/fact_choice.dart';
import 'package:event_counter/features/special/great_day_events.dart';
import 'package:event_counter/features/special/my_days.dart';
import 'package:event_counter/features/special/pages/discover_view.dart';
import 'package:event_counter/features/special/pages/festivals_page.dart';
import 'package:event_counter/features/special/pages/firsts_page.dart';
import 'package:event_counter/features/special/pages/great_day_page.dart';
import 'package:event_counter/features/special/pages/great_days_page.dart';
import 'package:event_counter/features/special/pages/kumbh_page.dart';
import 'package:event_counter/features/special/pages/people_page.dart';
import 'package:event_counter/features/special/pages/plan_visit_page.dart';
import 'package:event_counter/features/special/pages/pushkaralu_page.dart';
import 'package:event_counter/features/special/pages/share_day_page.dart';
import 'package:event_counter/features/special/pages/sky_of_day.dart';
import 'package:event_counter/features/special/pages/sky_page.dart';
import 'package:event_counter/features/special/pages/special_settings_page.dart';
import 'package:event_counter/features/special/special_mornings.dart';
import 'package:event_counter/features/special/widgets/day_star.dart';
import 'package:event_counter/features/special/widgets/night_sky.dart';
import 'package:event_counter/features/special/widgets/special_parts.dart';
import 'package:event_counter/features/special/widgets/tonight.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart';
import 'fake_facts.dart';
import 'special_app.dart';

/// Below the titles, which the main screen has.
const Widget _discover = Scaffold(
    body: CustomScrollView(slivers: <Widget>[
  SliverToBoxAdapter(
      child: ColoredBox(color: Colors.black, child: TonightPicture())),
  DiscoverView(),
]));

Widget _star(EventModel event) =>
    Scaffold(body: Center(child: DayStar(event: event)));

void main() {
  useClassicApp();

  Finder star() => find.bySemanticsLabel('Something special about this day');
  GreatDay fact(String id) => FakeFacts().greatDay(id)!;

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await tester.tap(what);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await settleApp(tester);
  }

  testWidgets('a star only where the day is special, and never for a loss',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showSpecial(tester, _star(ourWedding()));
    expect(star(), findsOneWidget);
    expect(tester.getSize(find.byType(DayStar)), const Size(48, 48));
    for (final EventModel event in <EventModel>[
      eventOn('Goa trip', DateTime(2027, 3, 12)),
      eventOn('Grandpa passed away', DateTime(2024, 4, 7)),
      eventOn('Accident', DateTime(2024, 4, 7)),
    ]) {
      await showSpecial(tester, _star(event));
      expect(star(), findsNothing, reason: event.title);
    }
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('the day is looked up once, and the choice of the user counts',
      (WidgetTester tester) async {
    final FakeFacts facts = FakeFacts();
    final Widget page = StatefulBuilder(
      builder: (_, StateSetter set) => Scaffold(
        body: Column(children: <Widget>[
          DayStar(event: ourWedding()),
          TextButton(onPressed: () => set(() {}), child: const Text('Again')),
        ]),
      ),
    );
    final ProviderContainer app = await showSpecial(tester, page, facts: facts);
    final int asked = facts.asked;
    await tapText(tester, 'Again');
    expect(facts.asked, asked);
    app.read(factChoiceProvider.notifier).state =
        const FactChoice(kinds: <FactKind>{FactKind.festival});
    await settleApp(tester);
    expect(tester.getSize(find.byType(DayStar)), Size.zero);
    await closeApp(tester);
  });

  testWidgets('the star turns only while it can be seen, and may stand still',
      (WidgetTester tester) async {
    Future<int> steps() async {
      int count = 0;
      final CustomPainter painter = tester
          .widget<CustomPaint>(find
              .descendant(
                  of: find.byType(DayStar, skipOffstage: false),
                  matching: find.byType(CustomPaint, skipOffstage: false),
                  skipOffstage: false)
              .last)
          .painter!
        ..addListener(() => count++);
      await tester.pump(const Duration(seconds: 1));
      expect(painter, isNotNull);
      return count;
    }

    await showSpecial(tester, _star(ourWedding()));
    expect(await steps(), greaterThan(10));
    await showSpecial(tester, _star(ourWedding()), isStill: true);
    expect(await steps(), 0);
    await showSpecial(
        tester, TickerMode(enabled: false, child: _star(ourWedding())));
    expect(await steps(), 0);
    // Scrolled away, but still built.
    await showSpecial(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Column(children: <Widget>[
              DayStar(event: ourWedding()),
              const SizedBox(height: 3000),
            ]),
          ),
        ));
    expect(await steps(), greaterThan(10));
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -600));
    await settleApp(tester);
    expect(await steps(), 0);
    await closeApp(tester);
  });

  testWidgets('the sky of the day opens and closes in three ways',
      (WidgetTester tester) async {
    await showSpecial(tester, _star(ourWedding()));
    Future<void> open() async {
      await tester.tap(find.byType(DayStar));
      await settleApp(tester);
      expect(find.byType(SkyOfDay), findsOneWidget);
    }

    await open();
    expect(find.text('Sunday 7 April 2024'), findsOneWidget);
    expect(find.text('The day of your wedding'), findsOneWidget);
    expect(find.text('An eclipse came the next day'), findsOneWidget);
    // What has happened since then belongs to the first day.
    expect(find.text('2.6 billion km since then'), findsOneWidget);
    expect(find.text('Share this sky'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settleApp(tester);
    expect(find.byType(SkyOfDay), findsNothing);
    await open();
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    expect(find.byType(SkyOfDay), findsNothing);
    await open();
    await tester.tapAt(const Offset(5, 5));
    await settleApp(tester);
    expect(find.byType(SkyOfDay), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the facts can be chosen by kind, and the other day opened',
      (WidgetTester tester) async {
    await showSpecial(
        tester,
        _star(ourWedding().copyWith(recurrence: EventRecurrence.yearly)));
    await tester.tap(find.byType(DayStar));
    await settleApp(tester);
    expect(find.text('Your 3rd wedding anniversary'), findsOneWidget);
    expect(find.text('It falls on Ugadi!'), findsOneWidget);
    expect(find.text('Share this day'), findsOneWidget);
    expect(find.text('People'), findsNothing);
    await tapText(tester, 'Sky');
    expect(find.text('It falls on Ugadi!'), findsNothing);
    expect(find.text('Share this sky'), findsOneWidget);
    await tapText(tester, 'See 7 April 2024');
    expect(find.text('The day of your wedding'), findsOneWidget);
    expect(find.text('See 7 April 2027'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a milestone knows whose day it is', (WidgetTester tester) async {
    final EventModel wedding = eventOn('Our wedding', DateTime(2024, 7, 11));
    // 1000 days after it is Ugadi.
    final EventModel milestone = milestoneEvent(
        wedding, milestonesOf(wedding, drawnDay).single);
    await showSpecial(tester, _star(milestone), events: <EventModel>[wedding]);
    await tester.tap(find.byType(DayStar));
    await settleApp(tester);
    expect(find.text('1000 days since your wedding'), findsOneWidget);
    expect(find.text('2.6 billion km since then'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the picture of the sky is 1080 x 1350',
      (WidgetTester tester) async {
    Uint8List? shared;
    final FakeFacts facts = FakeFacts();
    final DateTime day = DateTime(2024, 4, 7);
    await showSpecial(
        tester,
        ShareDayPage(
          day: day,
          about: 'Our wedding',
          moon: facts.moonOn(day),
          facts: facts.on(day),
          share: (Uint8List png, _) async => shared = png,
        ));
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Share'));
      for (int i = 0; i < 50 && shared == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
      final ui.Codec codec = await ui.instantiateImageCodec(shared!);
      final ui.Image image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (1080, 1350));
      image.dispose();
    });
    await closeApp(tester);
  });

  testWidgets('Discover begins with tonight and says what meets own days',
      (WidgetTester tester) async {
    await showSpecial(tester, _discover, events: <EventModel>[ourWedding()]);
    expect(find.text('More than half a Moon tonight'), findsOneWidget);
    expect(find.text('Ugadi, 7 April'), findsOneWidget);
    expect(find.text('On your 3rd wedding anniversary'), findsOneWidget);
    for (final String text in <String>[
      '2027 to 2040',
      'Godavari is next',
      'Haridwar in 15 days',
      'Eclipse, 2 August',
      'Who shares your day',
      'What happened when',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    await tapText(tester, 'Kumbh Mela');
    expect(find.byType(KumbhPage), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('nothing is said of tonight before the facts are read',
      (WidgetTester tester) async {
    await showSpecial(tester, _discover, facts: const NoFacts());
    expect(find.textContaining('tonight'), findsNothing);
    expect(find.byType(MoonPicture), findsNothing);
    expect(find.text('Plan ahead'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a great day becomes an event, and can be taken back',
      (WidgetTester tester) async {
    await showSpecial(tester, const GreatDaysPage(),
        events: <EventModel>[ourWedding()], size: const Size(400, 3000));
    // Diwali is neither rare nor on an own day.
    expect(find.text('Diwali'), findsNothing);
    final Finder ugadi = find.descendant(
        of: find.byKey(const ValueKey<String>('ugadi-2027')),
        matching: find.byType(FilledButton));
    await tap(tester, ugadi);
    final EventModel event =
        eventsBox.values.firstWhere((EventModel e) => e.title == 'Ugadi');
    expect(event.date, DateTime(2027, 4, 7));
    expect(event.emoji, '🪔');
    expect(event.reminderDays, <int>[0, 1]);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey<String>('ugadi-2027')),
            matching: find.text('Added')),
        findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect(eventsBox.length, 1);
    expect(find.text('Added'), findsNothing);
    await tapText(tester, 'Festivals');
    expect(find.text('Diwali'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an event that was written by hand counts as added',
      (WidgetTester tester) async {
    await showSpecial(tester, GreatDayPage(fact('ugadi-2027')),
        events: <EventModel>[eventOn('ugadi', DateTime(2027, 4, 7))]);
    expect(find.text('Added'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a visit is saved with what stays ticked',
      (WidgetTester tester) async {
    await showSpecial(tester, PlanVisitPage(fact('pushkaralu-godavari-2027')),
        size: const Size(400, 1600));
    // Without Spendlight there is no budget.
    expect(find.text('Budget in Spendlight'), findsNothing);
    await tapText(tester, 'Book the train');
    await tapText(tester, 'A week before');
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    final EventModel event = eventsBox.values.single;
    expect(event.title, 'Godavari Pushkaralu');
    expect(event.date, DateTime(2027, 6, 26));
    expect(event.category, 'Travel');
    expect(event.notes, contains('26 June to 7 July 2027'));
    expect(event.checklist,
        <String>['Choose the days', 'Find a place to stay', 'Ask the family']);
    expect(event.reminderDays, <int>[0, 60]);
    await closeApp(tester);
  });

  testWidgets('the app offers to move an event whose great day has moved',
      (WidgetTester tester) async {
    final EventModel eid = eventOn('Eid al-Fitr', DateTime(2027, 3, 9))
        .copyWith(notes: 'Expected on Tue 9 March 2027. Call Sana.');
    Future<ProviderContainer> show() async {
      await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
              .put('great_day_events', <String, dynamic>{
            eid.id: <String, String>{
              'id': 'eid-al-fitr-2027',
              'day': '2027-03-09',
              'note': 'Expected on Tue 9 March 2027.',
            },
          }));
      return showSpecial(tester, _discover, events: <EventModel>[eid]);
    }

    await show();
    await tapText(tester, 'Eid al-Fitr has another date now.');
    await tap(tester, find.widgetWithText(FilledButton, 'Move'));
    expect(eventsBox.get(eid.id)!.date, DateTime(2027, 3, 10));
    expect(eventsBox.get(eid.id)!.notes,
        'Expected on Wed 10 March 2027. Call Sana.');
    expect(find.byType(MovedDayNotice), findsNothing);

    // Or it stays, and nobody asks again.
    await show();
    await tap(tester, find.byTooltip('Keep the old date'));
    expect(eventsBox.get(eid.id)!.date, DateTime(2027, 3, 9));
    final ProviderContainer app = await showSpecial(tester, _discover);
    expect(app.read(movedDaysProvider), isEmpty);
    await closeApp(tester);
  });

  testWidgets('a river is chosen in the wheel, and its years are listed',
      (WidgetTester tester) async {
    await showSpecial(tester, const PushkaraluPage(),
        size: const Size(400, 1600));
    expect(find.text('14 to 25 July 2015'), findsOneWidget);
    expect(find.text('June 2039, expected'), findsOneWidget);
    final Rect wheel = tester.getRect(find.byType(RiverWheel));
    // Kaveri is at the bottom.
    await tester.tapAt(wheel.bottomCenter - const Offset(0, 25));
    await settleApp(tester);
    expect(find.text('About Kaveri'), findsOneWidget);
    // A quarter with the clock: from the bottom to the left.
    final TestGesture finger = await tester
        .startGesture(wheel.center + const Offset(-20, 130));
    for (int i = 1; i <= 20; i++) {
      await finger.moveTo(wheel.center +
          Offset.fromDirection(1.72 + i * 0.05, 130));
      await tester.pump();
    }
    await finger.up();
    await settleApp(tester);
    expect(find.text('About Kaveri'), findsNothing);
    // What stands above the list again.
    await tapText(tester, 'Krishna');
    expect(find.text('About Krishna'), findsOneWidget);
    final SemanticsHandle semantics = tester.ensureSemantics();
    expect(
        tester.getSemantics(find.byType(RiverWheel)),
        isSemantics(
            label: 'Wheel of the twelve rivers',
            value: 'Krishna',
            hasIncreaseAction: true,
            hasDecreaseAction: true));
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('the wheel turns at its sides too, and the page still scrolls',
      (WidgetTester tester) async {
    await showSpecial(tester, const PushkaraluPage());
    int chosen() =>
        tester.widget<RiverWheel>(find.byType(RiverWheel)).chosen;
    Rect wheel() => tester.getRect(find.byType(RiverWheel));
    final double top = wheel().top;
    Future<int> drag(Offset from, Offset by) async {
      final int before = chosen();
      final TestGesture finger =
          await tester.startGesture(wheel().center + from);
      for (int i = 0; i < 14; i++) {
        await finger.moveBy(by / 14);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await settleApp(tester);
      return (chosen() - before) % 12;
    }

    expect(await drag(const Offset(130, -70), const Offset(0, 140)), 1);
    expect(await drag(const Offset(-130, 70), const Offset(0, -140)), 1);
    expect(await drag(const Offset(-70, -130), const Offset(140, 0)), 1);
    expect(wheel().top, top);
    // From the middle, and from the lower edge straight up.
    for (final Offset from in const <Offset>[Offset.zero, Offset(0, 130)]) {
      final double before = wheel().top;
      expect(await drag(from, const Offset(0, -80)), 0);
      expect(wheel().top, lessThan(before - 40));
    }
    await closeApp(tester);
  });

  for (final (double width, double text) in const <(double, double)>[
    (320, 1), (360, 1), (360, 1.15), (360, 1.3), (390, 1.15), (390, 1.3), //
    (411, 1.5), (320, 2),
  ]) {
    testWidgets('no word is broken at $width with text at $text',
        (WidgetTester tester) async {
      for (final Widget page in const <Widget>[
        _discover,
        GreatDaysPage(),
        FestivalsPage(),
      ]) {
        await showSpecial(tester, page,
            size: Size(width, 5000), text: text);
        final List<String> broken = <String>[];
        for (final RenderParagraph p in tester.renderObjectList<RenderParagraph>(
            find.byType(RichText))) {
          final String words = p.text.toPlainText();
          for (final RegExpMatch m in RegExp(r'\p{L}+', unicode: true)
              .allMatches(words)) {
            final Set<double> lines = <double>{
              for (final TextBox box in p.getBoxesForSelection(
                  TextSelection(baseOffset: m.start, extentOffset: m.end)))
                box.top.roundToDouble(),
            };
            if (lines.length > 1) broken.add('${m[0]} in "$words"');
          }
        }
        expect(broken, isEmpty, reason: '$page');
      }
      await closeApp(tester);
    });
  }

  testWidgets('festivals by year and by group, with the own day in the row',
      (WidgetTester tester) async {
    await showSpecial(tester, const FestivalsPage(),
        events: <EventModel>[ourWedding()], size: const Size(400, 1800));
    List<String> rows() => <String>[
          for (final GreatDayRow row
              in tester.widgetList<GreatDayRow>(find.byType(GreatDayRow)))
            row.day.name,
        ];
    expect(rows(), contains('Diwali'));
    expect(find.textContaining('Your anniversary', findRichText: true),
        findsOneWidget);
    expect(find.textContaining('Wed 10 March, expected', findRichText: true),
        findsOneWidget);
    await tapText(tester, 'Christian');
    expect(rows(), <String>['Christmas']);
    await tapText(tester, '2028');
    expect(rows(), <String>['Ujjain, Simhastha', 'Krishna Pushkaralu']);
    await closeApp(tester);
  });

  testWidgets('a festival is found under all of its groups',
      (WidgetTester tester) async {
    final ProviderContainer app = await showSpecial(
        tester, const FestivalsPage(),
        events: <EventModel>[ourWedding()],
        size: const Size(400, 1800),
        facts: FakeFacts(more: <GreatDay>[
          GreatDay(
              id: 'varalakshmi-vratam-2027',
              series: 'varalakshmi-vratam',
              name: 'Varalakshmi Vratam',
              start: DateTime(2027, 8, 13),
              text: 'For the goddess.',
              picture: 'sparkles',
              kind: FactKind.festival,
              group: FestivalGroup.telugu,
              groups: const <FestivalGroup>{
                FestivalGroup.telugu,
                FestivalGroup.kannada,
              }),
        ]));
    final (DateTime, DateTime) year =
        (DateTime(2027), DateTime(2027, 12, 31));
    final List<MyDay> mine = app.read(myDaysProvider(year));
    await tapText(tester, 'Kannada');
    expect(find.text('Varalakshmi Vratam'), findsOneWidget);
    expect(find.text('Ugadi'), findsNothing);
    // The days of the user are not worked out once more for it.
    expect(app.read(myDaysProvider(year)), same(mine));
    // No group that is turned off.
    app.read(factChoiceProvider.notifier).state = const FactChoice(
        groups: <FestivalGroup>{FestivalGroup.kannada, FestivalGroup.islam});
    await settleApp(tester);
    expect(find.text('Telugu'), findsNothing);
    expect(find.text('Varalakshmi Vratam'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('people of a month, of own days and by name',
      (WidgetTester tester) async {
    await showSpecial(tester, const PeoplePage(), events: <EventModel>[
      eventOn("Aarav's birthday", DateTime(2021, 10, 15),
          recurrence: EventRecurrence.yearly),
    ]);
    expect(find.byType(PersonCard), findsNothing);
    await tapText(tester, 'On my days');
    expect(find.text('A. P. J. Abdul Kalam'), findsOneWidget);
    expect(find.textContaining("Aarav's birthday", findRichText: true),
        findsOneWidget);
    await tapText(tester, 'January');
    expect(find.byType(PersonCard), findsNothing);
    await tester.enterText(find.byType(TextField), 'kalam');
    await settleApp(tester);
    expect(find.byType(PersonCard), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the choice of kinds and festivals is kept',
      (WidgetTester tester) async {
    await showSpecial(tester, const SpecialSettingsPage(),
        size: const Size(400, 1400));
    await tapText(tester, 'Tamil');
    await tapText(tester, 'Great people');
    final FactChoice kept = loadFactChoice();
    expect(kept.groups, isNot(contains(FestivalGroup.tamil)));
    expect(kept.groups, hasLength(FestivalGroup.values.length - 1));
    expect(kept.kinds, isNot(contains(FactKind.person)));
    await tapText(tester, 'Festivals');
    expect(find.text('Tamil'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('special mornings are not turned on while all is off',
      (WidgetTester tester) async {
    await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
        .put(NotificationService.allKey, false));
    final ProviderContainer container = await showSpecial(
        tester, const SpecialSettingsPage(),
        size: const Size(400, 1400));
    expect(find.text('All notifications are off on this phone'), findsOneWidget);
    await tapText(tester, 'Tell me in the morning');
    await tapText(tester, 'Leave them off');
    expect(container.read(specialMorningsOnProvider), isFalse);
    await tapText(tester, 'Tell me in the morning');
    await tapText(tester, 'Turn them on');
    expect(container.read(notificationsOnProvider), isTrue);
    expect(container.read(specialMorningsOnProvider), isTrue);
    expect(find.text('At 8:00, when my day has something special'),
        findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the search finds festivals, rivers and people',
      (WidgetTester tester) async {
    await showSpecial(tester, const SearchPage(),
        events: <EventModel>[ourWedding()], size: const Size(400, 1200));
    await tester.enterText(find.byType(TextField), 'godavari');
    await settleApp(tester);
    // Only the next time.
    expect(find.byType(GreatDayRow), findsOneWidget);
    expect(find.text('1 special day found'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'kalam');
    await settleApp(tester);
    expect(find.byType(PersonCard), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'first vaccine');
    await settleApp(tester);
    expect(find.text('14 May 1796'), findsOneWidget);
    await tester.tap(find.text('14 May 1796'));
    await settleApp(tester);
    expect(find.byType(SkyOfDay), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settleApp(tester);
    await tester.enterText(find.byType(TextField), 'WEDDING, our');
    await settleApp(tester);
    expect(find.text('1 event found'), findsOneWidget);
    await closeApp(tester);
  });

  final Map<String, Widget> pages = <String, Widget>{
    'discover': _discover,
    'great days': const GreatDaysPage(),
    'great day': GreatDayPage(fact('pushkaralu-godavari-2027')),
    'visit': PlanVisitPage(fact('pushkaralu-godavari-2027')),
    'rivers': const PushkaraluPage(),
    'kumbh': const KumbhPage(),
    'festivals': const FestivalsPage(),
    'sky': const SkyPage(),
    'people': const PeoplePage(),
    'firsts': const FirstsPage(),
    'settings': const SpecialSettingsPage(),
    'day': Scaffold(
        body: SkyOfDay(day: DateTime(2024, 4, 7), event: ourWedding())),
  };
  for (final (String name, Size size, double text, Brightness brightness)
      in const <(String, Size, double, Brightness)>[
    ('small phone', Size(320, 640), 2, Brightness.light),
    ('phone on its side', Size(740, 340), 1.3, Brightness.dark),
    ('tablet', Size(1100, 800), 1, Brightness.light),
    ('large text', Size(390, 844), 1.5, Brightness.dark),
  ]) {
    testWidgets('all of it fits on a $name', (WidgetTester tester) async {
      for (final MapEntry<String, Widget> page in pages.entries) {
        await showSpecial(tester, page.value,
            events: <EventModel>[ourWedding()],
            size: size,
            text: text,
            brightness: brightness);
        for (int i = 0; i < 5; i++) {
          final Finder scroll = find.byType(Scrollable);
          await tester.drag(scroll.first, const Offset(0, -500),
              warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(tester.takeException(), isNull, reason: page.key);
      }
      await closeApp(tester);
    });
  }

  testWidgets('it works in all looks', (WidgetTester tester) async {
    for (final AppLook look in AppLook.values) {
      for (final MapEntry<String, Widget> page in pages.entries) {
        await showSpecial(tester, page.value,
            events: <EventModel>[ourWedding()], look: look);
        expect(tester.takeException(), isNull,
            reason: '${look.name} ${page.key}');
      }
    }
    await closeApp(tester);
  });
}
