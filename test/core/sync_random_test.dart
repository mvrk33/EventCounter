import 'dart:math';

import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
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
/// as not everybody updates all of theirs, and with folders and care tasks, which
/// those do not know.
const int _seeds = int.fromEnvironment('SEEDS', defaultValue: 12);
const int _first = int.fromEnvironment('FIRST');
const int _steps = 60;

void main() {
  useFakeDevices();

  /// [overlapping]: things are done while uploads and syncs are running.
  /// [automatic]: nobody ever asks for a sync, the app is only opened.
  /// [withOld]: not all devices have been updated.
  /// [withFolders]: folders are changed too, and events put into them.
  /// [withCare]: care tasks are ticked and changed too.
  void check(String name,
      {bool overlapping = false,
      bool automatic = false,
      bool failing = false,
      bool withOld = false,
      bool withFolders = false,
      bool withCare = false}) {
    test(name, () async {
      final List<String> wrong = <String>[];
      for (int seed = _first; seed < _first + _seeds; seed++) {
        useCloud();
        final _Run run = _Run(Random(seed),
            overlapping: overlapping,
            automatic: automatic,
            failing: failing,
            withOld: withOld,
            withFolders: withFolders,
            withCare: withCare);
        final List<String> differences = await run.play();
        if (differences.isNotEmpty) {
          wrong.add('seed $seed: $differences');
          // The same seed can end well the next time, as it depends on timing.
          printOnFailure('seed $seed:\n${run.log.join('\n')}');
        }
      }
      expect(wrong, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 10)));
  }

  void checkAll(
      {bool withOld = false, bool withFolders = false, bool withCare = false}) {
    check('devices end up the same',
        withOld: withOld, withFolders: withFolders, withCare: withCare);
    check('also when uploads fail part-way',
        failing: true,
        withOld: withOld,
        withFolders: withFolders,
        withCare: withCare);
    check('also with changes during uploads',
        overlapping: true,
        withOld: withOld,
        withFolders: withFolders,
        withCare: withCare);
    check('also if the app is only opened',
        automatic: true,
        withOld: withOld,
        withFolders: withFolders,
        withCare: withCare);
  }

  checkAll();
  group('with 1.4.3 on some devices:', () => checkAll(withOld: true));
  group('with folders:', () => checkAll(withFolders: true));
  group('with folders, and 1.4.3 on some devices:',
      () => checkAll(withOld: true, withFolders: true));
  group('with care tasks:', () => checkAll(withCare: true));
  group('with care tasks and folders, and 1.4.3 on some devices:',
      () => checkAll(withOld: true, withFolders: true, withCare: true));
}

class _Run {
  _Run(this.random,
      {required this.overlapping,
      required this.automatic,
      required this.failing,
      required this.withOld,
      required this.withFolders,
      required this.withCare});

  final Random random;
  final bool overlapping;
  final bool automatic;
  final bool failing;
  final bool withOld;
  final bool withFolders;
  final bool withCare;

  final List<Device> devices = <Device>[];
  final List<String> log = <String>[];
  final List<Future<void>> running = <Future<void>>[];

  /// Backup files that were saved on the way.
  final List<List<EventModel>> files = <List<EventModel>>[];

  // What the last change of each item left: its title, or null if deleted, and
  // whether days are checked in.
  final Map<String, String?> titles = <String, String?>{};
  final Map<String, Map<int, bool>> days = <String, Map<int, bool>>{};

  // The name of each folder, or null if deleted, and the folder of each event
  // after a change by a device that knew it, unless different ones have met.
  final Map<String, String?> folderNames = <String, String?>{};
  final Map<String, String?> folderOf = <String, String?>{};

  /// Titles that events can have instead of the one in [titles]: a change of the
  /// folder comes from a device with another title. Whether that one was edited
  /// there, or is only an old one, depends on what the device had uploaded.
  final Map<String, Set<String>> otherTitles = <String, Set<String>>{};
  final Map<String, Set<String>> allTitles = <String, Set<String>>{};

  /// All folders that were chosen for an event. One of them must be left after a
  /// change by a device that did not know the choice, but not for those in
  /// [mayLeaveFolder]: no device may still have had it when they came back.
  final Map<String, Set<String?>> choices = <String, Set<String?>>{};
  final Set<String> mayLeaveFolder = <String>{};

  // The title that the last edit of each care task left, or null if deleted, and
  // the last thing done about each slot. After a deletion, what was there before
  // may or may not come back with a tick from another device, but the same on all.
  final Map<String, String?> careTitles = <String, String?>{};
  final Map<String, Map<String, CareAction>> careSlots =
      <String, Map<String, CareAction>>{};
  final Set<String> mayHaveOldTitle = <String>{};

  /// Events that two devices changed at almost the same time, while the upload of
  /// the first was still running. The app then keeps both changes if it can, and
  /// else the later version as a whole, see SyncService. All devices must still
  /// end up with the same one.
  final Set<String> changedAtOnce = <String>{};
  final Map<String, (Device, DateTime)> _lastChange =
      <String, (Device, DateTime)>{};
  static const Duration _atOnce = Duration(milliseconds: 150);

  void noteDevice(Device d, String id) {
    final DateTime now = DateTime.now();
    if (overlapping) {
      if (_lastChange[id] case (final Device other, final DateTime at)
          when other != d && now.difference(at) < _atOnce) {
        changedAtOnce.add(id);
      }
    }
    _lastChange[id] = (d, now);
  }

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
      if (action != null) {
        final DateTime now = DateTime.now();
        log.add('$step ${now.second}.${'${now.millisecond}'.padLeft(3, '0')} '
            'device $i: $action');
      }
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

  /// Takes note of the folder that a change of the title of [event] saves with
  /// it. If another one was chosen elsewhere, one of them is left.
  void noteFolder(EventModel event) {
    if (event.hasFolderField) {
      (choices[event.id] ??= <String?>{}).add(event.folderId);
    }
    if (!event.hasFolderField || folderOf[event.id] != event.folderId) {
      folderOf.remove(event.id);
    }
  }

  void noteTitle(String id, String title) {
    titles[id] = title;
    otherTitles.remove(id);
    (allTitles[id] ??= <String>{}).add(title);
  }

  Future<String?> changeFolders(Device d, int step) async {
    if (!d.knowsFolders) return null;
    final int choice = random.nextInt(100);
    if (choice < 50) {
      if (d.events.isEmpty) return null;
      final String? folderId = pick<String?>(<String?>[
        ...d.folders.keys, 'gone', EventModel.noFolder, //
      ]);
      final EventModel before = d.events.get(pick<String>(d.events.keys))!;
      final EventModel changed = before.copyWith(
          folderId: () => folderId, updatedAt: DateTime.now());
      noteDevice(d, changed.id);
      if (titles[changed.id] == null) {
        // Deleted elsewhere. Another device can still have an edit from before.
        titles[changed.id] = changed.title;
        otherTitles[changed.id] = <String>{...?allTitles[changed.id]};
      } else if (titles[changed.id] != changed.title) {
        (otherTitles[changed.id] ??= <String>{}).add(changed.title);
      }
      // Choosing the one it is in is no change, which another one could lose to.
      if (before.hasFolderField && before.folderId == folderId) {
        noteFolder(changed);
      } else {
        folderOf[changed.id] = folderId;
      }
      (choices[changed.id] ??= <String?>{}).add(folderId);
      await change(d.sync.syncEvent(changed));
      return 'put ${changed.id} into $folderId';
    }
    final String id = choice < 60
        ? FolderKind.health.firstId
        : choice < 75 || d.folders.isEmpty
            ? 'folder $step'
            : pick<String>(d.folders.keys);
    if (choice >= 90 && d.folders.containsKey(id)) {
      folderNames[id] = null;
      await change(d.sync.deleteFolder(id));
      return 'delete $id';
    }
    folderNames[id] = 'name $step';
    await change(d.sync.syncFolder(folder(id, name: 'name $step')));
    return 'save $id';
  }

  Future<String?> changeCare(Device d, int step) async {
    // Those that know folders are up to date.
    if (!d.knowsFolders) return null;
    final CareNotifier care = CareNotifier(
        box: d.care, syncService: d.sync, uuid: const Uuid());
    final String title = 'title $step';
    final int choice = random.nextInt(100);
    if (choice < 15 || d.care.isEmpty) {
      final String id = 'care $step';
      careTitles[id] = title;
      careSlots[id] = <String, CareAction>{};
      await change(d.sync.syncCare(careTask(id, title: title)));
      return 'add $id';
    }
    final String id = pick<String>(d.care.keys);
    if (choice < 70) {
      // Few, so that two devices often tick the same one.
      final String slot = '2026010${1 + random.nextInt(4)}';
      final CareAction action =
          CareAction.values[random.nextInt(CareAction.values.length)];
      final bool isTicked = d.care.get(id)!.handled.containsKey(slot);
      if (action == CareAction.undone && !isTicked) return null;
      if (careTitles[id] == null) {
        // Deleted elsewhere, which this device has not heard of.
        careTitles[id] = d.care.get(id)!.title;
        mayHaveOldTitle.add(id);
      }
      (careSlots[id] ??= <String, CareAction>{})[slot] = action;
      await change(switch (action) {
        CareAction.done => care.done(id, slot: slot),
        CareAction.skipped => care.skip(id, slot: slot),
        CareAction.undone => care.undo(id, slot: slot),
      });
      return '${action.name} $slot of $id';
    }
    if (choice < 92) {
      careTitles[id] = title;
      mayHaveOldTitle.remove(id);
      await change(care.editTask(id,
          title: title,
          folderId: 'folder ${random.nextInt(3)}',
          every: 1 + random.nextInt(3),
          from: CareFrom.values[random.nextInt(2)],
          start: random.nextBool()
              ? null
              : DateTime(2026, 1, 1 + random.nextInt(4))));
      return 'edit $id';
    }
    careTitles[id] = null;
    careSlots.remove(id);
    await change(care.deleteTask(id));
    return 'delete $id';
  }

  Future<String?> act(Device d, int step) async {
    if (withCare && random.nextInt(3) == 0) return changeCare(d, step);
    if (withFolders && random.nextInt(4) == 0) return changeFolders(d, step);
    final String title = 'title $step';
    final int choice = random.nextInt(100);
    final bool online = d.connectivity.online;
    if (choice < 12) {
      final String id = 'event $step';
      noteTitle(id, title);
      await change(d.sync.syncEvent(event(id, title: title)));
      return 'add $id';
    }
    if (choice < 34) {
      if (d.events.isEmpty) return null;
      final String id = pick<String>(d.events.keys);
      final bool deletes = choice >= 28;
      noteDevice(d, id);
      if (deletes) {
        titles[id] = null;
        folderOf.remove(id);
        mayLeaveFolder.add(id);
      } else {
        noteTitle(id, title);
        noteFolder(d.events.get(id)!);
      }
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
    // An old device can upload an event without its folder, and leaves folders and
    // care tasks behind when it changes the encryption. That is only put right by a device
    // that has them, so they must not all have been removed.
    if (choice < 96 &&
        !overlapping &&
        !(withOld && (withFolders || withCare)) &&
        await d.sync.synchronize()) {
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
    final List<EventModel> file = <EventModel>[
      for (final EventModel e in files[random.nextInt(files.length)])
        // Adding a choice of folder to another version makes that up to 51 ms
        // newer. Here, unlike with people, it could then win over the next edit.
        if (d.events.get(e.id)?.hasFolderField == e.hasFolderField ||
            !d.events.containsKey(e.id))
          e,
    ];
    final Map<String, EventModel?> before = <String, EventModel?>{
      for (final EventModel e in file) e.id: d.events.get(e.id),
    };
    final Future<int> importing = d.sync.importEvents(file);
    for (final EventModel e in file) {
      // Deleted events come back. For others the newest version counts.
      if (titles[e.id] == null &&
          !identical(d.events.get(e.id), before[e.id])) {
        titles[e.id] = e.title;
        otherTitles[e.id] = <String>{...?allTitles[e.id]};
        folderOf.remove(e.id);
        mayLeaveFolder.add(e.id);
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
        final bool wasAtOnce = changedAtOnce.contains(id) &&
            here != null &&
            (allTitles[id]?.contains(here) ?? false);
        if (title != null &&
            (wasAtOnce || (otherTitles[id]?.contains(here) ?? false))) {
          final String? first = devices.first.events.get(id)?.title;
          if (here != first) found.add('$id is $here on $i, elsewhere $first');
          return;
        }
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
    return found..addAll(folderDifferences())..addAll(careDifferences());
  }

  Iterable<String> careDifferences() sync* {
    final List<Device> updated =
        devices.where((Device d) => d.knowsFolders).toList();
    String? contentOf(Device d, String id) {
      final CareTask? task = d.care.get(id);
      if (task == null) return null;
      // The order in which entries were added does not matter.
      final List<String> log = <String>[
        for (final MapEntry<String, String> e in task.log.entries)
          '${e.key} ${e.value}',
      ]..sort();
      return '${task.title} ${task.folderId} ${task.every} $log '
          '${task.updatedAt.millisecondsSinceEpoch}';
    }

    for (final Device d in updated) {
      final int i = devices.indexOf(d);
      for (final String id in careTitles.keys) {
        final String? content = contentOf(d, id);
        if (content != contentOf(updated.first, id)) {
          yield '$id is $content on $i and different elsewhere';
        }
        final String? title = careTitles[id];
        final String? here = d.care.get(id)?.title;
        if (mayHaveOldTitle.contains(id) && title != null
            ? here == null
            : here != title) {
          yield '$id is $here on $i, not $title';
        }
        final Map<String, CareEntry>? handled = d.care.get(id)?.handled;
        careSlots[id]?.forEach((String slot, CareAction action) {
          final CareAction last = handled?[slot]?.action ?? CareAction.undone;
          if (last != action) wrongSlots.add('$slot of $id is $last on $i');
        });
      }
    }
    yield* wrongSlots;
  }

  final List<String> wrongSlots = <String>[];

  Iterable<String> folderDifferences() sync* {
    final List<Device> updated =
        devices.where((Device d) => d.knowsFolders).toList();
    for (final Device d in updated) {
      final int i = devices.indexOf(d);
      for (final String id in <String>{
        ...folderNames.keys,
        ...d.folders.keys.cast<String>(),
      }) {
        final String? here = d.folders.get(id)?.name;
        if (here != updated.first.folders.get(id)?.name) {
          yield '$id is $here on $i and different elsewhere';
        }
        if (here != folderNames[id]) {
          yield '$id is $here on $i, not ${folderNames[id]}';
        }
      }
      for (final EventModel e in d.events.values) {
        final String? here = e.folderId;
        if (here != updated.first.events.get(e.id)?.folderId) {
          yield '${e.id} is in $here on $i and elsewhere in another folder';
        }
        if (changedAtOnce.contains(e.id) &&
            (choices[e.id] ?? <String?>{}).contains(here)) {
          continue;
        }
        if (folderOf.containsKey(e.id)
            ? here != folderOf[e.id]
            : !mayLeaveFolder.contains(e.id) &&
                !(choices[e.id] ?? <String?>{null}).contains(here)) {
          yield '${e.id} is in $here on $i, not in ${folderOf[e.id]} or one of '
              '${choices[e.id]}';
        }
      }
    }
  }
}
