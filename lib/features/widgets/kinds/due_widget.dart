import 'dart:ui' show Color;

import '../../../shared/widgets/fluent_picture.dart' show fluentNameOf;
import '../../care/care_reminder_plan.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_provider.dart';
import '../../care/services/care_reminders.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../widget_card.dart' show rgbOf;
import '../widget_kind.dart';

const WidgetKind dueWidget = WidgetKind(
  name: 'due',
  title: 'Reminders',
  text: 'Tick them right there',
  picture: 'bell',
  color: 0xFF7A4B2E,
  board: dueBoard,
);

/// So many times are handed over at most. With more, the widget asks for the app
/// sooner.
const int _most = 1200;

/// If every reminder counts from the last time, Android knows what follows, however
/// long the app is not opened.
const int _days = 400;

/// All reminders with their times ahead, also those that do not ring. DueWidget.kt
/// works out what is due, and what follows a tick, as for the notifications. While
/// the app is locked, they have no names.
WidgetBoard dueBoard(WidgetInput input, {DateTime? now}) {
  final List<CareTask> tasks = input.read(careProvider);
  final Map<String, CareTask> taskOf = <String, CareTask>{
    for (final CareTask task in tasks) task.id: task,
  };
  final Map<String, Folder> folderOf = <String, Folder>{
    for (final Folder folder in input.read(foldersProvider)) folder.id: folder,
  };
  final DateTime today = input.today;
  final CareReminderPlan plan = careReminderPlan(
    tasks: <CareTask>[
      // They are due all the same.
      for (final CareTask task in tasks) task.copyWith(remind: true),
    ],
    folders: folderOf.values,
    // Only for its times. The names are below.
    now: now ?? DateTime.now(),
    isAppLocked: true,
  );
  final List<CareReminder> times = plan.reminders.toList()
    ..sort((CareReminder a, CareReminder b) => a.at.compareTo(b.at));
  DateTime? end = plan.end;
  if (times.length > _most) {
    final DateTime last = times[_most].at.toLocal();
    if (end == null || last.isBefore(end)) end = last;
    times.length = _most;
  }
  // Of the last day, only the first hours are known.
  DateTime until = end == null
      ? DateTime(today.year, today.month, today.day + _days)
      : DateTime(end.year, end.month, end.day - 1);
  if (until.isBefore(today)) until = today;
  final Map<String, List<String>> slots = <String, List<String>>{};
  for (final CareReminder time in times) {
    slots.putIfAbsent(time.taskId, () => <String>[]).add(time.slot);
  }

  Map<String, Object?> look(CareTask task) {
    final Folder? folder = folderOf[task.folderId];
    // As in the notifications.
    if (folder != null && folder.hideNames) {
      return <String, Object?>{'f': folder.name};
    }
    final String? picture = fluentNameOf(task.emoji);
    return <String, Object?>{
      't': task.title,
      'c': rgbOf(input.scheme?.colourOf(task.color) ?? Color(task.color)),
      if (picture == null) 'e': task.emoji else 'p': picture,
    };
  }

  DateTime? last;
  for (final CareTask task in tasks) {
    for (final CareEntry entry in task.handled.values) {
      if (last == null || entry.doneAt.isAfter(last)) last = entry.doneAt;
    }
  }
  return <String, Object?>{
    // From yesterday on, which it still can be further west.
    ...boardOfDays(<DateTime, Map<String, Object?>>{
      DateTime(today.year, today.month, today.day - 1):
          const <String, Object?>{},
    }, end: until),
    if (last != null) 'last': widgetDay(last),
    'tasks': <String, Object?>{
      for (final CareReminderTask task in plan.tasks)
        if (slots[task.id] case final List<String> names)
          task.id: <String, Object?>{
            ...task.rhythm,
            if (!input.isLocked) ...look(taskOf[task.id]!),
            's': names,
          },
    },
  };
}
