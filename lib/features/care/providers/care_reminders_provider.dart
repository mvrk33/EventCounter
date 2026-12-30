import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../../live/live_provider.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notifications_allowed.dart';
import '../../widgets/widget_sync.dart';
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
    if (tick.isUndo) {
      await care.undo(tick.taskId,
          slot: tick.slot, at: tick.at, entryId: tick.id);
    } else {
      await (tick.isSkipped ? care.skip : care.done)(tick.taskId,
          slot: tick.slot, at: tick.at, entryId: tick.id);
    }
    // Android forgets it after this, so it has to survive an empty battery.
    await tasks.flush();
    return true;
  }

  final CareReminderSync sync = CareReminderSync(
    reminders: reminders,
    save: save,
    // From the boxes, as the providers follow a moment later.
    plan: () => ref.read(careRemindersActiveProvider)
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
  ref.listen(careRemindersActiveProvider, (_, __) => sync.runSoon());
  ref.listen(todayProvider, (_, __) => sync.runSoon());
  final Listenable? lockChanges = security.appLockChanges;
  lockChanges?.addListener(sync.runSoon);
  ref.onDispose(() => lockChanges?.removeListener(sync.runSoon));
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: sync.run, onInactive: sync.hurry);
  ref.onDispose(listener.dispose);

  /// The latest tap counts, if there were two while the app was locked.
  void forgetOpened() {
    for (final NotifierProvider<OpenedItem, String?> opened
        in <NotifierProvider<OpenedItem, String?>>[
      openedCareTaskProvider,
      openedEventProvider,
      openedPageProvider,
    ]) {
      ref.read(opened.notifier).take(evenIfLocked: true);
    }
  }

  reminders
      .start(
        onInboxChanged: sync.run,
        onLiveChanged: () => ref.read(liveSyncProvider).run(),
        onWidgetChanged: () => ref.read(widgetSyncProvider).run(),
        onNewEvent: (String typed) =>
            ref.read(newEventTextProvider.notifier).open(typed),
        onOpenTask: (String id) {
          forgetOpened();
          ref.read(openedCareTaskProvider.notifier).open(id);
        },
        onOpenEvent: (String id) {
          forgetOpened();
          ref.read(openedEventProvider.notifier).open(id);
        },
        onOpenPage: (String page) {
          forgetOpened();
          ref.read(openedPageProvider.notifier).open(page);
        },
      )
      .ignore();
  sync.run();
  return sync;
});

/// Opens what a reminder of an event or a special morning is about when it is
/// tapped, like the reminders above. To be read once when the app starts.
final Provider<void> notificationTapsProvider = Provider<void>((Ref ref) {
  ref.read(notificationServiceProvider).listenToTaps((TappedItem item) {
    ref.read(openedCareTaskProvider.notifier).take(evenIfLocked: true);
    ref.read(openedEventProvider.notifier).open(item.day == null
        ? item.id
        : '$openedDayMark${item.day!.toIso8601String().substring(0, 10)}'
            '${item.id}');
  }).ignore();
});

/// Begins an [openedEventProvider] that is about all of the day which follows,
/// and not only the event.
const String openedDayMark = 'day:';

/// Whether this phone shows care reminders. Not synced, as another phone of the
/// same account may be the one that is to remind.
final NotifierProvider<CareRemindersOn, bool> careRemindersOnProvider =
    NotifierProvider<CareRemindersOn, bool>(CareRemindersOn.new);

/// The same, unless all notifications of the app are switched off.
final Provider<bool> careRemindersActiveProvider = Provider<bool>((Ref ref) =>
    ref.watch(notificationsOnProvider) && ref.watch(careRemindersOnProvider));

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
final NotifierProvider<OpenedItem, String?> openedCareTaskProvider =
    NotifierProvider<OpenedItem, String?>(OpenedItem.new);

/// Before the id in [openedEventProvider] if the card is to be shared, and not the
/// event opened. LiveNotifications.kt writes it.
const String shareMark = 'share:';

/// The same for the event whose widget or live notification was tapped.
final NotifierProvider<OpenedItem, String?> openedEventProvider =
    NotifierProvider<OpenedItem, String?>(OpenedItem.new);

/// The same for what was typed for a new event outside the app.
final NotifierProvider<OpenedItem, String?> newEventTextProvider =
    NotifierProvider<OpenedItem, String?>(OpenedItem.new);

/// The same for a page that a widget opens, see widget_pages.dart.
final NotifierProvider<OpenedItem, String?> openedPageProvider =
    NotifierProvider<OpenedItem, String?>(OpenedItem.new);

class OpenedItem extends Notifier<String?> {
  String? _id;

  @override
  String? build() => ref.watch(appLockedProvider) ? null : _id;

  void open(String id) {
    _id = id;
    state = ref.read(appLockedProvider) ? null : id;
  }

  /// Returns the id and forgets it, so that it opens only once. Not while
  /// widgets are built. While the app is locked, it stays, unless
  /// [evenIfLocked] is true.
  String? take({bool evenIfLocked = false}) {
    final String? id = evenIfLocked ? _id : state;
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
