import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/desk_art.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The clocks of the look Classic: colours, sizes, spoken words and motion.
void main() {
  final DateTime now = DateTime.now();

  EventModel event(
    int days, {
    String title = 'Goa trip',
    String category = 'Travel',
    String emoji = '🌴',
    String unit = 'days',
    int color = 0xFF0A6F6A,
    bool isPinned = false,
  }) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + days).toIso8601String(),
        'mode': days < 0 ? 'countup' : 'countdown',
        'category': category,
        'emoji': emoji,
        'color': color,
        'countUnit': unit,
        'isPinned': isPinned,
      });

  // The usual font of tests is as wide as it is high, which no digit is.
  setUpAll(() async {
    final Uint8List bytes =
        File('assets/google_fonts/PlusJakartaSans-Bold.ttf').readAsBytesSync();
    await (FontLoader('Desk')
          ..addFont(Future<ByteData>.value(bytes.buffer.asByteData())))
        .load();
  });

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(412, 915),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    bool isStill = false,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildLookTheme(_style(brightness), brightness),
      // Only what the clocks do themselves should move.
      themeAnimationStyle: AnimationStyle.noAnimation,
      builder: (BuildContext context, Widget? page) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: isStill),
        child: page!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 27, 20),
          child: child,
        ),
      ),
    ));
    // The news of the font loaded above arrives now, and asks for a frame.
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
  }

  group('colours', () {
    // Stored, in light and in dark.
    const List<(int, int, int)> table = <(int, int, int)>[
      (0xC42F45, 0xC42F45, 0xCE344B),
      (0xB24A00, 0xB24A00, 0xBC4E00),
      (0x8A5A00, 0x8A5A00, 0x9C6600),
      (0x2F7A36, 0x2F7A36, 0x318038),
      (0x0A6F6A, 0x0A6F6A, 0x0B7D77),
      (0x0B6078, 0x0B6078, 0x0E7A99),
      (0x1C5FB8, 0x1C5FB8, 0x206ED5),
      (0x1E2A78, 0x222F86, 0x5566D5),
      (0x6A45B0, 0x6A45B0, 0x805EC0),
      (0xA8327D, 0xA8327D, 0xC0398F),
      (0x6B4A3F, 0x6B4A3F, 0x936657),
      (0x4A5468, 0x4A5468, 0x63718C),
      (0xFFC107, 0x936E00, 0x936E00),
      (0xEC4F85, 0xE3185E, 0xE3185E),
      (0x9E9E9E, 0x747474, 0x747474),
    ];
    String hex(Color color) => (color.toARGB32() & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
    ClockColors of(int color, Brightness brightness) =>
        ClockColors.of(0xFF000000 | color, brightness);

    /// The table comes from the drafts, which round at the end only: one step
    /// of lightness more or less cannot be seen.
    void expectClose(Color color, int expected) {
      for (final int shift in <int>[16, 8, 0]) {
        expect((color.toARGB32() >> shift) & 0xFF,
            closeTo((expected >> shift) & 0xFF, 2),
            reason: '${hex(color)} for ${hex(Color(expected))}');
      }
    }

    test('keep the stored colour where it can be read', () {
      for (final (int stored, int light, int dark) in table) {
        expectClose(of(stored, Brightness.light).body, light);
        expectClose(of(stored, Brightness.dark).body, dark);
        if (light == stored) {
          expect(hex(of(stored, Brightness.light).body), hex(Color(stored)));
        }
      }
    });

    test('are worked out once, whatever the transparency', () {
      final ClockColors colors = ClockColors.of(0xFFC42F45, Brightness.light);
      expect(ClockColors.of(0xFFC42F45, Brightness.light), same(colors));
      expect(ClockColors.of(0x00C42F45, Brightness.light), same(colors));
      expect(colors.body.a, 1);
      expect(ClockColors.of(0xFFC42F45, Brightness.dark), isNot(same(colors)));
    });

    test('have enough contrast for every stored colour', () {
      final List<int> stored = <int>[
        0x000000,
        0xFFFFFF,
        for (final (int color, _, _) in table) color,
        for (int hue = 0; hue < 360; hue += 15)
          for (final double lightness in <double>[0.05, 0.3, 0.5, 0.7, 0.95])
            for (final double saturation in <double>[0.2, 1])
              HSLColor.fromAHSL(1, hue.toDouble(), saturation, lightness)
                  .toColor()
                  .toARGB32(),
      ];
      for (final Brightness brightness in Brightness.values) {
        final bool dark = brightness == Brightness.dark;
        final DeskColors desk = dark ? DeskColors.dark : DeskColors.light;
        for (final int color in stored) {
          final ClockColors colors = ClockColors.of(color, brightness);
          final String name = '${hex(Color(color))} in ${brightness.name}';
          expect(_contrast(Colors.white, colors.body), greaterThan(4.55),
              reason: name);
          expect(inkOn(colors.body), Colors.white, reason: name);
          expect(_contrast(colors.body, desk.wall),
              greaterThanOrEqualTo(dark ? 3 : 3.5),
              reason: name);
          expect(_contrast(colors.body, _style(brightness).ground),
              greaterThanOrEqualTo(3.5),
              reason: name);
          expect(_contrast(colors.trim, desk.wall), greaterThan(7),
              reason: name);
        }
      }
    });

    test('of flaps, shelves and borders can be told apart', () {
      for (final FlapColors flap in <FlapColors>[
        darkFlap,
        creamFlap,
        yellowFlap
      ]) {
        expect(_contrast(flap.ink, flap.upper), greaterThan(8.4));
        expect(_contrast(flap.ink, flap.lower), greaterThan(8.4));
      }
      for (final Brightness brightness in Brightness.values) {
        final bool dark = brightness == Brightness.dark;
        final DeskColors desk = dark ? DeskColors.dark : DeskColors.light;
        final LookStyle style = _style(brightness);
        for (final Color ground in <Color>[
          style.ground,
          style.card,
          desk.wall
        ]) {
          expect(_contrast(_style(brightness).fieldLine!, ground),
              greaterThan(3.2));
          expect(_contrast(desk.eyes.trim, ground), greaterThan(4));
        }
        expect(_contrast(desk.tabMark, style.card), greaterThan(5));
        expect(_contrast(style.dim, desk.wall), greaterThan(5.6));
      }
      expect(_contrast(DeskColors.light.woodEdge, DeskColors.light.wall),
          greaterThan(3.9));
    });
  });

  group('sizes', () {
    Rect flapOf(WidgetTester tester, Finder text) => tester.getRect(
        find.ancestor(of: text, matching: find.byType(OverflowBox)).first);

    /// Every digit on its own flap, and all flaps side by side in the clock.
    void expectFits(WidgetTester tester, String number, Rect clock) {
      double end = clock.left;
      int found = 0;
      for (final Element element in find
          .descendant(of: find.byType(OverflowBox), matching: find.byType(Text))
          .evaluate()) {
        final String text = (element.widget as Text).data!;
        if (!number.contains(text)) continue;
        final Finder finder = find.byElementPredicate((e) => e == element);
        final Rect flap = flapOf(tester, finder);
        expect(number[found], text);
        expect(tester.getSize(finder).width, lessThanOrEqualTo(flap.width),
            reason: '$text of $number on its flap');
        expect(flap.left, greaterThanOrEqualTo(end), reason: number);
        expect(flap.right, lessThan(clock.right), reason: number);
        end = flap.right;
        found++;
      }
      expect(found, number.length, reason: number);
    }

    testWidgets('a small clock holds numbers of any length',
        (WidgetTester tester) async {
      for (final String number in <String>[
        '1',
        '46',
        '400',
        '1890',
        '13376',
        '133760',
        '3652059',
      ]) {
        for (final double scale in <double>[1, 1.3, 1.75]) {
          await show(
              tester,
              Align(
                alignment: Alignment.topLeft,
                child: SmallClock(
                    ClockFace(
                        number: number, words: 'days to go', color: 0xFF1C5FB8),
                    scale: scale),
              ));
          final Rect clock = tester.getRect(find.byType(SmallClock));
          expect(clock.size, const Size(90, 75) * scale);
          expectFits(tester, number, clock);
          expect(tester.takeException(), isNull);
          final double flap =
              flapOf(tester, find.text(number[0]).first).width / scale;
          expect(
              flap,
              switch (number.length) {
                < 4 => closeTo(21, 0.01),
                4 => closeTo(17, 0.01),
                5 => closeTo(13, 0.01),
                _ => lessThan(13),
              },
              reason: number);
        }
        await show(
            tester,
            Align(
              alignment: Alignment.topLeft,
              child: CompactFlaps(ClockFace(
                  number: number,
                  words: 'days since',
                  color: 0xFF1C5FB8,
                  flap: creamFlap)),
            ));
        final Rect column = tester.getRect(find.byType(CompactFlaps));
        expect(column.width, 72);
        expectFits(tester, number, column.inflate(0.01));
      }
    });

    testWidgets('the large clock holds numbers of any length',
        (WidgetTester tester) async {
      for (final int days in <int>[1, 46, 400, 1890, 13376, 133760]) {
        for (final Size size in const <Size>[
          Size(320, 760),
          Size(412, 915),
          Size(640, 320),
          Size(1280, 800),
        ]) {
          for (final double textScale in <double>[1, 2]) {
            await show(tester, LargeClock(event(-days)),
                size: size, textScale: textScale);
            expect(tester.takeException(), isNull,
                reason: '$days on $size at $textScale');
            expectFits(
                tester, '$days', tester.getRect(find.byType(LargeClock)));
          }
        }
      }
    });

    testWidgets('the usual large clock is as drawn',
        (WidgetTester tester) async {
      await show(tester, LargeClock(event(46)));
      expect(tester.getSize(find.byType(LargeClock)).width, 365);
      expect(flapOf(tester, find.text('4')).size, const Size(82, 112));
      expect(find.text('days'), findsOneWidget);
      expect(find.text('to go'), findsOneWidget);
      // On its own flap, after the words.
      expect(tester.getCenter(find.text('🌴')).dy,
          tester.getCenter(find.text('4')).dy);
      expect(tester.getTopLeft(find.text('🌴')).dx,
          greaterThan(tester.getTopRight(find.text('days')).dx));

      // No room for it: on the plate beside the name.
      await show(tester, LargeClock(event(-400)));
      expect(tester.getTopLeft(find.text('🌴')).dy,
          greaterThan(flapOf(tester, find.text('4')).bottom));
    });

    testWidgets('large text puts the words below the digits',
        (WidgetTester tester) async {
      await show(tester, LargeClock(event(46, isPinned: true)),
          size: const Size(320, 760), textScale: 2);
      final Rect flap = flapOf(tester, find.text('4'));
      expect(flap.height, 96);
      expect(tester.getTopLeft(find.text('days to go')).dy,
          greaterThan(flap.bottom));
      expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);
    });

    testWidgets('digits that would get too small do the same',
        (WidgetTester tester) async {
      await show(tester, LargeClock(event(-13376)));
      expect(find.text('since'), findsOneWidget);
      await show(tester, LargeClock(event(-13376)), size: const Size(320, 760));
      expect(find.text('days since'), findsOneWidget);
      expect(flapOf(tester, find.text('1')).width, greaterThan(42));
    });

    testWidgets('with room, the name is beside the window',
        (WidgetTester tester) async {
      for (final Size size in const <Size>[Size(900, 390), Size(1280, 800)]) {
        await show(tester, LargeClock(event(46)), size: size);
        expect(tester.getTopLeft(find.text('Goa trip')).dx,
            greaterThan(tester.getTopRight(find.text('🌴')).dx));
        expect(flapOf(tester, find.text('4')).height,
            size.height < 480 ? 52 : 112);
      }
    });

    testWidgets('today and an event without an emoji leave no gap',
        (WidgetTester tester) async {
      await show(tester, LargeClock(event(0)));
      expect(flapOf(tester, find.text('Today')).width, 329 - 4 - 329 * 0.26);
      expect(find.text('days'), findsNothing);
      await show(tester, LargeClock(event(0, emoji: '')));
      expect(flapOf(tester, find.text('Today')).width, 329);
      await show(tester, LargeClock(event(5, emoji: '')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the exact count is a line of its own',
        (WidgetTester tester) async {
      final EventModel moved = event(-1213, unit: 'years');
      await show(tester, LargeClock(moved));
      expect(find.text(EventCount.exactly(moved)!), findsNothing);
      await show(tester, LargeClock(moved, showExact: true));
      expect(find.text(EventCount.exactly(moved)!), findsOneWidget);
      expect(find.text('years'), findsOneWidget);
    });

    testWidgets('everything fits 320 wide with text twice as large',
        (WidgetTester tester) async {
      for (final Brightness brightness in Brightness.values) {
        await show(
          tester,
          Column(
            children: <Widget>[
              LargeClock(
                  event(-1213,
                      title: 'The wedding anniversary of my grandparents',
                      unit: 'months',
                      isPinned: true),
                  showExact: true,
                  onTap: () {}),
              LargeClock(event(0), onTap: () {}),
              const DeskShelf.wide(),
              const LiveClock(scale: 1.4),
              ClockPair(ClockFace.streak(16, 0xFF0A6F6A), '📚', scale: 1.75),
              const DeskShelf.row(),
              CompactFlaps(ClockFace.of(event(0)), scale: 1.3),
              const DeskShelf.low(),
              for (final DeskEyes eyes in DeskEyes.values)
                ClockWithEyes(eyes, width: 104),
              HabitDays(color: 0xFFB24A00, today: now, done: const <bool>[
                true,
                false,
                true,
                true,
                false,
                true,
                false
              ]),
              HabitFlap(title: 'Read', emoji: '📚', isDone: true, onTap: () {}),
              HabitTick(
                  title: 'Read',
                  color: 0xFF0A6F6A,
                  isDone: false,
                  onTap: () {}),
              PlusFlap(label: 'Add an event', onTap: () {}),
            ],
          ),
          size: const Size(320, 2600),
          textScale: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(ClockWithEyes).first),
            const Size(104, 104 * 0.775));
      }
    });

    testWidgets('clocks stand on their shelf', (WidgetTester tester) async {
      await show(
          tester,
          DeskShelf.row(
              child: ClockPair(ClockFace.of(event(46)), '🌴', scale: 1.3)));
      final Rect shelf = tester.getRect(find.byType(DeskShelf));
      expect(shelf.width, 412 - 47);
      expect(tester.getRect(find.byType(SmallClock)).bottomLeft,
          shelf.bottomLeft - const Offset(0, 5.5));
    });

    testWidgets('names in a list have one edge', (WidgetTester tester) async {
      double? edge;
      for (final (int days, String emoji) in <(int, String)>[
        (0, '🌴'),
        (5, ''),
        (13376, '👨‍👩‍👧‍👦'),
      ]) {
        await show(
            tester,
            Row(children: <Widget>[
              ClockPair(ClockFace.of(event(days, emoji: emoji)), emoji),
            ]));
        final double width = tester.getSize(find.byType(ClockPair)).width;
        expect(width, edge ??= width);
      }
    });

    testWidgets('days have two letters where "Today" has no room',
        (WidgetTester tester) async {
      final Widget days = HabitDays(
          color: 0xFFB24A00,
          today: DateTime(2026, 12, 28),
          done: List<bool>.filled(7, false));
      await show(tester, days);
      for (final String word in <String>['Tue', 'Sun', 'Today']) {
        expect(find.text(word), findsOneWidget);
      }
      await show(tester, days, textScale: 2);
      for (final String word in <String>['Tu', 'Su', 'Mo']) {
        expect(find.text(word), findsOneWidget);
      }
      expect(find.text('Today'), findsNothing);
      await show(tester, days, size: const Size(900, 600));
      expect(tester.getSize(find.byType(HabitDays)).width, 480);
    });
  });

  group('screen readers', () {
    testWidgets('hear a clock as one button', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final EventModel goa = event(46, isPinned: true);
      int taps = 0;
      await show(tester, LargeClock(goa, onTap: () => taps++));
      final Finder button = find.bySemanticsLabel(
          'Goa trip, 46 days to go, ${longDate(eventDate(goa))}, '
          'Travel, pinned');
      expect(tester.getSemantics(button),
          isSemantics(isButton: true, hasTapAction: true, isHeader: false));
      expect(find.bySemanticsLabel('4'), findsNothing);
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Goa trip')));
      await tester.tap(button);
      expect(taps, 2);

      // On its own page it is the title.
      await show(tester, LargeClock(goa));
      expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^Goa trip'))),
          isSemantics(isButton: false, hasTapAction: false, isHeader: true));
      handle.dispose();
    });

    test('hear the exact count only where it is shown', () {
      final EventModel moved =
          event(-1213, title: 'Moved', category: 'Other', unit: 'years');
      expect(spokenEvent(moved),
          'Moved, 3 years since, ${longDate(eventDate(moved))}');
      expect(
          spokenEvent(moved, withExact: true),
          'Moved, 3 years since, ${EventCount.exactly(moved)}, '
          '${longDate(eventDate(moved))}');
      expect(spokenEvent(event(0)), startsWith('Goa trip, today, '));
    });

    testWidgets('hear habits as boxes to tick and the time as one label',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final List<String> taps = <String>[];
      await show(
        tester,
        Column(children: <Widget>[
          HabitFlap(
              title: 'Read',
              emoji: '📚',
              isDone: true,
              onTap: () => taps.add('flap')),
          HabitTick(
              title: 'Walk',
              color: 0xFFB24A00,
              isDone: false,
              onTap: () => taps.add('tick')),
          PlusFlap(label: 'Add an event', onTap: () => taps.add('plus')),
          LiveClock(now: () => DateTime(2026, 12, 28, 13, 33)),
        ]),
      );
      expect(
          tester.getSemantics(find.bySemanticsLabel('Read, done today')),
          isSemantics(
              hasCheckedState: true, isChecked: true, hasTapAction: true));
      expect(
          tester.getSemantics(find.bySemanticsLabel('Walk, done today')),
          isSemantics(
              hasCheckedState: true, isChecked: false, hasTapAction: true));
      expect(tester.getSemantics(find.bySemanticsLabel('Add an event')),
          isSemantics(isButton: true, hasTapAction: true));
      expect(tester.getSemantics(find.bySemanticsLabel('13:33')),
          isSemantics(label: '13:33', isLiveRegion: false));
      await tester.tap(find.byType(HabitFlap));
      await tester.tap(find.byType(HabitTick));
      await tester.tap(find.byType(PlusFlap));
      expect(taps, <String>['flap', 'tick', 'plus']);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('hear nothing of what is only a picture',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await show(
        tester,
        Column(children: <Widget>[
          ClockPair(ClockFace.of(event(46)), '🌴'),
          CompactFlaps(ClockFace.of(event(46))),
          const ClockWithEyes(DeskEyes.up, width: 84),
          HabitDays(
              color: 0xFFB24A00, today: now, done: List<bool>.filled(7, true)),
          const DeskShelf.row(),
        ]),
      );
      expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('keys show what has the focus, taps do not',
      (WidgetTester tester) async {
    Finder ring() => find.descendant(
        of: find.byType(DeskTap),
        matching: find.byWidgetPredicate((Widget w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).border?.top.width == 2));
    int taps = 0;
    await show(
        tester,
        DeskTap(
            onTap: () => taps++,
            radius: 10,
            child: const SizedBox.square(dimension: 50)));
    await tester.tap(find.byType(DeskTap));
    await tester.pumpAndSettle();
    expect(ring(), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(ring(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 2);
  });

  group('motion', () {
    /// While a flap falls, its digit is there twice or more.
    int count(String digit) => find.text(digit).evaluate().length;

    testWidgets('only the digits that change fall, one after the other',
        (WidgetTester tester) async {
      await show(tester, LargeClock(event(46)));
      expect(tester.hasRunningAnimations, isFalse);
      expect(<int>[count('4'), count('6')], <int>[1, 1]);

      await show(tester, LargeClock(event(47)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(count('4'), 1);
      expect(count('6'), 2, reason: 'the old one below, and falling');
      expect(count('7'), 1, reason: 'the new one behind');
      await tester.pump(const Duration(milliseconds: 100));
      expect(<int>[count('6'), count('7')], <int>[1, 2]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(<int>[count('6'), count('7')], <int>[0, 1]);
      expect(tester.hasRunningAnimations, isFalse);

      // The tens wait for 40 ms.
      await show(tester, LargeClock(event(38)));
      await tester.pump(const Duration(milliseconds: 290));
      expect(<int>[count('7'), count('8')], <int>[0, 1]);
      expect(count('3'), 2);
      await tester.pumpAndSettle();
      expect(<int>[count('4'), count('3')], <int>[0, 1]);
    });

    testWidgets('another event is there at once', (WidgetTester tester) async {
      await show(tester, LargeClock(event(46)));
      await show(tester, LargeClock(event(57, title: 'Rent')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(count('4') + count('6'), 0);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the time falls every minute', (WidgetTester tester) async {
      DateTime time = DateTime(2026, 12, 28, 13, 38, 50);
      await show(tester, LiveClock(now: () => time));
      expect(count('8'), 1);
      time = DateTime(2026, 12, 28, 13, 39);
      await tester.pump(const Duration(seconds: 9));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 60));
      expect(<int>[count('8'), count('9')], <int>[2, 1]);
      expect(count('1'), 1);
      await tester.pumpAndSettle();
      expect(<int>[count('8'), count('9')], <int>[0, 1]);
    });

    testWidgets('the eyes blink once', (WidgetTester tester) async {
      await show(tester, const ClockWithEyes(DeskEyes.straight, width: 88));
      await tester.pump(const Duration(milliseconds: 3900));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(minutes: 1));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('nothing moves if that is switched off',
        (WidgetTester tester) async {
      Widget page(int days) => Column(children: <Widget>[
            LargeClock(event(days)),
            const ClockWithEyes(DeskEyes.down, width: 88),
          ]);
      await show(tester, page(46), isStill: true);
      await show(tester, page(57), isStill: true);
      expect(<int>[count('4'), count('5'), count('7')], <int>[0, 1, 1]);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.hasRunningAnimations, isFalse);

      // Also in the middle of a movement.
      await show(tester, page(57));
      await show(tester, page(46));
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.hasRunningAnimations, isTrue);
      await show(tester, page(46), isStill: true);
      expect(<int>[count('4'), count('5'), count('6')], <int>[1, 0, 1]);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}

double _contrast(Color a, Color b) {
  final double x = a.computeLuminance() + 0.05;
  final double y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

TextStyle _body({TextStyle? textStyle}) =>
    (textStyle ?? const TextStyle()).copyWith(fontFamily: 'Desk');

/// The colours of the look around the clocks.
LookStyle _style(Brightness brightness) => brightness == Brightness.dark
    ? const LookStyle(
        ground: Color(0xFF151A1B),
        card: Color(0xFF1E2527),
        soft: Color(0xFF2A3335),
        ink: Color(0xFFEEF0ED),
        dim: Color(0xFFAAB6B6),
        line: Color(0xFF384446),
        accent: Color(0xFFBFDAD8),
        onAccent: Color(0xFF13282B),
        link: Color(0xFF7FC4D1),
        done: Color(0xFF5CC08A),
        onDone: Color(0xFF0E1A14),
        doneSoft: Color(0xFF1D3B2C),
        cardRadius: 10,
        buttonRadius: 10,
        heading: _body,
        body: _body,
      )
    : const LookStyle(
        ground: Color(0xFFF6F8F6),
        card: Color(0xFFFFFFFF),
        soft: Color(0xFFE4EBE8),
        ink: Color(0xFF1F2528),
        dim: Color(0xFF4B585B),
        line: Color(0xFFC6D0CD),
        accent: Color(0xFF23434A),
        onAccent: Color(0xFFFFFFFF),
        link: Color(0xFF17606E),
        done: Color(0xFF1F7A4D),
        onDone: Color(0xFFFFFFFF),
        doneSoft: Color(0xFFD3EADD),
        cardRadius: 10,
        buttonRadius: 10,
        heading: _body,
        body: _body,
      );
