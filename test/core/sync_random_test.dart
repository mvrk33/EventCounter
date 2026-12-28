import 'dart:math';

import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import 'fake_devices.dart';

/// Three devices do random things. In the end all of them must hold what the
/// last change of each item left. After changing sync, try more, for example
/// with --dart-define=SEEDS=300, and one with --dart-define=FIRST=37
/// --dart-define=SEEDS=1 to see what it does.
///
/// Each kind of run is also done with one or two devices that still have 1.4.3,
/// as not everybody updates all of theirs.
const int _seeds = int.fromEnvironment('SEEDS', defaultValue: 12);
const int _first = int.fromEnvironment('FIRST');
const int _steps = 60;

void main() {
  useFakeDevices();

  /// [overlapping]: things are done while uploads and syncs are running.
  /// [automatic]: nobody ever asks for a sync, the app is only opened.
  /// [withOld]: not all devices have been updated.
  void check(String name,
      {bool overlapping = false,
      bool automatic = false,
      bool failing = false,
      bool withOld = false}) {
    test(name, () async {
      final List<String> wrong = <String>[];
      for (int seed = _first; seed < _first + _seeds; seed++) {
        useCloud();
        final _Run run = _Run(Random(seed),
            overlapping: overlapping,
            automatic: automatic,
            failing: failing,
            withOld: withOld);
        final List<String> differences = await run.play();
        if (differences.isNotEmpty) wrong.add('seed $seed: $differences');
        if (_seeds == 1) printOnFailure(run.log.join('\n'));
      }
      expect(wrong, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 10)));
  }

  check('devices end up the same');
  check('also when uploads fail part-way', failing: true);
  check('also with changes during uploads', overlapping: true);
  check('also if the app is only opened', automatic: true);

  group('with 1.4.3 on some devices:', () {
    check('devices end up the same', withOld: true);
    check('also when uploads fail part-way', failing: true, withOld: true);
    check('also with changes during uploads', overlapping: true, withOld: true);
    check('also if the app is only opened', automatic: true, withOld: true);
  });
}

class _Run {
  _Run(this.random,
      {required this.overlapping,
      required this.automatic,
      required this.failing,
      required this.withOld});

  final Random random;
  final bool overlapping;
  final bool automatic;
  final bool failing;
  final bool withOld;

  final List<Device> devices = <Device>[];
  final List<String> log = <String>[];
  final List<Future<void>> running = <Future<void>>[];

  /// Backup files that were saved on the way.
  final List<List<EventModel>> files = <List<EventModel>>[];

  // What the last change of each item left: its title, or null if deleted, and
  // whether days are checked in.
  final Map<String, String?> titles = <String, String?>{};
  final Map<String, Map<int, bool>> days = <String, Map<int, bool>>{};

  /// Events that were imported while another device had not uploaded yet that it
  /// had deleted them. Imported items do not count as edited now, or they would
  /// win over real edits, so that deletion may delete them again.
  final Set<String> maybeDeleted = <String>{};

  /// Whether a device ignores older cloud data, so that the cloud may hold the
  /// only copy of an item.
  bool startedFresh = false;
  String currentPassphrase = '';

  static DateTime day(int ago) {
    final DateTime now = DateTime.now();
    return DateTime(now.year, now.month, now.day - ago);
  }

  Future<void> pause(int milliseconds) =>
      Future<void>.delayed(Duration(milliseconds: milliseconds));

  Future<List<String>> play() async {
    final int oldDevices = withOld ? 1 + random.nextInt(2) : 0;
    for (int i = 0; i < 3; i++) {
      final Device d = i < oldDevices
          ? await oldDevice(isQuick: true)
          : await newDevice(isQuick: true);
      await d.sync.markRestoreScreenCompleted();
      if (overlapping) d.pin.beforeEach = () => pause(random.nextInt(25));
      devices.add(d);
    }
    for (int step = 0; step < _steps; step++) {
      // The order of changes must be clear.
      await pause(3);
      final int i = random.nextInt(devices.length);
      final String? action = await act(devices[i], step);
      if (action != null) log.add('$step device $i: $action');
    }
    await Future.wait(running);
    await settle();

    for (final Device d in devices) {
      d.pin.beforeEach = null;
      d.connectivity.online = true;
    }
    for (int round = 0; round < 3; round++) {
      for (final Device d in devices) {
        d.restart();
        await d.sync.stopIgnoringOlderCloudData();
        await decide(d);
        automatic ? await d.sync.refreshIfStale() : await d.sync.synchronize();
        await decide(d);
        await d.sync.refreshIfStale();
      }
    }
    return differences();
  }

  /// What the user does about paused encryption.
  Future<void> decide(Device d) async {
    if (d.sync.encryptionStatus == CloudEncryptionStatus.locked) {
      await d.sync.unlockEncryption(currentPassphrase);
    } else if (d.sync.encryptionStatus == CloudEncryptionStatus.missing) {
      await d.sync.disableEncryption();
    }
  }

  /// Only the local save is waited for while [overlapping].
  Future<void> change(Future<void> saving) async {
    overlapping ? running.add(saving) : await saving;
    await pause(1);
    if (!overlapping) await settleOne();
  }

  Future<void> settleOne() async {
    while (devices.any((Device d) => d.sync.isUploadingItems)) {
      await pause(1);
    }
  }

  T pick<T>(Iterable<dynamic> of) =>
      of.elementAt(random.nextInt(of.length)) as T;

  Future<String?> act(Device d, int step) async {
    final String title = 'title $step';
    final int choice = random.nextInt(100);
    final bool online = d.connectivity.online;
    if (choice < 12) {
      final String id = 'event $step';
      titles[id] = title;
      await change(d.sync.syncEvent(event(id, title: title)));
      return 'add $id';
    }
    if (choice < 34) {
      if (d.events.isEmpty) return null;
      final String id = pick<String>(d.events.keys);
      final bool deletes = choice >= 28;
      titles[id] = deletes ? null : title;
      await change(deletes
          ? d.sync.deleteEvent(id)
          : d.sync.syncEvent(d.events
              .get(id)!
              .copyWith(title: title, updatedAt: DateTime.now())));
      return '${deletes ? 'delete' : 'edit'} $id';
    }
    if (choice < 38) {
      final String id = 'habit $step';
      titles[id] = title;
      days[id] = <int, bool>{};
      await change(d.sync.syncHabit(habit(id).copyWith(title: title)));
      return 'add $id';
    }
    if (choice < 63) {
      if (d.habits.isEmpty) return null;
      final HabitModel h = d.habits.get(pick<String>(d.habits.keys))!;
      final HabitsNotifier habits = HabitsNotifier(
          box: d.habits, syncService: d.sync, uuid: const Uuid());
      if (choice < 56) {
        final int ago = random.nextInt(5);
        days[h.id]?[ago] = !h.isCheckedOn(day(ago));
        // The last change wins as a whole, with the title this device has.
        titles[h.id] = h.title;
        await change(habits.toggleDay(h, day(ago)));
        return 'toggle day $ago of ${h.id}';
      }
      if (choice < 60) {
        titles[h.id] = title;
        await change(habits.editHabit(h, title: title, color: 1, emoji: '📚'));
        return 'rename ${h.id}';
      }
      titles[h.id] = null;
      // If it comes back through a later change elsewhere, that device may not
      // have seen every check-in.
      days.remove(h.id);
      await change(habits.deleteHabit(h.id));
      return 'delete ${h.id}';
    }
    if (choice < 72) {
      d.connectivity.online = !online;
      if (!online) await d.sync.refreshIfStale();
      return online ? 'goes offline' : 'comes online';
    }
    if (!online) return null;
    if (choice < 88) {
      if (overlapping) {
        running.add(d.sync.synchronize());
        return 'starts a sync';
      }
      await decide(d);
      final bool opens = automatic || random.nextBool();
      if (opens) d.restart();
      if (failing && random.nextBool()) {
        int left = random.nextInt(6);
        d.pin.beforeEach = () async {
          if (left-- == 0) throw StateError('failure');
        };
      }
      opens ? await d.sync.refreshIfStale() : await d.sync.synchronize();
      d.pin.beforeEach = null;
      return 'syncs';
    }
    await decide(d);
    if (choice < 92) {
      if (d.sync.encryptionStatus == CloudEncryptionStatus.on) {
        return 'turns encryption off: ${await d.sync.disableEncryption()}';
      }
      final bool done = await d.sync.enableEncryption('passphrase $step');
      if (d.sync.encryptionStatus == CloudEncryptionStatus.on) {
        currentPassphrase = 'passphrase $step';
      }
      return 'turns encryption on: $done';
    }
    // If nobody asks for a sync, a cleared backup stays empty until something
    // changes on that device.
    if (choice < 94 && !startedFresh && !automatic) {
      return 'clears the backup: ${await d.sync.clearCloudBackup()}';
    }
    if (choice < 96 && !overlapping && await d.sync.synchronize()) {
      startedFresh = true;
      await d.sync.startFresh();
      return 'starts fresh';
    }
    if (choice >= 96) return exportOrImport(d);
    return null;
  }

  Future<String> exportOrImport(Device d) async {
    if (files.isEmpty || random.nextBool()) {
      files.add(d.events.values.toList());
      return 'saves a file';
    }
    final List<EventModel> file = files[random.nextInt(files.length)];
    final Map<String, EventModel?> before = <String, EventModel?>{
      for (final EventModel e in file) e.id: d.events.get(e.id),
    };
    final Future<int> importing = d.sync.importEvents(file);
    for (final EventModel e in file) {
      // Deleted events come back. For others the newest version counts.
      if (titles[e.id] == null &&
          !identical(d.events.get(e.id), before[e.id])) {
        titles[e.id] = e.title;
        if (devices.any((Device other) =>
            other != d &&
            (other.meta.get('deleted_events') as Map<dynamic, dynamic>? ??
                    <dynamic, dynamic>{})
                .containsKey(e.id))) {
          maybeDeleted.add(e.id);
        }
      }
    }
    await importing;
    final Future<bool> syncing = d.sync.synchronize();
    overlapping ? running.add(syncing) : await syncing;
    return 'imports a file';
  }

  List<String> differences() {
    final List<String> found = <String>[];
    for (int i = 0; i < devices.length; i++) {
      final Device d = devices[i];
      titles.forEach((String id, String? title) {
        final String? here =
            d.events.get(id)?.title ?? d.habits.get(id)?.title;
        if (here == title) return;
        if (maybeDeleted.contains(id) &&
            here == null &&
            devices.every((Device other) => !other.events.containsKey(id))) {
          return;
        }
        found.add('$id is $here on $i, not $title');
      });
      days.forEach((String id, Map<int, bool> checked) {
        checked.forEach((int ago, bool isChecked) {
          if (d.habits.get(id)?.isCheckedOn(day(ago)) != isChecked) {
            found.add('day $ago of $id is not $isChecked on $i');
          }
        });
      });
      if (d.meta.get('pending_sync') == true) found.add('$i is not done');
    }
    return found;
  }
}
