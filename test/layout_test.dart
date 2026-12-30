import 'dart:io';

import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/auth/screens/app_lock_screen.dart';
import 'package:event_counter/features/auth/screens/lock_step_screen.dart';
import 'package:event_counter/features/auth/screens/login_screen.dart';
import 'package:event_counter/features/auth/screens/restore_data_screen.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/widgets/habit_form.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_form_page.dart';
import 'package:event_counter/features/looks/pages/care_list_page.dart';
import 'package:event_counter/features/looks/pages/care_page.dart';
import 'package:event_counter/features/looks/pages/care_views.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/folder_form_page.dart';
import 'package:event_counter/features/looks/pages/folder_order_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/pages/look_colours_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/own_colour_page.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:event_counter/features/settings/screens/notification_times_screen.dart';
import 'package:event_counter/features/settings/screens/about_screen.dart';
import 'package:event_counter/features/settings/screens/account_screen.dart';
import 'package:event_counter/features/settings/screens/files_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'core/fake_devices.dart';

/// Shows each screen on small phones, turned sideways and with large text, and
/// fails if anything does not fit.
void main() {
  const Map<String, (Size, double)> phones = <String, (Size, double)>{
    'small phone': (Size(320, 600), 1),
    'landscape': (Size(640, 320), 1),
    'large text': (Size(320, 600), 2),
    'large text in landscape': (Size(640, 320), 2),
    'tablet': (Size(1280, 800), 1),
  };

  final DateTime now = DateTime.now();
  final EventModel trip = EventModel.fromMap(<String, dynamic>{
    'id': 'trip',
    'title': 'A summer trip to Copenhagen with the whole family',
    'date': DateTime(now.year, now.month, now.day + 3).toIso8601String(),
    'category': 'Anniversary',
    'emoji': '✈️',
    'countUnit': 'years',
    'recurrence': 'yearly',
    'checklist': <String>['Passport and travel insurance papers', 'Charger'],
    'checklistDone': <String>['Charger'],
    'notes': 'Book the train early.',
    'mood': 'High Energy',
    'durationMinutes': 150,
    'isPinned': true,
    'reminderDays': <int>[0, 1, 7, 30],
  });
  final EventModel old = trip.copyWith(
    id: 'old',
    title: 'Quit smoking',
    date: DateTime(1961, 2, 28),
    recurrence: EventRecurrence.once,
    mode: EventMode.countup,
    isPinned: false,
    notes: '',
  );
  // Another category, and one that is listed both as pinned and as ahead.
  final EventModel wedding = trip.copyWith(
    id: 'wedding',
    title: 'Our wedding in the old town hall',
    date: DateTime(now.year - 12, now.month, now.day + 40),
    category: 'Something of my own',
    countUnit: EventCountUnit.months,
    mode: EventMode.countup,
  );

  late FakeAuth auth;
  late SyncService sync;

  setUpAll(() async {
    // The real fonts: the one for tests is much wider.
    for (final (String family, String file) in <(String, String)>[
      ('Roboto', 'roboto-regular.ttf'),
      ('MaterialIcons', 'materialicons-regular.otf'),
    ]) {
      // The spelling of the file names differs between systems.
      final File font =
          Directory('${_flutterRoot()}/bin/cache/artifacts/material_fonts')
              .listSync()
              .whereType<File>()
              .firstWhere((File f) => f.path.toLowerCase().endsWith(file));
      await (FontLoader(family)
            ..addFont(font
                .readAsBytes()
                .then((Uint8List b) => b.buffer.asByteData())))
          .load();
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
    final Box<Folder> folders =
        await Hive.openBox<Folder>(HiveBoxes.folders, bytes: none);
    final Box<CareTask> care =
        await Hive.openBox<CareTask>(HiveBoxes.care, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: none);
    await Hive.openBox<dynamic>(HiveBoxes.categories, bytes: none);
    final Box<dynamic> meta =
        await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: none);
    await events.putAll(<String, EventModel>{
      for (final EventModel event in <EventModel>[trip, old, wedding])
        event.id: event,
    });
    for (final Folder f in <Folder>[
      folder('full',
          name: 'Everything about the summer with the family',
          categories: <String>['Anniversary', 'Something of my own']),
      folder('empty', name: 'Veterinarian'),
      folder('x', name: 'X'),
    ]) {
      await folders.put(f.id, f.copyWith(order: folders.length));
    }
    // Late with long names, ticked twice, and with more than three due.
    CareTask pills = careTask('pills',
            title: 'Blood pressure tablets before breakfast', folderId: 'full')
        .copyWith(
            start: DateTime(now.year, now.month, now.day - 9),
            times: <int>[0, 480, 1439],
            until: () => DateTime(now.year, now.month, now.day + 9),
            again: CareAgain.halfHour,
            notes: 'With a glass of water, after eating.');
    for (final int minute in <int>[1, 2]) {
      pills = pills.withEntry(
          CareAction.done,
          '${now.year}${'${now.month}'.padLeft(2, '0')}'
          '${'${now.day}'.padLeft(2, '0')}0000',
          now: DateTime(now.year, now.month, now.day, 0, minute));
    }
    await care.putAll(<String, CareTask>{
      'pills': pills,
      for (final (String id, int days) in const <(String, int)>[
        ('nails', -1234), ('plants', -1), ('fleas', 0), ('worms', 0), //
        ('filters', 4321),
      ])
        id: careTask(id,
                title: 'Something to do for $id',
                folderId: 'full',
                every: 999,
                unit: CareUnit.months,
                from: CareFrom.done)
            .copyWith(
                again: CareAgain.daily,
                start: DateTime(now.year, now.month, now.day + days)),
      'paused': careTask('paused', title: 'Veterinarian').copyWith(paused: true),
    });
    await habits.put('open', habit('open').copyWith(title: 'Walk'));
    await habits.put(
      'h',
      habit('h', checkIns: <DateTime>[now])
          .copyWith(title: 'Read twenty pages of a good book'),
    );
    useCloud();
    auth = FakeAuth();
    sync = serviceFor(auth, FakeConnectivity(), events, habits, meta);
  });

  tearDownAll(Hive.close);

  final Map<String, Widget Function()> screens = <String, Widget Function()>{
    for (final LookLayout layout in LookLayout.values)
      'today as ${layout.name}': LookHome.new,
    'habits': () => const _OnTab('Habits'),
    'five weeks': () => const _OnTab('Habits'),
    'settings': () => const _OnTab('Settings'),
    'reminders': NotificationsScreen.new,
    'reminders as cards': NotificationsScreen.new,
    'times of notifications': NotificationTimesScreen.new,
    'folder as a list': () => const FolderPage(id: 'full'),
    'colours': LookColoursPage.new,
    'own colour': () => const OwnColourPage(isAccent: true),
    'event page': () => const EventPage(id: 'trip'),
    'past event': () => const EventPage(id: 'old'),
    'form': EventFormPage.new,
    'habit page': () => const HabitPage(id: 'h'),
    'search': SearchPage.new,
    'folder': () => const FolderPage(id: 'full'),
    'empty folder': () => const FolderPage(id: 'empty'),
    'new folder': () => const FolderFormPage(kind: FolderKind.birthdays),
    'edited folder': () =>
        FolderFormPage(existing: Hive.box<Folder>(HiveBoxes.folders).get('x')),
    'order of folders': FolderOrderPage.new,
    'events of a folder': () => const _FromMenu('Add or remove events'),
    'deleting a folder': () => const _FromMenu('Delete'),
    'all reminders': CareListPage.new,
    'late reminder': () => const CarePage(id: 'nails'),
    'medicine': () => const CarePage(id: 'pills'),
    'paused reminder': () => const CarePage(id: 'paused'),
    'new reminder': CareFormPage.new,
    'open form of a reminder': () => CareFormPage(
        existing: Hive.box<CareTask>(HiveBoxes.care).get('nails')),
    'new habit': HabitForm.new,
    'edited habit': () => HabitForm(
        existing: Hive.box<HabitModel>(HiveBoxes.habits).get('h')),
    'lock': () => const AppLockScreen(onUnlocked: _nothing),
    'lock step': LockStepScreen.new,
    'login': LoginScreen.new,
    'restore': RestoreDataScreen.new,
    'account': AccountScreen.new,
    'files': FilesScreen.new,
    'about': () => const AboutScreen(),
  };

  /// What the user or the phone has set for one of the [screens].
  final Map<String, Override> settings = <String, Override>{
    for (final LookLayout layout in LookLayout.values)
      'today as ${layout.name}': lookLayoutProvider.overrideWith((_) => layout),
    'five weeks': fiveWeeksProvider.overrideWith((_) => true),
    'reminders as cards':
        careCardsProvider(CarePlace.tab).overrideWith((_) => true),
    'folder as a list':
        careCardsProvider(CarePlace.folder).overrideWith((_) => false),
    for (final String page in const <String>[
      'event page',
      'late reminder',
      'open form of a reminder',
    ])
      page: notificationServiceProvider.overrideWithValue(_NotificationsOff()),
  };

  for (final AppLook look in AppLook.values) {
    for (final MapEntry<String, (Size, double)> phone in phones.entries) {
      for (final MapEntry<String, Widget Function()> screen
          in screens.entries) {
        for (final Brightness brightness in Brightness.values) {
          testWidgets(
              '${look.name} ${brightness.name}: ${screen.key} fits: ${phone.key}',
              (WidgetTester tester) async {
            final (Size size, double textScale) = phone.value;
            tester.view.physicalSize = size * 2;
            tester.view.devicePixelRatio = 2;
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(tester.view.reset);
            addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue);

            final Set<String> problems = <String>{};
            final FlutterExceptionHandler? report = FlutterError.onError;
            FlutterError.onError = (FlutterErrorDetails details) {
              final RegExpMatch? where =
                  RegExp(r'lib/(\S+\.dart:\d+)').firstMatch('$details');
              problems.add('${details.exceptionAsString().split('\n').first} '
                  '(${where?[1] ?? 'unknown'})');
            };
            await tester.pumpWidget(ProviderScope(
              overrides: <Override>[
                authServiceProvider.overrideWithValue(auth),
                syncServiceProvider.overrideWithValue(sync),
                lookProvider.overrideWith((_) => look),
                if (settings[screen.key] case final Override setting) setting,
              ],
              child: MaterialApp(
                  theme: look.theme(brightness), home: screen.value()),
            ));
            await tester.runAsync(GoogleFonts.pendingFonts);

            /// Text in too small a space is cut off without an error.
            void checkText() {
              for (final RenderParagraph text in tester
                  .renderObjectList<RenderParagraph>(find.byType(RichText))) {
                if (!text.hasSize || text.size.isEmpty) continue;
                // For the width it was given, not the one it ended up with.
                final double needed =
                    text.getMaxIntrinsicHeight(text.constraints.maxWidth);
                if (needed > text.size.height + 1) {
                  problems.add('Cut off: ${text.text.toPlainText()}');
                }
              }
            }

            await tester.pump(const Duration(seconds: 1));
            if (find.byType(_OnTab).evaluate().isNotEmpty) {
              await tester.tap(find
                  .text(tester.widget<_OnTab>(find.byType(_OnTab)).label)
                  .last);
              await tester.pump(const Duration(seconds: 1));
            }
            if (find.byType(_FromMenu).evaluate().isNotEmpty) {
              final String entry =
                  tester.widget<_FromMenu>(find.byType(_FromMenu)).label;
              await tester.tap(find.byTooltip('More'));
              // The menu begins to open, and is open.
              await tester.pump();
              await tester.pump(const Duration(seconds: 1));
              await tester.tap(find.text(entry).last);
              await tester.pump(const Duration(seconds: 1));
            }
            if (screen.key == 'open form of a reminder') {
              // Not by dragging, which a field below the finger can take.
              final ScrollPosition position = tester
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position;
              for (final String part in <String>[
                'Start, end and history', 'Notification', 'Look and notes', //
              ]) {
                for (int i = 0;
                    i < 60 && find.text(part).hitTestable().evaluate().isEmpty;
                    i++) {
                  position.jumpTo(position.pixels + 60);
                  await tester.pump();
                }
                await tester.tap(find.text(part));
                await tester.pump(const Duration(seconds: 1));
              }
              position.jumpTo(0);
              await tester.pump();
            }
            // Texts that appeared meanwhile may have needed another font.
            await tester.runAsync(GoogleFonts.pendingFonts);
            await tester.pump();
            checkText();
            // Lists only build what is visible.
            final Finder scrollables = find.byType(Scrollable);
            final int pages = screen.key.contains('reminder') ? 12 : 4;
            for (int i = 0; i < pages && scrollables.evaluate().isNotEmpty; i++) {
              if (screen.key == 'open form of a reminder') {
                // Its fields would take the drag.
                final ScrollPosition position = tester
                    .state<ScrollableState>(scrollables.first)
                    .position;
                position.jumpTo(position.pixels + size.height / 3);
              } else {
                await tester.dragFrom(Offset(size.width / 2, size.height * 0.6),
                    const Offset(0, -300));
              }
              await tester.pump(const Duration(milliseconds: 400));
              checkText();
            }
            await tester.runAsync(GoogleFonts.pendingFonts);
            await tester.pump();
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 1));
            FlutterError.onError = report;
            expect(problems, isEmpty);
          });
        }
      }
    }
  }
}

class _NotificationsOff extends NotificationService {
  @override
  Future<bool> hasNotificationPermission() async => false;
}

/// The page of a folder, with what [label] in its menu opens.
class _FromMenu extends StatelessWidget {
  const _FromMenu(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => const FolderPage(id: 'full');
}

class _OnTab extends StatelessWidget {
  const _OnTab(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => const LookHome();
}

void _nothing() {}

String _flutterRoot() =>
    Platform.environment['FLUTTER_ROOT'] ??
    File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
