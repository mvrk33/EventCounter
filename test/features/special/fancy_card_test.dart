import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/special/fancy.dart';
import 'package:event_counter/features/special/widgets/fancy_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'fancy_events.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final FontWeight weight in const <FontWeight>[
      FontWeight.w400, FontWeight.w600, FontWeight.w700, //
    ]) {
      GoogleFonts.poppins(fontWeight: weight);
    }
    await GoogleFonts.pendingFonts();
    final FontLoader loader = FontLoader('CardSerif');
    for (final String file in <String>['Medium', 'MediumItalic']) {
      loader.addFont(rootBundle.load('assets/card_fonts/BodoniModa-$file.ttf'));
    }
    await loader.load();
  });

  Future<void> show(WidgetTester tester, FancyCard card) async {
    tester.view
      ..physicalSize = ShareCard.sizeOf(isStory: card.isStory)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      // It has to look the same whatever the size of text on this phone.
      builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!),
      home: card,
    ));
  }

  /// Every text is whole, in its box and on the card, and none is over another.
  void check(WidgetTester tester, String what) {
    expect(tester.takeException(), isNull, reason: what);
    final Rect card = Offset.zero & tester.view.physicalSize;
    final List<(String, Rect)> seen = <(String, Rect)>[];
    for (final Element e in find.byType(FittingText).evaluate()) {
      final FittingText text = e.widget as FittingText;
      final Finder letters = find.descendant(
          of: find.byWidget(text), matching: find.byType(RichText));
      final Rect box = tester.getRect(find.byWidget(text));
      final Rect inside = tester.getRect(letters);
      expect(
          card.contains(inside.topLeft) && card.contains(inside.bottomRight),
          isTrue,
          reason: '$what: ${text.text} at $inside');
      expect(inside.height, lessThanOrEqualTo(box.height + 1),
          reason: '$what: ${text.text}');
      if (text.text.isNotEmpty) seen.add((text.text, inside));
    }
    for (int i = 0; i < seen.length; i++) {
      for (int j = 0; j < i; j++) {
        final Rect both = seen[i].$2.intersect(seen[j].$2);
        // Lines may touch, as there is room above and below the letters.
        expect(both.width > 1 && both.height > 6, isFalse,
            reason: '$what: ${seen[i]} over ${seen[j]}');
      }
    }
  }

  test('there is one of every kind', () {
    expect(<FancyKind>{for (final (Fancy f, _) in fancyCards()) f.kind},
        FancyKind.values.toSet());
  });

  testWidgets('every card fits in both sizes, also with long names',
      (WidgetTester tester) async {
    for (final (Fancy fancy, EventModel event) in fancyCards()) {
      for (final bool isStory in <bool>[false, true]) {
        for (final String? names in <String?>[
          null,
          'Al',
          'Lakshmi Venkateswaran & Christopher Montgomery-Featherstonehaugh',
          'లక్ష్మీ వెంకటేశ్వరన్ & క్రిస్టోఫర్',
          'अनन्या त्रिपाठी और कृष्णमूर्ति',
        ]) {
          await show(
              tester,
              FancyCard(
                  fancy: fancy,
                  event: event,
                  isStory: isStory,
                  names: names,
                  today: fancyToday));
          check(tester, '${fancy.kind} $isStory $names');
        }
      }
    }
  });

  testWidgets('the words are right for a day long ago and one to come',
      (WidgetTester tester) async {
    String label(EventModel event, FancyKind kind, {DateTime? today}) =>
        FancyCard(
                fancy: fancyOf(event, today: today ?? fancyToday)
                    .firstWhere((Fancy f) => f.kind == kind),
                event: event,
                today: today ?? fancyToday)
            .label;
    expect(label(fancyEvent('Our house', DateTime(1912, 12, 12)),
            FancyKind.sameNumbers),
        allOf(contains('114 years'), contains('since 12 December 1912')));
    expect(
        label(fancyEvent('Party', DateTime(2033, 3, 3)), FancyKind.dayIsMonth),
        allOf(contains('days to go'), isNot(contains('married'))));
    // 1900 was no leap year.
    expect(
        label(
            fancyEvent('Birth of Rosa', DateTime(1896, 2, 29)),
            FancyKind.leapDay,
            today: DateTime(1904, 2, 29)),
        contains('Rosa, real birthday number 1 today'));
    expect(
        label(
            fancyEvent("Ira's birthday", DateTime(2004, 2, 29),
                recurrence: EventRecurrence.yearly),
            FancyKind.leapDay),
        contains('Ira, real birthday number 6 in 2028'));
    // Nobody knows in which year Ira was born.
    expect(
        label(
            fancyEvent("Ira's birthday", DateTime(2028, 2, 29),
                recurrence: EventRecurrence.yearly),
            FancyKind.leapDay),
        isNot(contains('real')));
    expect(label(fancyEvent('Our wedding', DateTime(2024, 4, 4)),
            FancyKind.dayIsMonth),
        contains('2 years married'));
    // On the page of a milestone it says that one.
    final EventModel ours = fancyEvent('Our wedding', DateTime(2024, 4, 4));
    expect(
        FancyCard(
                fancy: fancyOf(ours, today: fancyToday)
                    .firstWhere((Fancy f) => f.kind == FancyKind.dayIsMonth),
                event: ours,
                reached: '1000 days',
                today: fancyToday)
            .label,
        allOf(contains('1000 days married'), isNot(contains('2 years'))));
    expect(
        label(
            milestoneEvent(fancyEvent('Our wedding', DateTime(2021, 7, 9)),
                (label: '1000 days', day: DateTime(2024, 4, 4))),
            FancyKind.dayIsMonth),
        allOf(contains('1000 days married'), isNot(contains('1000 days: '))));
  });

  group('the moving card', () {
    final (Fancy fancy, EventModel event) = fancyCards().first;

    Future<void> pump(WidgetTester tester,
        {bool isStill = false, double above = 0, FancyKind? kind}) async {
      final (Fancy, EventModel) shown = kind == null
          ? (fancy, event)
          : fancyCards().firstWhere(
              ((Fancy, EventModel) c) => c.$1.kind == kind);
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (BuildContext context, Widget? child) => MediaQuery(
            data:
                MediaQuery.of(context).copyWith(disableAnimations: isStill),
            child: child!),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: <Widget>[
              SizedBox(height: above),
              Padding(
                padding: const EdgeInsets.all(16),
                child: MovingFancyCard(fancy: shown.$1, event: shown.$2),
              ),
              const SizedBox(height: 1000),
            ]),
          ),
        ),
      ));
    }

    double progress(WidgetTester tester) =>
        tester.widget<FancyCard>(find.byType(FancyCard)).progress!.value;

    testWidgets('moves once, and again on a tap', (WidgetTester tester) async {
      await pump(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(progress(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(progress(tester), 1);
      await tester.tap(find.byType(MovingFancyCard));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(progress(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
    });

    testWidgets('waits until it is seen', (WidgetTester tester) async {
      await pump(tester, above: 900);
      await tester.pump(const Duration(seconds: 3));
      expect(progress(tester), 0);
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -700));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(progress(tester), greaterThan(0));
      await tester.pumpAndSettle();
      expect(progress(tester), 1);
    });

    testWidgets('stands still where the phone asks for that',
        (WidgetTester tester) async {
      await pump(tester, isStill: true);
      expect(progress(tester), 1);
      await tester.tap(find.byType(MovingFancyCard));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(progress(tester), 1);
    });

    testWidgets('no kind fails on its way', (WidgetTester tester) async {
      for (final FancyKind kind in FancyKind.values) {
        await tester.pumpWidget(const SizedBox());
        await pump(tester, kind: kind);
        for (int i = 0; i < 28; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull, reason: kind.name);
        }
        expect(tester.hasRunningAnimations, isFalse);
      }
    });

    testWidgets('is read out and can be played again',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pump(tester);
      expect(
          find.bySemanticsLabel(
              RegExp('^Card: It exists only every four years.*Ira')),
          findsOneWidget);
      await tester.pumpAndSettle();
      handle.dispose();
    });
  });
}
