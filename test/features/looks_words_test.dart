import 'dart:io';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart' show folder, habit;
import 'classic_app.dart';

/// The same words, numbers and order on all pages, and no word or sign that is
/// torn apart.
void main() {
  useClassicApp();
  final DateTime now = DateTime.now();

  EventModel made(String id, int days,
          [Map<String, dynamic> more = const <String, dynamic>{}]) =>
      EventModel.fromMap(<String, dynamic>{
        'id': id,
        'title': id,
        'date':
            DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'category': 'Travel',
        'mode': days < 0 ? 'countup' : 'countdown',
        ...more,
      });

  Future<void> put(WidgetTester tester, List<EventModel> events) =>
      tester.runAsync(() => eventsBox.putAll(<String, EventModel>{
            for (final EventModel event in events) event.id: event,
          }));

  Future<void> show(WidgetTester tester, Widget home,
      {required AppLook look,
      LookLayout? layout,
      Size size = const Size(360, 800),
      double scale = 1}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
      await settings.put(lookSettingKey, look.name);
      if (layout != null) {
        await settings.put('look_layout_${look.name}', layout.name);
      }
    });
    await showApp(tester,
        MaterialApp(theme: look.theme(Brightness.light), home: home));
    expect(tester.takeException(), isNull);
  }

  /// The words of [text] that begin on one line and end on another.
  List<String> torn(RenderParagraph text) {
    final String plain = text.text.toPlainText(includeSemanticsLabels: false);
    return <String>[
      for (final RegExpMatch word in RegExp(r'\S+').allMatches(plain))
        if (text
                .getBoxesForSelection(TextSelection(
                    baseOffset: word.start, extentOffset: word.end))
                .map((TextBox box) => (box.top + box.bottom) / 2)
                .fold<List<double>>(
                    <double>[],
                    (List<double> lines, double y) =>
                        lines.any((double line) => (line - y).abs() < 8)
                            ? lines
                            : <double>[...lines, y])
                .length >
            1)
          word[0]!,
    ];
  }

  testWidgets('the pin is never alone on a line, and tears no word apart',
      (WidgetTester tester) async {
    final ThemeData theme = AppLook.classic.theme(Brightness.light);
    final String pin = String.fromCharCode(Icons.push_pin_rounded.codePoint);
    Future<void> name(String title, double width, {int? maxLines}) =>
        tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: IntrinsicHeight(
                  child: QuietName(title,
                      isPinned: true, size: 16, maxLines: maxLines)),
            ),
          ),
        ));
    // One of two is shown.
    RenderParagraph shown() =>
        tester.renderObject<RenderParagraph>(find.byType(RichText));
    await name('smoking', 500);
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pumpWidget(const SizedBox());
    await name('smoking', 500);
    TextBox box(int from, int to) => shown()
        .getBoxesForSelection(
            TextSelection(baseOffset: from, extentOffset: to))
        .first;
    final double withPin = box(8, 8 + pin.length).right;
    final double word = box(0, 7).right;

    bool? wasBeside;
    for (double width = word + 1; width < word * 3; width++) {
      for (final int? maxLines in <int?>[null, 3]) {
        await name('Quit smoking', width, maxLines: maxLines);
        final RenderParagraph text = shown();
        expect(text.text.toPlainText(includeSemanticsLabels: false), endsWith(pin));
        final bool isBeside =
            (box(13, 13 + pin.length).top - box(11, 12).top).abs() < 10;
        // Where only the word fits, it stays whole.
        if (width > withPin + 1) {
          expect(isBeside, isTrue, reason: 'alone at $width');
          wasBeside = true;
        }
        expect(
            text
                .getBoxesForSelection(
                    const TextSelection(baseOffset: 5, extentOffset: 12))
                .map((TextBox box) => box.top.round())
                .toSet(),
            hasLength(1),
            reason: 'torn at $width');
      }
    }
    expect(wasBeside, isTrue);
  });

  testWidgets('large text does not tear a unit or the name of a folder apart',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      // The real letters: those for tests are much wider.
      final String flutter = Platform.environment['FLUTTER_ROOT'] ??
          File(Platform.resolvedExecutable)
              .parent.parent.parent.parent.parent.path;
      final File font = Directory('$flutter/bin/cache/artifacts/material_fonts')
          .listSync()
          .whereType<File>()
          .firstWhere((File f) =>
              f.path.toLowerCase().endsWith('roboto-regular.ttf'));
      final ByteData bytes =
          ByteData.sublistView(font.readAsBytesSync());
      await (FontLoader('Roboto')..addFont(Future<ByteData>.value(bytes)))
          .load();
      await foldersBox.put(
          'f',
          folder('f',
              name: 'Grandparents and cousins',
              categories: <String>['Travel']));
    });
    await put(tester, <EventModel>[
      made('Passport', 1234, <String, dynamic>{'countUnit': 'months'}),
      made('Smoking', -6),
    ]);
    for (final AppLook look in AppLook.values) {
      for (final double scale in <double>[1, 1.3, 2]) {
        await show(tester, const FolderPage(id: 'f'),
            look: look,
            layout: LookLayout.list,
            size: const Size(320, 2000),
            scale: scale);
        expect(
          <String>[
            for (final RenderParagraph text in tester
                .renderObjectList<RenderParagraph>(find.byType(RichText)))
              ...torn(text),
          ],
          isEmpty,
          reason: '${look.name} $scale',
        );
        await closeApp(tester);
      }
    }
  });

  testWidgets('the events of one day are in the same order in every list',
      (WidgetTester tester) async {
    await put(tester, <EventModel>[
      for (final String id in <String>['c', 'a', 'e', 'b', 'd']) ...<EventModel>[
        made('$id-ahead', 9, <String, dynamic>{
          'updatedAt': DateTime(2026, 1, 1).toIso8601String(),
        }),
        made('$id-over', -9),
      ],
    ]);
    for (final EventSort sort in <EventSort>[
      EventSort.farthest,
      EventSort.recentlyUpdated,
      EventSort.titleAz,
    ]) {
      await show(tester, const LookHome(), look: AppLook.classic);
      final ProviderContainer container =
          ProviderScope.containerOf(tester.element(find.byType(LookHome)));
      container
          .read(eventFiltersProvider.notifier)
          .update((EventFilters f) => f.copyWith(sort: sort));
      final List<String> main = <String>[
        for (final EventModel event
            in container.read(boardDataProvider).groups.single.events)
          event.title,
      ];
      await closeApp(tester);

      await show(tester, const SearchPage(),
          look: AppLook.classic, size: const Size(400, 2000));
      await tester.tap(find.byTooltip('Sort'));
      await settleApp(tester);
      await tester.tap(find.widgetWithText(
          CheckedPopupMenuItem<EventSort>, sort.label));
      await settleApp(tester);
      final List<String> found = <String>[
        for (final QuietName name
            in tester.widgetList<QuietName>(find.byType(QuietName)))
          name.name,
      ];
      expect(found, main, reason: sort.label);
      if (sort != EventSort.titleAz) {
        expect(
            main.where((String t) => t.endsWith('ahead')),
            <String>[for (final String id in 'abcde'.split('')) '$id-ahead'],
            reason: '${sort.label}: by name within a day');
      }
      await closeApp(tester);
    }
  });

  testWidgets('the page of an anniversary says the number its card said',
      (WidgetTester tester) async {
    final EventModel wedding = made('Wedding', 12).copyWith(
        date: DateTime(now.year - 4, now.month, now.day + 12),
        recurrence: EventRecurrence.yearly,
        mode: EventMode.countup);
    await put(tester, <EventModel>[wedding]);
    await show(tester, const EventPage(id: 'Wedding'),
        look: AppLook.classic, size: const Size(400, 2000));
    expect(find.textContaining('12 days to go'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('habits are in the order they were made',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      for (final (int i, String id) in <String>['m', 'z', 'a', 'k'].indexed) {
        await habitsBox.put(id,
            habit(id).copyWith(title: id, createdAt: DateTime(2026, 1, i + 1)));
      }
    });
    await show(tester, const LookHome(), look: AppLook.classic);
    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(LookHome)));
    List<String> ids() => <String>[
          for (final HabitModel h in container.read(habitsProvider)) h.id,
        ];
    expect(ids(), <String>['m', 'z', 'a', 'k']);
    await tester.runAsync(() => container
        .read(habitsProvider.notifier)
        .addHabit(title: 'new', color: 0xFF000000, emoji: '🌱'));
    await settleApp(tester);
    expect(container.read(habitsProvider).last.title, 'new');
    await closeApp(tester);
  });

  testWidgets('the message about the birthdays goes away by itself',
      (WidgetTester tester) async {
    await put(tester, <EventModel>[
      made('Mum', -300, <String, dynamic>{'category': 'Birthday'}),
    ]);
    await show(tester, const LookHome(), look: AppLook.classic);
    await tester.tap(find.text('1 birthday does not repeat'));
    await settleApp(tester);
    expect(find.text('The birthday comes back every year.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('The birthday comes back every year.'), findsNothing);
    await closeApp(tester);
  });

  test('the date of an event is not worked out for every comparison', () {
    final DateTime today = DateTime(now.year, now.month, now.day);
    final List<DatedEvent> all = <DatedEvent>[
      for (int i = 0; i < 500; i++)
        (event: _Counted(made('$i', i)), next: today.add(Duration(days: i))),
    ];
    final LookData data = lookDataOf(all, today,
        habits: const <HabitModel>[], insights: const <Insight>[]);
    _Counted.asked = 0;
    expect(data.ahead, hasLength(500));
    expect(_Counted.asked, lessThan(1500));
  });
}

/// Counts how often its next date is asked for.
class _Counted extends EventModel {
  _Counted(EventModel event)
      : super(
          id: event.id,
          title: event.title,
          date: event.date,
          category: event.category,
          color: event.color,
          emoji: event.emoji,
          notes: event.notes,
          mode: event.mode,
          reminderDays: event.reminderDays,
          countUnit: event.countUnit,
          createdAt: event.createdAt,
          updatedAt: event.updatedAt,
        );

  static int asked = 0;

  @override
  DateTime get nextOccurrenceDate {
    asked++;
    return super.nextOccurrenceDate;
  }
}
