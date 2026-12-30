// Writes pictures of the cards with photos, the page of a milestone and the page
// for sharing:
//   flutter test test/share_shots.dart --dart-define=OUT=C:/some/folder
// Only some of them: --dart-define=ONLY=milestone
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:event_counter/features/money/money_link.dart';
import 'package:event_counter/features/money/money_provider.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/share/share_photo.dart';
import 'package:event_counter/features/share/share_store.dart';
import 'package:event_counter/features/share/share_words.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'features/classic_app.dart';
import 'card_shots.dart' show cardEvent, loadCardFonts, shoot;

/// A picture with somebody on it, to see what is cut off. Every second one is
/// taken sideways.
ui.Image testPhoto(int i) {
  final bool isWide = i.isOdd;
  final Size size = isWide ? const Size(1200, 900) : const Size(900, 1200);
  final Color color = HSLColor.fromAHSL(1, i * 55 % 360, 0.45, 0.62).toColor();
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height),
            <Color>[Color.lerp(color, Colors.white, 0.6)!, color]));
  for (int person = 0; person < 1 + i % 3; person++) {
    final Offset face = Offset(
        size.width * (person + 1) / (2 + i % 3), size.height * 0.4);
    canvas
      ..drawOval(
          Rect.fromCenter(
              center: face.translate(0, 430), width: 330, height: 640),
          Paint()..color = Color.lerp(color, Colors.black, 0.5)!)
      ..drawCircle(face, 100, Paint()..color = const Color(0xFFB9805A))
      ..drawArc(Rect.fromCircle(center: face, radius: 50), 0.3, math.pi - 0.6,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9);
  }
  return recorder
      .endRecording()
      .toImageSync(size.width.toInt(), size.height.toInt());
}

class _Money extends MoneyNotifier {
  @override
  MoneyState build() => const MoneyState(isThere: true);
}

void main() {
  setUpAll(() async {
    await loadCardFonts();
    // A phone finds the letters of India for every font.
    for (final (String family, String path) in <(String, String)>[
      ('Poppins', 'C:/Windows/Fonts/Nirmala.ttc'),
      ('Poppins', 'C:/Windows/Fonts/Nirmala.ttf'),
      (
        'MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter'}'
            '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
      ),
    ]) {
      if (!File(path).existsSync()) continue;
      final ByteData data =
          ByteData.sublistView(File(path).readAsBytesSync());
      await (FontLoader(family)..addFont(Future<ByteData>.value(data))).load();
    }
  });
  useClassicApp();

  final DateTime now = DateTime.now();
  DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
  final Map<String, (EventModel, String?)> events =
      <String, (EventModel, String?)>{
    'wedding': (cardEvent('Our wedding', inDays(-1000)), 'Meera & Arjun'),
    'birthday': (
      cardEvent("Mum's birthday", inDays(7),
          recurrence: EventRecurrence.yearly),
      null
    ),
    'trip': (cardEvent('Trip to Goa', inDays(72)), 'Anu and Ravi'),
    'date': (cardEvent('Our first date', inDays(-1234)), null),
    'memorial': (
      cardEvent('Grandpa died', inDays(-4000), mode: EventMode.countup),
      null
    ),
    'telugu': (
      cardEvent('Our wedding', inDays(-12345)),
      'లక్ష్మీ వెంకటేశ్వరరావు & శ్రీనివాస్ సుబ్రహ్మణ్యం'
    ),
    'hindi': (cardEvent('Our wedding', inDays(-2)), 'मीरा शर्मा & अर्जुन चतुर्वेदी'),
    'long': (
      cardEvent('Our wedding', inDays(-10000)),
      'Lakshmi Venkateswaran & Christopher Montgomery-Smith'
    ),
  };
  for (final MapEntry<String, (EventModel, String?)> e in events.entries) {
    testWidgets('cards of ${e.key}', (WidgetTester tester) async {
      final List<ui.Image> photos = <ui.Image>[
        for (int i = 0; i < 6; i++) testPhoto(i),
      ];
      for (final bool story in <bool>[false, true]) {
        final Size one = ShareCard.sizeOf(isStory: story) / 3;
        ShareCard card(ShareStyle style, int count, [CountIn? countIn]) =>
            ShareCard(
                event: e.value.$1,
                words: ShareWords.of(e.value.$1,
                    today: now, typed: e.value.$2, countIn: countIn),
                style: style,
                isStory: story,
                photos: photos.take(count).toList());
        await shoot(
            tester,
            'styles-${e.key}${story ? '-story' : ''}',
            Size(one.width * 7 + 60, one.height * 2 + 10),
            Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
              for (final Widget w in <Widget>[
                for (int i = 0; i <= 6; i++) card(ShareStyle.collage, i),
                card(ShareStyle.own, 0),
                card(ShareStyle.own, 0, CountIn.years),
                card(ShareStyle.own, 0, CountIn.exact),
                card(ShareStyle.photo, 0),
                card(ShareStyle.photo, 1),
                card(
                    ShareStyle.of(ShareWords.of(e.value.$1, today: now))[3], 0),
                card(ShareStyle.simple, 0, CountIn.exact),
              ])
                SizedBox.fromSize(size: one, child: FittedBox(child: w)),
            ]));
      }
      await tester.pumpWidget(const SizedBox());
      for (final ui.Image photo in photos) {
        photo.dispose();
      }
    });
  }

  final EventModel wedding = cardEvent('Our wedding', inDays(-997),
          mode: EventMode.countup)
      .copyWith(id: 'w', reminderDays: const <int>[0]);
  final EventModel loss = cardEvent('Grandpa died', inDays(-1000),
          mode: EventMode.countup)
      .copyWith(id: 'l');
  // With special cards, and a long name.
  final EventModel fancy = cardEvent(
          'Our wedding in the old town hall of Copenhagen',
          DateTime(2024, 4, 4),
          mode: EventMode.countup)
      .copyWith(id: 'f');
  final List<EventModel> all = <EventModel>[wedding, loss, fancy];
  for (final (String name, Size size, double text, AppLook look, bool isDark)
      in <(String, Size, double, AppLook, bool)>[
    ('phone', const Size(390, 860), 1, AppLook.classic, false),
    ('dark', const Size(390, 860), 1, AppLook.classic, true),
    ('small', const Size(320, 640), 1, AppLook.classic, false),
    ('large-text', const Size(320, 1500), 2, AppLook.classic, false),
    ('tablet', const Size(900, 1200), 1, AppLook.classic, false),
    for (final AppLook look in AppLook.values.skip(1))
      (look.name, const Size(390, 860), 1, look, false),
  ]) {
    testWidgets('pages $name', (WidgetTester tester) async {
      for (final EventModel e in all) {
        await eventsBox.put(e.id, e);
      }
      await const ShareStore().setWords('w', 'Meera & Arjun');
      Future<void> page(String title, Widget page,
          {ShareStyle? style, bool special = false}) async {
        await const ShareStore().save(
            style: (style ?? ShareStyle.own).name, isStory: false, hasMark: true);
        await shoot(
            tester,
            '$title-$name',
            size,
            ProviderScope(
              overrides: <Override>[
                authServiceProvider.overrideWithValue(auth),
                syncServiceProvider.overrideWithValue(sync),
                notificationServiceProvider.overrideWithValue(notifications),
                moneyProvider.overrideWith(_Money.new),
              ],
              child: Theme(
                data:
                    look.theme(isDark ? Brightness.dark : Brightness.light),
                child: MediaQuery(
                  data: MediaQueryData(
                      size: size,
                      disableAnimations: true,
                      textScaler: TextScaler.linear(text)),
                  child: Navigator(
                    key: UniqueKey(),
                    onDidRemovePage: (_) {},
                    pages: <Page<void>>[
                      const MaterialPage<void>(child: SizedBox()),
                      MaterialPage<void>(child: page),
                    ],
                  ),
                ),
              ),
            ),
            before: !special
                ? null
                : () => tester.tap(find.bySemanticsLabel('Style: Special')),
            ratio: 2);
      }

      await page('milestone', const MilestonePage(eventId: 'w', label: '1000 days'));
      await page('share', SharePage(event: wedding));
      await Hive.box<dynamic>(HiveBoxes.settings).put('count_in', 'exact');
      await page(
          'milestone-fancy', const MilestonePage(eventId: 'f', label: '1234 days'),
          special: true);
      await Hive.box<dynamic>(HiveBoxes.settings).delete('count_in');
      DateHelpers.countIn = CountIn.days;
      if (name != 'phone' && name != 'large-text' && name != 'dark') {
        return closeApp(tester);
      }
      await page(
          'milestone-reached', const MilestonePage(eventId: 'w', label: '500 days'));
      await page(
          'milestone-loss', const MilestonePage(eventId: 'l', label: '3 years'));
      await page('milestone-gone', const MilestonePage(eventId: 'w', label: 'x'));
      for (final int count in <int>[0, 4]) {
        final EventPhotos photos = EventPhotos.open('w')
          ..add(<ui.Image>[for (int i = 0; i < count; i++) testPhoto(i)]);
        await const ShareStore().save(
            style: ShareStyle.collage.name, isStory: false, hasMark: true);
        await page('share-photos$count', SharePage(event: wedding),
            style: count == 0 ? ShareStyle.photo : ShareStyle.collage);
        await tester.pumpWidget(const SizedBox());
        photos.close();
      }
      await closeApp(tester);
    });
  }
}
