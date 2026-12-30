import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/main_days.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_parts.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:event_counter/features/looks/views/event_row.dart';
import 'package:event_counter/features/looks/views/main_picture.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/looks/views/scenery.dart';
import 'package:event_counter/features/looks/views/star_tools.dart';
import 'package:event_counter/features/looks/views/week_strip.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/pages/sky_of_day.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart' show folder;
import 'classic_app.dart';

final DateTime _now = DateTime.now();
final DateTime _today = DateTime(_now.year, _now.month, _now.day);
DateTime _day(int by) => DateTime(_now.year, _now.month, _now.day + by);

EventModel _event(String title, DateTime date,
        {String category = 'Other',
        String emoji = '\u{2B50}',
        EventRecurrence recurrence = EventRecurrence.once,
        bool isPinned = false,
        int madeAgo = 50}) =>
    EventModel(
      id: title,
      title: title,
      date: date,
      category: category,
      color: 0xFF2F68CE,
      emoji: emoji,
      notes: '',
      mode: date.isBefore(_today) && recurrence == EventRecurrence.once
          ? EventMode.countup
          : EventMode.countdown,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      isPinned: isPinned,
      recurrence: recurrence,
      createdAt: _day(-madeAgo),
      updatedAt: _day(-madeAgo),
    );

GreatDay _great(String name, int by) => GreatDay(
    id: name, series: name, name: name, start: _day(by), text: 'A feast.',
    picture: 'fireworks', kind: FactKind.festival); //

LookData _dataOf(List<EventModel> events,
        {EventSort sort = EventSort.nearest,
        List<GreatDay> great = const <GreatDay>[],
        String? category}) =>
    lookDataOf(
      <DatedEvent>[
        for (final EventModel e in events)
          (event: e, next: e.occurrenceOnOrAfter(_today)),
      ]..sort(byNextDate),
      _today,
      habits: const [],
      insights: const [],
      sort: sort,
      great: great,
      category: category,
    );

List<String> _namesOf(Iterable<EventModel> events) =>
    <String>[for (final EventModel e in events) e.title];

Map<String, List<String>> _groupsOf(LookData data) => <String, List<String>>{
      for (final EventGroup g in data.groups) g.title: _namesOf(g.events),
    };

/// Knows somebody who was born today, and a feast in two days.
class _Facts extends NoFacts {
  const _Facts();

  @override
  List<DayFact> on(DateTime day,
          {DateTime? begin, FactChoice choice = const FactChoice()}) =>
      <DayFact>[
        const DayFact(
            id: 'kalam',
            kind: FactKind.person,
            title: 'You share it with A. P. J. Abdul Kalam',
            text: 'Scientist and President.',
            picture: 'rocket',
            weight: 3),
        if (DateHelpers.sameDay(day, _day(2)))
          const DayFact(
              id: 'feast',
              kind: FactKind.festival,
              title: 'It falls on Lamp Day',
              text: 'Lamps everywhere.',
              picture: 'diya_lamp',
              weight: 3),
      ];
}

void main() {
  group('each event is there once:', () {
    test('the nearest day of a wedding above, and the next one below', () {
      final EventModel wedding =
          _event('Our wedding', _day(-1000), category: 'Anniversary');
      final LookData data = _dataOf(<EventModel>[wedding]);
      expect(data.next?.title, '1000 days: Our wedding');
      expect(_namesOf(data.week.first.events), <String>[data.next!.title]);
      expect(_groupsOf(data), <String, List<String>>{
        'Later': <String>['3 years: Our wedding'],
      });
    });

    test('a birthday this week with its round number of days below', () {
      final LookData data = _dataOf(<EventModel>[
        _event("Mum's birthday", DateTime(_now.year - 60, _now.month, _now.day + 6),
            category: 'Birthday', recurrence: EventRecurrence.yearly),
      ]);
      expect(_namesOf(data.week.last.events), <String>["Mum's birthday"]);
      expect(_groupsOf(data)['Later']!.single, endsWith("days: Mum's birthday"));
      expect(data.groups, hasLength(1));
    });

    test('what is over counts its days, and says the next milestone', () {
      final LookData data = _dataOf(<EventModel>[
        _event('Quit smoking', _day(-304)),
        _event('Dad passed away', _day(-700)),
        _event('Trip', _day(20)),
      ]);
      expect(_groupsOf(data), <String, List<String>>{
        'Days since': <String>['Quit smoking', 'Dad passed away'],
      });
      final EventModel smoking = data.groups.single.events.first;
      expect(mainDetails(smoking), matches(r'^since \d+ \w+ \d{4}$'));
      expect(noteWords(smoking, data.notes[smoking.id]!),
          matches(r'^1 year on \d+ \w+$'));
    });

    test('its own next day is always listed, with a milestone that comes sooner',
        () {
      final List<EventModel> trips = <EventModel>[
        for (int i = 1; i <= 9; i++) _event('Trip $i', _day(i)),
      ];
      // 1000 days old in 104 days, and three years in about 200.
      final EventModel renewal = _event('Car insurance', _day(-896),
          recurrence: EventRecurrence.yearly);
      final LookData data = _dataOf(<EventModel>[...trips, renewal]);
      final EventModel row = data.groups.single.events.last;
      expect(row.id, renewal.id);
      expect(eventDate(row), renewal.occurrenceOnOrAfter(_today));
      expect(noteWords(row, data.notes[renewal.id]!),
          startsWith('1000 days on '));

      // One that counts up says it in its row.
      final EventModel home = _event('Moved in', _day(-896),
              recurrence: EventRecurrence.yearly)
          .copyWith(mode: EventMode.countup);
      final LookData up = _dataOf(<EventModel>[...trips, home]);
      expect(_groupsOf(up)['Days since'], <String>['Moved in']);
      expect(noteWords(home, up.notes[home.id]!),
          matches(r'^1000 days on .*, 3 years on \d'));
    });

    test('what is large says the next one below', () {
      final EventModel dad = _event('Dad passed away', _day(-400));
      final LookData data = _dataOf(<EventModel>[dad]);
      expect(data.next!.title, '2 years: Dad passed away');
      expect(noteWords(dad, data.notes[dad.id]!), startsWith('3 years on '));
      final EventModel smoking = _event('Quit smoking', _day(-304));
      final LookData other = _dataOf(<EventModel>[smoking]);
      expect(other.next!.title, '1 year: Quit smoking');
      expect(noteWords(smoking, other.notes[smoking.id]!),
          startsWith('500 days on '));
    });

    test('how old a baby is stands in its row', () {
      final EventModel baby = _event('Baby born', _day(-40));
      final LookData data = _dataOf(<EventModel>[baby, _event('Goa', _day(9))]);
      final EventModel row = data.groups.last.events.last;
      expect(row.title, '100 days: Baby born');
      expect(noteWords(row, data.notes[baby.id]!), '40 days so far');
      // Not if it is what the large number says.
      final LookData reached = _dataOf(<EventModel>[
        _event('Our wedding', _day(-1000), category: 'Anniversary'),
      ]);
      expect(
          noteWords(reached.groups.single.events.single,
              reached.notes['Our wedding']!),
          isNull);
    });

    test('a pinned event stays below its heading and is first on its day', () {
      final EventModel anna = _event("Anna's birthday",
          DateTime(_now.year - 30, _now.month, _now.day + 4),
          category: 'Birthday',
          recurrence: EventRecurrence.yearly,
          isPinned: true);
      final LookData data = _dataOf(<EventModel>[
        _event('Dentist', _day(1)),
        _event('A walk', _day(4)),
        anna,
      ]);
      expect(_groupsOf(data)['Pinned'], <String>["Anna's birthday"]);
      expect(_groupsOf(data)['Later']!.single, endsWith("days: Anna's birthday"));
      expect(_namesOf(data.week[4].events),
          <String>["Anna's birthday", 'A walk']);
    });

    test('nothing is lost in any order', () {
      final List<EventModel> events = <EventModel>[
        for (int i = -40; i < 80; i += 3) _event('event $i', _day(i)),
        _event('Weekly', _day(-20), recurrence: EventRecurrence.weekly),
        _event('Pinned', _day(3), isPinned: true),
        _event('Our wedding', _day(-900), category: 'Anniversary'),
      ];
      final Set<String> all = <String>{for (final EventModel e in events) e.id};
      for (final EventSort sort in EventSort.values) {
        final LookData data = _dataOf(events, sort: sort);
        final List<String> below = <String>[
          for (final EventGroup g in data.groups)
            for (final EventModel e in g.events) savedEventId(e.id),
        ];
        final Set<String> week = <String>{
          for (final WeekDay day in data.week)
            for (final EventModel e in day.events) savedEventId(e.id),
        };
        expect(
            <String>{...below, ...week, savedEventId(data.next!.id)}, all,
            reason: sort.name);
        expect(below.toSet(), hasLength(below.length));
        // The days themselves, too, not only a milestone of the event.
        final Set<String> days = <String>{
          data.next!.id,
          for (final WeekDay day in data.week)
            for (final EventModel e in day.events) e.id,
          for (final EventGroup g in data.groups)
            for (final EventModel e in g.events) e.id,
        };
        for (final EventModel e in events) {
          if (aheadOf(e, _today) == null) continue;
          expect(
              days.contains(e.id) &&
                  (aheadOf(e, _today) == e || data.notes[e.id] != null),
              isTrue,
              reason: '${sort.name} ${e.title}');
        }
        // Another order lists all of them.
        if (sort != EventSort.nearest) expect(below.toSet(), all);
      }
    });
  });

  test('great days are in the week, but not twice and not in one category', () {
    final List<GreatDay> great = <GreatDay>[_great("New Year's Day", 2)];
    final EventModel own = _event('Exam', _day(2), category: 'Education');
    expect(_dataOf(<EventModel>[own], great: great).week[2].great,
        hasLength(1));
    expect(
        _dataOf(<EventModel>[_event('New Year party', _day(2))], great: great)
            .week[2]
            .great,
        isEmpty);
    expect(
        _dataOf(<EventModel>[own], great: great, category: 'Education')
            .week
            .expand((WeekDay d) => d.great),
        isEmpty);
  });

  test('a feast is known by whole words', () {
    List<GreatDay> greatWith(String title) => _dataOf(
        <EventModel>[_event(title, _day(2))],
        great: <GreatDay>[_great('Holi', 2)]).week[2].great;
    expect(greatWith('Holiday in Goa'), hasLength(1));
    expect(greatWith('Holi party'), isEmpty);
  });

  test('on the day itself the number is the one that is reached', () {
    EventModel milestone(EventModel event, String label) =>
        milestoneEvent(event, milestoneOf(event, label)!);
    final EventModel wedding = _event('Our wedding', _day(-1000));
    expect(reachedToday(milestone(wedding, '1000 days')),
        (number: '1000', unit: 'days'));
    // That of another day is no matter for today.
    expect(reachedToday(milestone(wedding, '2000 days')), isNull);
    DateTime years(int n) => DateTime(_now.year - n, _now.month, _now.day);
    final EventModel mum = _event("Mum's birthday", years(60),
        category: 'Birthday', recurrence: EventRecurrence.yearly);
    expect(reachedToday(mum), (number: 'Turns 60', unit: ''));
    expect(SmallStar.wordsOf(mum), 'Turns 60, today!');
    final EventModel house = _event('Moved in', years(3),
        recurrence: EventRecurrence.yearly);
    expect(reachedToday(house), (number: '3', unit: 'years'));
    expect(SmallStar.wordsOf(house), '3 years, today!');
    // No feast for a death.
    expect(
        SmallStar.wordsOf(_event('Dad passed away', years(3),
            recurrence: EventRecurrence.yearly)),
        '3 years, today');
    expect(reachedToday(_event('Dentist', _today)), isNull);
    expect(SmallStar.wordsOf(_event('Dentist', _today)), 'Today');
  });

  test('the ring fills up as the day comes near', () {
    double of(EventModel event) => nearnessOf(event, _today);
    expect(of(_event('a', _day(50), madeAgo: 50)), closeTo(0.5, 0.01));
    expect(of(_event('a', _day(50), madeAgo: 0)), 0);
    expect(of(_event('a', _today)), 1);
    expect(of(_event('a', _day(-5))), 1);
    // At most a year.
    expect(of(_event('a', _day(73), madeAgo: 3000)), closeTo(0.8, 0.01));
    expect(of(_event('a', _day(500), madeAgo: 3000)), 0);
    // From the last time.
    expect(
        of(_event('a', DateTime(_now.year - 9, _now.month, _now.day + 73),
            recurrence: EventRecurrence.yearly, madeAgo: 1)),
        closeTo(0.8, 0.01));
  });

  test('no ring floats beside a wedding couple', () {
    final EventModel wedding =
        _event('Our wedding', _day(-1000), emoji: '\u{1F48D}');
    for (final bool isCentred in <bool>[true, false]) {
      final Scenery scenery = Scenery(
          SceneArt.of(wedding, Brightness.light), const Size(390, 248),
          isCentred: isCentred);
      expect(<String>[for (final SceneryPicture p in scenery.pictures) p.name],
          isNot(contains('ring')));
    }
  });

  group('the page', () {
    useClassicApp();
    setUp(() => shownStar.value = null);

    Future<ProviderContainer> show(WidgetTester tester, List<EventModel> events,
        {AppLook look = AppLook.classic,
        LookLayout? layout,
        Size size = const Size(390, 844),
        double textSize = 1,
        bool withFacts = false,
        List<String> folders = const <String>[]}) async {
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
      });
      tester.platformDispatcher.textScaleFactorTestValue = textSize;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await showScreen(tester, const LookHome(), size: size);
      final ProviderContainer container =
          ProviderScope.containerOf(tester.element(find.byType(LookShell)));
      if (withFacts) {
        container.read(dayFactsProvider.notifier).state = const _Facts();
        await settleApp(tester);
      }
      expect(tester.takeException(), isNull,
          reason: '${look.name} $size $textSize');
      return container;
    }

    Future<void> tapOn(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await settleApp(tester);
      expect(tester.takeException(), isNull);
    }

    Finder day(int by, String words) =>
        find.bySemanticsLabel(RegExp('^${longDate(_day(by))}.*$words'));

    final List<EventModel> usual = <EventModel>[
      _event('Our wedding', _day(-1000), category: 'Anniversary'),
      _event('Dentist', _day(1), category: 'Health'),
      _event('Dinner', _day(1), category: 'Food'),
      _event('Exam', _day(4), category: 'Education'),
      _event('Goa', _day(72), category: 'Travel'),
      _event('Quit smoking', _day(-304), category: 'Health'),
    ];

    testWidgets('a day of the week opens what is on it, or the form',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await show(tester, usual, withFacts: true);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      expect(tester.getSemantics(day(0, 'today, Our wedding, 1000 days')),
          isSemantics(isButton: true, hasTapAction: true));
      await tapOn(tester, day(0, 'today'));
      expect(find.byType(MilestonePage), findsOneWidget);
      Navigator.of(tester.element(find.byType(MilestonePage))).pop();
      await settleApp(tester);
      // Both of tomorrow on a sheet.
      await tapOn(tester, day(1, 'Dentist, and 1 more'));
      final Finder dinner = find.descendant(
          of: find.byType(MainRow), matching: find.text('Dinner'));
      expect(dinner, findsOneWidget);
      await tapOn(tester, dinner);
      expect(tester.widget<EventPage>(find.byType(EventPage)).id, 'Dinner');
      Navigator.of(tester.element(find.byType(EventPage))).pop();
      await settleApp(tester);
      // A feast, with a way to do something on that day.
      await tapOn(tester, day(2, 'Lamp Day'));
      await tapOn(tester, find.text('New event on this day'));
      EventFormPage form() =>
          tester.widget<EventFormPage>(find.byType(EventFormPage));
      expect(form().day, _day(2));
      Navigator.of(tester.element(find.byType(EventFormPage))).pop();
      await settleApp(tester);
      await tapOn(tester, day(3, 'nothing yet, add an event'));
      expect(form().day, _day(3));
      await closeApp(tester);
      semantics.dispose();
    });

    testWidgets('a feast in the week becomes an event with one tap',
        (WidgetTester tester) async {
      await show(tester, usual, withFacts: true);
      await tapOn(tester, day(2, 'Lamp Day'));
      // Not without Spendlight.
      expect(find.text('Plan money'), findsNothing);
      await tapOn(tester, find.text('Add to my events'));
      final EventModel added = eventsBox.values
          .singleWhere((EventModel e) => e.title == 'Lamp Day');
      expect(DateHelpers.sameDay(added.date, _day(2)), isTrue);
      expect(find.text('Lamp Day is among your events.'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('an event made on a day is on that day',
        (WidgetTester tester) async {
      await showScreen(tester, EventFormPage(day: _day(3)),
          size: const Size(412, 2000));
      // Not even a name that says when moves it.
      await tester.enterText(find.byType(TextField).first, 'Lunch with Sam');
      await settleApp(tester);
      await tester.tap(find.text('Save event'));
      await settleApp(tester);
      expect(DateHelpers.sameDay(eventsBox.values.single.date, _day(3)), isTrue);
      await closeApp(tester);
    });

    testWidgets('the row of folders is there only with folders',
        (WidgetTester tester) async {
      await show(tester, usual);
      expect(find.byType(FolderRow), findsNothing);
      await tapOn(tester, find.byTooltip('Add'));
      await tapOn(tester, find.text('A folder'));
      expect(find.byType(FolderFormPage), findsOneWidget);
      await closeApp(tester);
      await show(tester, usual, folders: <String>['dog']);
      expect(find.byType(FolderRow), findsOneWidget);
      expect(find.text(newFolderLabel), findsNothing);
      await closeApp(tester);
    });

    testWidgets('scrolled up, a small card stays that opens and shares',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final List<EventModel> many = <EventModel>[
        ...usual,
        for (int i = 10; i < 40; i++) _event('Trip $i', _day(i)),
      ];
      await show(tester, many);
      final Rect title = tester.getRect(find.text('Discover'));
      final Widget picture = tester.widget(find.byType(MainPicture));
      // What screen readers find.
      expect(find.semantics.byLabel('Next event'), findsOne);
      await tester.dragFrom(const Offset(200, 600), const Offset(0, -500));
      await settleApp(tester);
      // Nothing was built again for it, and the titles stay.
      expect(tester.widget(find.byType(MainPicture)), same(picture));
      expect(tester.getRect(find.text('Discover')), title);
      final Rect card = tester.getRect(find.byType(SmallStar));
      expect(card.top, greaterThan(title.bottom - 1));
      expect(card.bottom, lessThan(200));
      expect(find.semantics.byLabel('Next event'), findsNothing);
      expect(find.semantics
              .byPredicate((SemanticsNode node) => node.tooltip == 'Share'), findsOne);
      await tapOn(
          tester,
          find.descendant(
              of: find.byType(SmallStar), matching: find.byType(ShareButton)));
      expect(find.byType(LookShell), findsNothing);
      await closeApp(tester);

      shownStar.value = null;
      await show(tester, many);
      await tester.dragFrom(const Offset(200, 600), const Offset(0, -500));
      await settleApp(tester);
      await tester.tapAt(tester.getCenter(find.byType(SmallStar)));
      await settleApp(tester);
      expect(find.byType(MilestonePage), findsOneWidget);
      await closeApp(tester);
      semantics.dispose();
    });

    for (final AppLook look in <AppLook>[AppLook.classic, AppLook.night]) {
      testWidgets('the picture never stops halfway to the card: ${look.name}',
          (WidgetTester tester) async {
        Future<double> dragged(double by) async {
          await tester.dragFrom(const Offset(200, 600), Offset(0, -by));
          await settleApp(tester);
          return Scrollable.of(tester.element(find.byType(WeekStrip)))
              .position
              .pixels;
        }

        Future<void> open(List<EventModel> events) async {
          shownStar.value = null;
          await tester.runAsync(eventsBox.clear);
          await show(tester, events, look: look);
        }

        final List<EventModel> many = <EventModel>[
          ...usual,
          for (int i = 10; i < 40; i++) _event('Trip $i', _day(i)),
        ];
        final Set<double> stops = <double>{};
        for (double by = 100; by <= 330; by += 10) {
          await open(many);
          stops.add((await dragged(by)).roundToDouble());
          await closeApp(tester);
        }
        // Between the two ends of the change there is a gap.
        final List<double> all = stops.toList()..sort();
        double picture = 0;
        double card = 0;
        for (int i = 1; i < all.length; i++) {
          if (all[i] - all[i - 1] > card - picture) {
            (picture, card) = (all[i - 1], all[i]);
          }
        }
        expect(card - picture, closeTo(64, 1));
        // However short the page is.
        for (int count = 0; count < 9; count++) {
          await open(<EventModel>[
            for (int i = 0; i < count; i++) _event('Trip $i', _day(10 + i)),
          ]);
          final double end = (await dragged(700)).roundToDouble();
          expect(end <= picture + 1 || end >= card - 1, isTrue,
              reason: '$count events end at $end, the card is at $card');
          await closeApp(tester);
        }
      });
    }

    testWidgets('a page that is nearly empty says what to do',
        (WidgetTester tester) async {
      await show(tester, <EventModel>[_event('Goa trip', _day(72))]);
      expect(find.text('Tap a day to put something on it.'), findsOneWidget);
      await tapOn(tester, find.text('Add another event'));
      expect(find.byType(EventFormPage), findsOneWidget);
      await closeApp(tester);
      await tester.runAsync(eventsBox.clear);
      await show(tester, usual);
      expect(find.text('Add another event'), findsNothing);
      await closeApp(tester);
    });

    for (final AppLook look in AppLook.values) {
      testWidgets('the sheet of a day does not say the day again: ${look.name}',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await show(
            tester,
            <EventModel>[
              _event('Our wedding', _day(-1000), category: 'Anniversary'),
              _event("Mum's birthday",
                  DateTime(_now.year - 60, _now.month, _now.day),
                  category: 'Birthday', recurrence: EventRecurrence.yearly),
              _event('Exam', _today),
            ],
            look: look);
        await tapOn(tester, day(0, 'and 2 more'));
        final Finder sheet = find.byType(BottomSheet);
        Finder inSheet(String words) =>
            find.descendant(of: sheet, matching: find.textContaining(words));
        expect(inSheet(longDate(_today)), findsOneWidget);
        expect(inSheet('Today'), findsNothing);
        expect(inSheet('1000 days'), findsOneWidget);
        expect(inSheet('Turns 60'), findsOneWidget);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('the next milestone is in every layout: ${look.name}',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        for (final LookLayout layout in LookLayout.values) {
          shownStar.value = null;
          await show(
              tester,
              <EventModel>[
                _event('Goa', _day(9)),
                _event('Quit coffee', _day(-200)),
              ],
              look: look,
              layout: layout,
              size: const Size(390, 1600));
          expect(find.textContaining(RegExp(r'^1 year on \d')), findsOneWidget,
              reason: '$layout');
          expect(
              find.bySemanticsLabel(
                  RegExp(r'^Quit coffee, 200 days since.*1 year on \d')),
              findsOneWidget,
              reason: '$layout');
          await closeApp(tester);
        }
        semantics.dispose();
      });

      testWidgets('a phone on its side has room for all words: ${look.name}',
          (WidgetTester tester) async {
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        addTearDown(tester.view.resetPadding);
        for (final double width in <double>[740, 800]) {
          for (final double textSize in <double>[1, 1.3, 1.45]) {
            shownStar.value = null;
            await show(
                tester,
                <EventModel>[
                  _event(
                      'Surgery for Mum in the city hospital with an overnight '
                      'stay',
                      _day(1012)),
                ],
                look: look,
                size: Size(width, 360),
                textSize: textSize);
            final Rect unit = tester.getRect(find.descendant(
                of: find.byType(MainPicture),
                matching: find.byType(UnitButton)));
            final Rect name = tester.getRect(find.descendant(
                of: find.byType(MainPicture),
                matching: find.textContaining('Surgery')));
            final Rect number = tester.getRect(find.descendant(
                of: find.byType(MainPicture), matching: find.text('1012')));
            final String reason = '$width $textSize $number $unit $name';
            expect(unit.bottom, lessThanOrEqualTo(name.top), reason: reason);
            expect(number.bottom, lessThanOrEqualTo(name.top), reason: reason);
            expect(unit.overlaps(number), isFalse, reason: reason);
            await closeApp(tester);
          }
        }
      });
    }

    testWidgets('pulling down still looks for changes',
        (WidgetTester tester) async {
      auth.user = TestUser();
      await show(tester, usual);
      await tester.fling(find.text('This week'), const Offset(0, 500), 1500);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      await settleApp(tester);
      await settleApp(tester);
      expect(
          Hive.box<dynamic>(HiveBoxes.syncMeta).get('last_synced_at'),
          isNotNull);
      await closeApp(tester);
    });

    testWidgets('the ground changes gently with the page',
        (WidgetTester tester) async {
      await show(tester, usual);
      final TestGesture finger =
          await tester.startGesture(const Offset(300, 250));
      await finger.moveBy(const Offset(-30, 0));
      await finger.moveBy(const Offset(-210, 0));
      await tester.pump();
      expect(shownPlace.value, inExclusiveRange(0.2, 0.8));
      await finger.up();
      await settleApp(tester);
      expect(shownPlace.value, 1);
      await closeApp(tester);
    });

    for (final AppLook look in AppLook.values) {
      testWidgets('fits everywhere: ${look.name}', (WidgetTester tester) async {
        final List<List<EventModel>> all = <List<EventModel>>[
          usual,
          const <EventModel>[],
          <EventModel>[_event('Quit smoking', _day(-304))],
          <EventModel>[
            _event(
                'Surgery for Mum in the city hospital with an overnight stay',
                _day(3)),
            _event("Grandma's birthday",
                DateTime(_now.year - 100, _now.month, _now.day),
                category: 'Birthday', recurrence: EventRecurrence.yearly,
                isPinned: true),
          ],
        ];
        for (final (Size size, double textSize) in const <(Size, double)>[
          (Size(320, 640), 1),
          (Size(320, 1400), 2),
          (Size(360, 740), 1.3),
          (Size(560, 320), 1),
          (Size(892, 412), 1),
          (Size(1280, 800), 1.3),
        ]) {
          for (final List<EventModel> events in all) {
            shownStar.value = null;
            await tester.runAsync(eventsBox.clear);
            await show(tester, events,
                look: look, size: size, textSize: textSize, withFacts: true);
            await tester.dragFrom(
                Offset(size.width * 0.7, size.height * 0.6),
                const Offset(0, -300));
            await settleApp(tester);
            expect(tester.takeException(), isNull,
                reason: '${look.name} $size $textSize');
            await closeApp(tester);
          }
        }
      });
    }

    testWidgets('large text lets the week scroll sideways',
        (WidgetTester tester) async {
      await show(tester, usual, size: const Size(320, 1400), textSize: 2);
      expect(
          find.descendant(
              of: find.byType(WeekStrip),
              matching: find.byType(SingleChildScrollView)),
          findsOneWidget);
      await closeApp(tester);
      await show(tester, usual, size: const Size(360, 740));
      expect(
          find.descendant(
              of: find.byType(WeekStrip),
              matching: find.byType(SingleChildScrollView)),
          findsNothing);
      await closeApp(tester);
    });

    testWidgets('hundreds of events are there without building all of them',
        (WidgetTester tester) async {
      for (final LookLayout layout in LookLayout.values) {
        final ProviderContainer container = await show(tester, <EventModel>[
          for (int i = 1; i <= 400; i++) _event('Event $i', _day(i)),
        ], layout: layout);
        expect(container.read(boardDataProvider).groups.single.events,
            hasLength(394));
        expect(find.byType(MainRow).evaluate().length, lessThan(30));
        await closeApp(tester);
      }
    });

    testWidgets('nobody shares a day that is nobody\'s',
        (WidgetTester tester) async {
      await show(tester, usual, withFacts: true);
      final BuildContext context = tester.element(find.byType(LookShell));
      openSky(context, day: _today).ignore();
      await settleApp(tester);
      expect(find.text('Born on this day: A. P. J. Abdul Kalam'),
          findsOneWidget);
      expect(find.textContaining('You share it'), findsNothing);
      Navigator.of(context).pop();
      await settleApp(tester);
      openSky(context, day: _today, event: usual.first).ignore();
      await settleApp(tester);
      expect(find.text('You share it with A. P. J. Abdul Kalam'),
          findsOneWidget);
      await closeApp(tester);
    });
  });
}
