import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../care_status.dart';
import '../models/care_task.dart';

/// All care tasks, the oldest first.
final StateNotifierProvider<CareNotifier, List<CareTask>> careProvider =
    StateNotifierProvider<CareNotifier, List<CareTask>>((Ref ref) {
  return CareNotifier(
    box: Hive.box<CareTask>(HiveBoxes.care),
    syncService: ref.read(syncServiceProvider),
    uuid: ref.read(uuidProvider),
  );
});

class CareNotifier extends StateNotifier<List<CareTask>> {
  CareNotifier({
    required Box<CareTask> box,
    required SyncService syncService,
    required Uuid uuid,
    DateTime Function() now = DateTime.now,
  })  : _box = box,
        _syncService = syncService,
        _uuid = uuid,
        _now = now,
        super(_sorted(box.values)) {
    _listenBox();
  }

  final Box<CareTask> _box;
  final SyncService _syncService;
  final Uuid _uuid;
  final DateTime Function() _now;
  late final ValueListenable<Box<CareTask>> _boxListenable = _box.listenable();
  Timer? _refresh;
  VoidCallback? _boxListener;

  void _listenBox() {
    // A bulk write reports every item separately; rebuild the list once.
    _boxListener = () => _refresh ??= Timer(Duration.zero, () {
          _refresh = null;
          state = _sorted(_box.values);
        });
    _boxListenable.addListener(_boxListener!);
  }

  @override
  void dispose() {
    _refresh?.cancel();
    if (_boxListener != null) {
      _boxListenable.removeListener(_boxListener!);
    }
    super.dispose();
  }

  static List<CareTask> _sorted(Iterable<CareTask> tasks) =>
      tasks.toList(growable: false)
        ..sort((CareTask a, CareTask b) {
          final int byAge = a.createdAt.compareTo(b.createdAt);
          return byAge != 0 ? byAge : a.id.compareTo(b.id);
        });

  /// Makes a task that begins today, or on [start]. For hours, that is the
  /// moment of the first time. Of the [times], in minutes after midnight, those
  /// that are over today do not count as missed.
  Future<CareTask> createTask({
    required String title,
    required String emoji,
    required int color,
    required int every,
    required CareUnit unit,
    CareFrom from = CareFrom.plan,
    String folderId = '',
    String notes = '',
    DateTime? start,
    List<int> times = const <int>[],
    DateTime? until,
    bool remind = true,
    CareAgain? again,
  }) async {
    final DateTime now = _now();
    final CareTask made = withRhythm(
      CareTask(
        id: _uuid.v4(),
        folderId: folderId,
        title: title.trim(),
        emoji: emoji,
        color: color,
        notes: notes,
        every: every,
        unitName: unit.name,
        fromName: (unit == CareUnit.hours ? CareFrom.done : from).name,
        start: start ?? now,
        since: now,
        until: until,
        remind: remind,
        againName:
            (again ?? (times.isEmpty ? CareAgain.daily : CareAgain.halfHour))
                .name,
        createdAt: now,
        editedAt: now,
        updatedAt: now,
      ),
      now,
      times: times,
    );
    final CareTask task =
        start == null ? withFirstTimeAhead(made, now) : made;
    await _syncService.syncCare(task);
    return task;
  }

  /// Saves [change] of the latest version, as a sync may have changed the task
  /// since it was shown. Returns false, and does nothing, if it is gone or needs a
  /// newer version of the app, see [CareTask.canEdit].
  Future<bool> _edit(
      String id, CareTask Function(CareTask latest, DateTime now) change) async {
    final CareTask? latest = _box.get(id);
    if (latest == null || !latest.canEdit) return false;
    final DateTime now = _now();
    final CareTask changed = change(latest, now);
    if (identical(changed, latest)) return true;
    // Later than the edit before it, even if the clock was set back.
    final DateTime after =
        latest.editedAt.add(const Duration(milliseconds: 1));
    await _syncService.syncCare(changed.copyWith(
      editedAt: now.isAfter(after) ? now : after,
      updatedAt: now.isAfter(after) ? now : after,
    ));
    return true;
  }

  /// Whether the task is still there. The list can be a moment behind.
  bool has(String id) => _box.containsKey(id);

  /// Changes what is given and keeps the rest. For what happens to the times
  /// that are due, see [withRhythm]. [until] is a function, as it can also be
  /// set to null. Returns false if the task cannot be edited any more.
  Future<bool> editTask(
    String id, {
    String? title,
    String? emoji,
    int? color,
    String? notes,
    String? folderId,
    int? every,
    CareUnit? unit,
    CareFrom? from,
    DateTime? start,
    List<int>? times,
    DateTime? Function()? until,
    bool? remind,
    CareAgain? again,
  }) =>
      _edit(
        id,
        (CareTask latest, DateTime now) => withRhythm(
          latest,
          now,
          every: every,
          unit: unit,
          from: from,
          start: start,
          times: times,
        ).copyWith(
          title: title?.trim(),
          emoji: emoji,
          color: color,
          notes: notes,
          folderId: folderId,
          until: until,
          remind: remind,
          again: again,
        ),
      );

  /// Ticks what is open, or else what is next, and returns its slot. Pass it to
  /// [undo] to take that back. Null if nothing was ticked: the task is gone,
  /// paused or finished.
  ///
  /// With a [slot], that one is ticked in any case. [at] is when it was done, if
  /// not now. An [entryId], `<ms>-<4 characters>`, is for a tick from a
  /// notification: if it comes twice, it counts once.
  Future<String?> done(String id,
          {String? slot, DateTime? at, String? entryId}) =>
      _enter(id, CareAction.done, slot, at: at, entryId: entryId);

  /// Like [done], but it was not done. If the rhythm counts from the last time,
  /// it goes on from now.
  Future<String?> skip(String id,
          {String? slot, DateTime? at, String? entryId}) =>
      _enter(id, CareAction.skipped, slot, at: at, entryId: entryId);

  /// Takes back what was done about [slot], or about the one that was ticked or
  /// skipped last. Returns that slot, or null if there is none.
  Future<String?> undo(String id, {String? slot}) async {
    final Map<String, CareEntry> handled =
        _box.get(id)?.handled ?? const <String, CareEntry>{};
    CareEntry? last = handled[slot];
    if (slot == null) {
      for (final CareEntry entry in handled.values) {
        if (last == null || CareEntry.compareIds(entry.id, last.id) > 0) {
          last = entry;
        }
      }
    }
    return last == null ? null : _enter(id, CareAction.undone, last.slot);
  }

  Future<String?> _enter(String id, CareAction action, String? slot,
      {DateTime? at, String? entryId}) async {
    final CareTask? latest = _box.get(id);
    if (latest == null || !latest.isUnderstood) return null;
    final DateTime now = _now();
    final String? name = slot ?? careStatus(latest, now).slot?.name;
    if (name == null) return null;
    final CareTask changed = latest.withEntry(action, name,
        now: now, doneAt: at, entryId: entryId);
    if (!identical(changed, latest)) await _syncService.syncCare(changed);
    return name;
  }

  /// A paused task is never due. When it goes on, what was due meanwhile does
  /// not count as missed.
  Future<void> setPaused(String id, bool paused) => _edit(
      id,
      (CareTask latest, DateTime now) => latest.paused == paused
          ? latest
          : latest.copyWith(paused: paused, since: paused ? null : () => now));

  /// Puts tasks into the folder with the id [folderId], or into none if that is
  /// empty.
  Future<void> moveTasks(Iterable<String> ids, String folderId) =>
      Future.wait(<Future<void>>[
        for (final String id in ids.toSet())
          _edit(
              id,
              (CareTask latest, _) => latest.folderId == folderId
                  ? latest
                  : latest.copyWith(folderId: folderId)),
      ]);

  Future<void> deleteTask(String id) => _syncService.deleteCare(id);

  /// Returns how many tasks were new or newer than the local copy.
  Future<int> importTasks(List<CareTask> tasks) =>
      _syncService.importCare(tasks);
}

/// A task with what is to be done next.
typedef DatedCare = ({CareTask task, CareStatus status});

/// All care tasks with their status: what is open first, then by when they are
/// due, and at the end those that are paused or finished. Follows the clock.
final Provider<List<DatedCare>> datedCareProvider =
    Provider<List<DatedCare>>((Ref ref) {
  final List<CareTask> tasks = ref.watch(careProvider);
  // At least once a day, so that a wait is never too long for a timer.
  ref.watch(todayProvider);
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);

  final DateTime now = DateTime.now();
  final List<DatedCare> dated = <DatedCare>[
    for (final CareTask task in tasks)
      (task: task, status: careStatus(task, now)),
  ];
  DateTime? next;
  for (final DatedCare item in dated) {
    final DateTime? at = item.status.changesAt;
    if (at != null && (next == null || at.isBefore(next))) next = at;
  }
  if (next != null && next.difference(now) <= const Duration(days: 1)) {
    // A little later, as a timer can be early by the clock.
    final Timer timer = Timer(
        next.difference(now) + const Duration(milliseconds: 5),
        ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }

  int compare(DatedCare a, DatedCare b) {
    final CareSlot? first = a.status.slot;
    final CareSlot? second = b.status.slot;
    if (first == null || second == null) {
      return (first == null ? 1 : 0) - (second == null ? 1 : 0);
    }
    return first.at.compareTo(second.at);
  }

  // Sorting does not keep the order of what is due at the same time.
  final List<(int, DatedCare)> numbered = dated.indexed.toList()
    ..sort(((int, DatedCare) a, (int, DatedCare) b) {
      final int byTime = compare(a.$2, b.$2);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  return <DatedCare>[for (final (_, DatedCare item) in numbered) item];
});

/// What is overdue, due now, or due later today, the earliest first.
final Provider<List<DatedCare>> careDueProvider =
    Provider<List<DatedCare>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  final DateTime tomorrow = DateTime(today.year, today.month, today.day + 1);
  return <DatedCare>[
    for (final DatedCare item in ref.watch(datedCareProvider))
      if (item.status.slot case final CareSlot slot
          when slot.at.isBefore(tomorrow))
        item,
  ];
});

/// The tasks in the folder with this id, in the order of [datedCareProvider].
/// With null, those that are in no folder, also because theirs was deleted.
final AutoDisposeProviderFamily<List<DatedCare>, String?> careOfFolderProvider =
    Provider.autoDispose
        .family<List<DatedCare>, String?>((Ref ref, String? folderId) {
  final Set<String> folders = <String>{
    for (final Folder folder in ref.watch(foldersProvider)) folder.id,
  };
  return <DatedCare>[
    for (final DatedCare item in ref.watch(datedCareProvider))
      if ((folders.contains(item.task.folderId) ? item.task.folderId : null) ==
          folderId)
        item,
  ];
});
