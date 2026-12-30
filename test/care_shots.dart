// Writes pictures of everything about reminders:
// flutter test test/care_shots.dart --dart-define=OUT=C:/some/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/pages/care_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/settings/screens/notification_times_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'core/fake_devices.dart';
import 'features/classic_app.dart';

const String _out = String.fromEnvironment('OUT');

class _Phone extends TestNotifications {
  _Phone({this.isAllowed = true});

  final bool isAllowed;

  @override
  int? get habitReminderMinute => 20 * 60;

  @override
  Future<bool> hasNotificationPermission() async => isAllowed;
}

void main() {
  useClassicApp();

  testWidgets('pictures', (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    DateTime day(int by) => DateTime(now.year, now.month, now.day + by);
    final Directory out = Directory(_out)..createSync(recursive: true);
    await tester.runAsync(() async {
      final Directory fonts = Directory(
          '${File(Platform.resolvedExecutable).parent.parent.parent.parent.path}'
          '/artifacts/material_fonts');
      for (final (String family, String file) in <(String, String)>[
        ('Roboto', 'roboto-regular.ttf'),
        ('MaterialIcons', 'materialicons-regular.otf'),
      ]) {
        final File font = (fonts.existsSync()
                ? fonts
                : Directory('C:/flutter/bin/cache/artifacts/material_fonts'))
            .listSync()
            .whereType<File>()
            .firstWhere((File f) => f.path.toLowerCase().endsWith(file));
        await (FontLoader(family)
              ..addFont(font
                  .readAsBytes()
                  .then((Uint8List b) => b.buffer.asByteData())))
            .load();
      }
    });
    Future<void> fill() async {
      for (final (int i, (String id, String emoji, int color)) in const <(
        String,
        String,
        int
      )>[
        ('Dog', '🐶', 0xFF7A4B2E),
        ('Health', '🩺', 0xFF26752B),
        ('Home', '🏠', 0xFF1F2F86),
      ].indexed) {
        await foldersBox.put(
            id,
            folder(id, name: id)
                .copyWith(emoji: emoji, color: color, order: i));
      }
      CareTask task(String title, String emoji, int color, String of, int every,
              CareUnit unit, int start,
              {CareFrom from = CareFrom.done,
              List<int> times = const <int>[]}) =>
          careTask(title,
                  title: title,
                  folderId: of,
                  every: every,
                  unit: unit,
                  from: from)
              .copyWith(
                  emoji: emoji, color: color, start: day(start), times: times);
      for (final CareTask t in <CareTask>[
        task("Cut Bruno's nails", '✂️', 0xFF7A4B2E, 'Dog', 3, CareUnit.weeks,
            -3),
        task('Water the plants', '🌱', 0xFF0F7A55, '', 1, CareUnit.weeks, 0),
        task('Blood pressure tablets', '💊', 0xFFA92440, 'Health', 1,
            CareUnit.days, 0,
            from: CareFrom.plan,
            times: <int>[(now.hour * 60 + now.minute - 5).clamp(0, 1439)]),
        task('Eye drops', '💧', 0xFF2F68CE, 'Health', 1, CareUnit.days, 0,
            from: CareFrom.plan, times: <int>[1439]),
        task('Insulin', '💉', 0xFF0B7A86, 'Health', 1, CareUnit.days, 1),
        task('Flea treatment', '🐶', 0xFF7A4B2E, 'Dog', 1, CareUnit.months, 5),
        task('Deworming', '💊', 0xFF7A4B2E, 'Dog', 3, CareUnit.months, 41),
        task('Bath', '🛁', 0xFF7A4B2E, 'Dog', 1, CareUnit.months, 18),
      ]) {
        await careBox.put(t.id, t);
      }
      await eventsBox.put(
          'b',
          EventModel.fromMap(<String, dynamic>{
            'id': 'b',
            'title': "Bruno's birthday",
            'date': DateTime(now.year - 4, now.month, now.day + 80)
                .toIso8601String(),
            'emoji': '🐶',
            'color': 0xFF7A4B2E,
            'category': 'Birthday',
            'recurrence': 'yearly',
            'folderId': 'Dog',
          }));
    }

    Future<void> shoot(String name, Widget page,
        {Size size = const Size(390, 844),
        double text = 1,
        Brightness brightness = Brightness.light,
        bool trueBlack = false,
        AppLook look = AppLook.classic,
        bool isAllowed = true,
        bool isTab = false,
        Future<void> Function()? before}) async {
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      final GlobalKey key = GlobalKey();
      await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
          .put(lookSettingKey, look.name));
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          authServiceProvider.overrideWithValue(auth),
          syncServiceProvider.overrideWithValue(sync),
          notificationServiceProvider
              .overrideWithValue(_Phone(isAllowed: isAllowed)),
        ],
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: look.theme(
                brightness, LookColours(trueBlack: trueBlack)),
            themeAnimationStyle: AnimationStyle.noAnimation,
            home: isTab ? page : const Scaffold(),
          ),
        ),
      ));
      await settleApp(tester);
      if (!isTab) {
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(MaterialPageRoute<void>(builder: (_) => page));
        await settleApp(tester);
      }
      await before?.call();
      await settleApp(tester);
      await tester.runAsync(() async {
        await Future.wait(<Future<void>>[
          for (final Element e in find.byType(Image).evaluate())
            precacheImage((e.widget as Image).image, e),
        ]);
        await GoogleFonts.pendingFonts();
      });
      await settleApp(tester);
      await tester.runAsync(() async {
        final ui.Image image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
        final ByteData? data =
            await image.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
      expect(tester.takeException(), isNull, reason: name);
      await closeApp(tester);
    }

    Future<void> toTab() async =>
        tester.tap(find.text('Reminders').last);
    await shoot('tab-first', const LookHome(), isTab: true, before: toTab);
    await tester.runAsync(fill);
    await shoot('tab', const LookHome(), isTab: true, before: toTab);
    await shoot('tab-off', const LookHome(),
        isTab: true, isAllowed: false, before: toTab);
    await shoot('tab-cards', const LookHome(), isTab: true, before: () async {
      await toTab();
      await settleApp(tester);
      await tester.tap(find.text('List'));
    });
    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await settleApp(tester);
    }

    await shoot('form', const CareFormPage(),
        before: () => type('flea treatment every month'));
    await shoot('form-empty', const CareFormPage());
    await shoot('form-asks', const CareFormPage(),
        before: () => type('Tablet on Mondays and Fridays at 8'));
    await shoot('form-long', const CareFormPage(),
        size: const Size(390, 1700), before: () async {
      await type('antibiotics twice a day for 7 days');
      await tester.ensureVisible(find.text('Start, end and history'));
      await tester.tap(find.text('Start, end and history'));
    });
    await shoot('form-edit',
        CareFormPage(existing: careBox.get("Cut Bruno's nails")),
        size: const Size(390, 1500), before: () async {
      await tester.tap(find.text('Start, end and history'));
    });
    await shoot('folder', const FolderPage(id: 'Dog'));
    await shoot('times', const NotificationTimesScreen());
    await shoot('times-off', const NotificationTimesScreen(), isAllowed: false);
    await shoot('habits', const LookHome(), isTab: true, before: () async {
      await tester.tap(find.text('Habits').last);
      await settleApp(tester);
      await tester.tap(find.byTooltip('When to remind'));
    });
    for (final (String name, Size size, double text, Brightness b, bool black)
        in const <(String, Size, double, Brightness, bool)>[
      ('dark', Size(390, 1300), 1, Brightness.dark, false),
      ('black', Size(390, 1300), 1, Brightness.dark, true),
      ('small', Size(320, 1300), 1, Brightness.light, false),
      ('large', Size(320, 2600), 2, Brightness.light, false),
      ('tablet', Size(1000, 1200), 1, Brightness.light, false),
    ]) {
      await shoot('$name-tab', const LookHome(),
          isTab: true, size: size, text: text, brightness: b, trueBlack: black,
          before: toTab);
      await shoot('$name-form', const CareFormPage(),
          size: size, text: text, brightness: b, trueBlack: black,
          before: () => type('flea treatment every month at 8 and 20'));
      await shoot('$name-asks', const CareFormPage(),
          size: size, text: text, brightness: b, trueBlack: black,
          before: () => type('Tablet on Mondays and Fridays at 8'));
      await shoot('$name-folder', const FolderPage(id: 'Dog'),
          size: size, text: text, brightness: b, trueBlack: black);
      await shoot('$name-times', const NotificationTimesScreen(),
          size: size, text: text, brightness: b, trueBlack: black);
    }
    for (final AppLook look in AppLook.values) {
      await shoot('look-${look.name}-tab', const LookHome(),
          isTab: true, look: look, before: toTab);
      await shoot('look-${look.name}-folder', const FolderPage(id: 'Dog'),
          look: look);
    }
  },
      skip: _out.isEmpty,
      timeout: const Timeout(Duration(minutes: 9)));
}
