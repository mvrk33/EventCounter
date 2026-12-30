import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/care_task.dart';

final Provider<CareReminders> careRemindersProvider =
    Provider<CareReminders>((Ref ref) => CareReminders());

/// The app's end of the care reminders, which Android shows without the app:
/// see CareReceiver.kt. The app hands over a plan of what to show when, and gets
/// back what was ticked in the notifications, the inbox.
///
/// The order matters. Whenever the app starts, returns to the front or is told
/// that the inbox has changed:
///
/// 1. [readInbox]
/// 2. save every tick in the log of its task, under its [CareTick.id]
/// 3. [confirm] those ticks
/// 4. work out a new plan and [sendPlan]
///
/// A plan made before the inbox was read would bring back what was done. If the
/// app is closed after step 2, the same ticks come again with the same IDs.
///
/// Send a plan at every start and on a new day too, and after every change of a
/// task. CareReminderSync does all this. Except on Android, nothing here does
/// anything.
class CareReminders {
  static const MethodChannel _channel = MethodChannel('event_counter/app');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Call this once, when the app can show a task. [onInboxChanged] is called
  /// when a notification was ticked while the app is open; read the inbox at the
  /// start without waiting for it. [onOpenTask] gets the ID of a task whose
  /// notification was tapped, also if that started the app, and [onOpenEvent]
  /// that of an event whose widget or live notification was tapped. Both may have
  /// been deleted since. [onLiveChanged] is called when a button of a live
  /// notification was pressed while the app is open, and [onWidgetChanged] when a
  /// widget put something into its inbox. [onNewEvent] gets what was typed for a
  /// new event outside the app, for the form, and [onOpenPage] what else a widget
  /// opens, see widget_pages.dart.
  Future<void> start({
    required VoidCallback onInboxChanged,
    VoidCallback? onLiveChanged,
    VoidCallback? onWidgetChanged,
    ValueChanged<String>? onNewEvent,
    ValueChanged<String>? onOpenPage,
    required ValueChanged<String> onOpenTask,
    required ValueChanged<String> onOpenEvent,
  }) async {
    if (!isSupported) return;
    Future<void> openTask() async {
      final String? id = await _call<String>('takeOpenedCareTask');
      if (id != null) onOpenTask(id);
    }

    Future<void> openEvent() async {
      final String? id = await _call<String>('takeOpenedEvent');
      if (id != null) onOpenEvent(id);
      final String? typed = await _call<String>('takeNewEvent');
      if (typed != null) onNewEvent?.call(typed);
      final String? page = await _call<String>('takeOpenedPage');
      if (page != null) onOpenPage?.call(page);
    }

    // The widgets and live notifications are in here too, as this channel can only have one handler.
    _channel.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'careInboxChanged':
          onInboxChanged();
        case 'liveChanged':
          onLiveChanged?.call();
        case 'widgetChanged':
          onWidgetChanged?.call();
        case 'careTaskOpened':
          await openTask();
        case 'eventOpened':
          await openEvent();
      }
    });
    await openTask();
    await openEvent();
  }

  /// What was ticked in notifications and not confirmed yet, oldest first. They
  /// stay until [confirm]. Null if reading failed.
  Future<List<CareTick>?> readInbox() async {
    final List<Object?>? lines = await _call<List<Object?>>('readCareInbox');
    if (lines == null) return null;
    return <CareTick>[
      for (final Object? line in lines)
        CareTick._(jsonDecode(line! as String) as Map<String, dynamic>),
    ];
  }

  /// Removes [ticks] from the inbox once they are saved, and no others: more may
  /// have come since it was read. Returns whether that worked; if not, they come
  /// again.
  Future<bool> confirm(List<CareTick> ticks) async {
    if (ticks.isEmpty) return true;
    return _send('confirmCareInbox',
        <String>[for (final CareTick tick in ticks) tick.id]);
  }

  /// Replaces the plan. An empty one removes all reminders, for example when they
  /// are switched off on this phone. Returns whether that worked.
  Future<bool> sendPlan(CareReminderPlan plan) =>
      _send('setCarePlan', jsonEncode(plan.toJson()));

  /// Whether reminders come on the minute. If not, Android may let them wait,
  /// up to an hour or more.
  Future<bool> canBeExact() async =>
      await _call<bool>('canSetExactAlarms') ?? true;

  /// Opens Android's page that allows exact alarms. Returns false if there is
  /// none. Ask [canBeExact] again when the app returns to the front.
  Future<bool> openExactSettings() async =>
      await _call<bool>('openExactAlarmSettings') ?? false;

  Future<T?> _call<T>(String method) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<T>(method);
    } on Exception catch (e) {
      debugPrint('$method failed: $e');
      return null;
    }
  }

  Future<bool> _send(String method, Object arguments) async {
    if (!isSupported) return false;
    try {
      await _channel.invokeMethod<void>(method, arguments);
      return true;
    } on Exception catch (e) {
      debugPrint('$method failed: $e');
      return false;
    }
  }
}

/// One press of "Done" or "Skip" in a notification, or of a tick in a widget.
@immutable
class CareTick {
  const CareTick({
    required this.id,
    required this.taskId,
    required this.slot,
    required this.isSkipped,
    required this.at,
    this.isUndo = false,
  });

  CareTick._(Map<String, dynamic> json)
      : id = json['id'] as String,
        taskId = json['task'] as String,
        slot = json['slot'] as String,
        isSkipped = json['action'] == 'skip',
        isUndo = json['action'] == 'undo',
        at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);

  /// The key for the log of the task: `<milliseconds>-<4 random characters>`.
  final String id;
  final String taskId;
  final String slot;
  final bool isSkipped;

  /// Takes back what was ticked before, in a widget.
  final bool isUndo;
  final DateTime at;
}

/// What Android is to show in the coming time, all worked out in advance.
class CareReminderPlan {
  const CareReminderPlan({
    this.tasks = const <CareReminderTask>[],
    this.reminders = const <CareReminder>[],
    this.end,
  });

  /// More than this are cut off, and [end] moves to the last one that is left.
  static const int maxReminders = 1500;

  final List<CareReminderTask> tasks;

  /// In any order. Those of the coming time, and also the open one of a task
  /// if its time has passed: without it, its notification disappears. One that is
  /// new here and already late is not shown by itself, but "again" applies to it.
  ///
  /// A task with a [CareReminderTask.repeat] has only one, however far ahead.
  final List<CareReminder> reminders;

  /// When to ask the user to open the app, because more reminders would follow
  /// that are not in the plan. Null if there are none.
  final DateTime? end;

  Map<String, dynamic> toJson() {
    List<CareReminder> kept = reminders;
    DateTime? end = this.end;
    if (reminders.length > maxReminders) {
      kept = (<CareReminder>[...reminders]..sort(
              (CareReminder a, CareReminder b) => a.at.compareTo(b.at)))
          .sublist(0, maxReminders);
      if (end == null || kept.last.at.isBefore(end)) end = kept.last.at;
    }
    return <String, dynamic>{
      'tasks': <String, dynamic>{
        for (final CareReminderTask task in tasks) task.id: task._toJson(),
      },
      'reminders': <Map<String, dynamic>>[
        for (final CareReminder reminder in kept)
          <String, dynamic>{
            'task': reminder.taskId,
            'slot': reminder.slot,
            'at': _time(reminder.at),
          },
      ],
      if (end != null) 'end': _time(end),
    };
  }
}

/// What the notification of a task shows.
class CareReminderTask {
  const CareReminderTask({
    required this.id,
    required this.title,
    this.emoji = '',
    this.isHidden = false,
    this.folder,
    this.again = CareAgain.off,
    this.over,
    this.repeat,
  });

  final String id;
  final String title;
  final String emoji;

  /// Shows "A reminder from [folder]" instead of the name, or "A care reminder"
  /// without a folder. The name does not leave the app then.
  final bool isHidden;
  final String? folder;

  /// Once after half an hour, or every day at the same time until it is done.
  final CareAgain again;

  /// From when on not even the last one counts any more, as the course is over.
  /// Android works it out by itself for a task with a [repeat].
  final DateTime? over;

  /// Only for a task that counts from the day it was done, and for hours.
  final CareReminderRepeat? repeat;

  Map<String, dynamic> _toJson() => <String, dynamic>{
        'title': isHidden ? '' : title,
        'emoji': isHidden ? '' : emoji,
        'hidden': isHidden,
        if (isHidden && folder != null) 'folder': folder,
        'again': again.name,
        ...rhythm,
      };

  /// What Android needs to work out what follows a tick.
  Map<String, dynamic> get rhythm => <String, dynamic>{
        if (over != null) 'over': _time(over!),
        if (repeat != null) 'repeat': repeat!._toJson(),
      };
}

/// Lets Android work out the next reminder after "Done" or "Skip" while the app
/// is closed. The rule has to be the same as in the app;
/// test/features/care/care_reminders.json has examples for both.
class CareReminderRepeat {
  const CareReminderRepeat({
    required this.every,
    required this.unit,
    this.minute = 9 * 60,
    this.hasTime = false,
    this.until,
  });

  final int every;
  final CareUnit unit;

  /// When to remind, in minutes after midnight. Not used for hours.
  final int minute;

  /// Whether the task itself has this time, which is then part of the slot.
  /// Otherwise it is due some time that day.
  final bool hasTime;

  /// The last day on which it can be due.
  final DateTime? until;

  Map<String, dynamic> _toJson() => <String, dynamic>{
        'every': every,
        'unit': unit.name,
        'minute': minute,
        'hasTime': hasTime,
        if (until != null) 'until': _time(until!).substring(0, 10),
      };
}

class CareReminder {
  const CareReminder({
    required this.taskId,
    required this.slot,
    required this.at,
  });

  final String taskId;

  /// `202612280800`, `20261228` for some time that day, or `h29448000` for hours.
  final String slot;

  /// When to remind. A local time is what the clock shows, wherever the phone is
  /// then. A time in UTC is that moment, as needed for hours. Seconds are left
  /// out.
  final DateTime at;
}

/// `2026-12-28T08:00`, or `2026-12-28T08:00Z` in UTC.
String _time(DateTime time) =>
    time.toIso8601String().substring(0, 16) + (time.isUtc ? 'Z' : '');
