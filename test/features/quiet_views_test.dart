import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/event_tools.dart';
import 'package:event_counter/features/looks/pages/folder_parts.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/look_parts.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart';
import 'classic_app.dart';

/// The main screen that all looks have in common.
void main() {
  useClassicApp();
  final DateTime now = DateTime.now();

  EventModel event(String title, int days,
          {String category = 'Travel', bool isPinned = false, int? color}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': category,
        'isPinned': isPinned,
        'emoji': '⭐',
        if (color != null) 'color': color,
      });

  final List<EventModel> usual = <EventModel>[
    event('Star', 3),
    event('Goa', 5),
    event('Exam', 40, category: 'Education'),
    event('Pinned one', 60, isPinned: true),
    event('Quit smoking', -400, category: 'Health'),
  ];

  Future<void> show(WidgetTester tester, AppLook look,
      {List<EventModel>? events,
      LookLayout? layout,
      Size size = const Size(412, 892)}) async {
    await tester.runAsync(() async {
      for (final EventModel event in events ?? usual) {
        await eventsBox.put(event.id, event);
      }
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      await settings.put(lookSettingKey, look.name);
      if (layout != null) {
        await settings.put('look_layout_${look.name}', layout.name);
      }
    });
    await showScreen(tester, const LookHome(), size: size);
    expect(tester.takeException(), isNull);
  }

  Finder inReel(String title) =>
      find.descendant(of: find.byType(StarReel), matching: find.text(title));

  for (final AppLook look in AppLook.values) {
    group(look.name, () {
      testWidgets('has everything in its order', (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await tester.runAsync(() => foldersBox.put('dog', folder('dog')));
        await tester.runAsync(() => habitsBox.put(
            'h', habit('h').copyWith(title: 'Walk', emoji: '👟')));
        await show(tester, look, size: const Size(412, 2400));
        double top(Finder finder) => tester.getTopLeft(finder.first).dy;
        final List<Finder> parts = <Finder>[
          find.bySemanticsLabel('Discover'),
          find.bySemanticsLabel('This week'),
          find.byType(FolderRow),
          find.bySemanticsLabel('Pinned, 1 event'),
          find.bySemanticsLabel('Later, 1 event'),
          find.bySemanticsLabel('Days since, 1 event'),
          // 400 days on this very day.
          find.bySemanticsLabel('Good to know'),
        ];
        for (int i = 1; i < parts.length; i++) {
          expect(top(parts[i]), greaterThan(top(parts[i - 1])),
              reason: '${parts[i]}');
        }
        expect(tester.getBottomLeft(find.byType(StarReel)).dy,
            // Its end is behind the corners of the sheet.
            lessThanOrEqualTo(top(find.bySemanticsLabel('This week')) + 30));
        expect(find.text('Walk'), findsNothing);
        expect(find.bySemanticsLabel('Pinned, 1 event'), findsOneWidget);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('the first events are seen without scrolling',
          (WidgetTester tester) async {
        await tester.runAsync(() => foldersBox.put('dog', folder('dog')));
        await show(tester, look);
        expect(
            tester
                .getBottomLeft(find
                    .descendant(
                        of: find.byType(EventTap),
                        matching: find.textContaining('Pinned one',
                            findRichText: true))
                    .last)
                .dy,
            lessThan(820));
        await closeApp(tester);
      });

      testWidgets('swiping leads to the next event, and a tap opens it',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await show(tester, look);
        expect(shownStar.value?.id, 'Star');
        expect(
            tester.getSemantics(find.descendant(
                of: find.byType(StarReel),
                matching: find.bySemanticsLabel(
                    'Star, 3 days to go, ${longDate(eventDate(usual.first))}, '
                    'Travel'))),
            isSemantics(isButton: true, hasTapAction: true));
        await tester.fling(find.byType(StarReel), const Offset(-200, 0), 1200);
        await settleApp(tester);
        expect(shownStar.value?.id, 'Goa');
        await tester.tap(find.bySemanticsLabel('Next event'));
        await settleApp(tester);
        expect(shownStar.value?.id, 'Exam');
        // The same one after the phone was turned.
        tester.view.physicalSize = const Size(892, 412);
        await settleApp(tester);
        expect(shownStar.value?.id, 'Exam');
        expect(tester.getTopLeft(find.byType(StarReel)).dx,
            lessThanOrEqualTo(tester.getTopLeft(inReel('Exam')).dx));
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = const Size(412, 892);
        await settleApp(tester);
        await tester.tapAt(tester.getCenter(find.byType(StarReel)));
        await settleApp(tester);
        expect(tester.widget<EventPage>(find.byType(EventPage)).id, 'Exam');
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('one switch changes the unit of everything',
          (WidgetTester tester) async {
        addTearDown(() => DateHelpers.countIn = CountIn.days);
        final SemanticsHandle semantics = tester.ensureSemantics();
        await show(tester, look, size: const Size(412, 2400), events: <EventModel>[
          event('Star', 45),
          event('Goa', 100).copyWith(countUnit: EventCountUnit.months),
          event('Quit smoking', -800, category: 'Health'),
        ]);
        Finder says(String text) => find.bySemanticsLabel(RegExp(text));
        expect(says('^Star, 45 days to go'), findsWidgets);
        expect(says('^Goa, 100 days to go'), findsOneWidget);
        expect(says('^Quit smoking, 800 days since'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Count in').last);
        await settleApp(tester);
        await tester.tap(find.text('Years'));
        await settleApp(tester);
        await tester.tapAt(const Offset(200, 10));
        await settleApp(tester);
        expect(tester.takeException(), isNull);
        expect(says('^Star, 1 month to go'), findsWidgets);
        expect(says('^Star, 45 days'), findsNothing);
        expect(says('^Goa, 3 months to go'), findsOneWidget);
        expect(says('^Quit smoking, 2 years since'), findsOneWidget);
        await closeApp(tester);
        // It is kept.
        DateHelpers.countIn = CountIn.days;
        await showScreen(tester, const LookHome());
        expect(says('^Star, 1 month to go'), findsWidgets);
        await tester.tap(find.byTooltip('Order and view'));
        await settleApp(tester);
        await tapText(tester, 'Days');
        await settleApp(tester);
        expect(says('^Star, 45 days to go'), findsWidgets);
        await closeApp(tester);
        semantics.dispose();
      });

      testWidgets('the titles, the search and the menu stay in view',
          (WidgetTester tester) async {
        await show(tester, look);
        final Finder day = find.text('Discover');
        final Offset before = tester.getTopLeft(day);
        await tester.dragFrom(const Offset(200, 700), const Offset(0, -500));
        await settleApp(tester);
        expect(tester.getTopLeft(day), before);
        await tester.tap(find.byTooltip('Search'));
        await settleApp(tester);
        expect(find.byType(SearchPage), findsOneWidget);
        await closeApp(tester);
      });

      testWidgets('events open in every layout, and are one sentence to hear',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        for (final LookLayout layout in LookLayout.values) {
          await show(tester, look, layout: layout, size: const Size(412, 2400));
          for (final String label in <String>[
            'Quit smoking, 400 days since, ${longDate(eventDate(usual[4]))}, '
                'Health',
            'Pinned one, 60 days to go, ${longDate(eventDate(usual[3]))}, '
                'Travel, pinned',
          ]) {
            // With the next milestone, if there is one.
            expect(
                tester.getSemantics(find.bySemanticsLabel(RegExp(
                    '^${RegExp.escape(label)}(, 500 days on [^,]*)?\$'))),
                isSemantics(isButton: true, hasTapAction: true),
                reason: layout.name);
          }
          // The last one is in the list, below its milestone.
          await tester.tap(
              find.textContaining('Quit smoking', findRichText: true).last);
          await settleApp(tester);
          expect(find.byType(EventPage), findsOneWidget, reason: layout.name);
          await closeApp(tester);
        }
        semantics.dispose();
      });

      testWidgets('without events there is a picture, a button and the week',
          (WidgetTester tester) async {
        await show(tester, look, events: <EventModel>[]);
        expect(find.text('What are you looking forward to?'), findsOneWidget);
        expect(
            find.byWidgetPredicate((Widget w) =>
                w is FluentPicture &&
                w.name == 'spiral_calendar' &&
                w.size > 60),
            findsOneWidget);
        expect(find.text('Add an event'), findsOneWidget);
        expect(find.text('This week'), findsOneWidget);
        expect(find.text('Tap a day to put something on it.'), findsOneWidget);
        expect(find.byType(EventMenuButton), findsNothing);
        expect(find.bySemanticsLabel('Show'), findsNothing);
        await closeApp(tester);
        // Planned, and over: it has no milestones.
        await show(tester, look, events: <EventModel>[
          event('Dentist', -400).copyWith(createdAt: DateTime(2020)),
        ]);
        expect(find.text('Nothing coming up'), findsOneWidget);
        expect(find.text('Add an event'), findsNothing);
        await closeApp(tester);
      });

      testWidgets('500 events are built only as they are seen',
          (WidgetTester tester) async {
        for (final LookLayout layout in LookLayout.values) {
          await show(tester, look, layout: layout, events: <EventModel>[
            for (int i = 0; i < 500; i++) event('Event $i', i),
          ]);
          expect(find.byType(EventTap).evaluate().length, lessThan(40));
          await closeApp(tester);
        }
      });

      for (final Brightness brightness in Brightness.values) {
        testWidgets('all words can be read: ${brightness.name}',
            (WidgetTester tester) async {
          final LookStyle style = look.views.style(brightness);
          for (final Color back in <Color>[
            style.ground, style.card, style.soft, //
          ]) {
            for (final Color front in <Color>[
              style.ink, style.dim, style.accent, style.link, //
            ]) {
              expect(contrast(front, back), greaterThanOrEqualTo(4.5),
                  reason: '$front on $back');
            }
          }
          expect(contrast(style.onAccent, style.accent),
              greaterThanOrEqualTo(4.5));
          expect(contrast(style.onDone, style.done), greaterThanOrEqualTo(4.5));
          late BuildContext context;
          await tester.pumpWidget(MaterialApp(
            theme: look.theme(brightness),
            home: Builder(builder: (BuildContext c) {
              context = c;
              return const SizedBox();
            }),
          ));
          final QuietViews views = look.views as QuietViews;
          for (final int color in <int>[
            0xFF000000, 0xFFFFFFFF, 0xFFFFFF00, 0xFF1E2A78, 0x0000FF00, //
          ]) {
            expect(contrast(Colors.white, shapeColor(context, color)),
                greaterThanOrEqualTo(4.5));
            final QuietMarks marks =
                views.marks(context, event('x', 3, color: color));
            expect(contrast(marks.chosen, style.ground),
                greaterThanOrEqualTo(4.5));
            expect(
                contrast(marks.chosen, style.card), greaterThanOrEqualTo(4.5));
            // A sign needs less than words.
            expect(contrast(marks.onPlus, marks.plus), greaterThanOrEqualTo(3));
          }
          await settleApp(tester);
        });
      }

      testWidgets('every button is large enough and has a name',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await tester.runAsync(() => foldersBox.put('dog', folder('dog')));
        await show(tester, look, size: const Size(320, 2000));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await closeApp(tester);
        semantics.dispose();
      });
    });
  }

  testWidgets('a notice is one line that can be closed',
      (WidgetTester tester) async {
    int closed = 0;
    int opened = 0;
    await showScreen(
      tester,
      Scaffold(
        body: LookNotice(
          icon: Icons.cloud_off_rounded,
          title: 'Cloud backup paused',
          text: 'Tap to fix it',
          onTap: () => opened++,
          onClose: () => closed++,
        ),
      ),
      size: const Size(412, 892),
    );
    expect(tester.getSize(find.byType(LookNotice)).height, 48);
    await tester.tap(find.byTooltip('Close'));
    expect((closed, opened), (1, 0));
    await tester.tap(find.text('Cloud backup paused'));
    expect((closed, opened), (1, 1));
    await closeApp(tester);
  });

  test('what older versions have saved is taken over once', () async {
    final Box<dynamic> settings =
        await Hive.openBox<dynamic>('old_settings', bytes: Uint8List(0));
    addTearDown(settings.close);
    for (final (Map<String, String> before, String? layout)
        in <(Map<String, String>, String?)>[
      // Until version 1.4.3, where the grid did not follow the list.
      (<String, String>{}, null),
      (<String, String>{'home_card_view_v1': 'comfortable'}, null),
      (<String, String>{'home_card_view_v1': 'compact'}, 'compact'),
      (<String, String>{'board_view_mode_v1': 'grid'}, 'cards'),
      // A look that is gone takes its layout along.
      for (final String look in <String>['calendar', 'scenes', 'stickers'])
        (
          <String, String>{
            'look': look,
            'look_layout_$look': 'compact',
            'look_layout_classic': 'cards',
          },
          'compact'
        ),
      (<String, String>{'look': 'scenes'}, null),
      (
        <String, String>{'look': 'scenes', 'look_layout_classic': 'cards'},
        'cards'
      ),
      (
        <String, String>{'look': 'classic', 'look_layout_scenes': 'cards'},
        null
      ),
    ]) {
      await settings.clear();
      await settings.putAll(before);
      await keepOldLook(settings);
      expect(settings.get('look_layout_classic'), layout, reason: '$before');
      expect(
          settings.get('look'), before.containsKey('look') ? 'classic' : null);
      expect(settings.containsKey('board_view_mode_v1'), isFalse);
      // What is chosen afterwards stays.
      await settings.put('look_layout_classic', 'list');
      await keepOldLook(settings);
      expect(settings.get('look_layout_classic'), 'list');
    }
  });

  testWidgets('an unknown look is shown as Classic',
      (WidgetTester tester) async {
    for (final Object saved in <Object>['mosaic', 7]) {
      await tester.runAsync(() =>
          Hive.box<dynamic>(HiveBoxes.settings).put(lookSettingKey, saved));
      await showScreen(tester, const LookHome());
      expect(find.text('What are you looking forward to?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeApp(tester);
    }
  });
}
