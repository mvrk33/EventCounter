import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../events/providers/events_provider.dart';
import '../../notifications/notification_service.dart';
import '../models/habit_model.dart';

final StateNotifierProvider<HabitsNotifier, List<HabitModel>> habitsProvider =
    StateNotifierProvider<HabitsNotifier, List<HabitModel>>((Ref ref) {
  return HabitsNotifier(
    box: Hive.box<HabitModel>(HiveBoxes.habits),
    syncService: ref.read(syncServiceProvider),
    uuid: ref.read(uuidProvider),
    onReminderChanged: () =>
        ref.read(notificationServiceProvider).refreshHabitReminder().ignore(),
  );
});

class HabitsNotifier extends StateNotifier<List<HabitModel>> {
  HabitsNotifier({
    required Box<HabitModel> box,
    required SyncService syncService,
    required Uuid uuid,
    VoidCallback? onReminderChanged,
  })  : _box = box,
        _syncService = syncService,
        _uuid = uuid,
        _onReminderChanged = onReminderChanged,
        super(sorted(box)) {
    _listenBox();
  }

  /// In the order they were made: the box has them by their random ids.
  static List<HabitModel> sorted(Box<HabitModel> box) =>
      box.values.toList(growable: false)
        ..sort((HabitModel a, HabitModel b) {
          final int byAge = a.createdAt.compareTo(b.createdAt);
          return byAge != 0 ? byAge : a.id.compareTo(b.id);
        });

  final Box<HabitModel> _box;
  final SyncService _syncService;
  final Uuid _uuid;

  /// Called when there is something to remind of today, or no longer: the first
  /// habit was made or the last one is gone, or all are checked now.
  final VoidCallback? _onReminderChanged;
  late final ValueListenable<Box<HabitModel>> _boxListenable =
      _box.listenable();
  Timer? _refresh;
  VoidCallback? _boxListener;

  void _listenBox() {
    // A bulk write reports every item separately; rebuild the list once.
    _boxListener = () => _refresh ??= Timer(Duration.zero, () {
          _refresh = null;
          final DateTime now = DateTime.now();
          final (bool, bool) before =
              (state.isEmpty, areHabitsDone(state, now));
          state = sorted(_box);
          if ((state.isEmpty, areHabitsDone(state, now)) != before) {
            _onReminderChanged?.call();
          }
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

  /// Returns the new habit.
  Future<HabitModel> addHabit({
    required String title,
    required int color,
    required String emoji,
  }) async {
    final DateTime now = DateTime.now();
    final HabitModel habit = HabitModel(
      id: _uuid.v4(),
      title: title.trim(),
      color: color,
      emoji: emoji,
      checkIns: <DateTime>[],
      currentStreak: 0,
      longestStreak: 0,
      createdAt: now,
      updatedAt: now,
    );
    await _syncService.syncHabit(habit);
    return habit;
  }

  /// The latest copy: a sync may have changed [habit] since it was shown.
  HabitModel _latest(HabitModel habit) => _box.get(habit.id) ?? habit;

  /// Corrects a day, for example one that was forgotten.
  Future<void> toggleDay(HabitModel habit, DateTime day) async {
    await _syncService.syncHabit(
        _latest(habit).toggled(day).copyWith(updatedAt: DateTime.now()));
  }

  /// Saves what was done outside the app, if [change] makes a difference. That
  /// can be long ago, so it does not count as an edit of now: another phone may
  /// have renamed or deleted the habit since. Check-ins are combined anyway.
  Future<void> takeOver(
      String id, HabitModel Function(HabitModel habit) change) async {
    final HabitModel? habit = _box.get(id);
    if (habit == null) return;
    final HabitModel changed = change(habit);
    if (identical(changed, habit)) return;
    await _syncService.syncHabit(changed);
  }

  /// Changes what is given and keeps the rest, which a sync may have changed
  /// since the habit was shown.
  Future<void> editHabit(
    HabitModel habit, {
    String? title,
    int? color,
    String? emoji,
  }) async {
    await _syncService.syncHabit(_latest(habit).copyWith(
      title: title?.trim(),
      color: color,
      emoji: emoji,
      updatedAt: DateTime.now(),
    ));
  }

  /// Returns how many habits were new or newer than the local copy.
  Future<int> importHabits(List<HabitModel> habits) =>
      _syncService.importHabits(habits);

  Future<void> deleteHabit(String id) async {
    await _syncService.deleteHabit(id);
  }
}
