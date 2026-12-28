import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../care_reminder_plan.dart';
import '../models/care_task.dart';
import '../services/care_reminder_sync.dart';
import '../services/care_reminders.dart';
import 'care_provider.dart';

/// Keeps the care reminders of Android up to date and saves what was ticked in
/// them. To be read once when the app starts; nothing else has to use it.
final Provider<CareReminderSync> careReminderSyncProvider =
    Provider<CareReminderSync>((Ref ref) {
  final CareReminders reminders = ref.read(careRemindersProvider);
  final Box<CareTask> tasks = Hive.box<CareTask>(HiveBoxes.care);
  final Box<Folder> folders = Hive.box<Folder>(HiveBoxes.folders);
  final PinSecurityService security = ref.read(pinSecurityServiceProvider);

  Future<bool> save(CareTick tick) async {
    final CareTask? task = tasks.get(tick.taskId);
    // Deleted meanwhile, so there is nothing to save.
    if (task == null) return true;
    // A newer version of the app may be able to.
    if (!task.isUnderstood) return false;
    final CareNotifier care = ref.read(careProvider.notifier);
    await (tick.isSkipped ? care.skip : care.done)(tick.taskId,
        slot: tick.slot, at: tick.at, entryId: tick.id);
    // Android forgets it after this, so it has to survive an empty battery.
    await tasks.flush();
    return true;
  }

  final CareReminderSync sync = CareReminderSync(
    reminders: reminders,
    save: save,
    // From the boxes, as the providers follow a moment later.
    plan: () => ref.read(careRemindersOnProvider)
        ? careReminderPlan(
            tasks: tasks.values,
            folders: folders.values,
            now: DateTime.now(),
            isAppLocked: security.isAppLockEnabled,
          )
        : const CareReminderPlan(),
  );
  ref.onDispose(sync.dispose);
  if (!reminders.isSupported) return sync;

  ref.listen(careProvider, (_, __) => sync.runSoon());
  ref.listen(foldersProvider, (_, __) => sync.runSoon());
  ref.listen(careRemindersOnProvider, (_, __) => sync.runSoon());
  ref.listen(todayProvider, (_, __) => sync.runSoon());
  final Listenable? lockChanges = security.appLockChanges;
  lockChanges?.addListener(sync.runSoon);
  ref.onDispose(() => lockChanges?.removeListener(sync.runSoon));
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: sync.run, onInactive: sync.hurry);
  ref.onDispose(listener.dispose);

  reminders
      .start(
        onInboxChanged: sync.run,
        onOpenTask: (String id) =>
            ref.read(openedCareTaskProvider.notifier).open(id),
      )
      .ignore();
  sync.run();
  return sync;
});

/// Whether this phone shows care reminders. Not synced, as another phone of the
/// same account may be the one that is to remind.
final NotifierProvider<CareRemindersOn, bool> careRemindersOnProvider =
    NotifierProvider<CareRemindersOn, bool>(CareRemindersOn.new);

class CareRemindersOn extends Notifier<bool> {
  static const String _key = 'care_reminders_on';

  Box<dynamic> get _settings => Hive.box<dynamic>(HiveBoxes.settings);

  @override
  bool build() => _settings.get(_key) != false;

  Future<void> set(bool isOn) async {
    await _settings.put(_key, isOn);
    state = isOn;
  }
}

/// The id of the care task whose notification was tapped, to be shown once. Null
/// while the app is locked; it comes when the app is unlocked. The task may have
/// been deleted since.
final NotifierProvider<OpenedCareTask, String?> openedCareTaskProvider =
    NotifierProvider<OpenedCareTask, String?>(OpenedCareTask.new);

class OpenedCareTask extends Notifier<String?> {
  String? _id;

  @override
  String? build() => ref.watch(appLockedProvider) ? null : _id;

  void open(String id) {
    _id = id;
    state = ref.read(appLockedProvider) ? null : id;
  }

  /// Returns the id and forgets it, so that the task opens only once. Not while
  /// widgets are built.
  String? take() {
    final String? id = state;
    if (id != null) state = _id = null;
    return id;
  }
}

/// Whether reminders come on the minute, see [CareReminders.canBeExact]. Asked
/// again when the app returns to the front, for example from the page of
/// [CareReminders.openExactSettings].
final AutoDisposeFutureProvider<bool> careExactAlarmsProvider =
    FutureProvider.autoDispose<bool>((Ref ref) {
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.read(careRemindersProvider).canBeExact();
});
