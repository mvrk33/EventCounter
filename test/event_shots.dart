// Writes pictures of the page of an event and its sheets:
//   flutter test test/event_shots.dart --dart-define=OUT=C:/some/folder
// Others: --dart-define=LOOK=night, WIDTH, HEIGHT, TEXT (in percent), ONLY.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/money/money_link.dart';
import 'package:event_counter/features/money/money_provider.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'features/classic_app.dart';

class _Money extends MoneyLink {
  const _Money(this.state);

  final MoneyState state;

  @override
  Future<MoneyState> read() async => state;
}

void main() {
  const String out = String.fromEnvironment('OUT');
  const String only = String.fromEnvironment('ONLY');
  const int width = int.fromEnvironment('WIDTH', defaultValue: 390);
  const int height = int.fromEnvironment('HEIGHT', defaultValue: 844);
  const int textSize = int.fromEnvironment('TEXT', defaultValue: 100);
  final AppLook look = AppLook.values
      .byName(const String.fromEnvironment('LOOK', defaultValue: 'classic'));
  useClassicApp();

  testWidgets('shots of an event', (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    PaintingBinding.instance.imageCache
      ..maximumSize = 5000
      ..maximumSizeBytes = 1 << 30;
    await tester.runAsync(() async {
      Future<void> load(String family, String path) async {
        if (!File(path).existsSync()) return;
        await (FontLoader(family)
              ..addFont(Future<ByteData>.value(
                  File(path).readAsBytesSync().buffer.asByteData())))
            .load();
      }

      await load(
          'MaterialIcons',
          '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter'}/bin/cache/'
              'artifacts/material_fonts/materialicons-regular.otf');
      await load('Poppins', 'C:/Windows/Fonts/seguiemj.ttf');
      await Hive.box<dynamic>(HiveBoxes.settings)
          .put(lookSettingKey, look.name);
      final Box<EventModel> events = eventsBox;
      Future<void> put(String id, String title, String emoji, DateTime date,
              String category,
              [Map<String, dynamic> more = const <String, dynamic>{}]) =>
          events.put(
              id,
              EventModel.fromMap(<String, dynamic>{
                'id': id,
                'title': title,
                'emoji': emoji,
                'date': date,
                'category': category,
                'createdAt': DateTime(2025),
                'recurrence': 'yearly',
                'reminderDays': <int>[0, 1],
                ...more,
              }));
      final DateTime mum = inDays(6);
      await put("mum", "Mum's birthday", '🎂', DateTime(mum.year - 60, mum.month, mum.day),
          'Birthday', <String, dynamic>{
        'notes': 'Call Dad about the surprise.\n\n${'She likes roses. ' * 40}',
        'checklist': <String>['Order cake', 'Buy gift', 'Send invites'],
        'checklistDone': <String>['Order cake'],
      });
      await put('wedding', 'Our wedding', '💍', inDays(-997), 'Anniversary',
          <String, dynamic>{
        'mode': 'countup',
        'checklist': <String>['Order flowers', 'Book a table'],
      });
      await put('leap', "Ira's birthday", '🎂', DateTime(2004, 2, 29), 'Birthday');
      await put('trip', 'A long summer weekend in Copenhagen with the family',
          '✈️', inDays(72), 'Travel', <String, dynamic>{
        'recurrence': 'once',
        'isPinned': true,
      });
      await put('dad', 'Dad passed away', '🕯️', inDays(-2100), 'Other',
          <String, dynamic>{'mode': 'countup'});
    });
    tester.view
      ..physicalSize = const Size(width * 2, height * 2)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    Future<void> shoot(String name, String id, Brightness brightness,
        {String? openedAs, String? tap, double by = 0}) async {
      if (!name.contains(only)) return;
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(const SizedBox());
      await showApp(
        tester,
        ProviderScope(
          key: UniqueKey(),
          overrides: <Override>[
            moneyLinkProvider.overrideWithValue(_Money(MoneyState(
              isThere: true,
              shares: true,
              budgets: <MoneyBudget>[
                MoneyBudget(
                  id: 'b',
                  eventId: moneyIdOf(eventsBox.get('mum')!),
                  planned: '₹5,000',
                  spent: '₹1,800',
                  part: 0.36,
                ),
              ],
            ))),
            moneyProvider.overrideWith(MoneyNotifier.new),
          ],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: look.theme(brightness),
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(textSize / 100),
                    padding: const EdgeInsets.only(top: 40, bottom: 20)),
                child: child!,
              ),
              home: EventPage(id: id, openedAs: openedAs),
            ),
          ),
        ),
      );
      await ProviderScope.containerOf(tester.element(find.byType(EventPage)))
          .read(moneyProvider.notifier)
          .refresh();
      await tester.runAsync(() => loadFluent(<(String, double)>[
            for (final String name in fluentNames.values)
              for (final double size in <double>[32, 48, 64, 96, 128])
                (name, size),
          ], 2));
      await settleApp(tester);
      if (by > 0) {
        await tester.drag(find.byType(ListView).first, Offset(0, -by));
        await settleApp(tester);
      }
      if (tap != null) {
        await tester.tap(find.text(tap).last);
        await settleApp(tester);
        await settleApp(tester);
      }
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final ui.Image image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
        final ByteData? png =
            await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${look.name}-$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final Brightness b in <Brightness>[Brightness.light, Brightness.dark]) {
      final String as = b == Brightness.light ? '' : 'dark-';
      for (final String id in <String>['mum', 'wedding', 'leap', 'trip', 'dad']) {
        await shoot('$as$id', id, b);
      }
      await shoot('${as}wedding-below', 'wedding', b, by: 700);
      await shoot('${as}leap-below', 'leap', b, by: 700);
      await shoot('${as}wedding-money', 'wedding', b,
          tap: 'Plan money', openedAs: 'wedding#milestone:1000 days');
      await shoot('${as}mum-money', 'mum', b, tap: 'Plan money');
    }
    const Brightness light = Brightness.light;
    if (height >= 800 && textSize == 100) {
      await shoot('mum-notes', 'mum', light, tap: 'Notes');
      await shoot('mum-remind', 'mum', light, tap: 'Remind');
      await shoot('mum-checklist', 'mum', light, tap: 'Checklist');
      await shoot('dad-remind', 'dad', light, tap: 'Remind');
      if (look == AppLook.classic) {
        await shoot('mum-unit', 'mum', light, tap: 'days');
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
