import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../models/event_model.dart';
import '../providers/filtered_events_provider.dart' show byTitle;
import '../../../shared/utils/date_helpers.dart';
import '../utils/milestones.dart';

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
  // The look chosen in versions that had a page for it. Nothing sets these now.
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
  /// Upcoming events as JSON, see [EventHomeWidgetService.buildSchedule].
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

/// The colour of the card of an event, as a number without its alpha, and the name
/// of its picture in assets/fluent.
typedef WidgetCard = ({int color, String picture}) Function(EventModel event);

class EventHomeWidgetService {
  EventHomeWidgetService({bool Function()? hideEventList, WidgetCard? card})
      : _hideEventList = hideEventList ?? (() => false),
        _card = card {
    _initCachedConfig();
  }

  /// Whether the app is locked. The home screen must not list its events then.
  final bool Function() _hideEventList;

  /// How the app draws an event. Without it, a widget keeps the colour it has.
  final WidgetCard? _card;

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

  static const int _maxScheduleEntries = 500;

  /// The events the widget will count down to, soonest first, as a JSON list of
  /// {d: first date, t: title, e: emoji, r: recurrence, i: id, c: colour of its
  /// card, p: its picture}. The widget works out from it which comes next, so it stays correct while the app is not
  /// opened. The id is for opening the event.
  /// If everything has passed, the list holds the most recent event to count up
  /// from. With [hideNames], only the first event has a name.
  static String buildSchedule(List<EventModel> events, DateTime today,
          {bool hideNames = false, WidgetCard? card}) =>
      jsonEncode(_scheduleEntries(events, today,
          hideNames: hideNames, card: card));

  /// For a widget that shows certain [events], which can also count up although
  /// they repeat.
  static String buildOwnSchedule(List<EventModel> events, DateTime today,
          {bool hideNames = false, WidgetCard? card}) =>
      jsonEncode(_scheduleEntries(events, today,
          countUp: true, hideNames: hideNames, card: card));

  // Slow to create, and used for up to a hundred lists at once.
  static final DateFormat _dayFormat = DateFormat('yyyy-MM-dd', 'en_US');

  static List<Map<String, Object>> _scheduleEntries(
      List<EventModel> events, DateTime today,
      {bool countUp = false, bool hideNames = false, WidgetCard? card}) {
    bool countsUp(EventModel event) =>
        countUp && event.mode == EventMode.countup;
    final List<({DateTime day, EventModel event})> days =
        <({DateTime day, EventModel event})>[
      // What goes on for several days is there with its last day too: then the
      // widget knows what comes, also if the app is not opened.
      for (final EventModel event in <EventModel>[
        for (final EventModel e in events) ...<EventModel>[
          if (!e.isUnderway(today)) e,
          if (e.atLastDay case final EventModel last
              when !last.date.isBefore(today))
            last,
        ],
      ])
        (
          day: countsUp(event)
              ? DateHelpers.normalizeDay(event.date)
              : event.occurrenceOnOrAfter(today),
          event: event,
        ),
    ]..sort((({DateTime day, EventModel event}) a,
            ({DateTime day, EventModel event}) b) {
        // Of several on one day, the app has to show the same one first.
        final int byDay = a.day.compareTo(b.day);
        return byDay != 0 ? byDay : byTitle(a.event, b.event);
      });
    ({DateTime day, EventModel event})? latestPast;
    for (final ({DateTime day, EventModel event}) entry in days) {
      if (entry.day.isBefore(today) &&
          (latestPast == null || entry.day.isAfter(latestPast.day))) {
        latestPast = entry;
      }
    }
    days.removeWhere(
        (({DateTime day, EventModel event}) e) => e.day.isBefore(today));
    if (days.isEmpty && latestPast != null) days.add(latestPast);

    return <Map<String, Object>>[
      for (final (int i, (day: _, :EventModel event))
          in days.take(_maxScheduleEntries).indexed)
        <String, Object>{
          'd': _dayFormat.format(event.date),
          't': hideNames && i > 0 ? '' : event.title,
          'e': hideNames && i > 0 ? '🔒' : event.emoji,
          'r': !countsUp(event)
              ? event.repeatName
              // Its years are full on 1 March.
              : event.isLeapDayInMarch
                  ? 'onceMarch'
                  : EventRecurrence.once.name,
          'i': savedEventId(event.id),
          // They would say something about an event that has no name here.
          if (card != null && !(hideNames && i > 0))
            if (card(event) case (:final int color, :final String picture))
              ...<String, Object>{'c': color, 'p': picture},
        },
    ];
  }

  static const int _maxListedEvents = 100;

  /// The events to choose from when adding a widget, as a JSON list of {i: id,
  /// t: title, e: emoji, c: color, s: schedule}.
  static String buildEventList(List<EventModel> events, DateTime today,
      {WidgetCard? card}) {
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
        final int byDay =
            aPast ? b.day.compareTo(a.day) : a.day.compareTo(b.day);
        return byDay != 0 ? byDay : byTitle(a.event, b.event);
      });
    return jsonEncode(<Map<String, dynamic>>[
      for (final (day: _, :event) in sorted.take(_maxListedEvents))
        <String, dynamic>{
          'i': event.id,
          't': event.title,
          'e': event.emoji,
          'c': event.color & 0xFFFFFF,
          's': _scheduleEntries(<EventModel>[event], today,
              countUp: true, card: card),
        },
    ]);
  }

  static const MethodChannel _appChannel = MethodChannel('event_counter/app');

  /// Stores [values] for the widgets, removing those that are null. At once, as
  /// home_widget waits for the disk after every single one.
  static Future<void> _save(Map<String, Object?> values) async {
    try {
      await _appChannel.invokeMethod<void>('saveWidgetData', values);
    } on MissingPluginException {
      await Future.wait<void>(<Future<void>>[
        for (final MapEntry<String, Object?> entry in values.entries)
          HomeWidget.saveWidgetData<Object>(entry.key, entry.value),
      ]);
    }
  }

  static DateTime _today() => DateHelpers.normalizeDay(DateTime.now());

  // ── Public API ────────────────────────────────────────────────────────────

  /// What a widget for [event] counts, from the day [from] on: the event, or its
  /// [milestone] and those that follow. Once that is over, the next one of them.
  static List<EventModel> eventsOfWidget(EventModel event, Milestone? milestone,
      {required DateTime from}) {
    final DateTime today = DateHelpers.normalizeDay(from);
    if (milestone == null) return <EventModel>[event];
    final bool isAhead = !milestone.day.isBefore(today);
    // The next birthday is the event itself, and so is the one after it. Counted
    // down to, also if the app counts the days since the first.
    if (isOwnDay(event, milestone) &&
        !milestone.day.isAfter(event.occurrenceOnOrAfter(today))) {
      return <EventModel>[event.copyWith(mode: EventMode.countdown)];
    }
    final List<EventModel> all = <EventModel>[
      if (isAhead) milestoneEvent(event, milestone),
      for (final Milestone next in milestonesOf(
          event, isAhead ? milestone.day : today,
          count: 4))
        if (next.label != milestone.label) milestoneEvent(event, next),
    ];
    return all.isEmpty ? <EventModel>[event] : all;
  }

  /// Write "pending" widget data so the very next new widget placement
  /// (via [requestPinAppWidget]) picks up the display of this specific event, or
  /// of its [milestone].
  Future<void> pushPendingEventWidget({
    required EventModel event,
    Milestone? milestone,
    required bool transparent,
    required Color bgColor,
    required Color textColor,
    required bool showEmoji,
    required bool showTitle,
    required String countUnit,
  }) async {
    if (kIsWeb) return;
    try {
      final List<EventModel> own =
          eventsOfWidget(event, milestone, from: _today());
      final _DisplayData d = _computeDisplay(own.first, countUnit);
      await _save(<String, Object?>{
        WidgetKeys.pendingTitle: d.title,
        // Not that of the event for its next year: it can count up.
        WidgetKeys.pendingEventId: milestone == null
            ? event.id
            : milestoneEvent(event, milestone).id,
        WidgetKeys.pendingSchedule:
            buildOwnSchedule(own, _today(), card: _card),
        WidgetKeys.pendingTime: DateTime.now().millisecondsSinceEpoch,
        WidgetKeys.pendingCountNum: d.countNum,
        WidgetKeys.pendingCountUnit: d.countUnit,
        WidgetKeys.pendingCountDir: d.countDir,
        WidgetKeys.pendingEmoji: d.emoji,
        WidgetKeys.pendingTransparent: transparent,
        WidgetKeys.pendingBgColor: _colorToHex(bgColor),
        WidgetKeys.pendingShowEmoji: showEmoji,
        WidgetKeys.pendingShowTitle: showTitle,
        WidgetKeys.pendingTextColor: _colorToHex(textColor),
      });
    } catch (_) {}
  }

  /// Push the widget data (nearest / pinned event) and trigger a redraw for
  /// all widget instances.  Widgets in "specific" mode keep their own data.
  Future<void> pushEvents(List<EventModel> events) async {
    if (kIsWeb) return;

    try {
      // Ensure config is loaded
      if (!_configLoaded) {
        await _initCachedConfig();
      }

      // The same as in the app, which also lists the next milestones.
      final List<EventModel> listed = <EventModel>[
        ...events,
        ...nextMilestones(events, _today()),
      ];
      final EventModel? target = _nearestUpcoming(listed);
      // Worked out from many words, and asked for in several lists.
      final Map<EventModel, ({int color, String picture})> cards =
          Map<EventModel, ({int color, String picture})>.identity();
      final WidgetCard? cardOf = switch (_card) {
        null => null,
        final WidgetCard card => (EventModel event) =>
            cards[event] ??= card(event),
      };
      // Someone else could make the widget move on by changing the date, so
      // while the app is locked it only knows the name of the event it shows.
      final bool hideList = _hideEventList();
      final String schedule =
          buildSchedule(listed, _today(), hideNames: hideList, card: cardOf);

      final String pinnedSchedule = buildOwnSchedule(
          events.where((EventModel e) => e.isPinned).toList(), _today(),
          hideNames: hideList, card: cardOf);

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

      final Map<String, Object?> look = <String, Object?>{
        'title': title,
        'count_num': countNum,
        'count_unit': countUnit,
        'count_dir': countDir,
        'emoji': emoji,
        'transparent': _cachedTransparent,
        'bg_color': _cachedBgColor,
        'show_emoji': _cachedShowEmoji,
        'show_title': _cachedShowTitle,
        'text_color': _cachedTextColor,
      };
      final Map<String, Object?> values = <String, Object?>{
        WidgetKeys.schedule: schedule,
        WidgetKeys.pinnedSchedule: pinnedSchedule,
        WidgetKeys.eventsHidden: hideList,
        WidgetKeys.events: hideList
            ? null
            : buildEventList(events, _today(), card: cardOf),
        // For widgets that have no values of their own yet.
        for (final MapEntry<String, Object?> entry in look.entries)
          'w_${entry.key}': entry.value,
      };

      final String knownIdsStr =
          await HomeWidget.getWidgetData<String>(WidgetKeys.knownWidgetIds) ??
              '';
      for (final String id in knownIdsStr.split(',')) {
        if (id.isEmpty) continue;
        final String mode =
            await HomeWidget.getWidgetData<String>('w_${id}_event_mode') ?? '';
        if (mode == 'specific') {
          // Keeps its own look, but follows changes to its event. If that was
          // deleted, the list is empty: better than counting on.
          final String? eventId =
              await HomeWidget.getWidgetData<String>('w_${id}_event_id');
          final List<EventModel> own =
              await _eventsOfWidget(id, eventId, events);
          // What a widget was made for stays, also while its milestone is the
          // event itself.
          if (eventId == null && own.length == 1) {
            values['w_${id}_event_id'] = own.single.id;
          }
          values['w_${id}_schedule'] = buildOwnSchedule(own, _today(), card: cardOf);
          continue;
        }
        // The old choice was for all widgets. One that has its own keeps it.
        final bool showsPinned =
            (mode.isEmpty ? _cachedEventMode : mode) == 'pinned';
        values['w_${id}_schedule'] = showsPinned ? pinnedSchedule : schedule;
        // One that is only a list shows the next event while it is too small.
        values['w_${id}_event_mode'] = showsPinned
            ? 'pinned'
            : mode == 'list'
                ? 'list'
                : 'nearest';
        for (final MapEntry<String, Object?> entry in look.entries) {
          values['w_${id}_${entry.key}'] = entry.value;
        }
      }
      await _save(values);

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
  /// was stored are matched by title, which more than one event can have.
  Future<List<EventModel>> _eventsOfWidget(
      String widgetId, String? eventId, List<EventModel> events) async {
    final String? title = eventId != null
        ? null
        : await HomeWidget.getWidgetData<String>('w_${widgetId}_title');
    if (eventId != null && savedEventId(eventId) != eventId) {
      final EventModel? event = events
          .where((EventModel e) => e.id == savedEventId(eventId))
          .firstOrNull;
      return event == null
          ? const <EventModel>[]
          : eventsOfWidget(event,
              milestoneOf(event, eventId.split('#milestone:').last),
              from: _today());
    }
    return events
        .where((EventModel e) =>
            eventId != null ? e.id == eventId : e.title == title)
        .toList();
  }

  EventModel? _nearestUpcoming(List<EventModel> events) {
    final DateTime now = DateTime.now();
    ({DateTime day, EventModel event})? nearest;
    for (final EventModel event in events) {
      final DateTime day = event.nextOccurrenceDate;
      if (day.isAfter(now) && (nearest == null || day.isBefore(nearest.day))) {
        nearest = (day: day, event: event);
      }
    }
    return nearest?.event ?? events.firstOrNull;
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
