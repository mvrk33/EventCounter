import '../folders/models/folder.dart';
import 'care_status.dart';
import 'models/care_task.dart';
import 'services/care_reminders.dart';

/// For how long reminders are planned ahead.
const int carePlanDays = 60;

/// What Android is to show from [now] on for [tasks], if the app is not opened
/// again. With [isAppLocked], all names are hidden.
CareReminderPlan careReminderPlan({
  required Iterable<CareTask> tasks,
  required Iterable<Folder> folders,
  required DateTime now,
  required bool isAppLocked,
  CareZone zone = const CareZone(),
}) {
  final Map<String, Folder> folderOf = <String, Folder>{
    for (final Folder folder in folders) folder.id: folder,
  };
  // At the time at which it asks to open the app, if that is needed.
  final DateTime end = zone.at(
      zone.dayOf(now).add(const Duration(days: carePlanDays)), careDayReminder);
  final List<CareReminderTask> planned = <CareReminderTask>[];
  final List<CareReminder> reminders = <CareReminder>[];
  bool goesOn = false;
  for (final CareTask task in tasks) {
    if (!task.remind) continue;
    final CareStatus status = careStatus(task, now, zone: zone);
    final CareSlot? next = status.slot;
    if (next == null) continue;
    final bool isFromDone = task.from == CareFrom.done;
    final Map<String, CareSlot> slots = <String, CareSlot>{
      // One that is open stays on the screen only if it is in the plan. The one
      // of a task that counts from the last time can be years ahead.
      if (status.isOpen || isFromDone) next.name: next,
      if (!isFromDone)
        for (final CareSlot slot in careReminders(task, now, end, zone: zone))
          slot.name: slot,
    }
      // Kotlin has no name for these.
      ..removeWhere((_, CareSlot slot) => slot.at.year > 9999);
    // Android works out by itself what follows for the others.
    if (!isFromDone && hasCareReminders(task, end, zone: zone)) goesOn = true;
    if (slots.isEmpty) continue;

    final Folder? folder = folderOf[task.folderId];
    planned.add(CareReminderTask(
      id: task.id,
      title: task.title,
      emoji: task.emoji,
      isHidden: isAppLocked || (folder?.hideNames ?? false),
      folder: folder?.name,
      again: task.again,
      repeat: isFromDone ? _repeatOf(task) : null,
    ));
    for (final CareSlot slot in slots.values) {
      reminders.add(CareReminder(
        taskId: task.id,
        slot: slot.name,
        // Hours are the same moment everywhere, the others what the clock says.
        at: task.unit == CareUnit.hours
            ? DateTime.fromMillisecondsSinceEpoch(
                slot.remindAt.millisecondsSinceEpoch,
                isUtc: true)
            : slot.remindAt,
      ));
    }
  }
  return CareReminderPlan(
      tasks: planned, reminders: reminders, end: goesOn ? end : null);
}

CareReminderRepeat _repeatOf(CareTask task) {
  final bool isHours = task.unit == CareUnit.hours;
  return CareReminderRepeat(
    every: task.every,
    unit: task.unit!,
    minute: isHours ? 0 : task.times.firstOrNull ?? careDayReminder,
    hasTime: isHours || task.times.isNotEmpty,
    until: task.until,
  );
}
