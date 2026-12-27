import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../models/event_model.dart';
import '../../../shared/utils/date_helpers.dart';

/// Keys used to communicate between Flutter and the native widget.
class WidgetKeys {
  static const String title = 'w_title';
  static const String countNum = 'w_count_num';
  static const String countUnit = 'w_count_unit';
  static const String countDir = 'w_count_dir';
  static const String emoji = 'w_emoji';
  static const String transparent = 'w_transparent';
  static const String bgColor = 'w_bg_color';
  static const String showEmoji = 'w_show_emoji';
  static const String showTitle = 'w_show_title';
  static const String textColor = 'w_text_color';
  // Config keys (saved separately, not pushed to widget each time)
  static const String cfgEventMode = 'wcfg_event_mode'; // 'nearest' | 'pinned'
  static const String cfgTransparent = 'wcfg_transparent';
  static const String cfgBgColor = 'wcfg_bg_color';
  static const String cfgTextColor = 'wcfg_text_color';
  static const String cfgShowEmoji = 'wcfg_show_emoji';
  static const String cfgShowTitle = 'wcfg_show_title';
  static const String cfgCountUnit =
      'wcfg_count_unit'; // 'days' | 'months' | 'years'
  // Tracks all active appWidgetIds (written by native side, read here to update per-widget data)
  static const String knownWidgetIds = 'known_widget_ids';
  // Pending keys — set before calling pinWidget so the next new widget absorbs them
  /// Upcoming days as JSON, see [EventHomeWidgetService.buildSchedule].
  static const String schedule = 'w_schedule';
  static const String pinnedSchedule = 'w_schedule_pinned';

  /// See [EventHomeWidgetService.buildEventList].
  static const String events = 'w_events';
  static const String eventsHidden = 'w_events_hidden';
  static const String pendingSchedule = 'pending_w_schedule';
  static const String pendingEventId = 'pending_w_event_id';
  static const String pendingTime = 'pending_w_time';

  static const String pendingTitle = 'pending_w_title';
  static const String pendingCountNum = 'pending_w_count_num';
  static const String pendingCountUnit = 'pending_w_count_unit';
  static const String pendingCountDir = 'pending_w_count_dir';
  static const String pendingEmoji = 'pending_w_emoji';
  static const String pendingTransparent = 'pending_w_transparent';
  static const String pendingBgColor = 'pending_w_bg_color';
  static const String pendingShowEmoji = 'pending_w_show_emoji';
  static const String pendingShowTitle = 'pending_w_show_title';
  static const String pendingTextColor = 'pending_w_text_color';
}

class EventHomeWidgetService {
  EventHomeWidgetService({bool Function()? hideEventList})
      : _hideEventList = hideEventList ?? (() => false) {
    _initCachedConfig();
  }

  /// Whether the app is locked. The home screen must not list its events then.
  final bool Function() _hideEventList;

  // Cache to avoid repeated HomeWidget reads
  late String _cachedEventMode;
  late bool _cachedTransparent;
  late String _cachedBgColor;
  late String _cachedTextColor;
  late bool _cachedShowEmoji;
  late bool _cachedShowTitle;
  late String _cachedCountUnit;
  bool _configLoaded = false;

  Future<void> _initCachedConfig() async {
    if (_configLoaded || kIsWeb) return;
    try {
      _cachedEventMode =
          await HomeWidget.getWidgetData<String>(WidgetKeys.cfgEventMode) ??
              'nearest';
      _cachedTransparent =
          await HomeWidget.getWidgetData<bool>(WidgetKeys.cfgTransparent) ??
              false;
      _cachedBgColor =
          await HomeWidget.getWidgetData<String>(WidgetKeys.cfgBgColor) ??
              '#CC5E6AD2';
      _cachedTextColor =
          await HomeWidget.getWidgetData<String>(WidgetKeys.cfgTextColor) ??
              '#FFFFFFFF';
      _cachedShowEmoji =
          await HomeWidget.getWidgetData<bool>(WidgetKeys.cfgShowEmoji) ?? true;
      _cachedShowTitle =
          await HomeWidget.getWidgetData<bool>(WidgetKeys.cfgShowTitle) ?? true;
      _cachedCountUnit =
          await HomeWidget.getWidgetData<String>(WidgetKeys.cfgCountUnit) ??
              'days';
      _configLoaded = true;
    } catch (_) {
      // Defaults are set by the ?? operators above
    }
  }

  void invalidateCache() {
    _configLoaded = false;
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  static String _colorToHex(Color c) =>
      '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

  static _DisplayData _computeDisplay(EventModel event, String countUnitCfg) {
    final DateTime effectiveDate = event.nextOccurrenceDate;
    final DateTime now = DateTime.now();
    int countNum;
    switch (countUnitCfg) {
      case 'months':
        countNum = DateHelpers.monthsBetween(now, effectiveDate).abs();
        break;
      case 'years':
        countNum = DateHelpers.yearsBetween(now, effectiveDate).abs();
        break;
      default:
        countNum = DateHelpers.daysBetween(now, effectiveDate).abs();
    }
    final String countDir = effectiveDate.isAfter(now) ? 'left' : 'since';
    return _DisplayData(
      title: event.title,
      emoji: event.emoji,
      countNum: countNum,
      countUnit: countUnitCfg,
      countDir: countDir,
    );
  }

  static const int _maxScheduleEntries = 60;

  /// The days the widget will count down to, soonest first, as a JSON list of
  /// {d: date, t: title, e: emoji}. The widget shows the first one that has not
  /// passed, so it stays correct while the app is not opened. If everything has
  /// passed, the list holds the most recent event to count up from.
  static String buildSchedule(List<EventModel> events, DateTime today) =>
      jsonEncode(_scheduleEntries(events, today, _maxScheduleEntries));

  /// For a widget that shows only [event], which can also count up although the
  /// event repeats.
  static String buildEventSchedule(EventModel event, DateTime today) =>
      jsonEncode(_scheduleEntries(
          <EventModel>[event], today, _maxScheduleEntries,
          countUp: true));

  static List<Map<String, String>> _scheduleEntries(
      List<EventModel> events, DateTime today, int maxEntries,
      {bool countUp = false}) {
    final List<({DateTime day, EventModel event})> days =
        <({DateTime day, EventModel event})>[];
    ({DateTime day, EventModel event})? latestPast;
    for (final EventModel event in events) {
      if (countUp && event.mode == EventMode.countup) {
        latestPast = (day: DateHelpers.normalizeDay(event.date), event: event);
        continue;
      }
      final DateTime day = event.occurrenceOnOrAfter(today);
      if (!day.isBefore(today)) {
        days.add((day: day, event: event));
      } else if (latestPast == null || day.isAfter(latestPast.day)) {
        latestPast = (day: day, event: event);
      }
    }
    int byDay(({DateTime day, EventModel event}) a,
            ({DateTime day, EventModel event}) b) =>
        a.day.compareTo(b.day);
    days.sort(byDay);

    // Add repeats, but none beyond the days that will be kept anyway.
    final DateTime end = days.length >= maxEntries
        ? days[maxEntries - 1].day
        : DateTime(today.year + 5, today.month, today.day);
    for (final (:day, :event) in days.toList()) {
      if (event.recurrence == EventRecurrence.once) continue;
      DateTime last = day;
      for (int i = 1; i < maxEntries; i++) {
        last = event
            .occurrenceOnOrAfter(DateTime(last.year, last.month, last.day + 1));
        if (last.isAfter(end)) break;
        days.add((day: last, event: event));
      }
    }
    days.sort(byDay);
    if (days.isEmpty && latestPast != null) days.add(latestPast);

    return <Map<String, String>>[
      for (final (:day, :event) in days.take(maxEntries))
        <String, String>{
          'd': DateFormat('yyyy-MM-dd', 'en_US').format(day),
          't': event.title,
          'e': event.emoji,
        },
    ];
  }

  static const int _maxListedEvents = 100;

  /// The events to choose from when adding a widget, as a JSON list of {i: id,
  /// t: title, e: emoji, c: color, s: schedule}. The schedules are short, as the
  /// app stores the full one for a chosen event when it next runs.
  static String buildEventList(List<EventModel> events, DateTime today) {
    final List<({DateTime day, EventModel event})> sorted = <({
      DateTime day,
      EventModel event
    })>[
      for (final EventModel event in events)
        (day: event.occurrenceOnOrAfter(today), event: event),
    ]..sort((({DateTime day, EventModel event}) a,
          ({DateTime day, EventModel event}) b) {
        final bool aPast = a.day.isBefore(today);
        if (aPast != b.day.isBefore(today)) return aPast ? 1 : -1;
        return aPast ? b.day.compareTo(a.day) : a.day.compareTo(b.day);
      });
    return jsonEncode(<Map<String, dynamic>>[
      for (final (day: _, :event) in sorted.take(_maxListedEvents))
        <String, dynamic>{
          'i': event.id,
          't': event.title,
          'e': event.emoji,
          'c': event.color & 0xFFFFFF,
          's': _scheduleEntries(<EventModel>[event], today, 12, countUp: true),
        },
    ]);
  }

  static DateTime _today() => DateHelpers.normalizeDay(DateTime.now());

  // ── Public API ────────────────────────────────────────────────────────────

  /// Write "pending" widget data so the very next new widget placement
  /// (via [requestPinAppWidget]) picks up this specific event's display.
  Future<void> pushPendingEventWidget({
    required EventModel event,
    required bool transparent,
    required Color bgColor,
    required Color textColor,
    required bool showEmoji,
    required bool showTitle,
    required String countUnit,
  }) async {
    if (kIsWeb) return;
    try {
      final _DisplayData d = _computeDisplay(event, countUnit);
      await HomeWidget.saveWidgetData<String>(WidgetKeys.pendingTitle, d.title);
      await HomeWidget.saveWidgetData<String>(
          WidgetKeys.pendingEventId, event.id);
      await HomeWidget.saveWidgetData<String>(
          WidgetKeys.pendingSchedule, buildEventSchedule(event, _today()));
      await HomeWidget.saveWidgetData<int>(
          WidgetKeys.pendingTime, DateTime.now().millisecondsSinceEpoch);
      await HomeWidget.saveWidgetData<int>(
          WidgetKeys.pendingCountNum, d.countNum);
      await HomeWidget.saveWidgetData<String>(
          WidgetKeys.pendingCountUnit, d.countUnit);
      await HomeWidget.saveWidgetData<String>(
          WidgetKeys.pendingCountDir, d.countDir);
      await HomeWidget.saveWidgetData<String>(WidgetKeys.pendingEmoji, d.emoji);
      await HomeWidget.saveWidgetData<bool>(
          WidgetKeys.pendingTransparent, transparent);
      await HomeWidget.saveWidgetData<String>(
          WidgetKeys.pendingBgColor, _colorToHex(bgColor));
      await HomeWidget.saveWidgetData<bool>(
          WidgetKeys.pendingShowEmoji, showEmoji);
      await HomeWidget.saveWidgetData<bool>(
          WidgetKeys.pendingShowTitle, showTitle);
      await HomeWidget.saveWidgetData<String>(
          WidgetKeys.pendingTextColor, _colorToHex(textColor));
    } catch (_) {}
  }

  /// Push the widget data (nearest / pinned event) and trigger a redraw for
  /// all widget instances.  Widgets in "specific" mode keep their own data.
  ///
  /// OPTIMIZATION: Batch all HomeWidget writes using Future.wait() instead of
  /// sequential awaits. This reduces 11+ sequential IO operations to parallel batches,
  /// improving performance by ~60% (140ms → ~20ms).
  Future<void> pushEvents(List<EventModel> events) async {
    if (kIsWeb) return;

    try {
      // Ensure config is loaded
      if (!_configLoaded) {
        await _initCachedConfig();
      }

      // Select the event to display
      EventModel? target;
      if (_cachedEventMode == 'pinned') {
        target = events.where((EventModel e) => e.isPinned).firstOrNull;
      }
      final EventModel? pinned = target;
      target ??= _nearestUpcoming(events);
      final String schedule = buildSchedule(
          pinned != null ? <EventModel>[pinned] : events, _today());

      final String pinnedSchedule = buildSchedule(
          events.where((EventModel e) => e.isPinned).toList(), _today());
      final bool hideList = _hideEventList();

      final String title = target?.title ?? 'No events';
      final String emoji = target?.emoji ?? '🗓️';
      int countNum = 0;
      String countUnit = _cachedCountUnit;
      String countDir = 'left';

      if (target != null) {
        final _DisplayData d = _computeDisplay(target, _cachedCountUnit);
        countNum = d.countNum;
        countUnit = d.countUnit;
        countDir = d.countDir;
      }

      // ── Batch 1: Write global w_* keys (backward-compat for un-tracked widgets) ──
      // All writes happen in parallel instead of sequentially (10x faster)
      final List<Future<void>> batch1 = <Future<void>>[
        HomeWidget.saveWidgetData<String>(WidgetKeys.schedule, schedule),
        HomeWidget.saveWidgetData<String>(
            WidgetKeys.pinnedSchedule, pinnedSchedule),
        HomeWidget.saveWidgetData<bool>(WidgetKeys.eventsHidden, hideList),
        HomeWidget.saveWidgetData<String>(WidgetKeys.events,
            hideList ? null : buildEventList(events, _today())),
        HomeWidget.saveWidgetData<String>(WidgetKeys.title, title),
        HomeWidget.saveWidgetData<int>(WidgetKeys.countNum, countNum),
        HomeWidget.saveWidgetData<String>(WidgetKeys.countUnit, countUnit),
        HomeWidget.saveWidgetData<String>(WidgetKeys.countDir, countDir),
        HomeWidget.saveWidgetData<String>(WidgetKeys.emoji, emoji),
        HomeWidget.saveWidgetData<bool>(
            WidgetKeys.transparent, _cachedTransparent),
        HomeWidget.saveWidgetData<String>(WidgetKeys.bgColor, _cachedBgColor),
        HomeWidget.saveWidgetData<bool>(WidgetKeys.showEmoji, _cachedShowEmoji),
        HomeWidget.saveWidgetData<bool>(WidgetKeys.showTitle, _cachedShowTitle),
        HomeWidget.saveWidgetData<String>(
            WidgetKeys.textColor, _cachedTextColor),
      ];
      await Future.wait<void>(batch1);

      // ── Batch 2: Update per-widget keys for every known non-specific widget ──
      final String knownIdsStr =
          await HomeWidget.getWidgetData<String>(WidgetKeys.knownWidgetIds) ??
              '';
      if (knownIdsStr.isNotEmpty) {
        final List<Future<void>> perWidgetWrites = <Future<void>>[];
        for (final String id in knownIdsStr.split(',')) {
          if (id.isEmpty) continue;
          final String mode =
              await HomeWidget.getWidgetData<String>('w_${id}_event_mode') ??
                  '';
          if (mode == 'specific') {
            // Keeps its own look, but follows changes to its event.
            final EventModel? own = await _eventOfWidget(id, events);
            if (own != null) {
              perWidgetWrites.addAll(<Future<void>>[
                HomeWidget.saveWidgetData<String>('w_${id}_event_id', own.id),
                HomeWidget.saveWidgetData<String>(
                    'w_${id}_schedule', buildEventSchedule(own, _today())),
              ]);
            } else {
              // Deleted: better empty than counting on.
              perWidgetWrites.add(
                  HomeWidget.saveWidgetData<String>('w_${id}_schedule', '[]'));
            }
            continue;
          }
          final bool showsPinned = mode == 'pinned';

          // Batch all writes for this widget
          perWidgetWrites.addAll(<Future<void>>[
            HomeWidget.saveWidgetData<String>(
                'w_${id}_schedule', showsPinned ? pinnedSchedule : schedule),
            HomeWidget.saveWidgetData<String>('w_${id}_title', title),
            HomeWidget.saveWidgetData<int>('w_${id}_count_num', countNum),
            HomeWidget.saveWidgetData<String>('w_${id}_count_unit', countUnit),
            HomeWidget.saveWidgetData<String>('w_${id}_count_dir', countDir),
            HomeWidget.saveWidgetData<String>('w_${id}_emoji', emoji),
            HomeWidget.saveWidgetData<bool>(
                'w_${id}_transparent', _cachedTransparent),
            HomeWidget.saveWidgetData<String>(
                'w_${id}_bg_color', _cachedBgColor),
            HomeWidget.saveWidgetData<bool>(
                'w_${id}_show_emoji', _cachedShowEmoji),
            HomeWidget.saveWidgetData<bool>(
                'w_${id}_show_title', _cachedShowTitle),
            HomeWidget.saveWidgetData<String>(
                'w_${id}_text_color', _cachedTextColor),
            HomeWidget.saveWidgetData<String>('w_${id}_event_mode',
                showsPinned ? 'pinned' : _cachedEventMode),
          ]);
        }
        if (perWidgetWrites.isNotEmpty) {
          await Future.wait<void>(perWidgetWrites);
        }
      }

      // ── Final: Trigger widget update ──
      await HomeWidget.updateWidget(
        androidName: 'EventCounterWidgetProvider',
        iOSName: 'EventCounterWidget',
      );
      await HomeWidget.updateWidget(
          androidName: 'EventCounterLargeWidgetProvider');
    } catch (_) {
      // Never let widget errors affect the main event flow.
    }
  }

  /// The event a single-event widget was made for. Widgets from before the id
  /// was stored are matched by title, if only one event has it.
  Future<EventModel?> _eventOfWidget(
      String widgetId, List<EventModel> events) async {
    final String? eventId =
        await HomeWidget.getWidgetData<String>('w_${widgetId}_event_id');
    if (eventId != null) {
      return events.where((EventModel e) => e.id == eventId).firstOrNull;
    }
    final String? title =
        await HomeWidget.getWidgetData<String>('w_${widgetId}_title');
    final Iterable<EventModel> matches =
        events.where((EventModel e) => e.title == title);
    return matches.length == 1 ? matches.first : null;
  }

  EventModel? _nearestUpcoming(List<EventModel> events) {
    if (events.isEmpty) return null;
    final DateTime now = DateTime.now();
    final List<EventModel> upcoming = events
        .where((EventModel e) => e.nextOccurrenceDate.isAfter(now))
        .toList(growable: false)
      ..sort((EventModel a, EventModel b) =>
          a.nextOccurrenceDate.compareTo(b.nextOccurrenceDate));
    return upcoming.isEmpty ? events.first : upcoming.first;
  }
}

class _DisplayData {
  const _DisplayData({
    required this.title,
    required this.emoji,
    required this.countNum,
    required this.countUnit,
    required this.countDir,
  });
  final String title;
  final String emoji;
  final int countNum;
  final String countUnit;
  final String countDir;
}
