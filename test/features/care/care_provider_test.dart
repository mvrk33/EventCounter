import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/folders/providers/folders_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import '../../core/fake_devices.dart' show careTask, folder;
import '../classic_app.dart';

void main() {
  useClassicApp();

  DateTime now = DateTime(2026, 5, 3, 14);
  late CareNotifier care;

  setUp(() {
    now = DateTime(2026, 5, 3, 14);
    care = CareNotifier(
        box: careBox, syncService: sync, uuid: const Uuid(), now: () => now);
  });

  tearDown(() => care.dispose());

  Future<CareTask> create({
    int every = 1,
    CareUnit unit = CareUnit.days,
    CareFrom from = CareFrom.plan,
    List<int> times = const <int>[480, 1200],
  }) =>
      care.createTask(
          title: ' Pills ',
          emoji: '💊',
          color: 1,
          every: every,
          unit: unit,
          from: from,
          times: times);

  String? slot(String id) => careStatus(careBox.get(id)!, now).slot?.name;

  test('a new task begins now, without anything that was missed', () async {
    final CareTask task = await create(times: <int>[1200, 480]);
    expect(task.title, 'Pills');
    expect(task.times, <int>[480, 1200]);
    expect(task.again, CareAgain.halfHour);
    expect(slot(task.id), '202605032000');
    final CareTask hours =
        await create(every: 8, unit: CareUnit.hours, times: <int>[]);
    expect(careStatus(careBox.get(hours.id)!, now).state, CareState.due);
  });

  test('done, skipped and undone work on the open time', () async {
    final String id = (await create()).id;
    now = DateTime(2026, 5, 3, 20, 5);
    expect(await care.done(id), '202605032000');
    expect(slot(id), '202605040800');
    expect(await care.skip(id), '202605040800');
    expect(slot(id), '202605042000');
    expect(await care.undo(id), '202605040800');
    expect(await care.undo(id, slot: '202605032000'), '202605032000');
    expect(slot(id), '202605032000');
    expect(await care.undo(id), isNull);
    expect(await care.done('gone'), isNull);
  });

  test('a tick from a notification counts once and keeps its time', () async {
    final String id = (await create()).id;
    for (int i = 0; i < 2; i++) {
      await care.done(id,
          slot: '202605032000',
          at: DateTime(2026, 5, 3, 20, 1),
          entryId: '1777800000000-ab12');
    }
    expect(careBox.get(id)!.ticksOf('202605032000'),
        <DateTime>[DateTime(2026, 5, 3, 20, 1)]);
  });

  test('two changes in the same moment both stay', () async {
    final String id = (await create()).id;
    await Future.wait(<Future<void>>[
      care.done(id, slot: '202605032000'),
      care.done(id, slot: '202605040800'),
      care.editTask(id, title: 'New'),
      care.editTask(id, folderId: 'f1'),
    ]);
    final CareTask task = careBox.get(id)!;
    expect(task.handled.length, 2);
    expect((task.title, task.folderId), ('New', 'f1'));
  });

  test('an edit counts as later than the one before, whatever the clock says',
      () async {
    final String id = (await create()).id;
    now = DateTime(2026, 5, 1);
    final CareTask before = careBox.get(id)!;
    await care.editTask(id, title: 'New', until: () => DateTime(2026, 6));
    final CareTask after = careBox.get(id)!;
    expect(after.until, DateTime(2026, 6));
    expect(before.mergedWith(after).title, 'New');
    expect(after.mergedWith(before), same(after));
    await care.editTask(id, until: () => null);
    expect(careBox.get(id)!.until, isNull);
  });

  test('a new one counted from the last time is not late at once', () async {
    Future<DateTime> first({DateTime? start}) async =>
        careStatus(
                await care.createTask(
                    title: 'Nails',
                    emoji: 'x',
                    color: 1,
                    every: 3,
                    unit: CareUnit.weeks,
                    from: CareFrom.done,
                    start: start,
                    times: <int>[480]),
                now)
            .slot!
            .at;
    expect(await first(), DateTime(2026, 5, 4, 8));
    // Whoever chooses today means it.
    expect(await first(start: DateTime(2026, 5, 3)), DateTime(2026, 5, 3, 8));
  });

  test('an edit says whether there was something to edit', () async {
    final String id = (await create()).id;
    expect(await care.editTask(id, title: 'New'), isTrue);
    expect(await care.editTask(id, title: 'New'), isTrue);
    expect(await care.editTask('gone', title: 'New'), isFalse);
  });

  test('what was due during a pause does not count as missed', () async {
    final String id = (await create()).id;
    await care.setPaused(id, true);
    expect(slot(id), isNull);
    expect(await care.done(id), isNull);
    now = DateTime(2026, 5, 20, 9);
    await care.setPaused(id, false);
    expect(slot(id), '202605202000');
  });

  test('a task that needs a newer version is not edited', () async {
    final CareTask newer = CareTask.fromMap(
        <String, dynamic>{...careTask('n').toJson(), 'needs': 2});
    await careBox.put('n', newer);
    await care.editTask('n', title: 'New');
    await care.setPaused('n', true);
    await care.editTask('n', folderId: 'f');
    expect(careBox.get('n'), same(newer));
    await care.deleteTask('n');
    expect(careBox.isEmpty, isTrue);
  });

  group('the lists', () {
    ProviderContainer container() {
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[syncServiceProvider.overrideWithValue(sync)]);
      addTearDown(container.dispose);
      return container;
    }

    List<String> ids(List<DatedCare> list) =>
        <String>[for (final DatedCare item in list) item.task.id];

    testWidgets('say what is due today, and what is in a folder',
        (WidgetTester tester) async {
      final DateTime today = DateTime.now();
      DateTime day(int offset) =>
          DateTime(today.year, today.month, today.day + offset);
      await tester.runAsync(() async {
        await foldersBox.put('f1', folder('f1'));
        await careBox.putAll(<String, CareTask>{
          'later': careTask('later', folderId: 'f1').copyWith(start: day(3)),
          'paused': careTask('paused', folderId: 'f1').copyWith(paused: true),
          'today': careTask('today', folderId: 'f1'),
          'late': careTask('late', folderId: 'gone', from: CareFrom.done)
              .copyWith(start: day(-3)),
        });
      });
      final ProviderContainer c = container();
      expect(ids(c.read(datedCareProvider)),
          <String>['late', 'today', 'later', 'paused']);
      expect(ids(c.read(careOfFolderProvider('f1'))),
          <String>['today', 'later', 'paused']);
      expect(ids(c.read(careOfFolderProvider(null))), <String>['late']);
      expect(c.read(foldersProvider).length, 1);

      await tester
          .runAsync(() => c.read(careProvider.notifier).done('today'));
      await tester.pump(const Duration(milliseconds: 1));
      // Next on tomorrow, but still before what comes later.
      expect(ids(c.read(datedCareProvider)),
          <String>['late', 'today', 'later', 'paused']);
      expect(c.read(datedCareProvider)[1].status.isOpen, isFalse);
      c.dispose();
    });

    testWidgets('are worked out again when something changes by the clock',
        (WidgetTester tester) async {
      // It began long before it was done, also shortly after midnight.
      final CareTask task = careTask('t', unit: CareUnit.hours)
          .copyWith(start: DateTime.now().subtract(const Duration(days: 3)));
      await tester.runAsync(() => careBox.put(
          't',
          task.withEntry(CareAction.done, 'h1',
              now: DateTime.now(),
              doneAt: DateTime.now().subtract(const Duration(minutes: 50)))));
      final ProviderContainer c = container();
      c.listen(datedCareProvider, (_, __) {});
      final List<DatedCare> before = c.read(datedCareProvider);
      final CareStatus status = before.single.status;
      expect(status.state, CareState.upcoming);
      expect(status.changesAt, status.slot!.at);
      await tester.pump(const Duration(minutes: 5));
      expect(c.read(datedCareProvider), same(before));
      await tester.pump(const Duration(minutes: 6));
      expect(c.read(datedCareProvider), isNot(same(before)));
      c.dispose();
    });
  });
}
