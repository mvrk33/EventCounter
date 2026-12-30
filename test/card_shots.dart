// Writes pictures of the scenery and the shared cards:
//   flutter test test/card_shots.dart --dart-define=OUT=C:/some/folder
// Only some of them: --dart-define=ONLY=scenery, or readme for its five cards
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/looks/views/scenery.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/share/share_words.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

const String out = String.fromEnvironment('OUT');
const String only = String.fromEnvironment('ONLY');

Future<void> shoot(WidgetTester tester, String name, Size size, Widget child,
    {double ratio = 1, Future<void> Function()? before}) async {
  if (!name.contains(only)) return;
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  final GlobalKey key = GlobalKey();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: RepaintBoundary(
        key: key,
        child: Material(
            child: DefaultTextStyle.merge(
                style: const TextStyle(
                    fontFamilyFallback: <String>['Phone', 'Poppins']),
                child: child))),
  ));
  if (before != null) {
    await before();
    await tester.pump();
  }
  await tester.runAsync(() async {
    await loadFluent(<(String, double)>[
      for (final FluentPicture p
          in tester.widgetList<FluentPicture>(find.byType(FluentPicture)))
        (p.name, p.size),
    ], 1);
    await GoogleFonts.pendingFonts();
  });
  await tester.pump();
  await tester.runAsync(() async {
    final ui.Image image =
        await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImage(pixelRatio: ratio);
    final ByteData data =
        (await image.toByteData(format: ui.ImageByteFormat.png))!;
    File('$out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data.buffer.asUint8List());
  });
}

/// The fonts of the cards, and one with the letters of a phone.
Future<void> loadCardFonts() async {
  Future<void> load(String family, List<String> files) async {
    final FontLoader loader = FontLoader(family);
    for (final String file in files) {
      if (!File(file).existsSync()) continue;
      final Uint8List bytes = File(file).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(bytes.buffer.asByteData()));
    }
    await loader.load();
  }

  // A phone finds its own letters; here a font has to have them.
  await load('Phone', <String>['C:/Windows/Fonts/Nirmala.ttc']);
  await load('Phone', <String>['C:/Windows/Fonts/Nirmala.ttf']);
  await load('Poppins', <String>['C:/Windows/Fonts/seguiemj.ttf']);
  const String cards = 'assets/card_fonts';
  await load('CardSerif', <String>[
    '$cards/BodoniModa-Medium.ttf', '$cards/BodoniModa-MediumItalic.ttf', //
  ]);
  await load('CardRound', <String>['$cards/Baloo2-ExtraBold.ttf']);
  await load('CardNarrow', <String>[
    '$cards/BarlowCondensed-SemiBold.ttf', '$cards/BarlowCondensed-Bold.ttf', //
  ]);
}

EventModel cardEvent(String title, DateTime date,
        {String category = 'Other',
        String emoji = '',
        EventMode mode = EventMode.countdown,
        EventRecurrence recurrence = EventRecurrence.once,
        DateTime? createdAt}) =>
    EventModel(
      id: title,
      title: title,
      date: date,
      category: category,
      color: 0xFF2196F3,
      emoji: emoji,
      notes: '',
      mode: mode,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      createdAt: createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
      recurrence: recurrence,
    );

void main() {
  setUpAll(loadCardFonts);

  final DateTime now = DateTime.now();
  DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
  final Map<String, (EventModel, String?)> events =
      <String, (EventModel, String?)>{
    'wedding1000': (
      cardEvent('Meera and Arjun wedding', inDays(-1000), emoji: '💍'),
      null
    ),
    'wedding100': (cardEvent('Our wedding', inDays(-100)), 'Meera & Arjun'),
    'wedding500': (cardEvent('Our wedding', inDays(-500)), null),
    'wedding1234': (cardEvent('Our wedding', inDays(-1234)), 'मीरा & अर्जुन'),
    'wedding10000': (
      cardEvent('Our wedding', inDays(-10000)),
      'Lakshmi Venkateswaran & Christopher Montgomery'
    ),
    'weddingahead': (cardEvent('Our wedding', inDays(3)), null),
    'weddingtoday': (cardEvent('Meera & Arjun wedding', inDays(0)), null),
    'birthday60': (
      cardEvent("Mum's birthday",
          DateTime(now.year + (now.month == 12 ? 1 : 0) - 60, 1, 5),
          recurrence: EventRecurrence.yearly),
      null
    ),
    'birthday7': (
      cardEvent("Mum's birthday", inDays(7),
          recurrence: EventRecurrence.yearly),
      null
    ),
    'birthdaytoday': (cardEvent("Ravi's birthday", inDays(0)), null),
    'birthday10000': (
      cardEvent("Ravi's birthday", inDays(-10000),
          mode: EventMode.countup, recurrence: EventRecurrence.yearly),
      null
    ),
    'tripgoa': (cardEvent('Trip to Goa', inDays(7)), 'Anu and Ravi'),
    'trip': (cardEvent('San Francisco trip', inDays(123)), null),
    'triplong': (
      cardEvent('Flight to Thiruvananthapuram', inDays(12345)),
      'Alexandria Papadopoulou and the whole family'
    ),
    'smoke500': (cardEvent('Quit smoking', inDays(-500)), null),
    'dots1000': (cardEvent('First day at the job', inDays(-1000)), null),
    'dots12000': (cardEvent('Moved to Berlin', inDays(-12000)), null),
    'dots3': (cardEvent('Started running', inDays(-3)), null),
    'baby100': (cardEvent('Aarav born', inDays(-100)), null),
    'baby37': (cardEvent('Aarav was born', inDays(-37)), 'ఆరవ్ 👶'),
    'baby1000': (cardEvent('Birth of Aarav', inDays(-1000)), null),
    'baby500': (cardEvent('Birth of Aarav', inDays(-500)), null),
  };
  // What is about a death or another hard time.
  final List<EventModel> calm = <EventModel>[
    cardEvent("Dad's death anniversary",
        DateTime(now.year - 12, now.month, now.day + 5),
        category: 'Anniversary',
        emoji: '❤️',
        recurrence: EventRecurrence.yearly),
    cardEvent('Grandpa died', inDays(-4000),
        category: 'Milestone', emoji: '🎉', mode: EventMode.countup),
    cardEvent('Divorce', inDays(-100),
        category: 'Anniversary', emoji: '💍', mode: EventMode.countup),
  ];
  for (final Brightness brightness in Brightness.values) {
    for (final AppLook look in AppLook.values) {
      testWidgets('calm', (WidgetTester tester) async {
        final QuietViews views = look.views as QuietViews;
        await shoot(
          tester,
          'calm-${look.name}-${brightness.name}',
          const Size(1200, 640),
          ProviderScope(
            child: Theme(
              data: look.theme(brightness),
              child: MediaQuery(
                data: const MediaQueryData(size: Size(390, 844)),
                child: Builder(
                  builder: (BuildContext context) => ColoredBox(
                    color: LookStyle.of(context).ground,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final EventModel e in calm)
                          SizedBox(
                            width: 400,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                views.star(
                                  context,
                                  QuietStar(
                                    art: views.art(context, e),
                                    event: e,
                                    title: e.title,
                                    text: longDate(eventDate(e)),
                                    scale: starScale(context, sides: 32),
                                  ),
                                ),
                                views.eventRow(context, e, () {}),
                                for (final Milestone m in milestonesOf(e, now))
                                  views.eventRow(
                                      context, milestoneEvent(e, m), () {}),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      });
    }
  }
  testWidgets('calm', (WidgetTester tester) async {
    await shoot(
      tester,
      'calm-shared',
      const Size(1460, 1360),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          for (final EventModel e in calm)
            for (final ShareStyle style
                in ShareStyle.of(ShareWords.of(e, today: now)))
              SizedBox(
                width: 355,
                height: 444,
                child: FittedBox(
                  child: ShareCard(
                      event: e,
                      words: ShareWords.of(e, today: now),
                      style: style),
                ),
              ),
        ],
      ),
    );
  });
  for (final bool story in <bool>[false, true]) {
    testWidgets('cards', (WidgetTester tester) async {
      Future<void> sheet(String name, List<Widget> cards) async {
        final Size one = ShareCard.sizeOf(isStory: story) / 2.4;
        await shoot(
            tester,
            '$name${story ? '-story' : ''}',
            Size(one.width * 4 + 50,
                (one.height + 10) * (cards.length / 4).ceil()),
            Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
              for (final Widget card in cards)
                SizedBox.fromSize(size: one, child: FittedBox(child: card)),
            ]));
      }

      ShareCard card(EventModel event, String? typed,
              [ShareStyle style = ShareStyle.own]) =>
          ShareCard(
              event: event,
              words: ShareWords.of(event, today: now, typed: typed),
              style: style,
              isStory: story);
      final List<Widget> own = <Widget>[
        for (final (EventModel e, String? typed) in events.values)
          card(e, typed),
      ];
      for (int i = 0; i < own.length; i += 8) {
        await sheet('cards-own$i', own.skip(i).take(8).toList());
      }
      await sheet('cards-styles', <Widget>[
        for (final String name in <String>[
          'wedding1000',
          'birthday60',
          'smoke500'
        ])
          for (final ShareStyle style
              in ShareStyle.of(ShareWords.of(events[name]!.$1, today: now))
                  .skip(1))
            card(events[name]!.$1, null, style),
      ]);
      final List<Widget> scenes = <Widget>[
        for (final (String title, String category, int day)
            in const <(String, String, int)>[
          ('Alex concert', '', 12),
          ('Final exam', '', 5),
          ('City marathon', '', 40),
          ('Hiking in spring 🌸', '', 0),
          ('Moving to the new house', '', 44),
          ('Job interview', '', 1),
          ('Salary', '', 9),
          ('Vet for Bruno', '', 2),
          ('Kitty comes home', '', 3),
          ('Dinner with Priya', '', 0),
          ('Christmas', '', 200),
          ('Diwali', '', 300),
          ('Pick up the new car', '', 15),
          ('Something quite long that nobody would write on a card', '', 12345),
          ('Beach', '', 8),
          ('Dentist', '', -8),
        ])
          card(cardEvent(title, inDays(day), category: category), null),
      ];
      for (int i = 0; i < scenes.length; i += 8) {
        await sheet('cards-scenes$i', scenes.skip(i).take(8).toList());
      }
    });
  }
  // Those in the README: --dart-define=ONLY=readme
  for (final (String name, String event, String? typed)
      in const <(String, String, String?)>[
    ('wedding', 'wedding1000', 'Meera & Arjun'),
    ('birthday', 'birthday60', null),
    ('trip', 'tripgoa', 'Anu and Ravi'),
    ('days', 'smoke500', null),
    ('baby', 'baby100', null),
  ]) {
    testWidgets('readme', (WidgetTester tester) async {
      final EventModel e = events[event]!.$1;
      final Size one = ShareCard.sizeOf(isStory: false) / 2;
      await shoot(
          tester,
          'readme-card-$name',
          one,
          FittedBox(
              child: ShareCard(
                  event: e,
                  words: ShareWords.of(e, today: now, typed: typed),
                  style: ShareStyle.own)));
    });
  }
  for (final bool night in <bool>[false, true]) {
    final Brightness brightness = night ? Brightness.dark : Brightness.light;
    for (final (String name, Size size, double text)
        in const <(String, Size, double)>[
      ('phone', Size(412, 915), 1),
      ('small', Size(320, 640), 1),
      ('large-text', Size(320, 1700), 2),
    ]) {
      testWidgets('page', (WidgetTester tester) async {
        await shoot(
            tester,
            'page-$name-${brightness.name}',
            size,
            Theme(
              data: AppLook.classic.theme(brightness),
              child: MediaQuery(
                data: MediaQueryData(
                    size: size, textScaler: TextScaler.linear(text)),
                child: SharePage(
                    event: cardEvent(
                        name == 'large-text' ? 'Trip to Goa' : 'Our wedding',
                        inDays(name == 'large-text' ? 7 : -1000))),
              ),
            ),
            ratio: 2);
      });
    }
    testWidgets('scenery', (WidgetTester tester) async {
      Widget card(Scene scene, Size size, List<Rect> words, bool centred) =>
          Stack(children: <Widget>[
            SceneryBackdrop(Scenery(
                SceneArt.empty(brightness, scene: scene), size,
                words: words, isCentred: centred)),
            for (final Rect r in words)
              Positioned.fromRect(
                  rect: r, child: const ColoredBox(color: Color(0x33FFFFFF))),
          ]);
      await shoot(
          tester,
          'scenery-app-${brightness.name}',
          const Size(1480, 1330),
          Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
            for (final Scene scene in Scene.values)
              card(
                  scene,
                  const Size(360, 255),
                  <Rect>[
                    Rect.fromLTWH(21, 40, scene.index.isEven ? 60 : 130, 118),
                    const Rect.fromLTWH(21, 196, 170, 48),
                  ],
                  false),
          ]));
      await shoot(
          tester,
          'scenery-centred-${brightness.name}',
          const Size(2220, 1400),
          Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
            for (final Scene scene in Scene.values)
              card(scene, const Size(360, 450),
                  <Rect>[const Rect.fromLTWH(24, 40, 312, 190)], true),
          ]));
    });
  }
}
