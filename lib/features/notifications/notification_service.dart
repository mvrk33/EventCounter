import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/hive_boxes.dart';
import '../../features/events/models/event_model.dart';
import '../../features/habits/models/habit_model.dart';
import '../../shared/utils/date_helpers.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../live/live_notifications.dart';

// Channel IDs
const String _kEventChannel = 'event_counter_events';
const String _kHabitChannel = 'event_counter_habits';
const String _kProgressChannel = 'event_counter_progress';
const String _kTodayChannel = 'event_counter_today';
const String _kMorningChannel = 'event_counter_morning';

/// Used for the last three together before 1.1.1. Android keeps the importance
/// a channel was first created with, so silent progress could mute the others.
const String _kOldLiveChannel = 'event_counter_live';

const MethodChannel _appChannel = MethodChannel('event_counter/app');

final Provider<NotificationService> notificationServiceProvider = Provider<NotificationService>(
  (Ref ref) => NotificationService(),
);

/// A notification at 8 on a day of the user that has something special.
/// [eventId] is the event whose day it is.
typedef SpecialMorning = ({
  DateTime day,
  String title,
  String body,
  String eventId
});

/// What a tap on a notification opens: the event or milestone with this [id], or
/// if there is a [day], all that is special about it.
typedef TappedItem = ({String id, DateTime? day});

const String _eventMark = '\nevent:';
const String _dayMark = '\nday:';

/// Reads what [EventReminder.payload] and that of a special morning end with.
/// Null for all others, such as those of older versions.
TappedItem? tappedItem(String? payload) {
  if (payload == null) return null;
  for (final String mark in <String>[_eventMark, _dayMark]) {
    final int at = payload.lastIndexOf(mark);
    if (at < 0) continue;
    final String id = payload.substring(at + mark.length);
    final DateTime? day =
        mark == _dayMark ? DateTime.tryParse(payload.split('|').first) : null;
    if (id.isNotEmpty && (mark == _eventMark || day != null)) {
      return (id: id, day: day);
    }
  }
  return null;
}

class NotificationService {
  NotificationService() : _plugin = FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _isInitialized = false;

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
        AndroidInitializationSettings('ic_notification');
    const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const InitializationSettings settings =
        InitializationSettings(android: androidSettings, iOS: iosSettings);

    await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (NotificationResponse response) =>
            _tapped(response.payload));
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.deleteNotificationChannel(channelId: _kOldLiveChannel);
    _isInitialized = true;
  }

  void Function(TappedItem item)? _onTapped;

  void _tapped(String? payload) {
    final TappedItem? item = tappedItem(payload);
    if (item != null) _onTapped?.call(item);
  }

  /// Tells [onTapped] of each tap on a reminder of an event or on a special
  /// morning, also of the one that has started the app.
  Future<void> listenToTaps(void Function(TappedItem item) onTapped) async {
    _onTapped = onTapped;
    if (!_isSupportedPlatform) return;
    try {
      await _ensureInitialized();
      final NotificationAppLaunchDetails? launch =
          await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        _tapped(launch.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('Asking what was tapped failed: $e');
    }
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

  /// Android soon stops showing its dialog. Unless [openSettings] is false, the
  /// settings of the phone are opened then instead.
  Future<bool> requestPermissions({bool openSettings = true}) async {
    await _ensureInitialized();

    if (!_isSupportedPlatform) {
      return true;
    }

    final PermissionStatus status = await Permission.notification.status;
    if (status.isGranted) return true;
    // If permanently denied, user must go to settings.
    if (status.isPermanentlyDenied || !await _canAsk()) {
      if (openSettings) await openAppSettings();
      return false;
    }

    final bool hadRationale =
        await Permission.notification.shouldShowRequestRationale;
    final PermissionStatus result = await Permission.notification.request();
    if (result.isGranted) {
      return true;
    }
    // Android only tells after asking that it no longer shows its dialog. If the
    // user has just refused in the dialog, leave it at that: asking again would
    // show it a second time, and refusing twice is final.
    if (defaultTargetPlatform == TargetPlatform.android) {
      if (result.isPermanentlyDenied && !hadRationale && openSettings) {
        await openAppSettings();
      }
      return false;
    }

    // Also request via the plugin for completeness.
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    return hasNotificationPermission();
  }

  /// Before Android 13 there is no dialog, only the settings of the phone.
  Future<bool> _canAsk() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await _appChannel.invokeMethod<bool>('canAskForNotifications') !=
          false;
    } on MissingPluginException {
      return true;
    }
  }

  // ── Scheduled reminder notifications ───────────────────────────────────────

  static const int _habitReminderId = 999001;
  static const int _todayEventsId = 999002;
  static const int _morningSummaryId = 999003;
  static const List<int> _specialMorningIds = <int>[
    999010, 999011, 999012, 999013, 999014, 999015, //
  ];

  /// How many special mornings are scheduled ahead. The next follow when these
  /// have passed and the app is opened.
  static const int maxSpecialMornings = 6;
  static const Set<int> _reservedIds = <int>{
    _habitReminderId,
    _todayEventsId,
    _morningSummaryId,
    ..._specialMorningIds,
  };

  /// How many of the soonest reminders to schedule. iOS allows 64 notifications
  /// in total; on Android more would mainly slow the plugin down.
  static int get _maxScheduledReminders =>
      defaultTargetPlatform == TargetPlatform.iOS ? 50 : 200;

  /// Further rounds of repeating events are only added up to this total. The
  /// plugin rewrites its whole list for each reminder that is added or
  /// cancelled, so a long one makes every edit slow.
  static const int _maxWithExtra = 50;

  /// More than the app offers, as older versions accepted any number of days. An
  /// imported file can hold nonsense.
  static const int _maxReminderDays = 3660;

  /// Brings the scheduled reminders in line with [events]: adds what is missing
  /// and cancels what is outdated. Works from the events alone, so it also
  /// covers imports, cloud restores and the next round of recurring events.
  Future<void> syncEventReminders(List<EventModel> events) {
    // One at a time: overlapping runs would schedule the same reminders twice.
    return _reminderSync = _reminderSync
        .catchError((_) {})
        .then((_) => _syncEventReminders(events))
        .then((_) => _repairSpecialMornings());
  }

  Future<void> _reminderSync = Future<void>.value();

  /// What the scheduled reminders were last worked out for.
  ({bool isAllowed, String zone})? _remindersFor;
  String? _dailyRemindersFor;

  static String get _zone {
    final DateTime now = DateTime.now();
    return '${now.timeZoneName} ${now.timeZoneOffset}';
  }

  /// Call this when the app returns to the front. Returns whether the
  /// notifications of the events are outdated, because meanwhile notifications
  /// were allowed or the time zone has changed.
  Future<bool> checkPhoneSettings() async {
    if (!_isSupportedPlatform) return false;
    final String zone = _zone;
    if (_dailyRemindersFor != null && _dailyRemindersFor != zone) {
      await scheduleDailyReminders();
    }
    final bool isAllowed = await hasNotificationPermission();
    return _remindersFor != null &&
        _remindersFor != (isAllowed: isAllowed, zone: zone);
  }

  static const String allKey = 'notifications_on';
  static const String eventRemindersKey = 'event_reminders_on';
  static const String milestoneRemindersKey = 'milestone_reminders_on';

  /// Whether the user has left the switch with this [key] on, on this phone.
  static bool isSwitchedOn(String key) =>
      !Hive.isBoxOpen(HiveBoxes.settings) ||
      Hive.box<dynamic>(HiveBoxes.settings).get(key) != false;

  /// Whether the app tells about anything. While it does not, all other choices
  /// are kept.
  static bool get areOn => isSwitchedOn(allKey);
  static bool get areEventRemindersOn =>
      areOn && isSwitchedOn(eventRemindersKey);
  static bool get areMilestoneRemindersOn =>
      areOn && isSwitchedOn(milestoneRemindersKey);

  Future<void> _syncEventReminders(List<EventModel> events) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;
    final bool isAllowed = await hasNotificationPermission();
    _remindersFor = (isAllowed: isAllowed, zone: _zone);

    final DateTime now = DateTime.now();
    final List<EventModel> reminded = <EventModel>[
      // What is scheduled and not in here is outdated.
      if (areEventRemindersOn) ...events,
      if (areMilestoneRemindersOn) ...milestonesToRemind(events, now),
    ];
    List<EventReminder> all({required bool withExtra}) => <EventReminder>[
          for (final EventModel event in reminded)
            for (final int day in event.reminderDays.toSet())
              if (day >= 0 && day <= _maxReminderDays)
                ...eventReminders(event, day, now.subtract(_deliveryDelay),
                    withExtra: withExtra),
        ];
    List<EventReminder> upcoming = all(withExtra: false);
    // Slow with many events, which leave no room for more anyway.
    final bool hasRoom = upcoming.length < _maxWithExtra;
    if (hasRoom) upcoming = all(withExtra: true);
    upcoming.sort((EventReminder a, EventReminder b) => a.isExtra == b.isExtra
        ? a.at.compareTo(b.at)
        : (a.isExtra ? 1 : -1));
    final Map<int, EventReminder> wanted = <int, EventReminder>{
      for (final EventReminder reminder in upcoming) reminder.id: reminder,
    };

    // Every change makes the plugin rewrite its whole list of scheduled
    // notifications, so change as little as possible.
    final Set<int> scheduled = <int>{};
    bool hasMornings = false;
    for (final PendingNotificationRequest pending
        in await _plugin.pendingNotificationRequests()) {
      hasMornings = hasMornings || _specialMorningIds.contains(pending.id);
      if (_reservedIds.contains(pending.id)) continue;
      if (wanted[pending.id]?.payload == pending.payload) {
        scheduled.add(pending.id);
      } else {
        await _plugin.cancel(id: pending.id);
      }
    }
    await _removeOutdatedReminders(reminded, now);
    // Outdated ones were cancelled all the same, as notifications can be allowed
    // again without opening the app.
    if (!isAllowed) return;
    if ((scheduled.isNotEmpty || hasMornings) && await _rearmScheduled()) {
      // The same can have happened to them.
      if (hasMornings) _morningsFor = null;
      // Those that were exact, when that is no longer allowed, get dropped.
      scheduled.retainAll(<int>{
        for (final PendingNotificationRequest pending
            in await _plugin.pendingNotificationRequests())
          pending.id,
      });
    }
    // Only the first ones; the others are added as these pass.
    final List<EventReminder> missing = wanted.values
        .take(hasRoom ? _maxWithExtra : _maxScheduledReminders)
        .where((EventReminder reminder) =>
            !scheduled.contains(reminder.id) && reminder.at.isAfter(now))
        .toList();
    if (missing.isEmpty) return;

    // iOS drops the oldest beyond 64, which could be the daily ones. Make room
    // by removing the reminders that matter least.
    final int limit = defaultTargetPlatform == TargetPlatform.iOS ? 55 : 400;
    final int excess = scheduled.length + missing.length - limit;
    if (excess > 0) {
      final List<int> last = wanted.keys
          .skip(_maxScheduledReminders)
          .where(scheduled.contains)
          .toList();
      for (final int id in last.reversed.take(excess)) {
        await _plugin.cancel(id: id);
      }
    }

    final AndroidScheduleMode mode = await _scheduleMode();
    final String? place = await _place();
    for (final EventReminder reminder in missing) {
      try {
        await _scheduleReminder(reminder, mode, place);
      } catch (e) {
        // One that fails must not stop the others.
        debugPrint('Scheduling a reminder failed: $e');
      }
    }
  }

  /// Removes reminders that have come from the notifications of the phone, if
  /// their event was deleted or changed since, or was more than a week ago.
  Future<void> _removeOutdatedReminders(
      List<EventModel> events, DateTime now) async {
    final List<ActiveNotification> showing = <ActiveNotification>[
      for (final ActiveNotification n in await _plugin.getActiveNotifications())
        if (n.id != null &&
            !_reservedIds.contains(n.id) &&
            // Android 7 does not tell the channel. On iOS only reminders have a
            // payload.
            (defaultTargetPlatform == TargetPlatform.android
                ? n.channelId == _kEventChannel
                : (n.payload ?? '').isNotEmpty))
          n,
    ];
    if (showing.isEmpty) return;
    final Map<int, String> valid = <int, String>{
      for (final EventModel event in events)
        for (final int day in event.reminderDays.toSet())
          if (day >= 0 && day <= _maxReminderDays)
            for (final EventReminder reminder in eventReminders(
                event, day, DateTime(now.year, now.month, now.day - day - 7)))
              if (!reminder.at.isAfter(now)) reminder.id: reminder.title,
    };
    for (final ActiveNotification n in showing) {
      if (valid[n.id] != n.title) await _plugin.cancel(id: n.id!);
    }
  }

  Future<void> _scheduleReminder(
          EventReminder reminder, AndroidScheduleMode mode, String? place) =>
      _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: _inPlace(reminder.at, place),
        notificationDetails: const NotificationDetails(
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

  /// Without permission for exact alarms, Android may deliver a notification
  /// this much later. Until then it must not be replaced or cancelled.
  static const Duration _deliveryDelay = Duration(hours: 2);

  /// The name of the time zone, such as "Europe/Berlin". With it, the plugin
  /// repeats what is daily by the clock, and Android can move the reminders to
  /// another time zone without the app: see EventReminders.kt. Null if it is not
  /// known, as on iOS.
  Future<String?> _place() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _appChannel.invokeMethod<String>('timeZone');
    } catch (e) {
      debugPrint('Asking for the time zone failed: $e');
      return null;
    }
  }

  /// [at] is a local time. The plugin only passes on the name of the place and
  /// what the clock shows there, so the rules of all time zones are not needed.
  static tz.TZDateTime _inPlace(DateTime at, String? place) =>
      tz.TZDateTime.from(
          at,
          place == null
              ? tz.UTC
              : tz.Location(place, <int>[], <int>[], <tz.TimeZone>[
                  tz.TimeZone(at.timeZoneOffset,
                      isDst: false, abbreviation: at.timeZoneName),
                ]));

  bool _hasRearmed = false;

  /// The plugin's list of scheduled notifications can outlive the alarms behind
  /// it, for example after a force stop or on a phone restored from a backup.
  /// Sets the alarms again, once per start. Must run after outdated ones were
  /// cancelled, or those would show up late.
  /// Returns whether it did so now.
  Future<bool> _rearmScheduled() async {
    if (_hasRearmed || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    _hasRearmed = true;
    try {
      await _appChannel.invokeMethod<void>('rearmNotifications');
    } catch (e) {
      debugPrint('Setting the alarms again failed: $e');
    }
    return true;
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
    // Scheduled again on each launch, and when the app returns to the front in
    // another time zone. On iOS it only follows DST changes then.
    final DateTime now = DateTime.now();
    DateTime at = DateTime(now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, hour, minute);
    }
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: _inPlace(at, await _place()),
      notificationDetails: details,
      androidScheduleMode: await _scheduleMode(),
      matchDateTimeComponents: DateTimeComponents.time,
      // For EventReminders.kt.
      payload: 'daily',
    );
  }

  static const String _habitReminderKey = 'habit_reminder_minute';
  static const String _morningKey = 'morning_reminder_on';

  Box<dynamic> get _settings => Hive.box<dynamic>(HiveBoxes.settings);

  /// When the daily habit reminder comes, in minutes after midnight, or null if
  /// it is off.
  int? get habitReminderMinute {
    final int? minute = _settings.get(_habitReminderKey) as int?;
    return minute == null || minute < 0 ? null : minute;
  }

  /// Off unless asked for: a daily message about nothing makes people turn off
  /// all notifications.
  bool get isMorningReminderOn =>
      _settings.get(_morningKey, defaultValue: false) == true;

  /// Schedules the daily reminders that are on. Doing so at each start keeps
  /// them on time after a change of time zone or daylight saving.
  Future<void> scheduleDailyReminders() async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;
    // After a change, what is still to come belongs to the old time zone.
    final String zone = _zone;
    final bool hasMoved =
        _dailyRemindersFor != null && _dailyRemindersFor != zone;
    _dailyRemindersFor = zone;
    if (!_settings.containsKey(_habitReminderKey)) {
      // Versions before 1.1.1 kept the time only in the plugin's own storage.
      final int? minute = defaultTargetPlatform == TargetPlatform.android
          ? await _appChannel.invokeMethod<int>(
              'scheduledMinuteOfDay', _habitReminderId)
          : null;
      await _settings.put(_habitReminderKey, minute ?? -1);
    }
    final Set<int> pending = <int>{
      for (final PendingNotificationRequest request
          in await _plugin.pendingNotificationRequests())
        request.id,
    };
    bool mayStillCome(int id, int minuteOfDay) {
      final DateTime now = DateTime.now();
      final int late = now.hour * 60 + now.minute - minuteOfDay;
      return !hasMoved &&
          pending.contains(id) &&
          late >= 0 &&
          late < _deliveryDelay.inMinutes;
    }

    final int? habitMinute = habitReminderMinute;
    if (habitMinute == null ||
        !_hasHabits ||
        !mayStillCome(_habitReminderId, habitMinute)) {
      await _applyHabitReminder();
    }
    if (!areOn || !isMorningReminderOn || !mayStillCome(_morningSummaryId, 8 * 60)) {
      await _applyMorningReminder();
    }
  }

  Future<void> setHabitReminder(int? minuteOfDay) async {
    await _settings.put(_habitReminderKey, minuteOfDay ?? -1);
    await _ensureInitialized();
    if (_isSupportedPlatform) await _applyHabitReminder();
  }

  /// Call this when the first habit was made or the last one is gone, and when
  /// all of them are checked today or no longer.
  Future<void> refreshHabitReminder() async {
    if (habitReminderMinute == null) return;
    await _ensureInitialized();
    if (_isSupportedPlatform) await _applyHabitReminder();
  }

  /// Without any, there is nothing to check in.
  static bool get _hasHabits =>
      !Hive.isBoxOpen(HiveBoxes.habits) ||
      Hive.box<HabitModel>(HiveBoxes.habits).isNotEmpty;

  Future<void> setMorningReminder(bool on) async {
    await _settings.put(_morningKey, on);
    await _ensureInitialized();
    if (_isSupportedPlatform) await _applyMorningReminder();
  }

  /// One at a time, as habits can be checked and unchecked quickly.
  Future<void> _applyHabitReminder() {
    final Future<void>? before = _habitReminder;
    return _habitReminder = before == null
        ? _setHabitReminder()
        : before.catchError((_) {}).then((_) => _setHabitReminder());
  }

  Future<void>? _habitReminder;

  Future<void> _setHabitReminder() async {
    final int? minute = habitReminderMinute;
    if (!areOn || minute == null || !_hasHabits) return _plugin.cancel(id: _habitReminderId);
    final DateTime now = DateTime.now();
    final bool isDone = Hive.isBoxOpen(HiveBoxes.habits) &&
        areHabitsDone(Hive.box<HabitModel>(HiveBoxes.habits).values, now);
    // It may be showing already.
    if (isDone) await _plugin.cancel(id: _habitReminderId);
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
      hour: minute ~/ 60,
      minute: minute % 60,
    );
    if (isDone) await _skipDaily(_habitReminderId, now);
  }

  /// Leaves out a daily reminder on [day] only. The plugin cannot do that: it
  /// takes the very next time, whatever date it is given.
  Future<void> _skipDaily(int id, DateTime day) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _appChannel.invokeMethod<void>('skipDaily', <String, Object>{
        'id': id,
        'day': DateFormat('yyyy-MM-dd', 'en_US').format(day),
      });
    } catch (e) {
      debugPrint('Leaving out a reminder failed: $e');
    }
  }

  Future<void> _applyMorningReminder() async {
    if (!areOn || !isMorningReminderOn) return _plugin.cancel(id: _morningSummaryId);
    await _scheduleDaily(
      _morningSummaryId,
      '📅 Good morning!',
      'Check your events and habits for today in Event Counter.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _kMorningChannel,
          'Morning Reminder',
          channelDescription: 'A reminder every morning at 8',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      hour: 8,
      minute: 0,
    );
  }

  /// Brings the notifications for special mornings in line with [mornings], the
  /// soonest first. None takes all of them away.
  Future<void> syncSpecialMornings(List<SpecialMorning> mornings) =>
      // One at a time, also with the reminders, as the plugin rewrites its list.
      _reminderSync = _reminderSync
          .catchError((_) {})
          .then((_) => _syncSpecialMornings(mornings));

  List<SpecialMorning>? _mornings;

  /// As [_remindersFor], for [_mornings].
  ({bool isAllowed, String zone})? _morningsFor;

  /// The permission or the time zone may have changed since, of which only the
  /// events are told.
  Future<void> _repairSpecialMornings() async {
    if (_mornings case final List<SpecialMorning> mornings
        when mornings.isNotEmpty && _morningsFor != _remindersFor) {
      await _syncSpecialMornings(mornings);
    }
  }

  Future<void> _syncSpecialMornings(List<SpecialMorning> mornings) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;
    _mornings = mornings;
    _morningsFor = (isAllowed: await hasNotificationPermission(), zone: _zone);
    final DateTime now = DateTime.now();
    // By what it says. The day comes first, as for a reminder of an event: see
    // EventReminders.kt.
    final Map<String, SpecialMorning> wanted = <String, SpecialMorning>{
      for (final SpecialMorning m in mornings.take(maxSpecialMornings))
        if (DateTime(m.day.year, m.day.month, m.day.day, 8).isAfter(now))
          '${DateFormat('yyyy-MM-dd', 'en_US').format(m.day)}|${m.title}|'
              '${m.body}$_dayMark${m.eventId}': m,
    };
    final Set<int> free = _specialMorningIds.toSet();
    for (final PendingNotificationRequest pending
        in await _plugin.pendingNotificationRequests()) {
      if (!_specialMorningIds.contains(pending.id)) continue;
      final bool mayStillCome = mornings.isNotEmpty &&
          (pending.payload ?? '').startsWith(
              '${DateFormat('yyyy-MM-dd', 'en_US').format(now)}|') &&
          now.hour >= 8 &&
          now.hour < 8 + _deliveryDelay.inHours;
      if (wanted.remove(pending.payload) != null || mayStillCome) {
        free.remove(pending.id);
      } else {
        await _plugin.cancel(id: pending.id);
      }
    }
    if (wanted.isEmpty || !_morningsFor!.isAllowed) return;
    final AndroidScheduleMode mode = await _scheduleMode();
    final String? place = await _place();
    for (final MapEntry<String, SpecialMorning>(
          key: String payload,
          value: SpecialMorning morning
        ) in wanted.entries) {
      if (free.isEmpty) return;
      final int id = free.first;
      free.remove(id);
      final DateTime day = morning.day;
      await _plugin.zonedSchedule(
        id: id,
        title: morning.title,
        body: morning.body,
        scheduledDate:
            _inPlace(DateTime(day.year, day.month, day.day, 8), place),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _kMorningChannel,
            'Morning Reminder',
            channelDescription: 'A reminder every morning at 8',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: mode,
        payload: payload,
      );
    }
  }

  // ── Live / Today's events notification ─────────────────────────────────────

  static const String _todayShownKey = 'today_alert_shown';

  /// Events without reminders stay quiet, and a reminder on the day itself
  /// already says the same.
  static bool wantsTodayAlert(EventModel event) =>
      event.reminderDays.isNotEmpty && !event.reminderDays.contains(0);

  /// What Android shows as live notifications, see [LiveNotifications]. Nothing
  /// here may come beside them.
  LiveDays liveDays = const LiveDays();

  /// Whether [event] has a live notification today, or had one that was ended.
  /// Then neither its ordinary one nor the alert for today is needed.
  bool _isLiveToday(EventModel event) =>
      defaultTargetPlatform == TargetPlatform.android &&
      ((event.liveNotification && event.isToday) ||
          liveDays.running.contains(event.id) ||
          liveDays.ended.contains(event.id));

  /// Shows a live notification listing today's events AND refreshes the
  /// ongoing progress notification for every event.
  Future<void> showLiveEventNotification(List<EventModel> allEvents) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;

    final DateTime now = DateTime.now();
    final List<EventModel> todayEvents = allEvents
        .where((EventModel e) =>
            areEventRemindersOn &&
            e.isToday &&
            wantsTodayAlert(e) &&
            !_isLiveToday(e))
        .toList();
    // Once per event and day: not again at every start of the app.
    final String day = DateTime(now.year, now.month, now.day).toIso8601String();
    final List<dynamic> shown =
        (_settings.get(_todayShownKey) as List<dynamic>?) ?? const <dynamic>[];
    final bool sameDay = shown.isNotEmpty && shown.first == day;
    final bool anyNew = todayEvents.any(
        (EventModel e) => !sameDay || !shown.skip(1).contains(e.id));

    final bool isShowing = (await _plugin.getActiveNotifications())
        .any((ActiveNotification n) => n.id == _todayEventsId);
    // Android updates one that is showing without alerting again.
    final bool canUpdate =
        isShowing && defaultTargetPlatform == TargetPlatform.android;

    if (todayEvents.isEmpty) {
      if (isShowing) await _plugin.cancel(id: _todayEventsId);
    } else if ((anyNew || canUpdate) && await hasNotificationPermission()) {
      final String title = todayEvents.length == 1
          ? '${shownEmoji(todayEvents.first)} ${todayEvents.first.title} is today!'
          : '${todayEvents.length} events happening today!';
      final String body = todayEvents
          .map((EventModel e) => '${shownEmoji(e)} ${e.title}')
          .join(' · ');

      await _plugin.show(
        id: _todayEventsId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _kTodayChannel,
            "Today's Events",
            channelDescription: 'Notifies you when events are happening today',
            importance: Importance.high,
            priority: Priority.high,
            onlyAlertOnce: true,
            // Tomorrow it would be wrong. Android 8 and later remove it then.
            timeoutAfter: DateTime(now.year, now.month, now.day + 1)
                .difference(now)
                .inMilliseconds,
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
      );
      await _settings.put(_todayShownKey,
          <String>[day, ...todayEvents.map((EventModel e) => e.id)]);
    }

    // Refresh the persistent progress notification for every event.
    await refreshLiveProgressNotifications(allEvents);
  }

  // ── Live progress (ongoing) notifications ──────────────────────────────────

  /// Called when the ordinary notifications below may have to change. On Android,
  /// LiveNotifications.kt shows them, as it can count the days without the app.
  VoidCallback? onLiveProgress;

  /// Posts/updates a persistent ongoing notification for every event that has
  /// [liveNotification] enabled, and cancels it for events that have it off. On
  /// the day of the event, the live one takes its place.
  Future<void> refreshLiveProgressNotifications(
      List<EventModel> allEvents) async {
    await _ensureInitialized();
    if (!_isSupportedPlatform) return;
    if (!await hasNotificationPermission()) return;
    onLiveProgress?.call();

    final Set<int> wanted = <int>{};
    final Set<int> turnedOff = <int>{};
    for (final EventModel event in allEvents) {
      if (areOn && event.liveNotification && !_isLiveToday(event)) {
        wanted.add(liveProgressId(event.id));
        if (defaultTargetPlatform == TargetPlatform.android) continue;
        try {
          await _postLiveProgressNotification(event);
        } catch (e) {
          debugPrint('Showing live progress failed: $e');
        }
      } else {
        turnedOff.add(liveProgressId(event.id));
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
          ? active.channelId == _kProgressChannel
          : defaultTargetPlatform == TargetPlatform.android
              ? turnedOff.contains(id)
              : (active.payload ?? '').isEmpty;
      if (isLive) await _plugin.cancel(id: id);
    }
  }

  Future<void> _postLiveProgressNotification(EventModel event) async {
    await _plugin.show(
      id: liveProgressId(event.id),
      title: '${shownEmoji(event)} ${event.title}',
      body: progressText(
          event, DateHelpers.normalizeDay(DateTime.now())),
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(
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
    await _plugin.cancel(id: liveProgressId(eventId));
  }

  /// The number of the ordinary notification of an event.
  static int liveProgressId(String eventId) =>
      (eventId.hashCode & 0x7FFFFF) + 500000;

}

/// What the ordinary notification of [event] says on [today], a date without a
/// time, where nothing updates it while the app is closed: the date and not the
/// number of days.
String progressText(EventModel event, DateTime today) {
  final bool isUnderway = event.isUnderway(today);
  final DateTime date = event.mode == EventMode.countdown || isUnderway
      ? event.occurrenceOnOrAfter(today)
      : DateHelpers.normalizeDay(event.date);
  final String day = DateFormat('EEEE d MMMM y').format(date);
  if (date.isBefore(today)) return 'Since $day';
  return isUnderway ? 'Until $day' : day;
}

/// Whether there are [habits] and all of them are checked on [day].
bool areHabitsDone(Iterable<HabitModel> habits, DateTime day) =>
    habits.isNotEmpty &&
    habits.every((HabitModel habit) => habit.isCheckedOn(day));

/// The 9 AM reminders [daysBefore] days ahead of [event] that are still to come.
/// Repeating events get several, as new ones are only added when the app runs:
/// some that have a place among the first of all events, and more that only fill
/// up what is left, unless [withExtra] is false. What goes on for several days
/// has one for its beginning, and one for its last day.
List<EventReminder> eventReminders(
    EventModel event, int daysBefore, DateTime now,
    {bool withExtra = true}) {
  final (int sure, int most) = switch (event.recurrence) {
    EventRecurrence.once => (1, 1),
    EventRecurrence.weekly => (5, 26),
    EventRecurrence.monthly => (3, 12),
    EventRecurrence.yearly => (2, 3),
  };
  final int count = withExtra ? most : sure;
  final List<EventReminder> reminders = <EventReminder>[];
  void add(DateTime day, {bool isEnd = false}) {
    final DateTime at = DateTime(day.year, day.month, day.day - daysBefore, 9);
    if (!at.isAfter(now)) return;
    reminders.add(EventReminder(
      id: '${event.id}|$daysBefore|${at.year}-${at.month}-${at.day}'.hashCode &
          0x7FFFFFFF,
      eventId: event.id,
      at: at,
      day: day,
      title: '${shownEmoji(event)} ${event.title}',
      // The day and not "tomorrow": it can be read, or even come, days later
      // if the phone was off.
      body: '${isEnd ? 'Its last day is' : 'On'} ${DateFormat(daysBefore < 300 ? 'EEEE d MMMM' : 'EEEE d MMMM y').format(day)}',
      isExtra: !isEnd && reminders.length >= sure,
    ));
  }

  if (event.lastDay case final DateTime last) {
    final DateTime first = DateHelpers.normalizeDay(event.date);
    add(first);
    // Only once it has begun: before, its beginning is what counts.
    if (DateHelpers.daysBetween(first, last) > daysBefore) {
      add(last, isEnd: true);
    }
    return reminders;
  }
  DateTime from = DateTime(now.year, now.month, now.day + daysBefore);
  // One more than needed, as today's may have passed already.
  for (int i = 0; i <= count && reminders.length < count; i++) {
    final DateTime day = event.occurrenceOnOrAfter(from);
    add(day);
    if (event.recurrence == EventRecurrence.once) break;
    from = DateTime(day.year, day.month, day.day + 1);
  }
  return reminders;
}

class EventReminder {
  const EventReminder({
    required this.id,
    required this.eventId,
    required this.at,
    required this.day,
    required this.title,
    required this.body,
    this.isExtra = false,
  });

  final int id;

  /// Also of a milestone, see [milestoneEvent].
  final String eventId;
  final DateTime at;

  /// That of the event.
  final DateTime day;
  final String title;
  final String body;

  /// Whether this one is only scheduled if there is room.
  final bool isExtra;

  /// Stored with the scheduled notification to detect when it is outdated.
  /// EventReminders.kt reads the day, and [tappedItem] the [eventId].
  String get payload => '${DateFormat('yyyy-MM-dd', 'en_US').format(day)}|'
      '${at.toUtc().toIso8601String()}|$title$_eventMark$eventId';
}
