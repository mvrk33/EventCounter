import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/hive_boxes.dart';
import '../../features/events/models/event_model.dart';

// Channel IDs
const String _kEventChannel = 'event_counter_events';
const String _kHabitChannel = 'event_counter_habits';
const String _kLiveChannel = 'event_counter_live';

final Provider<NotificationService> notificationServiceProvider = Provider<NotificationService>(
  (Ref ref) => NotificationService(),
);

class NotificationService {
  NotificationService() : _plugin = FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _isInitialized = false;

  static const String _firstLaunchPromptKey = 'notifications_prompted_once';

  bool get _isSupportedPlatform {
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  Future<void> initialize() async {
    // Skip unsupported platforms (web/desktop) where local notifications are not configured.
    if (!_isSupportedPlatform) {
      _isInitialized = true;
      return;
    }

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const InitializationSettings settings =
        InitializationSettings(android: androidSettings, iOS: iosSettings);

    await _plugin.initialize(settings: settings);
    _isInitialized = true;
  }

  Future<void> _ensureInitialized() async {
    if (_isInitialized) {
      return;
    }
    await initialize();
  }

  Future<bool> hasNotificationPermission() async {
    if (!_isSupportedPlatform) {
      return true;
    }
    final PermissionStatus status = await Permission.notification.status;
    return status.isGranted;
  }

  Future<bool> requestPermissions() async {
    await _ensureInitialized();

    if (!_isSupportedPlatform) {
      return true;
    }

    // If permanently denied, user must go to settings.
    final PermissionStatus status = await Permission.notification.status;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return false;
    }

    final bool hadRationale =
        await Permission.notification.shouldShowRequestRationale;
    final PermissionStatus result = await Permission.notification.request();
    if (result.isGranted) {
      return true;
    }
    // Android only tells after asking that it no longer shows its dialog. If the
    // user has just refused in the dialog, leave it at that.
    if (defaultTargetPlatform == TargetPlatform.android &&
        result.isPermanentlyDenied) {
      if (!hadRationale) await openAppSettings();
      return false;
    }

    // Also request via the plugin for completeness.
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    return hasNotificationPermission();
  }

  Future<void> requestPermissionsOnFirstLaunch() async {
    if (!_isSupportedPlatform) {
      return;
    }

    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
    final bool alreadyPrompted = settings.get(_firstLaunchPromptKey, defaultValue: false) == true;
    if (alreadyPrompted) {
      return;
    }

    await settings.put(_firstLaunchPromptKey, true);
    await requestPermissions();
  }

  // ── Scheduled reminder notifications ───────────────────────────────────────

  static const int _habitReminderId = 999001;
  static const int _todayEventsId = 999002;
  static const int _morningSummaryId = 999003;
  static const Set<int> _reservedIds = <int>{
    _habitReminderId,
    _todayEventsId,
    _morningSummaryId,
  };

  /// How many of the soonest reminders to schedule. iOS allows 64 notifications
  /// in total; on Android more would mainly slow the plugin down.
  static int get _maxScheduledReminders =>
      defaultTargetPlatform == TargetPlatform.iOS ? 50 : 200;

  /// Brings the scheduled reminders in line with [events]: adds what is missing
  /// and cancels what is outdated. Works from the events alone, so it also
  /// covers imports, cloud restores and the next round of recurring events.
  Future<void> syncEventReminders(List<EventModel> events) {
    // One at a time: overlapping runs would schedule the same reminders twice.
    return _reminderSync = _reminderSync
        .catchError((_) {})
        .then((_) => _syncEventReminders(events));
  }

  Future<void> _reminderSync = Future<void>.value();

  Future<void> _syncEventReminders(List<EventModel> events) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform || !await hasNotificationPermission()) return;

    final List<_Reminder> upcoming = <_Reminder>[
      for (final EventModel event in events)
        for (final int day in event.reminderDays.toSet())
          if (_nextReminder(event, day) case final _Reminder reminder) reminder,
    ]..sort((_Reminder a, _Reminder b) => a.at.compareTo(b.at));
    final Map<int, _Reminder> wanted = <int, _Reminder>{
      for (final _Reminder reminder in upcoming) reminder.id: reminder,
    };

    // Every change makes the plugin rewrite its whole list of scheduled
    // notifications, so change as little as possible.
    final Set<int> scheduled = <int>{};
    for (final PendingNotificationRequest pending
        in await _plugin.pendingNotificationRequests()) {
      if (_reservedIds.contains(pending.id)) continue;
      if (wanted[pending.id]?.payload == pending.payload) {
        scheduled.add(pending.id);
      } else {
        await _plugin.cancel(id: pending.id);
      }
    }
    // Only the soonest ones; later ones are added as these pass.
    final List<_Reminder> missing = wanted.values
        .take(_maxScheduledReminders)
        .where((_Reminder reminder) => !scheduled.contains(reminder.id))
        .toList();
    if (missing.isEmpty) return;

    // iOS drops the oldest beyond 64, which could be the daily ones. Make room
    // by removing the reminders that are furthest away.
    final int limit = defaultTargetPlatform == TargetPlatform.iOS ? 55 : 400;
    final int excess = scheduled.length + missing.length - limit;
    if (excess > 0) {
      final List<int> furthest = wanted.keys
          .skip(_maxScheduledReminders)
          .where(scheduled.contains)
          .toList();
      for (final int id in furthest.reversed.take(excess)) {
        await _plugin.cancel(id: id);
      }
    }

    final AndroidScheduleMode mode = await _scheduleMode();
    for (final _Reminder reminder in missing) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.UTC),
        notificationDetails:
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _kEventChannel,
            'Event Reminders',
            channelDescription: 'Scheduled reminders before your events',
            importance: Importance.max,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        androidScheduleMode: mode,
        payload: reminder.payload,
      );
    }
  }

  /// The next 9 AM reminder [daysBefore] days ahead of [event], if any is left.
  _Reminder? _nextReminder(EventModel event, int daysBefore) {
    final DateTime now = DateTime.now();
    for (int skip = 0; skip <= 1; skip++) {
      final DateTime day = event.occurrenceOnOrAfter(
          DateTime(now.year, now.month, now.day + daysBefore + skip));
      final DateTime at = DateTime(day.year, day.month, day.day - daysBefore, 9);
      if (at.isAfter(now)) {
        return _Reminder(
          id: _notificationId(event.id, daysBefore),
          at: at,
          title: '${event.emoji} ${event.title}',
          body: daysBefore == 0
              ? '${event.emoji} Today is ${event.title}!'
              : '${event.emoji} ${event.title} is in $daysBefore '
                  'day${daysBefore == 1 ? '' : 's'}.',
        );
      }
    }
    return null;
  }

  /// Exact alarms need a permission that newer Android versions do not grant by
  /// default.
  Future<AndroidScheduleMode> _scheduleMode() async {
    final bool exact = await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.canScheduleExactNotifications() ??
        true;
    return exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  /// Schedules a notification every day at a time on the device clock.
  Future<void> _scheduleDaily(
    int id,
    String title,
    String body,
    NotificationDetails details, {
    required int hour,
    required int minute,
  }) async {
    // Worked out from the device clock and passed on as UTC, which needs no time
    // zone database. Scheduled again on each launch, so it follows DST changes.
    final DateTime now = DateTime.now();
    DateTime at = DateTime(now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, hour, minute);
    }
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: details,
      androidScheduleMode: await _scheduleMode(),
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// Gives a habit reminder from before the app was called Event Counter its new
  /// text. Its time is only known to the plugin's own storage on Android.
  Future<void> renameOldHabitReminder() async {
    await _ensureInitialized();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final bool isOld = (await _plugin.pendingNotificationRequests()).any(
        (PendingNotificationRequest n) =>
            n.id == _habitReminderId && n.title == 'Daymark Habit Reminder');
    if (!isOld) return;
    final int? minuteOfDay = await const MethodChannel('event_counter/app')
        .invokeMethod<int>('scheduledMinuteOfDay', _habitReminderId);
    if (minuteOfDay == null) return;
    await scheduleDailyHabitReminder(
        hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60);
  }

  Future<void> scheduleDailyHabitReminder({required int hour, required int minute}) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) {
      return;
    }

    await _scheduleDaily(
      _habitReminderId,
      'Habit reminder',
      'Open Event Counter and check in your habits today.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _kHabitChannel,
          'Habit Reminders',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      hour: hour,
      minute: minute,
    );
  }

  // ── Live / Today's events notification ─────────────────────────────────────

  /// Shows a live notification listing today's events AND refreshes the
  /// ongoing progress notification for every event.
  Future<void> showLiveEventNotification(List<EventModel> allEvents) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;

    final DateTime today = DateTime.now();
    final List<EventModel> todayEvents = allEvents.where((EventModel e) {
      final DateTime next = e.nextOccurrenceDate;
      return next.year == today.year &&
          next.month == today.month &&
          next.day == today.day;
    }).toList();

    if (todayEvents.isEmpty) {
      final List<ActiveNotification> active =
          await _plugin.getActiveNotifications();
      if (active.any((ActiveNotification n) => n.id == _todayEventsId)) {
        await _plugin.cancel(id: _todayEventsId);
      }
    } else {
      final String title = todayEvents.length == 1
          ? '${todayEvents.first.emoji} ${todayEvents.first.title} is today!'
          : '${todayEvents.length} events happening today!';
      final String body = todayEvents
          .map((EventModel e) => '${e.emoji} ${e.title}')
          .join(' · ');

      await _plugin.show(
        id: _todayEventsId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _kLiveChannel,
            'Live Event Alerts',
            channelDescription: 'Notifies you when events are happening today',
            importance: Importance.high,
            priority: Priority.high,
            onlyAlertOnce: true,
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
      );
    }

    // Refresh the persistent progress notification for every event.
    await refreshLiveProgressNotifications(allEvents);
  }

  // ── Live progress (ongoing) notifications ──────────────────────────────────

  /// Posts/updates a persistent ongoing notification for every event that has
  /// [liveNotification] enabled, and cancels it for events that have it off.
  Future<void> refreshLiveProgressNotifications(
      List<EventModel> allEvents) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;
    if (!await hasNotificationPermission()) return;

    final Set<int> wanted = <int>{};
    final Set<int> turnedOff = <int>{};
    for (final EventModel event in allEvents) {
      if (event.liveNotification) {
        wanted.add(_liveProgressId(event.id));
        await _postLiveProgressNotification(event);
      } else {
        turnedOff.add(_liveProgressId(event.id));
      }
    }
    // Remove those of events that were deleted or had the flag turned off.
    for (final ActiveNotification active
        in await _plugin.getActiveNotifications()) {
      final int? id = active.id;
      if (id == null || wanted.contains(id) || _reservedIds.contains(id)) {
        continue;
      }
      // Only Android 8 and later report the channel, and only iOS the payload,
      // which reminders have.
      final bool isLive = active.channelId != null
          ? active.channelId == _kLiveChannel
          : defaultTargetPlatform == TargetPlatform.android
              ? turnedOff.contains(id)
              : (active.payload ?? '').isEmpty;
      if (isLive) await _plugin.cancel(id: id);
    }
  }

  Future<void> _postLiveProgressNotification(EventModel event) async {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime nextDate = DateTime(
      event.nextOccurrenceDate.year,
      event.nextOccurrenceDate.month,
      event.nextOccurrenceDate.day,
    );

    final int daysUntil = nextDate.difference(today).inDays;

    // Compute progress (0–100).
    int progress = 0;
    int maxProgress = 100;
    String subtitle;

    if (event.mode == EventMode.countdown || daysUntil >= 0) {
      // Countdown: progress fills as the day approaches.
      final int totalDays = _periodDays(event);
      if (totalDays > 0) {
        final int elapsed = (totalDays - daysUntil).clamp(0, totalDays);
        progress = ((elapsed / totalDays) * 100).round().clamp(0, 100);
      }

      if (daysUntil == 0) {
        subtitle = 'Today! 🎉';
        progress = 100;
      } else if (daysUntil == 1) {
        subtitle = 'Tomorrow – 1 day to go';
      } else {
        subtitle = '$daysUntil ${daysUntil == 1 ? 'day' : 'days'} to go';
      }
    } else {
      // Count-up: days since the event.
      final int daysSince = today.difference(nextDate).inDays.abs();
      subtitle = '$daysSince days ago';
      progress = 100; // already passed
    }

    await _plugin.show(
      id: _liveProgressId(event.id),
      title: '${event.emoji} ${event.title}',
      body: subtitle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _kLiveChannel,
          'Live Event Alerts',
          channelDescription: 'Ongoing countdown progress for your events',
          importance: Importance.low,   // low = no sound/heads-up, stays in shade
          priority: Priority.low,
          ongoing: true,               // can't be dismissed by swipe
          onlyAlertOnce: true,         // no sound after first post
          showProgress: true,
          maxProgress: maxProgress,
          progress: progress,
          indeterminate: false,
          styleInformation: BigTextStyleInformation(
            subtitle,
            contentTitle: '${event.emoji} ${event.title}',
            summaryText: 'Event Counter',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: false,   // iOS: don't pop up, just update silently
          presentBadge: false,
          presentSound: false,
        ),
      ),
    );
  }

  /// Cancels the live progress notification for a single event.
  Future<void> cancelLiveProgressNotification(String eventId) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;
    await _plugin.cancel(id: _liveProgressId(eventId));
  }

  /// Returns the total period in days for the event's recurrence,
  /// used to compute progress towards next occurrence.
  int _periodDays(EventModel event) {
    switch (event.recurrence) {
      case EventRecurrence.weekly:
        return 7;
      case EventRecurrence.monthly:
        return 30;
      case EventRecurrence.yearly:
        return 365;
      case EventRecurrence.once:
        // For a one-time event, use days from creation to event date.
        final int total = event.date
            .difference(event.createdAt)
            .inDays
            .abs();
        return total > 0 ? total : 1;
    }
  }

  int _liveProgressId(String eventId) =>
      (eventId.hashCode & 0x7FFFFF) + 500000;

  /// Schedules a daily morning notification (8 AM) summarising today's events.
  Future<void> scheduleTodayEventsNotification() async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;

    await _scheduleDaily(
      _morningSummaryId,
      '📅 Good morning!',
      'Check your events and habits for today in Event Counter.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _kLiveChannel,
          'Live Event Alerts',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      hour: 8,
      minute: 0,
    );
  }

  int _notificationId(String eventId, int day) {
    return eventId.hashCode ^ day;
  }
}

class _Reminder {
  const _Reminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
  });

  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// Stored with the scheduled notification to detect when it is outdated.
  String get payload => '${at.toUtc().toIso8601String()}|$title';
}
