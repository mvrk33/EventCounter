import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../../core/sync_service.dart';
import '../../looks/colour_scheme.dart';
import '../../looks/look_colours.dart';
import '../../notifications/notification_service.dart';
import '../../widgets/widget_card.dart';
import '../models/event_model.dart';
import '../services/home_widget_service.dart';
import '../utils/milestones.dart';
import '../../share/share_store.dart';
import 'filtered_events_provider.dart';

final Provider<Uuid> uuidProvider = Provider<Uuid>((Ref ref) => const Uuid());

final StateNotifierProvider<EventsNotifier, List<EventModel>> eventsProvider =
    StateNotifierProvider<EventsNotifier, List<EventModel>>((Ref ref) {
  final EventsNotifier notifier = EventsNotifier(
    box: Hive.box<EventModel>(HiveBoxes.events),
    syncService: ref.read(syncServiceProvider),
    notificationService: ref.read(notificationServiceProvider),
    homeWidgetService: EventHomeWidgetService(
        hideEventList: () =>
            ref.read(pinSecurityServiceProvider).isAppLockEnabled,
        card: (EventModel event) => widgetCardOf(
            event,
            switch (ref.read(lookColoursProvider).accent) {
              final Tint tint => ColourScheme.of(tint.hue, tint.strength),
              null => null,
            })),
    uuid: ref.read(uuidProvider),
  );
  // Notifications count days too.
  ref.listen<DateTime>(todayProvider, (_, __) => notifier.refreshOutsideViews());
  final AppLifecycleListener listener = AppLifecycleListener(
      onResume: () => notifier.checkPhoneSettings().ignore());
  ref.onDispose(listener.dispose);
  return notifier;
});

class EventsNotifier extends StateNotifier<List<EventModel>> {
  EventsNotifier({
    required Box<EventModel> box,
    required SyncService syncService,
    required NotificationService notificationService,
    required EventHomeWidgetService homeWidgetService,
    required Uuid uuid,
  })  : _box = box,
        _syncService = syncService,
        _notificationService = notificationService,
        _homeWidgetService = homeWidgetService,
        _uuid = uuid,
        super(box.values.toList(growable: false)) {
    _listenBox();
    // Not while the first screen is still being built.
    _scheduleSideEffects(state, const Duration(seconds: 2));
  }

  final Box<EventModel> _box;
  final SyncService _syncService;
  final NotificationService _notificationService;
  final EventHomeWidgetService _homeWidgetService;
  final Uuid _uuid;
  late final ValueListenable<Box<EventModel>> _boxListenable = _box.listenable();
  Timer? _sideEffectsDebounce;
  Timer? _refresh;
  VoidCallback? _boxListener;
  int _lastSideEffectsHash = 0;

  void _listenBox() {
    // A bulk write reports every item separately; rebuild the list once.
    _boxListener = () => _refresh ??= Timer(Duration.zero, () {
          _refresh = null;
          final List<EventModel> list = _box.values.toList(growable: false);
          // Events can also be removed by a sync, not only by deleteEvent.
          for (final EventModel removed in state.where((EventModel e) =>
              e.liveNotification && !_box.containsKey(e.id))) {
            _notificationService
                .cancelLiveProgressNotification(removed.id)
                .ignore();
          }
          state = list;
          _scheduleSideEffects(list, const Duration(milliseconds: 250));
        });
    _boxListenable.addListener(_boxListener!);
  }

  /// Updates notifications and the widget although no event has changed, for
  /// example because the date has.
  void refreshOutsideViews() {
    _lastSideEffectsHash = 0;
    _scheduleSideEffects(state, const Duration(milliseconds: 250));
  }

  /// Notifications also depend on the settings of the phone, which can change
  /// while the app is in the background.
  Future<void> checkPhoneSettings() async {
    if (await _notificationService.checkPhoneSettings() && mounted) {
      refreshOutsideViews();
    }
  }

  void _scheduleSideEffects(List<EventModel> list, Duration delay) {
    final int sideEffectsHash = Object.hashAll(
      list.map((EventModel e) => Object.hash(e.id, e.updatedAt.millisecondsSinceEpoch)),
    );
    if (sideEffectsHash == _lastSideEffectsHash) {
      return;
    }
    _lastSideEffectsHash = sideEffectsHash;

    _sideEffectsDebounce?.cancel();
    _sideEffectsDebounce = Timer(delay, () {
      _homeWidgetService.pushEvents(list);
      // Update live "today's events" notification whenever events change.
      _notificationService.showLiveEventNotification(list).ignore();
      _notificationService.syncEventReminders(list).ignore();
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _sideEffectsDebounce?.cancel();
    if (_boxListener != null) {
      _boxListenable.removeListener(_boxListener!);
    }
    super.dispose();
  }

  // Creates a local-first event and syncs in background.
  Future<void> addEvent({
    required String title,
    required DateTime date,
    required String category,
    required int color,
    required String emoji,
    required String notes,
    required List<int> reminderDays,
    required EventCountUnit countUnit,
    EventRecurrence recurrence = EventRecurrence.once,
    bool countUp = false,
    bool liveNotification = false,
    String? mood,
    List<String> checklist = const <String>[],
    List<String> checklistDone = const <String>[],
    bool requiresTravel = false,
    String? visualTheme,
    Duration? duration,
    String? folderId,
    Map<String, dynamic> other = const <String, dynamic>{},
  }) async {
    final DateTime now = DateTime.now();
    final EventMode mode = EventModel.modeFor(date, recurrence, countUp: countUp);
    final EventModel event = EventModel(
      id: _uuid.v4(),
      title: title.trim(),
      date: date,
      category: category,
      color: color,
      emoji: emoji,
      notes: notes,
      mode: mode,
      reminderDays: reminderDays,
      countUnit: countUnit,
      recurrence: recurrence,
      liveNotification: liveNotification,
      mood: mood,
      checklist: checklist,
      checklistDone: checklistDone,
      requiresTravel: requiresTravel,
      visualTheme: visualTheme,
      duration: duration,
      folderId: folderId,
      other: other,
      createdAt: now,
      updatedAt: now,
    );
    await _syncService.syncEvent(event);
  }

  /// Saves an [event] that was made outside the app, unless it is there already.
  Future<void> takeOver(EventModel event) async {
    if (!_box.containsKey(event.id)) await _syncService.syncEvent(event);
  }

  Future<void> updateEvent(EventModel event) async {
    await _syncService.syncEvent(event.copyWith(updatedAt: DateTime.now()));
  }

  /// Saves what the user changed in a form that was opened with [before].
  Future<void> saveEdits(EventModel before, EventModel after) =>
      updateEvent((_box.get(before.id) ?? before).withEdits(before, after));

  /// Whether to be reminded on the day of [milestone], without a change to the
  /// other reminders of its event.
  Future<void> setMilestoneReminder(
      String eventId, Milestone milestone, bool on) async {
    final EventModel? latest = _box.get(eventId);
    if (latest == null) return;
    await updateEvent(withMilestoneReminder(latest, milestone, on));
  }

  /// Notifications are skipped while they are not allowed; call this once they
  /// are.
  Future<void> refreshReminders() async => refreshOutsideViews();

  Future<void> deleteEvent(String id) async {
    await _syncService.deleteEvent(id);
    await const ShareStore().forget(id);
  }

  Future<void> toggleChecklistItem(EventModel event, String item) async {
    final EventModel? latest = _box.get(event.id);
    if (latest == null) return;
    final bool done = latest.checklistDone.contains(item);
    await updateEvent(latest.copyWith(checklistDone: <String>[
      for (final String other in latest.checklistDone)
        if (other != item) other,
      if (!done) item,
    ]));
  }

  /// Ticks [item] of the event with this [id]. Nothing happens if that was done
  /// already, or if the event or item is gone or has another name now. [at] is
  /// when it was ticked, which can be long ago: what another phone did later wins.
  Future<void> tickChecklistItem(String id, String item, DateTime at) async {
    final EventModel? latest = _box.get(id);
    if (latest == null ||
        !latest.checklist.contains(item) ||
        latest.checklistDone.contains(item)) {
      return;
    }
    await _syncService.syncEvent(latest.copyWith(
        checklistDone: <String>[...latest.checklistDone, item],
        updatedAt: at));
  }

  Future<void> addChecklistItem(EventModel event, String item) =>
      addChecklistItems(event, <String>[item]);

  /// Leaves out those that are there already, as items are told apart by their
  /// text.
  Future<void> addChecklistItems(EventModel event, List<String> items) async {
    final EventModel? latest = _box.get(event.id);
    if (latest == null || items.every(latest.checklist.contains)) return;
    await updateEvent(latest.copyWith(checklist: <String>[
      ...latest.checklist,
      for (final String item in items)
        if (!latest.checklist.contains(item)) item,
    ]));
  }

  /// Lets the events with these [ids] come back, or not, counting down.
  Future<void> setRecurrence(
      Iterable<String> ids, EventRecurrence recurrence) async {
    for (final String id in ids) {
      final EventModel? latest = _box.get(id);
      if (latest == null || latest.recurrence == recurrence) continue;
      await updateEvent(latest.copyWith(
          recurrence: recurrence,
          mode: EventModel.modeFor(latest.date, recurrence)));
    }
  }

  Future<void> togglePinned(EventModel event) async {
    // Not [event] itself: a sync may have changed or deleted it meanwhile.
    final EventModel? latest = _box.get(event.id);
    if (latest == null) return;
    await updateEvent(latest.copyWith(isPinned: !event.isPinned));
  }

  /// Returns how many events were new or newer than the local copy.
  Future<int> importEvents(List<EventModel> events) =>
      _syncService.importEvents(events);
}
