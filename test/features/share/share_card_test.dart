import 'dart:ui' as ui;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/looks/views/scenery.dart';
import 'package:event_counter/features/share/collage.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/share/share_words.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'share_words_test.dart' show inDays, made, now;

const Map<Scene, String> _titles = <Scene, String>{
  Scene.balloon: 'Something',
  Scene.birthday: "Mum's birthday",
  Scene.flight: 'Trip to Paris',
  Scene.beach: 'Beach',
  Scene.concert: 'Concert',
  Scene.school: 'Exam',
  Scene.sport: 'Marathon',
  Scene.nature: 'Quit smoking',
  Scene.home: 'New home',
  Scene.love: 'Our wedding',
  Scene.work: 'Job interview',
  Scene.money: 'Salary',
  Scene.dog: 'Dog',
  Scene.cat: 'Cat',
  Scene.food: 'Dinner',
  Scene.winter: 'Christmas',
  Scene.fireworks: 'Diwali',
  Scene.road: 'New car',
  Scene.memorial: "Dad's death anniversary",
  Scene.hard: 'Surgery',
  Scene.romance: 'Our first date',
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final FontWeight weight in const <FontWeight>[
      FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, //
    ]) {
      GoogleFonts.poppins(fontWeight: weight);
    }
    await GoogleFonts.pendingFonts();
    for (final (String family, List<String> files)
        in const <(String, List<String>)>[
      ('CardSerif', <String>['BodoniModa-Medium', 'BodoniModa-MediumItalic']),
      ('CardRound', <String>['Baloo2-ExtraBold']),
      (
        'CardNarrow',
        <String>[
          'BarlowCondensed-SemiBold', 'BarlowCondensed-Bold', //
        ]
      ),
    ]) {
      final FontLoader loader = FontLoader(family);
      for (final String file in files) {
        loader.addFont(rootBundle.load('assets/card_fonts/$file.ttf'));
      }
      await loader.load();
    }
  });

  Future<void> show(WidgetTester tester, ShareCard card) async {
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
    final List<Rect> boxes = <Rect>[];
    for (final Element e in find.byType(FittingText).evaluate()) {
      final FittingText text = e.widget as FittingText;
      final Rect box = tester.getRect(find.byWidget(text));
      expect(
          card.contains(box.topLeft) && card.contains(box.bottomRight), isTrue,
          reason: '$what: ${text.text} at $box');
      final Rect inside = tester.getRect(find.descendant(
          of: find.byWidget(text), matching: find.byType(Text)));
      expect(inside.height, lessThanOrEqualTo(box.height + 1),
          reason: '$what: ${text.text}');
      boxes.add(inside);
    }
    for (final Element e in find.byType(BigNumber).evaluate()) {
      boxes.add(tester.getRect(find.byWidget(e.widget)));
    }
    for (int i = 0; i < boxes.length; i++) {
      for (int j = 0; j < i; j++) {
        final Rect both = boxes[i].intersect(boxes[j]);
        expect(both.width > 1 && both.height > 1, isFalse,
            reason: '$what: ${boxes[i]} over ${boxes[j]}');
      }
    }
  }

  testWidgets('every scene has a card in every style and both sizes',
      (WidgetTester tester) async {
    for (final Scene scene in Scene.values) {
      for (final int days in <int>[-1000, 0, 7]) {
        final ShareWords words =
            ShareWords.of(made(_titles[scene]!, inDays(days)), today: now);
        expect(Scene.of(made(_titles[scene]!, inDays(days))), scene);
        final List<ShareStyle> styles = ShareStyle.of(words);
        expect(styles.toSet(), hasLength(5));
        expect(
            styles.map((ShareStyle s) => s.label(words)).toSet(), hasLength(5));
        for (final ShareStyle style in styles) {
          for (final bool story in <bool>[false, true]) {
            await show(
                tester,
                ShareCard(
                    event: made(_titles[scene]!, inDays(days)),
                    words: words,
                    style: style,
                    isStory: story));
            check(tester, '$scene $days $style $story');
          }
        }
      }
    }
  });

  testWidgets('long names, other letters, emojis and five digits fit',
      (WidgetTester tester) async {
    for (final String title in <String>[
      'Our wedding', "Mum's birthday", 'Trip to Goa', 'Aarav born', //
      'Moved to Berlin', 'Concert',
    ]) {
      for (final String typed in <String>[
        'Lakshmi Venkateswaran-Papadopoulou & Christopher Montgomery-Smith Jr.',
        'Thiruvananthapuramkaranmarudeyum',
        'मीरा शर्मा & अर्जुन चतुर्वेदी',
        'లక్ష్మీ వెంకటేశ్వరరావు & శ్రీనివాస్',
        '👨‍👩‍👧‍👦 Meera 💍 & 🎉 Arjun 🥳',
      ]) {
        for (final int days in <int>[-12345, 12345]) {
          final ShareWords words = ShareWords.of(made(title, inDays(days)),
              today: now, typed: typed);
          for (final ShareStyle style in ShareStyle.of(words)) {
            await show(
                tester,
                ShareCard(
                    event: made(title, inDays(days)),
                    words: words,
                    style: style));
            check(tester, '$title $typed $days $style');
          }
        }
      }
    }
  });

  testWidgets('years, months and days fit in every style',
      (WidgetTester tester) async {
    for (final String title in _titles.values) {
      for (final int days in <int>[-4321, 4321]) {
        final ShareWords words = ShareWords.of(made(title, inDays(days)),
            today: now, countIn: CountIn.exact);
        for (final ShareStyle style in ShareStyle.of(words)) {
          await show(
              tester,
              ShareCard(
                  event: made(title, inDays(days)),
                  words: words,
                  style: style));
          check(tester, '$title $days $style');
        }
      }
    }
  });

  testWidgets('a collage has a place for each of two to six photos',
      (WidgetTester tester) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFF00FF00), BlendMode.src);
    final ui.Image image = recorder.endRecording().toImageSync(30, 40);
    for (final bool story in <bool>[false, true]) {
      for (final bool mark in <bool>[false, true]) {
        for (int count = 1; count <= mostPhotos; count++) {
          final (photos: List<Rect> photos, words: Rect words) =
              collageOf(count, isStory: story, hasMark: mark);
          expect(photos, hasLength(count));
          final Rect card = Offset.zero & ShareCard.sizeOf(isStory: story);
          final List<Rect> all = <Rect>[...photos, words];
          for (int i = 0; i < all.length; i++) {
            expect(card.expandToInclude(all[i]), card);
            for (int j = 0; j < i; j++) {
              final Rect both = all[i].deflate(0.1).intersect(all[j]);
              expect(both.width > 0 && both.height > 0, isFalse,
                  reason: '$count $i $j');
            }
          }
          // Nothing so flat or narrow that a face is cut off.
          for (final Rect photo in photos) {
            expect(photo.width / photo.height, inInclusiveRange(0.4, 2.1),
                reason: '$count $story');
          }
          await show(
              tester,
              ShareCard(
                  event: made('Our wedding', inDays(-1000)),
                  words: ShareWords.of(made('Our wedding', inDays(-1000)),
                      today: now,
                      typed: 'లక్ష్మీ వెంకటేశ్వరరావు & శ్రీనివాస్'),
                  style: ShareStyle.collage,
                  isStory: story,
                  hasMark: mark,
                  photos: List<ui.Image>.filled(count, image)));
          check(tester, '$count $story');
          expect(find.byType(CardPhoto), findsNWidgets(count));
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    image.dispose();
  });

  testWidgets('without photos there is scenery, and a quiet one for hard times',
      (WidgetTester tester) async {
    Iterable<Decor> seen() => tester
        .widgetList<DecorPicture>(find.byType(DecorPicture))
        .map((DecorPicture p) => p.decor);
    for (final (String title, bool isCalm) in const <(String, bool)>[
      ('Our wedding', false), ('Dad died', true), ('Surgery', true), //
    ]) {
      final EventModel e = made(title, inDays(-1000));
      await show(
          tester,
          ShareCard(
              event: e,
              words: ShareWords.of(e, today: now),
              style: ShareStyle.collage));
      expect(find.byType(ScenePhoto), findsNWidgets(5));
      if (isCalm) {
        expect(seen().toSet(), <Decor>{Decor.tree, Decor.cloud});
        expect(find.byType(FluentPicture), findsNothing);
      } else {
        expect(seen(), contains(Decor.arch));
      }
    }
  });

  testWidgets('screen readers hear the card, and only once',
      (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final ShareWords words =
        ShareWords.of(made('Quit smoking', inDays(-500)), today: now);
    await show(tester,
        ShareCard(event: made('Quit smoking', inDays(-500)), words: words));
    expect(
        find.bySemanticsLabel(RegExp('^Card: 500 days without a cigarette, '
            'One dot for every day since')),
        findsOneWidget);
    expect(find.bySemanticsLabel('Event Counter'), findsNothing);
    handle.dispose();
  });

  testWidgets('"Event Counter" can be left out', (WidgetTester tester) async {
    for (final String title in _titles.values) {
      final ShareWords words =
          ShareWords.of(made(title, inDays(7)), today: now);
      for (final ShareStyle style in ShareStyle.of(words)) {
        for (final bool on in <bool>[true, false]) {
          await show(
              tester,
              ShareCard(
                  event: made(title, inDays(7)),
                  words: words,
                  style: style,
                  hasMark: on));
          expect(
              find.text('Event Counter'), on ? findsOneWidget : findsNothing);
        }
      }
    }
  });

  test('zeros at the end become rings', () {
    expect(ringsIn('100'), ('1', 2));
    expect(ringsIn('1000'), ('1', 3));
    expect(ringsIn('500'), ('5', 2));
    expect(ringsIn('10000'), ('1', 4));
    expect(ringsIn('12000'), ('12', 3));
    expect(ringsIn('5'), isNull);
    expect(ringsIn('105'), isNull);
    expect(ringsIn('1050'), isNull);
    expect(ringsIn('Today'), isNull);
  });

  test('there are as many dots as days, and all are in their field', () async {
    const Size size = Size(936, 400);
    for (final int count in <int>[1, 2, 7, 8, 99, 500, 999, 1000]) {
      final (int columns, double cell) = dotGrid(size, count);
      final int rows = (count / columns).ceil();
      expect(columns * cell, lessThanOrEqualTo(size.width + 0.01));
      expect(rows * cell, lessThanOrEqualTo(size.height));
      // Still to be seen on a phone, where a card is a third as large.
      expect(cell, greaterThan(16));

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      paintDots(Canvas(recorder), Offset.zero & size, count,
          color: const Color(0xFFFFFFFF), last: const Color(0xFFFF0000));
      final ui.Image image = await recorder.endRecording().toImage(936, 400);
      final ByteData data = (await image.toByteData())!;
      int white = 0;
      int red = 0;
      for (int i = 0; i < count + 1; i++) {
        final int x = ((i % columns + 0.5) * cell).floor();
        final int y = ((i ~/ columns + 0.5) * cell).floor();
        if (y >= 400) continue;
        final int at = (y * 936 + x) * 4;
        if (data.getUint8(at + 3) == 0) continue;
        data.getUint8(at + 1) == 0 ? red++ : white++;
      }
      expect((white, red), (count - 1, 1));
    }
  });
}
