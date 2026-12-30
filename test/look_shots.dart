// Writes pictures of a look: flutter test test/look_shots.dart
//   --dart-define=LOOK=classic --dart-define=OUT=C:/some/folder
// Only the colours the user can choose: --dart-define=COLOURS=true
// Only the reminders in folders: --dart-define=ONLY=care
// Only account, lock, restore, settings and search: --dart-define=ONLY=own-
// Only the main screen in all its states: --dart-define=MAIN=true
// Another height, as for a phone held sideways: --dart-define=HEIGHT=390
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/auth/screens/app_lock_screen.dart';
import 'package:event_counter/features/auth/screens/lock_step_screen.dart';
import 'package:event_counter/features/auth/screens/login_screen.dart';
import 'package:event_counter/features/auth/screens/restore_data_screen.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/widgets/habit_form.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_form_page.dart';
import 'package:event_counter/features/looks/pages/care_list_page.dart';
import 'package:event_counter/features/looks/pages/care_page.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:event_counter/features/looks/pages/folder_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_order_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/pages/look_colours_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/own_colour_page.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/views/quiet_star.dart';
import 'package:event_counter/features/money/money_link.dart';
import 'package:event_counter/features/money/money_provider.dart';
import 'package:event_counter/features/settings/screens/notification_times_screen.dart';
import 'package:event_counter/features/settings/screens/about_screen.dart';
import 'package:event_counter/features/settings/screens/account_screen.dart';
import 'package:event_counter/features/settings/screens/files_screen.dart';
import 'package:event_counter/features/settings/screens/updates_screen.dart';
import 'package:event_counter/features/updates/update_flow.dart';
import 'package:event_counter/features/updates/update_service.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import 'core/fake_devices.dart';
import 'features/special/fake_facts.dart';
import 'features/classic_app.dart' show TestAuth, TestSync, TestUser;

void _nothing() {}

/// Shares the same as Spendlight would.
class _Money extends MoneyLink {
  const _Money(this.state);

  final MoneyState state;

  @override
  Future<MoneyState> read() async => state;
}

/// Every day is special.
class _Special extends FakeFacts {
  @override
  List<DayFact> on(DateTime day,
          {DateTime? begin, FactChoice choice = const FactChoice()}) =>
      const <DayFact>[
        DayFact(
            id: 'ugadi',
            kind: FactKind.festival,
            title: 'It falls on Ugadi!',
            text: 'The Telugu New Year is on your day this time.',
            picture: 'diya_lamp',
            weight: 3),
      ];
}

/// The only great day is that of a new year.
class _NewYear extends FakeFacts {
  _NewYear(this.newYear);

  final DateTime newYear;

  @override
  List<DayFact> on(DateTime day,
          {DateTime? begin, FactChoice choice = const FactChoice()}) =>
      <DayFact>[
        if (DateHelpers.sameDay(day, newYear))
          const DayFact(
              id: 'new-year',
              kind: FactKind.festival,
              title: "It falls on New Year's Day",
              text: 'A new year begins almost everywhere.',
              picture: 'fireworks',
              weight: 3,
              group: FestivalGroup.world),
      ];
}

const AppUpdate _update = AppUpdate(
  version: '1.9.0',
  installed: '1.8.0',
  notes: '',
  page: '',
  apk: UpdateFile(url: '', size: 14000000),
);

/// Nobody confirms who they are.
class _NoPrompt extends LocalAuthPlatform {
  @override
  Future<bool> deviceSupportsBiometrics() async => true;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async =>
      false;
}

/// Has a backup that cannot be read.
class _CloudWith extends TestSync {
  _CloudWith(super.auth, this.summary);

  final CloudBackupSummary summary;

  @override
  Future<CloudBackupSummary> getCloudBackupSummary() async => summary;

  @override
  Future<RestoreResult> restoreAll() async =>
      const RestoreResult(restored: 0, decryptionFailures: 9);
}

String _slotName(DateTime day, int minutes) =>
    '${day.year}${'${day.month}'.padLeft(2, '0')}${'${day.day}'.padLeft(2, '0')}'
    '${'${minutes ~/ 60}'.padLeft(2, '0')}${'${minutes % 60}'.padLeft(2, '0')}';

void main() {
  const String out = String.fromEnvironment('OUT');
  // Only those with this in their name.
  const int width = int.fromEnvironment('WIDTH', defaultValue: 412);
  const int height = int.fromEnvironment('HEIGHT', defaultValue: 892);
  const String only = String.fromEnvironment('ONLY');
  // In percent.
  const int textSize = int.fromEnvironment('TEXT', defaultValue: 100);
  final AppLook look = AppLook.values
      .byName(const String.fromEnvironment('LOOK', defaultValue: 'classic'));

  testWidgets('shots of ${look.name}', (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    final FakeAuth auth = FakeAuth()..uid = null;
    // Notifications are allowed.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (MethodCall call) async =>
            call.method == 'checkPermissionStatus' ? 1 : null);
    late final SyncService sync;
    // All pictures in all sizes are more than an app needs.
    PaintingBinding.instance.imageCache
      ..maximumSize = 5000
      ..maximumSizeBytes = 1 << 30;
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
        'Poppins',
      ]) {
        await load(family, 'C:/Windows/Fonts/seguiemj.ttf');
      }
      Hive.registerAdapter(EventModelAdapter());
      Hive.registerAdapter(HabitModelAdapter());
      Hive.registerAdapter(FolderAdapter());
      Hive.registerAdapter(CareTaskAdapter());
      final Uint8List none = Uint8List(0);
      final Box<EventModel> events =
          await Hive.openBox<EventModel>(HiveBoxes.events, bytes: none);
      final Box<HabitModel> habits =
          await Hive.openBox<HabitModel>(HiveBoxes.habits, bytes: none);
      await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
      await Hive.openBox<CareTask>(HiveBoxes.care, bytes: none);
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

      // Those of the drafts: the nearest one in the large picture.
      Future<void> usual() async {
        await event('Our first date', '💕', -362, 'Anniversary', 0xFFD8433B,
            <String, dynamic>{'recurrence': 'yearly'});
        await event('Beach trip', '✈️', 7, 'Travel', 0xFF1769C2);
        await event("Mum's birthday", '🎂', 7, 'Birthday',
            0xFFB8327E, <String, dynamic>{
          'recurrence': 'yearly',
          'notes': 'Order the cake and call Dad about the surprise.',
          'checklist': <String>['Order cake', 'Buy gift', 'Send invites'],
        });
        await event("Trim Bruno's nails", '🐶', 19, 'Pet', 0xFF7A4FC0);
        await event('Wedding anniversary', '💍', 44, 'Anniversary', 0xFF0F766E);
        await event('Quit smoking', '🚭', -400, 'Health', 0xFF3D6B35);
      }

      await usual();
      HabitModel make(String id, String title, String emoji, int color,
              List<int> ago) =>
          habit(id, checkIns: <DateTime>[
            for (final int d in ago) DateTime(now.year, now.month, now.day - d),
          ]).copyWith(title: title, emoji: emoji, color: color);
      await habits.put(
          'h1',
          make('h1', 'Read 20 pages', '📚', 0xFF6A45B0,
              <int>[for (int i = 0; i < 16; i++) i]));
      await habits.put(
          'h2',
          make('h2', 'Morning walk', '👟', 0xFF2F7A36,
              <int>[1, 2, 3, for (int i = 6; i < 18; i++) i]));
      await habits.put('h3', make('h3', 'Drink water', '💧', 0xFF1C5FB8, <int>[0, 1, 2, 3]));
      await habits.put(
          'h4', make('h4', 'Meditate', '🧘', 0xFFA8327D, <int>[4, 5]));
      useCloud();
      sync = serviceFor(auth, FakeConnectivity(), events, habits, meta);
    });

    tester.view.physicalSize = const Size(width * 2, height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    Future<void> shoot(String name, Brightness brightness, Widget page,
        {Future<void> Function()? before,
        List<Override> overrides = const <Override>[]}) async {
      if (!name.contains(only)) return;
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          authServiceProvider.overrideWithValue(auth),
          syncServiceProvider.overrideWithValue(sync),
          ...overrides,
        ],
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: look.theme(
                brightness,
                LookColours.fromStored(Hive.box<dynamic>(HiveBoxes.settings)
                    .get(lookColoursKey))),
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  alwaysUse24HourFormat: true,
                  textScaler: const TextScaler.linear(textSize / 100),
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

      // Images are only read outside of the test's clock.
      await tester.runAsync(() async {
        await loadFluent(<(String, double)>[
          for (final String name in fluentNames.values)
            for (final double size in <double>[32, 48, 64, 96, 128])
              (name, size),
        ], 2);
      });
      await settle();
      if (before != null) {
        await before();
        await settle();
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

    const Brightness light = Brightness.light;
    Future<void> scroll(double by) =>
        tester.dragFrom(const Offset(200, 700), Offset(0, -by));
    Future<void> keep(Future<void> Function() change) =>
        tester.runAsync(() async {
          await change();
          await pumpEventQueue();
        });
    final Box<EventModel> events = Hive.box<EventModel>(HiveBoxes.events);
    final Box<Folder> folders = Hive.box<Folder>(HiveBoxes.folders);
    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);

    if (const bool.fromEnvironment('COLOURS')) {
      for (final (int i, (String, int) f) in const <(String, int)>[
        ('Birthdays', 0xFFC42F45),
        ('Dog', 0xFF6B4A3F),
        ('Trips', 0xFF0B6078),
      ].indexed) {
        await keep(() => folders.put(
            'c$i',
            folder('c$i', name: f.$1, categories: <String>['Travel'])
                .copyWith(color: f.$2, order: i)));
      }
      for (final MapEntry<String, Tint?>(key: String name, value: Tint? tint)
          in readyAccents.entries) {
        await keep(() => settings.put(
            lookColoursKey, LookColours(accent: tint).toStored()));
        for (final Brightness b in Brightness.values) {
          await shoot('$name-${b.name}', b, const LookHome());
          await shoot('$name-list-${b.name}', b, const LookHome(),
              before: () => scroll(420));
        }
      }
      for (final (String name, LookColours colours) in <(String, LookColours)>[
        ('original', const LookColours()),
        (
          'own',
          const LookColours(
              accent: Tint(295, 75),
              background: Tint(85, 75),
              trueBlack: true,
              strongText: true)
        ),
      ]) {
        await keep(() => settings.put(lookColoursKey, colours.toStored()));
        for (final Brightness b in Brightness.values) {
          // On top of another one, as they are no tabs.
          Future<void> open(String as, Widget page, [double by = 0]) =>
              shoot('$as-$name-${b.name}', b, const Scaffold(),
                  before: () async {
                unawaited(Navigator.of(tester.element(find.byType(Scaffold)))
                    .push(MaterialPageRoute<void>(builder: (_) => page)));
                await tester.pumpAndSettle();
                if (by > 0) await scroll(by);
              });
          await open('page', const LookColoursPage());
          await open('page2', const LookColoursPage(), 600);
          await open('mix', const OwnColourPage(isAccent: true));
          await open('mix2', const OwnColourPage(isAccent: false));
          await shoot('home-$name-${b.name}', b, const LookHome());
          await shoot('form-$name-${b.name}', b, const EventFormPage(),
              before: () => scroll(600));
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      await tester.runAsync(Hive.close);
      return;
    }
    if (const bool.fromEnvironment('MAIN')) {
      final DateTime today = DateTime(now.year, now.month, now.day);
      DateTime day(int by) => DateTime(now.year, now.month, now.day + by);
      final EventModel usual = events.get('e1')!
          .copyWith(createdAt: day(-60), updatedAt: day(-60));
      EventModel make(String title, String emoji, DateTime date,
              String category, int color,
              {bool isYearly = false, int madeAgo = 60}) =>
          usual.copyWith(
              id: title, title: title, emoji: emoji, date: date,
              category: category, color: color,
              mode: date.isBefore(today) && !isYearly
                  ? EventMode.countup
                  : EventMode.countdown,
              recurrence:
                  isYearly ? EventRecurrence.yearly : EventRecurrence.once,
              createdAt: day(-madeAgo));
      Future<void> set(List<EventModel> all) async {
        shownStar.value = null;
        await keep(() async {
          await events.clear();
          await events.putAll(<String, EventModel>{
            for (final EventModel e in all) e.id: e,
          });
        });
      }

      final List<Override> facts = <Override>[
        dayFactsProvider.overrideWith((_) => _NewYear(day(2))),
      ];
      final EventModel wedding = make('Our wedding', '\u{1F48D}', day(-1000),
          'Anniversary', 0xFFA92440);
      final List<EventModel> rest = <EventModel>[
        make('Dentist', '\u{1F9B7}', day(1), 'Health', 0xFF0F7A55),
        make("Mum's birthday", '\u{1F382}',
            DateTime(now.year - 60, now.month, now.day + 6), 'Birthday',
            0xFFB53A80, isYearly: true),
        make('Goa trip', '\u{2708}', day(72), 'Travel', 0xFF2F68CE,
            madeAgo: 48),
        make('Ugadi', '\u{1F96D}', day(98), 'Personal', 0xFFB0620C,
            madeAgo: 10),
        make("Bruno's birthday", '\u{1F436}',
            DateTime(now.year - 4, now.month, now.day + 80), 'Pet', 0xFF7A4B2E,
            isYearly: true),
        make('Quit smoking', '\u{1F6AD}', day(-304), 'Health', 0xFF0F7A55),
      ];
      Future<void> collapse() =>
          tester.dragFrom(const Offset(200, 600), const Offset(0, -420));
      for (final Brightness b in Brightness.values.reversed) {
        final String name = b == light ? 'home' : 'home-dark';
        await set(<EventModel>[wedding, ...rest]);
        await shoot('$name-great', b, const LookHome(), overrides: facts);
        await shoot('$name-scrolled', b, const LookHome(),
            overrides: facts, before: collapse);
        await set(rest);
        await keep(() => folders.putAll(<String, Folder>{
              for (final (int i, (String, String, int, String) f)
                  in const <(String, String, int, String)>[
                ('Birthdays', '\u{1F382}', 0xFFC22F45, 'Birthday'),
                ('Dog', '\u{1F436}', 0xFF7A4B2E, 'Pet'),
                ('Home', '\u{1F3E0}', 0xFF1F2F86, 'Home'),
              ].indexed)
                f.$1: folder(f.$1, name: f.$1, categories: <String>[f.$4])
                    .copyWith(emoji: f.$2, color: f.$3, order: i),
            }));
        await shoot('$name-ordinary', b, const LookHome(), overrides: facts);
        await keep(folders.clear);
        await shoot('$name-between', b, const LookHome(),
            overrides: facts,
            before: () => tester.dragFrom(
                const Offset(200, 600), const Offset(0, -215)));
        await shoot('$name-swiping', b, const LookHome(),
            overrides: facts,
            before: () => tester.runAsync(() async {
                  final TestGesture finger =
                      await tester.startGesture(const Offset(300, 250));
                  await finger.moveBy(const Offset(-30, 0));
                  await finger.moveBy(const Offset(-170, 0));
                }));
        await shoot('$name-discover', b, const LookHome(),
            overrides: facts,
            before: () =>
                tester.tap(find.bySemanticsLabel(RegExp('^Discover'))));
        await shoot('$name-discover-scrolled', b, const LookHome(),
            overrides: facts, before: () async {
          await tester.tap(find.bySemanticsLabel(RegExp('^Discover')));
          await tester.pumpAndSettle();
          await collapse();
        });
        await shoot('$name-day', b, const LookHome(), overrides: facts,
            before: () async {
          await keep(() => events.put('Dinner', make('Dinner with Anu',
              '\u{1F35C}', day(1), 'Food', 0xFF0F7A55)));
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel(RegExp('and 1 more')).first);
        });
        for (final LookLayout layout in LookLayout.values) {
          await keep(
              () => settings.put('look_layout_${look.name}', layout.name));
          await shoot('$name-${layout.name}', b, const LookHome(),
              overrides: facts, before: collapse);
        }
        await keep(() => settings.delete('look_layout_${look.name}'));
        await set(<EventModel>[
          make('Dad passed away', '\u{2B50}',
              DateTime(now.year - 3, now.month, now.day), 'Other', 0xFF2F68CE,
              isYearly: true),
          ...rest.skip(2),
        ]);
        await shoot('$name-calm', b, const LookHome(), overrides: facts);
        await set(<EventModel>[
          make('Surgery for Mum in the city hospital with an overnight stay',
              '\u{1F3E5}', day(12), 'Health', 0xFFB53A80),
        ]);
        await shoot('$name-hard', b, const LookHome());
        await set(<EventModel>[
          make("Mum's birthday", '\u{1F382}',
              DateTime(now.year - 60, now.month, now.day), 'Birthday',
              0xFFB53A80, isYearly: true),
        ]);
        await shoot('$name-turns', b, const LookHome());
        await set(const <EventModel>[]);
        await shoot('$name-none', b, const LookHome(), overrides: facts);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      await tester.runAsync(Hive.close);
      return;
    }
    await shoot('plain', light, const LookHome());
    await keep(() async {
      for (final (String id, String name, String emoji, int color, String of)
          in const <(String, String, String, int, String)>[
        ('kind-birthdays', 'Birthdays', '🎂', 0xFFC42F45, 'Birthday'),
        ('dog', 'Dog', '🐶', 0xFF6B4A3F, 'Pet'),
        ('home', 'Home', '🏠', 0xFF1E2A78, 'Home'),
      ]) {
        await folders.put(
            id,
            folder(id, name: name, categories: <String>[of])
                .copyWith(emoji: emoji, color: color, order: folders.length));
      }
    });
    for (final Brightness b in Brightness.values.reversed) {
      final String name = b == light ? '' : 'dark-';
      await shoot('${name}today', b, const LookHome());
      await shoot('${name}scrolled', b, const LookHome(),
          before: () => scroll(700));
      for (final LookLayout layout in LookLayout.values) {
        await keep(() => settings.put('look_layout_${look.name}', layout.name));
        await shoot('$name${layout.name}', b, const LookHome(),
            before: () => scroll(300));
      }
      await keep(() => settings.delete('look_layout_${look.name}'));
      await shoot('${name}event', b, const EventPage(id: 'e2'));
      await shoot('${name}form', b, const EventFormPage(),
          before: () => tester.enterText(
              find.byType(TextField).first, 'Flight to Paris'));
      await shoot('${name}folder', b, const FolderPage(id: 'dog'));
    }
    await shoot('menu', light, const LookHome(),
        before: () => tester.tap(find.byTooltip('Order and view')));
    await shoot('swiped', light, const LookHome(),
        before: () =>
            tester.fling(find.byType(StarReel), const Offset(-300, 0), 1500));
    // The main screen and what it opens, by day and by night.
    for (final Brightness b in Brightness.values.reversed) {
      final String name = b == light ? 'main-' : 'main-dark-';
      shownStar.value = null;
      await shoot('${name}today', b, const LookHome());
      await shoot('${name}add', b, const LookHome(),
          before: () => tester.tap(find.byTooltip('Add')));
      await shoot('${name}shown', b, const LookHome(),
          before: () => tester.tap(find.bySemanticsLabel('Show')));
      await shoot('${name}discover', b, const LookHome(),
          before: () => tester.tap(find.bySemanticsLabel('Discover')));
      await keep(() => settings.put('count_in', CountIn.exact.name));
      for (final LookLayout layout in LookLayout.values) {
        await keep(() => settings.put('look_layout_${look.name}', layout.name));
        await shoot('${name}exact-${layout.name}', b, const LookHome());
      }
      await keep(() => settings
          .deleteAll(<String>['look_layout_${look.name}', 'count_in']));
      DateHelpers.countIn = CountIn.days;
    }
    // The real star beside Share, and what is behind the second title.
    final EventModel dentist = events.get('e1')!;
    await keep(() => events.put('e1', dentist.copyWith(
        title: "Ira's birthday",
        emoji: '\u{1F382}',
        category: 'Birthday',
        recurrence: EventRecurrence.yearly,
        date: DateTime(2004, 2, 29))));
    final List<Override> special = <Override>[
      dayFactsProvider.overrideWith((_) => _Special()),
    ];
    for (final Brightness b in Brightness.values.reversed) {
      final String name = b == light ? 'main-star' : 'main-dark-star';
      shownStar.value = null;
      await shoot(name, b, const LookHome(), overrides: special);
      await shoot('$name-event', b, const EventPage(id: 'e0'),
          overrides: special);
      await shoot('$name-discover', b, const LookHome(),
          overrides: special,
          before: () =>
              tester.tap(find.bySemanticsLabel(RegExp('^Discover'))));
      shownStar.value = events.get('e1');
      await shoot('$name-leap', b, const LookHome(), overrides: special);
      await shoot('$name-leap-event', b, const EventPage(id: 'e1'),
          overrides: special);
    }
    await shoot('main-star-great', light, const LookHome(),
        overrides: special, before: () async {
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A festival or great day'));
    });
    await keep(() => events.put('e1', dentist));
    shownStar.value = null;
    // The longest counts, in months too.
    await keep(() => events.put('long', events.get('e4')!.copyWith(
        id: 'long',
        title: 'Our wedding',
        mode: EventMode.countup,
        date: DateTime(now.year - 12, now.month - 8, now.day - 23))));
    await keep(() => events.put('far', events.get('e1')!.copyWith(
        id: 'far',
        title: 'Back to Iceland',
        isPinned: true,
        date: DateTime(now.year + 2, now.month + 8, now.day + 23))));
    final Map<dynamic, EventModel> near = <dynamic, EventModel>{
      for (int i = 0; i < 6; i++) 'e$i': events.get('e$i')!,
    };
    await keep(() => events.deleteAll(near.keys));
    await keep(() => settings.put('count_in', CountIn.exact.name));
    for (final LookLayout layout in LookLayout.values) {
      await keep(() => settings.put('look_layout_${look.name}', layout.name));
      shownStar.value = null;
      await shoot('main-long-${layout.name}', light, const LookHome());
    }
    await keep(() => settings
        .deleteAll(<String>['look_layout_${look.name}', 'count_in']));
    DateHelpers.countIn = CountIn.days;
    await keep(() => events.deleteAll(<String>['long', 'far']));
    await keep(() => events.putAll(near));
    // A date of two people, which is no wedding.
    await keep(() => events.put('e0', events.get('e0')!.copyWith(
        date: DateTime(now.year - 1, now.month, now.day + 3))));
    shownStar.value = null;
    for (final Brightness b in Brightness.values) {
      await shoot('main-date-${b.name}', b, const LookHome());
    }
    await keep(() => events.put('e0', events.get('e0')!.copyWith(
        date: DateTime(now.year, now.month, now.day - 362))));
    for (final Brightness b in Brightness.values.reversed) {
      final String name = b == light ? '' : 'dark-';
      Future<void> tab() async {
        await tester.tap(find.text('Habits').last);
        await tester.pumpAndSettle();
      }

      await shoot('${name}habits', b, const LookHome(), before: tab);
      await shoot('${name}habits-weeks', b, const LookHome(), before: () async {
        await tab();
        await keep(() => tester.tap(find.byTooltip('Show five weeks')));
      });
      await shoot('${name}habits-one-week', b, const LookHome(),
          before: () async {
        await tab();
        await keep(() => tester.tap(find.byTooltip('Show one week')));
        await scroll(500);
      });
      await shoot('${name}habit', b, const HabitPage(id: 'h1'));
      await shoot('${name}habit-end', b, const HabitPage(id: 'h2'),
          before: () => scroll(900));
      await shoot('${name}habit-new', b, const HabitForm());
      await shoot('${name}habit-typed', b, const HabitForm(),
          before: () =>
              tester.enterText(find.byType(TextField), 'Morning yoga'));
      await shoot('${name}habit-all', b,
          HabitForm(existing: Hive.box<HabitModel>(HiveBoxes.habits).get('h2')),
          before: () async {
        await tester.tap(find.bySemanticsLabel('All pictures'));
        await tester.tap(find.byTooltip('All colours'));
        await tester.pumpAndSettle();
        await scroll(300);
      });
    }
    await shoot('settings', light, const LookHome(),
        before: () => tester.tap(find.text('Settings').last));
    await shoot('search', light, const SearchPage(),
        before: () => tester.enterText(find.byType(TextField), 'o'));
    await shoot(
        'new-folder', light, const FolderFormPage(kind: FolderKind.pet));
    await shoot('order', light, const FolderOrderPage());

    // Every kind of row: today, an age, a long name with a pin, a milestone.
    final Map<dynamic, EventModel> others = events.toMap();
    await keep(() async {
      EventModel row(String id, String title, String emoji, int days) =>
          others['e1']!.copyWith(
              id: id, title: title, emoji: emoji,
              date: DateTime(now.year, now.month, now.day + days));
      await events.put('r1', row('r1', 'Dinner with Anu', '🍜', 0));
      await events.put(
          'r2',
          row('r2', "Dad's birthday", '🎂', 5).copyWith(
              recurrence: EventRecurrence.yearly,
              category: 'Birthday',
              color: 0xFFB8327E,
              date: DateTime(now.year - 60, now.month, now.day + 5)));
      await events.put(
          'r3',
          row('r3', 'A long summer weekend in Copenhagen with the family',
                  '🏖️', 40)
              .copyWith(isPinned: true));
    });
    for (final Brightness b in Brightness.values) {
      await shoot('rows-${b.name}', b, const LookHome(),
          before: () => scroll(420));
    }
    await keep(() => events.deleteAll(<String>['r1', 'r2', 'r3']));

    // A milestone as the next event.
    final EventModel first = events.get('e0')!;
    await keep(() async {
      await events.delete('e0');
      await events.put(
          'm',
          first.copyWith(
              id: 'm',
              title: 'Our wedding',
              emoji: '💍',
              date: DateTime(now.year, now.month, now.day - 996)));
    });
    shownStar.value = null;
    await shoot('milestone', light, const LookHome());
    await shoot('milestone-event', light, const EventPage(id: 'm'));
    await shoot('dark-milestone-event', Brightness.dark, const EventPage(id: 'm'));
    await shoot('milestone-section', light, const EventPage(id: 'm'),
        before: () => scroll(420));
    await shoot('dark-milestone-section', Brightness.dark,
        const EventPage(id: 'm'),
        before: () => scroll(420));
    await keep(() => events.put('m', events.get('m')!.copyWith(
        date: DateTime(now.year, now.month, now.day - 1000))));
    await shoot('milestone-today', light, const EventPage(id: 'm'),
        before: () => scroll(420));
    // Nothing in a folder yet, and a milestone that is far away.
    final Box<Folder> folderBox = Hive.box<Folder>(HiveBoxes.folders);
    final Map<dynamic, Folder> kept = folderBox.toMap();
    await keep(() async {
      await folderBox.clear();
      await events.put('m', events.get('m')!.copyWith(
          date: DateTime(now.year, now.month, now.day - 860)));
    });
    await shoot('no-folders', light, const LookHome());
    await keep(() => folderBox.putAll(kept));
    await keep(() async {
      await events.delete('m');
      await events.put('e0', first);
    });
    // With what Spendlight shares.
    final EventModel trip = events.values.firstWhere(
        (EventModel e) => e.category == 'Travel' && !e.date.isBefore(now));
    final List<Override> withMoney = <Override>[
      moneyLinkProvider.overrideWithValue(_Money(MoneyState(
        isThere: true,
        shares: true,
        dates: <MoneyDate>[
          MoneyDate(
              id: 'bill:1',
              kind: MoneyKind.bill,
              name: 'Rent',
              day: DateTime(now.year, now.month, now.day + 3),
              amount: '₹12,000'),
          MoneyDate(
              id: 'loan:1',
              kind: MoneyKind.loan,
              name: 'Car loan',
              day: DateTime(now.year, now.month, now.day + 38)),
        ],
        budgets: <MoneyBudget>[
          MoneyBudget(
              id: 'occasion:1',
              eventId: moneyIdOf(trip),
              planned: '₹50,000',
              spent: '₹18,000',
              part: 0.36),
        ],
      ))),
    ];
    await shoot('money', light, const LookHome(),
        overrides: withMoney,
        before: () =>
            tester.drag(find.byType(StarReel), const Offset(0, -330)));
    await shoot('dark-money', Brightness.dark, const LookHome(),
        overrides: withMoney,
        before: () =>
            tester.drag(find.byType(StarReel), const Offset(0, -330)));
    await shoot('form-date', light, const EventFormPage(),
        before: () => tester.enterText(
            find.byType(TextField).first, 'Anniversary 28 Feb'));

    // Reminders in folders.
    final Box<CareTask> care = Hive.box<CareTask>(HiveBoxes.care);
    DateTime day(int by, [int minutes = 0]) =>
        DateTime(now.year, now.month, now.day + by, minutes ~/ 60, minutes % 60);
    CareTask task(String id, String title, String emoji, int color, String of,
            int every, CareUnit unit,
            {CareFrom from = CareFrom.done,
            int start = 0,
            List<int> times = const <int>[]}) =>
        careTask(id,
                title: title,
                folderId: of,
                every: every,
                unit: unit,
                from: from)
            .copyWith(
                emoji: emoji, color: color, start: day(start), times: times);
    // Due a few minutes ago, whenever this runs.
    final int due = (now.hour * 60 + now.minute - 5).clamp(0, 1439);
    await keep(() async {
      await folders.put(
          'health',
          folder('health', name: 'Health', categories: <String>['Health'])
              .copyWith(emoji: '🩺', color: 0xFF2E7D32, order: 3));
      for (final CareTask t in <CareTask>[
        task('nails', "Cut Bruno's nails", '✂️', 0xFF7A4FC0, 'dog', 3,
                CareUnit.weeks, start: -66)
            .withEntry(CareAction.done, 'y',
                now: day(-45, 1105))
            .withEntry(CareAction.done, 'x', now: day(-24, 560)),
        task('fleas', 'Flea treatment', '🐾', 0xFF1769C2, 'dog', 1,
            CareUnit.months, start: 12),
        task('worms', 'Deworming', '💊', 0xFF0F766E, 'dog', 3,
            CareUnit.months, start: 41),
        task('brush', 'Brush his coat', '🐶', 0xFF6B4A3F, 'dog', 1,
                CareUnit.weeks)
            .copyWith(paused: true),
        task('plants', 'Water the plants', '🌱', 0xFF3D6B35, 'home', 1,
            CareUnit.weeks),
        task('pills', 'Blood pressure tablets', '💊', 0xFFC42F45, 'health', 1,
                CareUnit.days,
                from: CareFrom.plan, start: -9, times: <int>[due])
            .copyWith(notes: 'With a glass of water, after eating.')
            .withEntry(CareAction.done, _slotName(day(-2), due),
                now: day(-2, due + 3))
            .withEntry(CareAction.skipped, _slotName(day(-1), due),
                now: day(-1, due + 1)),
        task('drops', 'Eye drops', '💧', 0xFF1769C2, 'health', 1,
            CareUnit.days,
            from: CareFrom.plan, times: <int>[due]),
        task('twice', 'Insulin', '💉', 0xFF1769C2, 'health', 1, CareUnit.days,
                from: CareFrom.plan, start: -9, times: <int>[due])
            .withEntry(CareAction.done, _slotName(day(0), due),
                now: day(0, due))
            .withEntry(CareAction.done, _slotName(day(0), due),
                now: day(0, due + 4)),
      ]) {
        await care.put(t.id, t);
      }
    });
    for (final Brightness b in Brightness.values.reversed) {
      final String name = b == light ? 'care-' : 'care-dark-';
      await shoot('${name}today', b, const LookHome());
      await shoot('${name}folder', b, const FolderPage(id: 'dog'));
      await shoot('${name}health', b, const FolderPage(id: 'health'));
      await shoot('${name}late', b, const CarePage(id: 'nails'));
      await shoot('${name}pills', b, const CarePage(id: 'pills'));
      await shoot('${name}twice', b, const CarePage(id: 'twice'));
      await shoot('${name}form', b,
          CareFormPage(folder: folders.get('dog')));
      await shoot('${name}list', b, const CareListPage());
      await shoot('${name}search', b, const SearchPage(),
          before: () => tester.enterText(find.byType(TextField), 'dr'));
    }
    await shoot('care-done', light, const FolderPage(id: 'health'),
        before: () => keep(() async {
              await tester.tap(find.text('Done').first);
              // The sync here has boxes of its own.
              await care.put(
                  'drops',
                  care.get('drops')!.withEntry(
                      CareAction.done, _slotName(day(0), due), now: now));
            }));
    await shoot('care-paused', light, const CarePage(id: 'brush'));
    await shoot('care-ahead', light, const CarePage(id: 'fleas'));
    await shoot('care-form-medicine', light,
        CareFormPage(folder: folders.get('health')),
        before: () => tester.tap(find.byWidgetPredicate((Widget w) =>
              w is LookChoice && w.label == 'Medicine')));
    Future<void> unfold(String name, String fold, double by) =>
        shoot(name, light, CareFormPage(folder: folders.get('dog')),
            before: () async {
          await tester.tap(find.textContaining('Cut nails'));
          await tester.pumpAndSettle();
          await scroll(400);
          await tester.pumpAndSettle();
          await tester.tap(find.text(fold));
          await tester.pumpAndSettle();
          await scroll(by);
        });
    await unfold('care-form-start', 'Start, end and history', 420);
    await unfold('care-form-reminding', 'Notification', 420);
    await unfold('care-form-look', 'Look and notes', 420);
    await shoot('care-form-edit', light, CareFormPage(existing: care.get('pills')));
    // The pages for the account and the lock.
    LocalAuthPlatform.instance = _NoPrompt();
    final TestAuth guest = TestAuth();
    final TestAuth owner = TestAuth()..user = TestUser();
    List<Override> as(TestAuth auth, [CloudBackupSummary? summary]) =>
        <Override>[
          authServiceProvider.overrideWithValue(auth),
          syncServiceProvider.overrideWithValue(summary == null
              ? TestSync(auth)
              : _CloudWith(auth, summary)),
        ];
    const CloudBackupSummary full = CloudBackupSummary(
        eventsCount: 41, habitsCount: 6, foldersCount: 4, careCount: 12);
    const CloudBackupSummary none =
        CloudBackupSummary(eventsCount: 0, habitsCount: 0);
    await keep(() => TestSync(owner).synchronize());
    for (final Brightness b in Brightness.values.reversed) {
      final String name = b == light ? 'own-' : 'own-dark-';
      // On top of another one, as they are no tabs.
      Future<void> open(String as, List<Override> overrides, Widget page) =>
          shoot('$name$as', b, const Scaffold(), overrides: overrides,
              before: () async {
            unawaited(Navigator.of(tester.element(find.byType(Scaffold)))
                .push(MaterialPageRoute<void>(builder: (_) => page)));
            await tester.pumpAndSettle();
          });
      await shoot('${name}lock', b, const AppLockScreen(onUnlocked: _nothing));
      await shoot('${name}lock-step', b, const LockStepScreen());
      await shoot('${name}welcome', b, const LoginScreen());
      await open('account', as(owner), const AccountScreen());
      await open('account-guest', as(guest), const AccountScreen());
      await open('files', as(owner), const FilesScreen());
      await open('about', as(owner), const AboutScreen());
      for (final (String state, bool isNew) in const <(String, bool)>[
        ('updates', false),
        ('updates-found', true),
      ]) {
        final UpdateFlow flow = UpdateFlow(UpdateService());
        if (isNew) flow.found(_update);
        await open(state, <Override>[
          ...as(owner),
          updateFlowProvider.overrideWith((_) => flow),
        ], const UpdatesScreen(version: '1.8.0'));
      }
      await shoot('${name}settings-guest', b, const LookHome(),
          overrides: as(guest),
          before: () => tester.tap(find.text('Settings').last));
      await shoot('${name}settings', b, const LookHome(),
          overrides: as(owner),
          before: () => tester.tap(find.text('Settings').last));
      await shoot('${name}settings-end', b, const LookHome(),
          overrides: as(owner), before: () async {
        await tester.tap(find.text('Settings').last);
        await tester.pumpAndSettle();
        await scroll(1500);
      });
      await shoot('${name}restore', b, const RestoreDataScreen(),
          overrides: as(owner, full));
      await shoot('${name}restore-none', b, const RestoreDataScreen(),
          overrides: as(owner, none));
      await shoot('${name}restore-unreadable', b, const RestoreDataScreen(),
          overrides: as(owner, full),
          before: () => tester.tap(find.text('Restore backup')));
      await shoot('${name}widget', b, const LookHome(), before: () async {
        unawaited(showDialog<void>(
            context: tester.element(find.byType(LookHome)),
            builder: (_) => EventWidgetDialog(event: events.get('e2')!)));
      });
      await shoot('${name}search', b, const SearchPage(),
          before: () => tester.enterText(find.byType(TextField), 'r'));
      await shoot('${name}search-nothing', b, const SearchPage(),
          before: () => tester.enterText(find.byType(TextField), 'zz'));
    }
    await shoot('care-settings', light, const Scaffold(),
        before: () async {
      unawaited(Navigator.of(tester.element(find.byType(Scaffold))).push(
          MaterialPageRoute<void>(builder: (_) => const NotificationTimesScreen())));
      await tester.pumpAndSettle();
      await scroll(500);
    });
    await keep(events.clear);
    await shoot('care-no-events', light, const LookHome());
    await keep(care.clear);

    // One event, in each kind of picture and with every kind of number.
    for (final (String name, EventModel Function(EventModel) change)
        in <(String, EventModel Function(EventModel))>[
      ('one-birthday', (EventModel e) => e),
      (
        'one-trip',
        (EventModel e) =>
            e.copyWith(title: 'Trip to Goa', emoji: '✈️', category: 'Travel')
      ),
      (
        'one-wedding',
        (EventModel e) =>
            e.copyWith(title: "Priya's wedding", emoji: '💍', category: 'Other')
      ),
      (
        'one-dentist',
        (EventModel e) =>
            e.copyWith(title: 'Dentist', emoji: '🦷', category: 'Health')
      ),
      (
        'one-other',
        (EventModel e) =>
            e.copyWith(title: 'Something nice', emoji: '⭐', category: 'Other')
      ),
      (
        'one-long',
        (EventModel e) => e.copyWith(
            title: 'A long summer weekend in Copenhagen with the whole family',
            category: 'Other',
            emoji: '🏝️',
            isPinned: true,
            date: DateTime(now.year, now.month, now.day + 1234))
      ),
      (
        'one-years',
        (EventModel e) => e.copyWith(
            date: DateTime(now.year + 2, now.month + 2, now.day + 3),
            recurrence: EventRecurrence.once,
            countUnit: EventCountUnit.years)
      ),
      (
        'one-today',
        (EventModel e) =>
            e.copyWith(date: DateTime(now.year, now.month, now.day))
      ),
      (
        'one-far',
        (EventModel e) => e.copyWith(
            title: 'The next comet',
            emoji: '☄️',
            category: 'Other',
            recurrence: EventRecurrence.once,
            date: DateTime(now.year + 400))
      ),
    ]) {
      await keep(() async {
        await events.clear();
        await folders.clear();
        await events.put(
            'e2',
            change(EventModel.fromMap(<String, dynamic>{
              'id': 'e2',
              'title': 'Aunt Leela',
              'emoji': '🎂',
              'date':
                  DateTime(now.year, now.month, now.day + 7).toIso8601String(),
              'category': 'Birthday',
              'color': 0xFFB8327E,
            })));
      });
      await shoot(name, light, const LookHome());
      await shoot('dark-$name', Brightness.dark, const LookHome());
    }
    await keep(events.clear);
    await shoot('none', light, const LookHome());
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(Hive.close);
  });
}
