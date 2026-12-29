// On-device performance benchmark with a large, isolated data set.
//
// flutter drive --profile --keep-app-running -d <device> \
//   --driver=test_driver/perf_driver.dart --target=integration_test/perf_test.dart
import 'dart:io';
import 'dart:ui';

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/care_page.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/intl.dart';

const int _eventCount = 300;
const int _habitCount = 30;
const int _folderCount = 30;
const int _careCount = 50;

/// CPU time used by all threads of this process so far, in milliseconds.
int _cpuMs() {
  final String stat = File('/proc/self/stat').readAsStringSync();
  final List<String> fields =
      stat.substring(stat.lastIndexOf(')') + 2).split(' ');
  // utime and stime, in clock ticks of 10 ms.
  return (int.parse(fields[11]) + int.parse(fields[12])) * 10;
}

Map<String, dynamic> _summarize(
    List<FrameTiming> frames, Duration wall, int cpuMs) {
  double at(List<int> sorted, double p) => sorted.isEmpty
      ? 0
      : sorted[((sorted.length - 1) * p).round()] / 1000;
  final List<int> build = frames
      .map((FrameTiming f) => f.buildDuration.inMicroseconds)
      .toList()
    ..sort();
  final List<int> raster = frames
      .map((FrameTiming f) => f.rasterDuration.inMicroseconds)
      .toList()
    ..sort();
  return <String, dynamic>{
    'frames': frames.length,
    'build_p50_ms': at(build, .5),
    'build_p90_ms': at(build, .9),
    'build_p99_ms': at(build, .99),
    'build_max_ms': at(build, 1),
    'raster_p50_ms': at(raster, .5),
    'raster_p90_ms': at(raster, .9),
    'raster_p99_ms': at(raster, .99),
    'raster_max_ms': at(raster, 1),
    'over_16ms': frames
        .where((FrameTiming f) =>
            f.buildDuration.inMicroseconds > 16667 ||
            f.rasterDuration.inMicroseconds > 16667)
        .length,
    // Share of one CPU core in use: a proxy for heat and battery drain.
    'cpu_percent': 100 * cpuMs / wall.inMilliseconds,
  };
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('performance', (WidgetTester tester) async {
    final Map<String, dynamic> report = <String, dynamic>{};
    binding.reportData = report;

    final Directory dir = await Directory.systemTemp.createTemp('perf');
    Hive.init(dir.path);
    Hive.registerAdapter(EventModelAdapter());
    Hive.registerAdapter(HabitModelAdapter());
    Hive.registerAdapter(FolderAdapter());
    Hive.registerAdapter(CareTaskAdapter());
    final Box<EventModel> events =
        await Hive.openBox<EventModel>(HiveBoxes.events);
    final Box<HabitModel> habits =
        await Hive.openBox<HabitModel>(HiveBoxes.habits);
    final Box<Folder> folders = await Hive.openBox<Folder>(HiveBoxes.folders);
    final Box<CareTask> care = await Hive.openBox<CareTask>(HiveBoxes.care);
    await Hive.openBox<dynamic>(HiveBoxes.settings);
    await Hive.openBox<dynamic>(HiveBoxes.syncMeta);

    final DateTime now = DateTime.now();
    await events.putAll(<String, EventModel>{
      for (int i = 0; i < _eventCount; i++)
        'e$i': EventModel(
          id: 'e$i',
          title: 'Event number $i',
          // Old recurring dates are the expensive case.
          date: DateTime(now.year - i % 12, now.month, now.day + i % 90),
          category: const <String>['Birthday', 'Work', 'Travel'][i % 3],
          color: const <int>[0xFF3F51B5, 0xFFE91E63, 0xFF009688][i % 3],
          emoji: const <String>['🎂', '💼', '✈️'][i % 3],
          notes: 'Some notes for this event',
          mode: i.isEven ? EventMode.countdown : EventMode.countup,
          reminderDays: const <int>[0, 1],
          countUnit: EventCountUnit.values[i % 3],
          recurrence: EventRecurrence.values[i % 4],
          folderId: i % 3 == 0 ? 'f${i % _folderCount}' : null,
          createdAt: now,
          updatedAt: now,
        ),
    });
    await habits.putAll(<String, HabitModel>{
      for (int i = 0; i < _habitCount; i++)
        'h$i': HabitModel(
          id: 'h$i',
          title: 'Habit $i',
          color: 0xFF4CAF50,
          emoji: '📚',
          checkIns: <DateTime>[
            for (int d = 200; d > 0; d--)
              DateTime(now.year, now.month, now.day - d),
          ],
          currentStreak: 200,
          longestStreak: 200,
          createdAt: now,
          updatedAt: now,
        ),
    });

    await folders.putAll(<String, Folder>{
      for (int i = 0; i < _folderCount; i++)
        'f$i': Folder(
          id: 'f$i',
          name: 'Folder $i',
          emoji: '🐶',
          color: 0xFF3F51B5,
          kindName: FolderKind.own.name,
          order: i,
          createdAt: now,
          updatedAt: now,
        ),
    });
    // Taken three times a day until yesterday, which is as much as is kept.
    const List<int> times = <int>[8 * 60, 14 * 60, 20 * 60];
    final Map<String, String> log = <String, String>{
      for (int d = CareTask.maxLog ~/ times.length; d > 0; d--)
        for (final int time in times)
          if (DateTime(now.year, now.month, now.day - d, time ~/ 60)
              case final DateTime at)
            '${at.millisecondsSinceEpoch}-perf':
                '${DateFormat('yyyyMMddHHmm').format(at)}|d'
                    '|${at.millisecondsSinceEpoch}',
    };
    await care.putAll(<String, CareTask>{
      for (int i = 0; i < _careCount; i++)
        'c$i': CareTask(
          id: 'c$i',
          folderId: 'f${i % _folderCount}',
          title: 'Medicine $i',
          emoji: '💊',
          color: 0xFF43A047,
          every: 1,
          unitName: CareUnit.days.name,
          fromName: CareFrom.plan.name,
          start: DateTime(now.year, now.month, now.day - 200),
          times: times,
          log: log,
          createdAt: now,
          editedAt: now,
          updatedAt: now,
        ),
    });

    final List<FrameTiming> frames = <FrameTiming>[];
    binding.addTimingsCallback(frames.addAll);

    Future<void> measure(String name, Future<void> Function() action) async {
      // Timings arrive in batches of up to a second.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      frames.clear();
      final int cpuBefore = _cpuMs();
      final Stopwatch watch = Stopwatch()..start();
      await action();
      watch.stop();
      final int cpu = _cpuMs() - cpuBefore;
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      report[name] = _summarize(List<FrameTiming>.of(frames), watch.elapsed, cpu);
    }

    Future<void> wait(int ms) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    Future<void> scroll(Finder finder, {int flings = 5}) async {
      for (final double dy in <double>[-1, 1]) {
        for (int i = 0; i < flings; i++) {
          await tester.fling(finder, Offset(0, 500 * dy), 3000,
              warnIfMissed: false);
          await wait(500);
        }
      }
    }

    // Control: what the test harness costs without any app content.
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await measure('blank_idle_3s', () => wait(3000));

    late BuildContext context;
    await measure('open_board', () async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppLook.classic.theme(Brightness.light),
          darkTheme: AppLook.classic.theme(Brightness.dark),
          home: Builder(builder: (BuildContext c) {
            context = c;
            return const LookHome();
          }),
        ),
      ));
      await wait(1500);
    });
    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(LookHome)));

    await measure('board_idle_5s', () => wait(5000));
    final Finder board = find.byType(CustomScrollView).first;
    await measure('board_scroll', () => scroll(board));

    for (final LookLayout layout in <LookLayout>[
      LookLayout.compact,
      LookLayout.cards,
    ]) {
      container.read(lookLayoutProvider.notifier).state = layout;
      await wait(800);
      await measure('${layout.name}_scroll', () => scroll(board));
    }
    container.read(lookLayoutProvider.notifier).state = LookLayout.list;
    await wait(800);

    final NavigatorState navigator = Navigator.of(context);
    navigator.push(
        MaterialPageRoute<void>(builder: (_) => const SearchPage()));
    await wait(1000);
    await measure('search_typing', () async {
      for (final String text in <String>['e', 'ev', 'event 1', 'event', '']) {
        await tester.enterText(find.byType(TextField), text);
        await wait(400);
      }
    });
    navigator.pop();
    await wait(600);

    await measure('switch_tabs', () async {
      for (final LookPage page in <LookPage>[
        LookPage.habits,
        LookPage.reminders,
        LookPage.settings,
        LookPage.today,
        LookPage.habits,
      ]) {
        await tester.tap(find.byWidgetPredicate(
            (Widget w) =>
                w is FluentPicture && w.name == tabPictures[page]));
        await wait(700);
      }
    });
    await measure('habits_scroll',
        () => scroll(find.byType(Scrollable).first, flings: 3));
    await measure('habits_idle_3s', () => wait(3000));

    await measure('open_reminder', () async {
      navigator.push(MaterialPageRoute<void>(
          builder: (_) => const CarePage(id: 'c0')));
      await wait(1000);
    });
    await measure('reminder_scroll',
        () => scroll(find.byType(Scrollable).first, flings: 2));
    navigator.pop();
    await wait(600);

    await measure('open_editor', () async {
      navigator.push(MaterialPageRoute<void>(
          builder: (_) => const EventFormPage()));
      await wait(1000);
    });
    await measure('editor_typing', () async {
      const String title = 'Mum birthday party';
      for (int i = 1; i <= title.length; i++) {
        await tester.enterText(
            find.byType(TextField).first, title.substring(0, i));
        await wait(120);
      }
      await wait(600);
    });
    await measure('editor_scroll',
        () => scroll(find.byType(Scrollable).first, flings: 2));
    await measure('editor_idle_3s', () => wait(3000));
    navigator.pop();
    await wait(600);

    final Stopwatch filter = Stopwatch()..start();
    for (int i = 0; i < 50; i++) {
      container.invalidate(datedEventsProvider);
      container.read(boardDataProvider);
    }
    report['filter_sort_ms'] = filter.elapsedMicroseconds / 50 / 1000;

    final Stopwatch theme = Stopwatch()..start();
    for (final Brightness brightness in Brightness.values) {
      buildLookTheme(AppLook.classic.views.style(brightness), brightness);
    }
    report['build_themes_ms'] = theme.elapsedMicroseconds / 1000;

    report['rss_mb'] = ProcessInfo.currentRss / (1 << 20);
    report['max_rss_mb'] = ProcessInfo.maxRss / (1 << 20);
    report['image_cache_mb'] =
        PaintingBinding.instance.imageCache.currentSizeBytes / (1 << 20);
    report['refresh_rate'] =
        PlatformDispatcher.instance.views.first.display.refreshRate;
    SchedulerBinding.instance.removeTimingsCallback(frames.addAll);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
