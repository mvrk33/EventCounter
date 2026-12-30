import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:event_counter/app/router.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/main_days.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/event_tools.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/pages/look_colours_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/views/classic_views.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:event_counter/features/special/pages/discover_view.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';
import 'classic_app.dart' show TestAuth, TestSync, TestUser, contrast;

const Key _sideways = ValueKey<String>('sideways');

/// Shows what the shared parts hand to a look, whatever the looks make of it.
class _PlainViews extends ClassicViews {
  const _PlainViews();

  @override
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
          {Widget? notice}) =>
      <Widget>[
        SliverList.list(children: <Widget>[
          if (notice != null) notice,
          if (data.categories.length > 1) ...<Widget>[
            TextButton(
                onPressed: actions.chooseShown, child: const Text('Kinds')),
            const SingleChildScrollView(
              key: _sideways,
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: 900, height: 48),
            ),
          ],
          for (final EventGroup group in data.groups) ...<Widget>[
            Text('${group.title} (${group.events.length})'),
            for (final EventModel event in group.events) Text(event.title),
          ],
        ]),
      ];

  @override
  List<Widget> habits(
          BuildContext context, LookData data, LookActions actions) =>
      <Widget>[
        SliverList.list(children: <Widget>[
          Text(data.fiveWeeks ? 'Five weeks' : 'One week'),
          TextButton(
              onPressed: actions.toggleFiveWeeks, child: const Text('Weeks')),
          for (final HabitModel habit in data.habits) ...<Widget>[
            TextButton(
                onPressed: () => actions.toggleHabit(habit),
                child: Text('Tick ${habit.title}')),
            HabitMenuButton(habit: habit),
          ],
        ]),
      ];
}

/// Fetches from the cloud until [fetched] is completed.
class _SlowSync extends TestSync {
  _SlowSync(super.auth);

  final Completer<void> fetched = Completer<void>();

  @override
  Future<void> refreshIfStale() => fetched.future;
}

void main() {
  late ProviderContainer container;
  late FakeAuth auth;
  final DateTime now = DateTime.now();

  EventModel made(String id, int days, {String mode = 'countdown'}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': id,
        'title': id,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': mode,
      });

  setUp(() async {
    final Uint8List none = Uint8List(0);
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(EventModelAdapter());
      Hive.registerAdapter(HabitModelAdapter());
      Hive.registerAdapter(FolderAdapter());
      Hive.registerAdapter(CareTaskAdapter());
    }
    final Box<EventModel> events =
        await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
    final Box<HabitModel> habits =
        await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
    await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
    await Hive.openBox<CareTask>(HiveBoxes.care, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.categories, bytes: none);
    final Box<dynamic> meta =
        await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
    await events.putAll(<String, EventModel>{
      'later': made('later', 9),
      'today': made('today', 0, mode: 'countup'),
      'recent': made('recent', -1, mode: 'countup'),
      'old': made('old', -900, mode: 'countup'),
    });
    await habits.put('h', habit('h').copyWith(title: 'Walk'));
    useCloud();
    auth = FakeAuth()..uid = null;
    container = ProviderContainer(overrides: <Override>[
      authServiceProvider.overrideWithValue(auth),
      syncServiceProvider.overrideWithValue(
          serviceFor(auth, FakeConnectivity(), events, habits, meta)),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await Hive.close();
  });

  test("today's event is the star, and the past starts with the latest", () {
    final LookData data = container.read(lookDataProvider);
    expect(data.next?.id, 'today');
    expect(data.coming.map((EventModel e) => e.id), <String>['later']);
    expect(data.past.map((EventModel e) => e.id), <String>['recent', 'old']);
  });

  test('a repeating event that counts up is also ahead', () async {
    // Four years, so that a 29 February stays one.
    EventModel wedding(int days) {
      final DateTime next = DateTime(now.year, now.month, now.day + days);
      return made('wedding', 0, mode: 'countup').copyWith(
          date: DateTime(next.year - 4, next.month, next.day),
          recurrence: EventRecurrence.yearly);
    }

    final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
    await events.clear();
    await events.put('wedding', wedding(44));
    LookData data = container.read(lookDataProvider);
    expect(data.next?.id, 'wedding');
    expect(EventCount.of(data.next!).sentence, '44 days to go');
    expect(data.coming, isEmpty);
    // The days since are still there, and it is one event.
    expect(EventCount.of(data.past.single).isPast, isTrue);
    expect(data.eventCount, 1);

    await events.put('trip', made('trip', 9));
    await events.put('moved', made('moved', -50, mode: 'countup'));
    await pumpEventQueue();
    data = container.read(lookDataProvider);
    expect(data.next?.id, 'trip');
    expect(data.coming.map((EventModel e) => e.id), <String>['wedding']);
    expect(data.past.map((EventModel e) => e.id), <String>['moved', 'wedding']);

    // On the day itself it is the star, and once more in the days since.
    await events.put('wedding', wedding(0));
    await pumpEventQueue();
    data = container.read(lookDataProvider);
    expect(data.next?.id, 'wedding');
    expect(EventCount.of(data.next!).isToday, isTrue);
  });

  EventModel yearly(String id, int inDays, {bool isPinned = false}) {
    final DateTime next = DateTime(now.year, now.month, now.day + inDays);
    return made(id, 0, mode: 'countup').copyWith(
        date: DateTime(next.year - 4, next.month, next.day),
        recurrence: EventRecurrence.yearly,
        isPinned: isPinned);
  }

  LookData dataOf(List<EventModel> events,
      {String? category,
      EventSort sort = EventSort.nearest,
      List<Insight> insights = const <Insight>[]}) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    return lookDataOf(
      <DatedEvent>[
        for (final EventModel event in events)
          (event: event, next: event.occurrenceOnOrAfter(today)),
      ]..sort(byNextDate),
      today,
      habits: const <HabitModel>[],
      insights: insights,
      category: category,
      sort: sort,
      // They have their own tests, in milestones_test.dart.
      withMilestones: false,
    );
  }

  Map<String, List<String>> groupsOf(LookData data) => <String, List<String>>{
        for (final EventGroup group in data.groups)
          group.title: <String>[
            for (final EventModel event in group.events) event.id,
          ],
      };

  /// The days of the week that have something, by how far away they are.
  Map<int, List<String>> weekOf(LookData data) => <int, List<String>>{
        for (final (int i, WeekDay day) in data.week.indexed)
          if (day.events.isNotEmpty || day.great.isNotEmpty)
            i: <String>[
              for (final EventModel event in day.events) event.id,
              for (final GreatDay great in day.great) great.name,
            ],
      };

  group('the lists of the main screen', () {
    test('have the week first, and below what comes later or is over', () {
      final LookData data = dataOf(<EventModel>[
        made('first', 0),
        made('today', 0),
        made('in 6', 6),
        made('in 7', 7),
        made('in 8', 8),
        made('yesterday', -1, mode: 'countup'),
      ]);
      expect(data.next?.id, anyOf('first', 'today'));
      expect(data.week, hasLength(7));
      expect(weekOf(data), <int, List<String>>{
        0: <String>['first', 'today'],
        6: <String>['in 6'],
      });
      expect(groupsOf(data), <String, List<String>>{
        'Later': <String>['in 7', 'in 8'],
        'Days since': <String>['yesterday'],
      });
    });

    test('do not repeat what is in the large picture', () {
      final LookData data =
          dataOf(<EventModel>[made('next', 9), made('later', 19)]);
      expect(data.next?.id, 'next');
      expect(weekOf(data), isEmpty);
      expect(groupsOf(data), <String, List<String>>{
        'Later': <String>['later'],
      });
      expect(dataOf(<EventModel>[made('next', 1)]).groups, isEmpty);
      expect(dataOf(<EventModel>[yearly('wedding', 20)]).groups, isEmpty);
      // The days since the last cigarette count more than its next year.
      expect(groupsOf(dataOf(<EventModel>[yearly('Quit smoking', 20)])),
          <String, List<String>>{
            'Days since': <String>['Quit smoking'],
          });
    });

    test('begin with the nearest event, as the large one does', () {
      final List<EventModel> events = <EventModel>[
        made('anniversary', 61).copyWith(recurrence: EventRecurrence.yearly),
        made('birthday', 43).copyWith(recurrence: EventRecurrence.yearly),
      ];
      final LookData data = dataOf(events);
      expect(data.next?.id, 'birthday');
      expect(groupsOf(data), <String, List<String>>{
        'Later': <String>['anniversary'],
      });
      // Also if it is pinned.
      expect(
          groupsOf(dataOf(<EventModel>[
            events.first,
            events.last.copyWith(isPinned: true),
          ])),
          <String, List<String>>{
            'Later': <String>['anniversary'],
          });
    });

    test('start with the pinned events, past ones too', () {
      final LookData data = dataOf(<EventModel>[
        made('next', 1),
        made('soon', 2),
        made('pinned later', 90).copyWith(isPinned: true),
        made('old', -900, mode: 'countup'),
        made('pinned old', -800, mode: 'countup').copyWith(isPinned: true),
        made('pinned new', -8, mode: 'countup').copyWith(isPinned: true),
      ]);
      expect(groupsOf(data), <String, List<String>>{
        'Pinned': <String>['pinned later', 'pinned new', 'pinned old'],
        'Days since': <String>['old'],
      });
      expect(weekOf(data), <int, List<String>>{
        1: <String>['next'],
        2: <String>['soon'],
      });
      expect(data.ahead.map((EventModel e) => e.id),
          <String>['next', 'soon', 'pinned later']);
    });

    test('are swiped through by date, whatever is pinned', () {
      final LookData data = dataOf(<EventModel>[
        made('tomorrow', 1),
        made('in 5', 5),
        yearly('wedding', 40, isPinned: true),
        made('in 90', 90).copyWith(isPinned: true),
        made('in 200', 200),
        made('over', -3).copyWith(isPinned: true),
      ]);
      expect(data.ahead.map((EventModel e) => e.id),
          <String>['tomorrow', 'in 5', 'wedding', 'in 90', 'in 200']);
    });

    test('have the events of one day by name, however many there are', () {
      // More than 32, where sorting alone would mix up those of the same day.
      final List<String> names = <String>[
        for (int i = 10; i < 50; i++) 'event $i',
      ];
      for (final int days in <int>[5, 50, -5]) {
        final LookData data = dataOf(<EventModel>[
          for (final String name in names.toList()..shuffle(Random(1)))
            made(name, days, mode: days < 0 ? 'countup' : 'countdown'),
        ]);
        expect(
            days == 5 ? weekOf(data)[5] : groupsOf(data).values.single,
            // The first is in the large picture.
            days == 50 ? names.skip(1) : names);
        expect(data.next?.id, days < 0 ? null : names.first);
      }
    });

    test('are in one order by date with the farthest first', () {
      final LookData data = dataOf(<EventModel>[
        made('in 5', 5),
        yearly('wedding', 20),
        made('in 50', 50),
      ], sort: EventSort.farthest);
      final List<EventModel> events = data.groups.single.events;
      expect(events.map((EventModel e) => EventCount.of(e).sentence),
          <String>['50 days to go', '20 days to go', '5 days to go']);
      // By name, it is as it was saved.
      expect(
          EventCount.of(dataOf(<EventModel>[yearly('wedding', 20)],
                      sort: EventSort.titleAz)
                  .groups
                  .single
                  .events
                  .single)
              .isPast,
          isTrue);
    });

    test('show a pinned event that repeats and counts up once', () {
      final LookData data = dataOf(<EventModel>[
        made('next', 1),
        yearly('wedding', 40, isPinned: true),
      ]);
      expect(groupsOf(data), <String, List<String>>{
        'Pinned': <String>['wedding'],
      });
      expect(EventCount.of(data.groups.single.events.single).sentence,
          '40 days to go');
      expect(EventCount.of(data.pinned.single).isPast, isTrue);
      expect(EventCount.of(data.coming.single).sentence, '40 days to go');
      // Once for browsing, and it is one event.
      expect(
          data.ahead.map((EventModel e) => e.id), <String>['next', 'wedding']);
      expect(data.eventCount, 2);
    });

    test('show nothing else twice', () {
      final LookData data = dataOf(<EventModel>[
        made('a', 1).copyWith(isPinned: true),
        made('b', 3).copyWith(isPinned: true),
        made('c', 3),
        made('d', 30).copyWith(recurrence: EventRecurrence.monthly),
        made('e', -3, mode: 'countup'),
        made('f', -3).copyWith(isPinned: true),
      ]);
      expect(<String>[
        for (final List<String> ids in weekOf(data).values) ...ids,
        for (final List<String> ids in groupsOf(data).values) ...ids,
        // One that is pinned is always below its heading, too.
      ], unorderedEquals(<String>['a', 'b', 'b', 'c', 'd', 'e', 'f']));
    });

    test('show one category, but sum up all events', () {
      const Insight busy = Insight(InsightKind.busyDay,
          title: '2 events today', subtitle: 'A full day');
      const Insight next =
          Insight(InsightKind.comingUp, title: 'Rome', subtitle: 'In 1 day');
      final List<EventModel> events = <EventModel>[
        made('exam', 1),
        made('rome', 3).copyWith(category: 'Travel'),
        made('oslo', -3, mode: 'countup').copyWith(category: 'Travel'),
      ];
      final LookData all = dataOf(events, insights: <Insight>[next, busy]);
      expect(all.next?.id, 'exam');
      // The next event is shown large already.
      expect(all.insights, <Insight>[busy]);
      final LookData travel =
          dataOf(events, insights: <Insight>[next, busy], category: 'Travel');
      expect(travel.next?.id, 'rome');
      expect(weekOf(travel), <int, List<String>>{
        3: <String>['rome'],
      });
      expect(groupsOf(travel), <String, List<String>>{
        'Days since': <String>['oslo'],
      });
      expect(travel.insights, isEmpty);
      expect(travel.eventCount, 3);
    });

    test('become one in any other order', () {
      EventModel changed(EventModel event, int hour) =>
          event.copyWith(updatedAt: DateTime(2020, 1, 1, hour));
      final List<EventModel> events = <EventModel>[
        changed(made('beach', 5), 1),
        changed(made('Attic', 50), 3),
        // Pins only matter in the usual order.
        changed(made('cinema', -5, mode: 'countup'), 2)
            .copyWith(isPinned: true),
        changed(yearly('wedding', 20), 4),
      ];
      Map<String, List<String>> by(EventSort sort) =>
          groupsOf(dataOf(events, sort: sort));
      expect(by(EventSort.farthest), <String, List<String>>{
        'Farthest': <String>['Attic', 'wedding', 'beach', 'cinema'],
      });
      expect(by(EventSort.recentlyUpdated), <String, List<String>>{
        'Recently updated': <String>['wedding', 'Attic', 'cinema', 'beach'],
      });
      expect(by(EventSort.titleAz), <String, List<String>>{
        'Name A–Z': <String>['Attic', 'beach', 'cinema', 'wedding'],
      });
      expect(by(EventSort.nearest).keys,
          <String>['Pinned', 'Later']);
      // Then nothing is left out, and the week is still there.
      expect(weekOf(dataOf(events, sort: EventSort.titleAz)),
          <int, List<String>>{
            5: <String>['beach'],
          });
      expect(dataOf(<EventModel>[], sort: EventSort.farthest).groups, isEmpty);
    });
  });

  test('a category without events counts as all', () async {
    final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
    void choose(String category) => container
        .read(eventFiltersProvider.notifier)
        .update((EventFilters f) => f.copyWith(category: category));

    // All events are in the same one, so there is nothing to choose from.
    choose('Other');
    expect(container.read(lookCategoryProvider), isNull);
    await events.put('rome', made('rome', 3).copyWith(category: 'Travel'));
    await pumpEventQueue();
    expect(container.read(usedCategoriesProvider),
        unorderedEquals(<String>['Other', 'Travel']));
    choose('Birthday');
    expect(container.read(lookCategoryProvider), isNull);
    expect(container.read(boardDataProvider).category, isNull);
    choose('Travel');
    expect(container.read(boardDataProvider).category, 'Travel');
    expect(container.read(boardDataProvider).next?.id, 'rome');
    await events.delete('rome');
    await pumpEventQueue();
    expect(container.read(boardDataProvider).category, isNull);
    expect(container.read(boardDataProvider).next?.id, 'today');
  });

  Future<void> settleLook(WidgetTester tester) async {
    for (int i = 0; i < 3; i++) {
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(tester.takeException(), isNull);
  }

  /// Shows [home] in the look Classic.
  Future<void> open(WidgetTester tester, Widget home) async {
    container.read(lookProvider.notifier).state = AppLook.classic;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: AppLook.classic.theme(Brightness.light), home: home),
    ));
    await settleLook(tester);
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.runAsync(pumpEventQueue);
    await settleLook(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Its timer waits for midnight.
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  }

  /// On the sheet, which is closed again.
  Future<void> choose(WidgetTester tester, String kind) async {
    await tapOn(tester, find.text('Kinds'));
    await tapOn(tester, find.bySemanticsLabel(RegExp('^$kind, ')));
    expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^$kind, '))),
        isSemantics(isButton: true, isSelected: true));
    await tapOn(tester, find.text('Done'));
  }

  const LookShell plain = LookShell(views: _PlainViews());

  testWidgets('order, layout and category can be chosen above the events',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.runAsync(() => Hive.box<EventModel>(HiveBoxes.events)
        .put('rome', made('rome', 3).copyWith(category: 'Travel')));
    await open(tester, plain);
    bool isMarked() => tester
        .widget<Badge>(find.descendant(
            of: find.byTooltip('Order and view'), matching: find.byType(Badge)))
        .isLabelVisible;
    expect(isMarked(), isFalse);
    expect(find.textContaining('Later ('), findsOneWidget);

    await tapOn(tester, find.byTooltip('Order and view'));
    expect(<String>[
      for (final CheckedPopupMenuItem<void> item
          in tester.widgetList<CheckedPopupMenuItem<void>>(
              find.byType(CheckedPopupMenuItem<void>)))
        if (item.checked) (item.child! as Text).data!,
    ], <String>[
      'Nearest',
      'List',
      'Days',
    ]);
    await tapOn(
        tester, find.widgetWithText(CheckedPopupMenuItem<void>, 'Name A–Z'));
    expect(find.text('Name A–Z (5)'), findsOneWidget);
    expect(isMarked(), isTrue);
    // The mark is not only for the eye.
    expect(find.bySemanticsLabel('Name A–Z'), findsOneWidget);

    await tapOn(tester, find.byTooltip('Order and view'));
    await tapOn(
        tester, find.widgetWithText(CheckedPopupMenuItem<void>, 'Cards'));
    expect(container.read(boardDataProvider).layout, LookLayout.cards);

    await choose(tester, 'Travel');
    expect(find.text('Name A–Z (1)'), findsOneWidget);
    await choose(tester, 'All');
    expect(find.text('Name A–Z (5)'), findsOneWidget);

    // Each look has its own layout, which is kept.
    for (final AppLook look in <AppLook>[AppLook.tiles]) {
      container.read(lookProvider.notifier).state = look;
      expect(container.read(lookLayoutProvider), look.views.usualLayout);
    }
    container.read(lookProvider.notifier).state = AppLook.classic;
    expect(container.read(lookLayoutProvider), LookLayout.cards);
    final ProviderContainer restarted = ProviderContainer(overrides: <Override>[
      lookProvider.overrideWith((_) => AppLook.classic),
    ]);
    expect(restarted.read(lookLayoutProvider), LookLayout.cards);
    restarted.dispose();
    semantics.dispose();
    await close(tester);
  });

  testWidgets(
      'there are no tools without events, and no choice of one category',
      (WidgetTester tester) async {
    await open(tester, plain);
    expect(find.byType(EventMenuButton), findsOneWidget);
    expect(find.text('Kinds'), findsNothing);
    await tester.runAsync(() => Hive.box<EventModel>(HiveBoxes.events).clear());
    await settleLook(tester);
    expect(find.byType(EventMenuButton), findsNothing);
    await close(tester);
  });

  for (final AppLook look in AppLook.values) {
    test('the layout falls back to the usual one: ${look.name}', () async {
      container.read(lookProvider.notifier).state = look;
      expect(container.read(lookLayoutProvider), look.views.usualLayout);
      // Written by a later version.
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put('look_layout_${look.name}', 'mosaic');
      container.invalidate(lookLayoutProvider);
      expect(container.read(lookLayoutProvider), look.views.usualLayout);
    });

    for (final Brightness brightness in Brightness.values) {
      testWidgets(
          'the days of a habit can be read: ${look.name} ${brightness.name}',
          (WidgetTester tester) async {
        for (final int color in <int>[
          0xFF4CAF50, 0xFFFFFFFF, 0xFF000000, 0xFFFFEB3B, 0xFF1A237E, //
        ]) {
          await tester.pumpWidget(MaterialApp(
            theme: look.theme(brightness),
            themeAnimationStyle: AnimationStyle.noAnimation,
            home: Scaffold(
              body: HabitWeeks(
                habit: habit('h', checkIns: <DateTime>[now])
                    .copyWith(color: color),
                today: DateTime(now.year, now.month, now.day),
              ),
            ),
          ));
          await settleLook(tester);
          final LookStyle style = look.views.style(brightness);
          final Finder today = find.text('${now.day}').last;
          final Color box = (tester
                  .widget<Container>(find.ancestor(
                      of: today, matching: find.byType(Container)))
                  .decoration! as BoxDecoration)
              .color!;
          expect(contrast(box, style.card), greaterThanOrEqualTo(3));
          expect(contrast(tester.widget<Text>(today).style!.color!, box),
              greaterThanOrEqualTo(4.5));
          expect(contrast(style.dim, style.soft), greaterThanOrEqualTo(4.5));
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('five weeks of the habits are remembered',
      (WidgetTester tester) async {
    await open(tester, plain);
    await tapOn(tester, find.text('Habits').last);
    expect(find.text('One week'), findsOneWidget);
    await tapOn(tester, find.text('Weeks'));
    expect(find.text('Five weeks'), findsOneWidget);
    ProviderContainer restarted = ProviderContainer();
    expect(restarted.read(fiveWeeksProvider), isTrue);
    restarted.dispose();
    await tapOn(tester, find.text('Weeks'));
    expect(find.text('One week'), findsOneWidget);
    restarted = ProviderContainer();
    expect(restarted.read(fiveWeeksProvider), isFalse);
    restarted.dispose();
    await close(tester);
  });

  testWidgets('a check-in that is taken back can be restored',
      (WidgetTester tester) async {
    await open(tester, plain);
    await tapOn(tester, find.text('Habits').last);
    bool isDone() => container.read(habitsProvider).single.isCheckedOn(now);
    await tapOn(tester, find.text('Tick Walk'));
    expect(isDone(), isTrue);
    expect(find.text('Undo'), findsNothing);
    await tapOn(tester, find.text('Tick Walk'));
    expect(isDone(), isFalse);
    expect(find.text('Check-in for today removed'), findsOneWidget);
    await tapOn(tester, find.text('Undo'));
    expect(isDone(), isTrue);
    await close(tester);
  });

  testWidgets('a habit can be edited and deleted from the list',
      (WidgetTester tester) async {
    await open(tester, plain);
    await tapOn(tester, find.text('Habits').last);
    await tapOn(tester, find.byTooltip('Options for Walk'));
    await tapOn(tester, find.text('Edit'));
    expect(find.widgetWithText(TextField, 'Walk'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settleLook(tester);

    await tapOn(tester, find.text('Tick Walk'));
    await tapOn(tester, find.text('Tick Walk'));
    expect(find.text('Undo'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Options for Walk'));
    await tapOn(tester, find.text('Delete'));
    expect(container.read(habitsProvider), hasLength(1));
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(container.read(habitsProvider), isEmpty);
    // It would not bring the habit back.
    expect(find.text('Undo'), findsNothing);
    await close(tester);
  });

  testWidgets('a new event is shown on the first tab, unless it is cancelled',
      (WidgetTester tester) async {
    await open(tester, plain);
    int tab() => <Type>[EventMenuButton, SettingsScreen]
        .indexWhere((Type t) => find.byType(t).evaluate().isNotEmpty);
    for (final String? saved in <String?>[null, 'Travel']) {
      await tapOn(tester, find.text('Settings').last);
      expect(tab(), 1);
      await tapOn(tester, find.byTooltip('Add'));
      await tapOn(tester, find.text('An event'));
      final NavigatorState navigator =
          Navigator.of(tester.element(find.byType(EventFormPage)));
      navigator.pop(saved);
      await settleLook(tester);
      expect(tab(), saved == null ? 1 : 0, reason: saved);
      expect(container.read(settingsOpenProvider), saved == null);
    }
    await close(tester);
  });

  testWidgets('a category that is gone does not come back by itself',
      (WidgetTester tester) async {
    final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
    final EventModel rome = made('rome', 3).copyWith(category: 'Travel');
    String chosen() => container.read(eventFiltersProvider).category;
    Future<void> change(Future<void> Function() change) async {
      await tester.runAsync(() async {
        await change();
        await pumpEventQueue();
      });
      await settleLook(tester);
    }

    // As if its last event had just been deleted.
    container
        .read(eventFiltersProvider.notifier)
        .update((EventFilters f) => f.copyWith(category: 'Travel'));
    await open(tester, plain);
    expect(chosen(), 'All');
    await change(() => events.put('rome', rome));
    expect(container.read(boardDataProvider).category, isNull);

    await choose(tester, 'Travel');
    expect(chosen(), 'Travel');
    await change(() => events.delete('rome'));
    expect(chosen(), 'All');
    await change(() => events.put('rome', rome));
    expect(container.read(boardDataProvider).category, isNull);

    // A new event is shown, whatever was chosen.
    for (final (String saved, String then) in <(String, String)>[
      ('Travel', 'Travel'),
      ('Birthday', 'All'),
    ]) {
      await choose(tester, 'Travel');
      await tapOn(tester, find.byTooltip('Add'));
      await tapOn(tester, find.text('An event'));
      Navigator.of(tester.element(find.byType(EventFormPage))).pop(saved);
      await settleLook(tester);
      expect(chosen(), then);
    }
    await close(tester);
  });

  testWidgets("Android's back gesture is no swipe between the tabs",
      (WidgetTester tester) async {
    await open(tester, plain);
    await tapOn(tester, find.text('Habits').last);
    expect(find.text('One week'), findsOneWidget);
    for (final bool isTakenOver in <bool>[true, false]) {
      final TestGesture finger =
          await tester.startGesture(const Offset(3, 300));
      for (int i = 1; i <= 5; i++) {
        await finger.moveBy(const Offset(30, 0),
            timeStamp: Duration(milliseconds: 8 * i));
      }
      await (isTakenOver
          ? finger.cancel(timeStamp: const Duration(milliseconds: 48))
          : finger.up(timeStamp: const Duration(milliseconds: 48)));
      await settleLook(tester);
      expect(
          find.text('One week'), isTakenOver ? findsOneWidget : findsNothing);
    }
    await close(tester);
  });

  testWidgets('a swipe changes the tab, but not on what scrolls sideways',
      (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
      for (final String category in <String>[
        'Travel', 'Birthday', 'Anniversary', 'Education', 'Fitness',
        'Health', //
      ]) {
        await events.put(
            category, made(category, 3).copyWith(category: category));
      }
    });
    await open(tester, plain);
    Future<void> swipe(Finder on, double by) async {
      await tester.fling(on, Offset(by, 0), 1200);
      await settleLook(tester);
    }

    final Finder page = find.byType(CustomScrollView);
    final Finder choices = find.byKey(_sideways);
    await swipe(choices, -300);
    expect(choices, findsOneWidget);
    // Also where it cannot go on.
    await swipe(choices, -300);
    await swipe(choices, -300);
    expect(choices, findsOneWidget);
    // There is nothing before the first tab.
    await swipe(page, 300);
    expect(choices, findsOneWidget);
    // A slow or upright one is something else.
    await tester.timedDrag(
        page, const Offset(-150, 0), const Duration(seconds: 2));
    await settleLook(tester);
    expect(choices, findsOneWidget);
    await tester.fling(page, const Offset(-60, -300), 1200);
    await settleLook(tester);
    expect(find.text('One week'), findsNothing);

    // What there is to discover comes between the events and the habits.
    await swipe(page, -300);
    expect(find.byType(DiscoverView, skipOffstage: false), findsOneWidget);
    expect(choices, findsNothing);
    await swipe(page, -300);
    expect(find.text('One week'), findsOneWidget);
    await swipe(page, -300);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    await swipe(page, -300);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(container.read(settingsOpenProvider), isTrue);
    for (int i = 0; i < 2; i++) {
      await tester.flingFrom(const Offset(50, 100), const Offset(300, 0), 1200);
      await settleLook(tester);
    }
    expect(find.text('One week'), findsOneWidget);
    await swipe(page, 300);
    expect(find.byType(DiscoverView, skipOffstage: false), findsOneWidget);
    await swipe(page, 300);
    expect(find.byType(DiscoverView, skipOffstage: false), findsNothing);
    expect(choices, findsOneWidget);
    await close(tester);
  });

  testWidgets('screen readers do not hear of the swipe',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await open(tester, plain);
    expect(
        find.semantics.byPredicate((SemanticsNode node) =>
            node.getSemanticsData().hasAction(SemanticsAction.scrollLeft) ||
            node.getSemanticsData().hasAction(SemanticsAction.scrollRight)),
        findsNothing);
    semantics.dispose();
    await close(tester);
  });

  for (final (String how, bool signedIn, bool fails) in <(String, bool, bool)>[
    ('not when signed out', false, false),
    ('until they are there', true, false),
    ('until it fails', true, true),
  ]) {
    testWidgets('says that changes are fetched: $how',
        (WidgetTester tester) async {
      final TestAuth auth = TestAuth();
      if (signedIn) auth.user = TestUser();
      final _SlowSync sync = _SlowSync(auth);
      container.dispose();
      container = ProviderContainer(overrides: <Override>[
        authServiceProvider.overrideWithValue(auth),
        syncServiceProvider.overrideWithValue(sync),
      ]);
      final Finder notice =
          find.text('Looking for changes from your other devices');
      await open(tester, plain);
      expect(notice, signedIn ? findsOneWidget : findsNothing);
      // The events on this phone can be used meanwhile.
      expect(find.byType(EventMenuButton), findsOneWidget);
      if (fails) {
        sync.fetched.completeError(StateError('no connection'));
      } else {
        sync.fetched.complete();
      }
      await settleLook(tester);
      expect(notice, findsNothing);
      await close(tester);
    });
  }

  testWidgets('an event can be pinned from the menu of its page',
      (WidgetTester tester) async {
    await open(tester, const EventPage(id: 'later'));
    bool isPinned() =>
        Hive.box<EventModel>(HiveBoxes.events).get('later')!.isPinned;
    expect(find.byTooltip('Share'), findsOneWidget);
    await tapOn(tester, find.byTooltip('More'));
    await tapOn(tester, find.text('Pin to the top'));
    expect(isPinned(), isTrue);
    await tapOn(tester, find.byTooltip('More'));
    expect(find.text('Pin to the top'), findsNothing);
    await tapOn(tester, find.text('Unpin'));
    expect(isPinned(), isFalse);

    await tapOn(tester, find.byTooltip('More'));
    await tapOn(tester, find.text('Delete'));
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(Hive.box<EventModel>(HiveBoxes.events).get('later'), isNull);
    await close(tester);
  });

  testWidgets('the page of an event says its unit and the number of days',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    Future<void> show(EventModel event) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await Hive.box<EventModel>(HiveBoxes.events).put(event.id, event);
        await pumpEventQueue();
      });
      await open(tester, EventPage(id: event.id));
    }

    addTearDown(() => DateHelpers.countIn = CountIn.days);
    container.read(countInProvider.notifier).state =
        DateHelpers.countIn = CountIn.years;
    await show(made('far', 800));
    expect(find.text('In days'), findsOneWidget);
    expect(find.text('800 days'), findsOneWidget);

    // Less than a month, so it is in days already.
    await show(made('far', 5));
    expect(find.text('In days'), findsNothing);

    // What an older version has chosen for one event no longer counts.
    container.read(countInProvider.notifier).state =
        DateHelpers.countIn = CountIn.days;
    await show(made('far', 800).copyWith(countUnit: EventCountUnit.years));
    expect(find.text('In days'), findsNothing);
    await close(tester);
  });

  testWidgets('notes can be added from the page of an event',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await open(tester, const EventPage(id: 'later'));
    await tapOn(tester, find.text('Add a note'));
    await tester.enterText(find.byType(TextField), 'Bring cake.\nAnd tea.');
    await tapOn(tester, find.text('Done'));
    expect(Hive.box<EventModel>(HiveBoxes.events).get('later')!.notes,
        'Bring cake.\nAnd tea.');
    // The tile has its first line, the sheet all of it.
    expect(find.text('Add a note'), findsNothing);
    await tapOn(tester, find.text('Bring cake.'));
    expect(find.text('Bring cake.\nAnd tea.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the page of an event stays clear of the camera at the side',
      (WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(900, 400)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(left: 60, right: 40);
    addTearDown(tester.view.reset);
    await open(tester, const EventPage(id: 'later'));
    final Rect section = tester.getRect(find.byType(LookSection).first);
    expect(section.left, greaterThanOrEqualTo(60));
    expect(section.right, lessThanOrEqualTo(860));
    await close(tester);
  });

  testWidgets('switching looks keeps the settings open',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (BuildContext context, WidgetRef ref, _) => MaterialApp(
          theme: ref.watch(lookProvider).theme(Brightness.light),
          themeAnimationStyle: AnimationStyle.noAnimation,
          home: const LookHome(),
        ),
      ),
    ));
    Future<void> settle() async {
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }

    await settle();
    // Above the page, and in the bar.
    expect(find.text('Events'), findsNWidgets(2));
    await tester.tap(find.text('Settings').last);
    await settle();
    await tester.ensureVisible(find.text('Look'));
    await settle();
    await tester.tap(find.text('Look'));
    await settle();
    for (final AppLook look in <AppLook>[
      ...AppLook.values.skip(1),
      AppLook.classic,
    ]) {
      await tester.ensureVisible(find.text(look.title));
      await settle();
      await tester.tap(find.text(look.title));
      await settle();
      expect(container.read(lookProvider), look);
      expect(find.byType(LookColoursPage), findsOneWidget, reason: look.name);
    }
    Navigator.of(tester.element(find.byType(LookColoursPage))).pop();
    await settle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    // Its timer waits for midnight.
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a past event can become a yearly count since the first one',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    // Made while its date was still ahead.
    final EventModel over = made('over', -20);
    await tester.runAsync(
        () => Hive.box<EventModel>(HiveBoxes.events).put(over.id, over));
    container.read(lookProvider.notifier).state = AppLook.classic;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: AppLook.classic.theme(Brightness.light),
          home: EventFormPage(existing: over)),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump(const Duration(seconds: 1));
    for (final String choice in <String>[
      'Yearly',
      'Days since the first one',
    ]) {
      await tester.ensureVisible(find.text(choice));
      await tester.tap(find.text(choice));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.byType(FilledButton).last);
    await tester.runAsync(settle);
    await tester.pump(const Duration(seconds: 1));
    final EventModel saved =
        Hive.box<EventModel>(HiveBoxes.events).get(over.id)!;
    expect(saved.recurrence, EventRecurrence.yearly);
    expect(saved.mode, EventMode.countup);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  test('after signing out the app starts with the events', () async {
    container.read(settingsOpenProvider.notifier).state = true;
    // Nobody is signed in, and the router hears of it.
    container.read(routerProvider);
    await settle();
    expect(container.read(settingsOpenProvider), isFalse);
  });

  for (final AppLook look in AppLook.values) {
    testWidgets(
        'says that the backup is paused for another account: '
        '${look.name}', (WidgetTester tester) async {
      await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.syncMeta)
          .put('local_owner_uid', 'user-1'));
      container.read(lookProvider.notifier).state = look;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: look.theme(Brightness.light), home: const LookHome()),
      ));
      Future<void> settle() async {
        await tester.runAsync(GoogleFonts.pendingFonts);
        await tester.pump(const Duration(seconds: 1));
      }

      await settle();
      expect(find.text('Cloud backup paused'), findsNothing);
      await tester.tap(find.text('Settings').last);
      await settle();
      auth.uid = 'user-2';
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.text('Cloud backup paused'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(seconds: 5));
    });

    for (final (String page, Widget Function() build)
        in <(String, Widget Function())>[
      ('tools', () => plain),
      ('event', () => const EventPage(id: 'later')),
    ]) {
      testWidgets(
          'every button is large enough and has a name: ${look.name}, $page',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(320, 1600)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(() => Hive.box<EventModel>(HiveBoxes.events)
            .put('rome', made('rome', 3).copyWith(category: 'Travel')));
        container.read(lookProvider.notifier).state = look;
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child:
              MaterialApp(theme: look.theme(Brightness.light), home: build()),
        ));
        await settleLook(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
        await close(tester);
      });
    }

    testWidgets('a habit can be ticked with a screen reader: ${look.name}',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      container.read(lookProvider.notifier).state = look;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: look.theme(Brightness.light), home: const LookHome()),
      ));
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(seconds: 1));
      await tapOn(tester, find.text('Habits').last);
      final SemanticsFinder walk = find.semantics.byPredicate(
          (SemanticsNode node) =>
              node.label.contains('Walk, done today') &&
              node.getSemanticsData().hasAction(SemanticsAction.tap));
      expect(walk, findsAtLeast(1));
      tester.semantics.tap(walk.first);
      await tester.runAsync(settle);
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(habitsProvider).single.isCheckedOn(now), isTrue);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      // Its timer waits for midnight.
      container.dispose();
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
