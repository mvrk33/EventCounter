// Writes pictures of a look: flutter test test/look_shots.dart
//   --dart-define=LOOK=calendar --dart-define=OUT=C:/some/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'core/fake_devices.dart';

void main() {
  const String out = String.fromEnvironment('OUT');
  final AppLook look = AppLook.values
      .byName(const String.fromEnvironment('LOOK', defaultValue: 'calendar'));

  testWidgets('shots of ${look.name}', (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    final FakeAuth auth = FakeAuth()..uid = null;
    late final SyncService sync;
    await tester.runAsync(() async {
      final Directory fonts =
          Directory('${Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter'}'
              '/bin/cache/artifacts/material_fonts');
      Future<void> load(String family, String path) async {
        if (!File(path).existsSync()) return;
        final Uint8List bytes = File(path).readAsBytesSync();
        await (FontLoader(family)
              ..addFont(Future<ByteData>.value(bytes.buffer.asByteData())))
            .load();
      }

      for (final File f in fonts.listSync().whereType<File>()) {
        final String name = f.path.toLowerCase();
        if (name.endsWith('roboto-regular.ttf')) await load('Roboto', f.path);
        if (name.endsWith('materialicons-regular.otf')) {
          await load('MaterialIcons', f.path);
        }
      }
      // google_fonts falls back to the plain family name, which is not loaded
      // otherwise. A phone finds its own emoji there; here they need a font.
      for (final String family in <String>[
        'Segoe UI Emoji',
        'BagelFatOne',
        'Caprasimo',
        'Figtree',
        'Fredoka',
        'Nunito',
        'PlusJakartaSans',
        'Rubik',
      ]) {
        await load(family, 'C:/Windows/Fonts/seguiemj.ttf');
      }
      Hive.registerAdapter(EventModelAdapter());
      Hive.registerAdapter(HabitModelAdapter());
      Hive.registerAdapter(FolderAdapter());
      final Uint8List none = Uint8List(0);
      final Box<EventModel> events =
          await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
      final Box<HabitModel> habits =
          await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
      await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
      final Box<dynamic> settings =
          await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: none);
      await Hive.openBox<dynamic>(HiveBoxes.categories, bytes: none);
      final Box<dynamic> meta =
          await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
      await settings.put(lookSettingKey, look.name);
      int n = 0;
      Future<void> event(
          String title, String emoji, int days, String category, int color,
          [Map<String, dynamic> more = const <String, dynamic>{}]) {
        final String id = 'e${n++}';
        final DateTime date = DateTime(now.year, now.month, now.day + days);
        return events.put(
          id,
          EventModel.fromMap(<String, dynamic>{
            'id': id,
            'title': title,
            'emoji': emoji,
            'date': date.toIso8601String(),
            'category': category,
            'color': color,
            'mode': days < 0 ? 'countup' : 'countdown',
            'reminderDays': <int>[0, 1],
            ...more,
          }),
        );
      }

      await event(
          "Mum's birthday", '🎂', 5, 'Birthday', 0xFFC42F45, <String, dynamic>{
        'recurrence': 'yearly',
        'notes': 'Order the cake and call Dad about the surprise.',
        'checklist': <String>['Order cake', 'Buy gift', 'Send invites'],
        'checklistDone': <String>['Order cake'],
      });
      await event('Concert night', '🎵', 12, 'Personal', 0xFF6A45B0);
      await event('Summer trip to Copenhagen', '🏝️', 23, 'Travel', 0xFF0A6F6A);
      await event('Final exam', '🎓', 41, 'Education', 0xFF1C5FB8);
      await event('Marathon', '🏃', 64, 'Fitness', 0xFFB24A00);
      await event('Quit smoking', '🚭', -400, 'Health', 0xFF2F7A36);
      await event('Moved to Hyderabad', '🏡', -1890, 'Home', 0xFF6B4A3F);
      // For all kinds of insights: a day that comes again, a full day, and most
      // events in one category.
      await event('Our first date', '💕', -362, 'Travel', 0xFFC42F45,
          <String, dynamic>{'recurrence': 'yearly'});
      for (int i = 0; i < 6; i++) {
        await event('Hike number ${i + 1}', '🥾', i < 2 ? 12 : 80 + 90 * i,
            'Travel', 0xFF0A6F6A);
      }
      HabitModel make(String id, String title, String emoji, List<int> ago) =>
          habit(id, checkIns: <DateTime>[
            for (final int d in ago) DateTime(now.year, now.month, now.day - d),
          ]).copyWith(title: title, emoji: emoji);
      await habits.put(
          'h1',
          make('h1', 'Read 20 pages', '📚',
              <int>[for (int i = 0; i < 16; i++) i]));
      await habits.put(
          'h2',
          make('h2', 'Morning walk', '👟',
              <int>[1, 2, 3, for (int i = 6; i < 18; i++) i]));
      await habits.put('h3', make('h3', 'Drink water', '💧', <int>[2, 3]));
      useCloud();
      sync = serviceFor(auth, FakeConnectivity(), events, habits, meta);
    });

    tester.view.physicalSize = const Size(780, 1640);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    Future<void> shoot(String name, Brightness brightness, Widget page,
        {Future<void> Function()? before}) async {
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          authServiceProvider.overrideWithValue(auth),
          syncServiceProvider.overrideWithValue(sync),
        ],
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: look.theme(brightness),
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  padding: const EdgeInsets.only(top: 34, bottom: 14)),
              child: DefaultTextStyle.merge(
                style: const TextStyle(
                    fontFamilyFallback: <String>['Segoe UI Emoji']),
                child: child!,
              ),
            ),
            home: page,
          ),
        ),
      ));
      Future<void> settle() async {
        for (int i = 0; i < 3; i++) {
          await tester.runAsync(GoogleFonts.pendingFonts);
          await tester.pump(const Duration(milliseconds: 500));
        }
      }

      await settle();
      if (before != null) {
        await before();
        await settle();
      }
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final ui.Image image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 1.5);
        final ByteData? png =
            await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${look.name}-$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    const Brightness light = Brightness.light;
    await shoot('1-today', light, const LookHome());
    await shoot('2-today-scrolled', light, const LookHome(),
        before: () => tester.drag(
            find.byType(CustomScrollView).first, const Offset(0, -500)));
    await shoot('3-habits', light, const LookHome(),
        before: () => tester.tap(find.text('Habits').last));
    await shoot('4-event', light, const EventPage(id: 'e0'));
    await shoot('5-form', light, const EventFormPage(),
        before: () =>
            tester.enterText(find.byType(TextField).first, 'Flight to Paris'));
    await shoot('6-habit', light, const HabitPage(id: 'h2'));
    await shoot('7-settings', light, const LookHome(),
        before: () => tester.tap(find.text('Settings').last));
    await shoot('8-dark-today', Brightness.dark, const LookHome());
    await shoot('9-dark-event', Brightness.dark, const EventPage(id: 'e2'));
    await shoot('10-dark-habits', Brightness.dark, const LookHome(),
        before: () => tester.tap(find.text('Habits').last));
    // A single event far ahead: its count in years, and to the day.
    await tester.runAsync(() async {
      final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
      final EventModel far = events.get('e2')!.copyWith(
          date: DateTime(now.year + 1, now.month + 2, now.day + 3),
          countUnit: EventCountUnit.years);
      await events.clear();
      await events.put(far.id, far);
    });
    await shoot('11-today-years', light, const LookHome());
    await shoot('12-dark-today-years', Brightness.dark, const LookHome());
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(Hive.close);
  });
}
