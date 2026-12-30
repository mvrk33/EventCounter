import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../shared/utils/calendar_day.dart';

enum EventMode { countdown, countup }

enum EventCountUnit { days, months, years }

/// Recurrence pattern for an event.
enum EventRecurrence {
  once,
  weekly,
  monthly,
  yearly;

  String get label {
    switch (this) {
      case EventRecurrence.once:
        return 'One time';
      case EventRecurrence.weekly:
        return 'Every week';
      case EventRecurrence.monthly:
        return 'Every month';
      case EventRecurrence.yearly:
        return 'Every year';
    }
  }

  String get emoji {
    switch (this) {
      case EventRecurrence.once:
        return '🗓️';
      case EventRecurrence.weekly:
        return '🗓️';
      case EventRecurrence.monthly:
        return '📆';
      case EventRecurrence.yearly:
        return '🔁';
    }
  }
}

class EventFields {
  const EventFields._();

  static const String id = 'id';
  static const String title = 'title';
  static const String date = 'date';
  static const String category = 'category';
  static const String color = 'color';
  static const String emoji = 'emoji';
  static const String notes = 'notes';
  static const String mode = 'mode';
  static const String reminderDays = 'reminderDays';
  static const String countUnit = 'countUnit';
  static const String isPinned = 'isPinned';
  static const String createdAt = 'createdAt';
  static const String updatedAt = 'updatedAt';
  static const String recurrence = 'recurrence';
  static const String liveNotification = 'liveNotification';
  static const String mood = 'mood';
  static const String checklist = 'checklist';
  static const String checklistDone = 'checklistDone';
  static const String requiresTravel = 'requiresTravel';
  static const String visualTheme = 'visualTheme';
  static const String durationMinutes = 'durationMinutes';
  static const String folderId = 'folderId';

  static const Set<String> _all = <String>{
    id, title, date, category, color, emoji, notes, mode, reminderDays, //
    countUnit, isPinned, createdAt, updatedAt, recurrence, liveNotification,
    mood, checklist, checklistDone, requiresTravel, visualTheme,
    durationMinutes, folderId,
  };
}

class EventModel {
  const EventModel({
    required this.id,
    required this.title,
    required this.date,
    required this.category,
    required this.color,
    required this.emoji,
    required this.notes,
    required this.mode,
    required this.reminderDays,
    required this.countUnit,
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
    this.recurrence = EventRecurrence.once,
    this.liveNotification = false,
    this.mood,
    this.checklist = const <String>[],
    this.checklistDone = const <String>[],
    this.requiresTravel = false,
    this.visualTheme,
    this.duration,
    this.folderId,
    this.other = const <String, dynamic>{},
    bool? hasFolderField,
  }) : hasFolderField = hasFolderField ?? folderId != null;

  final String id;
  final String title;
  final DateTime date;
  final String category;
  final int color;
  final String emoji;
  final String notes;
  final EventMode mode;
  final List<int> reminderDays;
  final EventCountUnit countUnit;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final EventRecurrence recurrence;

  /// Whether this event shows a persistent live-progress notification.
  final bool liveNotification;

  /// Predicted mood or energy level (e.g. "High Energy", "Low Energy").
  final String? mood;

  /// A list of tasks recommended for this type of event.
  final List<String> checklist;

  /// The items of [checklist] that are ticked off. By text, as items have no id
  /// and can be removed from the middle.
  final List<String> checklistDone;

  /// Whether this event likely requires travel time.
  final bool requiresTravel;

  /// A keyword or key for an AI-generated or curated background theme.
  final String? visualTheme;

  /// Predicted length of the event.
  final Duration? duration;

  /// The folder the user chose, or [noFolder]. Null if they never did: then the
  /// event is in the folder that collects its category, if there is one. An id
  /// without a folder counts as no folder.
  final String? folderId;

  /// What a newer version of the app has added. It is kept and written back, so
  /// that nothing gets lost.
  final Map<String, dynamic> other;

  /// Whether [folderId] was ever set, also back to null. If not, another version
  /// of this event may know better: 1.4.3 and before lose the folder.
  final bool hasFolderField;

  /// The [folderId] of an event that must not be in any folder.
  static const String noFolder = '';

  /// Whether an event counts down or up. One-time events follow their date. For
  /// repeating ones it is a choice: down to the next occurrence, or, once they
  /// have started, up from the first with [countUp].
  static EventMode modeFor(
    DateTime date,
    EventRecurrence recurrence, {
    bool countUp = false,
  }) {
    final DateTime now = DateTime.now();
    if (recurrence == EventRecurrence.once) {
      return date.isAfter(now) ? EventMode.countdown : EventMode.countup;
    }
    return countUp && !date.isAfter(now)
        ? EventMode.countup
        : EventMode.countdown;
  }

  /// For recurring events returns the next future occurrence of this date.
  /// For one-time events returns [date], or [lastDay] while they go on.
  DateTime get nextOccurrenceDate {
    if (recurrence == EventRecurrence.once && lastDay == null) return date;
    final DateTime now = DateTime.now();
    return occurrenceOnOrAfter(DateTime(now.year, now.month, now.day));
  }

  /// The first occurrence that is not before [day], which must be a date
  /// without a time. One-time events always return their own date, or their
  /// [lastDay] once they have begun, as that is what is still ahead of them.
  DateTime occurrenceOnOrAfter(DateTime day) {
    final DateTime first = DateTime(date.year, date.month, date.day);
    if (isUnderway(day)) return lastDay!;
    if (recurrence == EventRecurrence.once || !first.isBefore(day)) {
      return first;
    }
    // Always counted from the original date so a 31st (or Feb 29) that is
    // clamped in a short month returns to its real day afterwards.
    DateTime occurrence(int n) => switch (recurrence) {
          EventRecurrence.yearly => isLeapDayInMarch
              // Becomes 1 March in a year without it.
              ? DateTime(date.year + n, date.month, date.day)
              : _clampedDate(date.year + n, date.month, date.day),
          EventRecurrence.monthly =>
            _clampedDate(date.year, date.month + n, date.day),
          _ => DateTime(date.year, date.month, date.day + 7 * n),
        };
    final int periods = switch (recurrence) {
      EventRecurrence.yearly => day.year - date.year,
      EventRecurrence.monthly =>
        (day.year - date.year) * 12 + day.month - date.month,
      _ => DateTime.utc(day.year, day.month, day.day)
              .difference(DateTime.utc(date.year, date.month, date.day))
              .inDays ~/
          7,
    };
    final DateTime candidate = occurrence(periods);
    return candidate.isBefore(day) ? occurrence(periods + 1) : candidate;
  }

  static DateTime _clampedDate(int year, int month, int day) {
    final int lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day <= lastDay ? day : lastDay);
  }

  /// Whether this began on 29 February and comes back every year.
  bool get isYearlyLeapDay =>
      recurrence == EventRecurrence.yearly &&
      date.month == DateTime.february &&
      date.day == 29;

  static const String _lastDayKey = 'lastDay';

  /// The last day of what goes on for several days, such as a Kumbh Mela. Null
  /// for one day, and for what comes again. Kept in [other], as [isLeapDayInMarch].
  DateTime? get lastDay {
    if (recurrence != EventRecurrence.once) return null;
    if (other[_lastDayKey] case final String text) {
      final DateTime? day = CalendarDay.tryParse(text);
      if (day != null && day.isAfter(date)) return day;
    }
    return null;
  }

  EventModel withLastDay(DateTime? day) =>
      copyWith(other: <String, dynamic>{
        for (final MapEntry<String, dynamic> e in other.entries)
          if (e.key != _lastDayKey) e.key: e.value,
        if (day != null) _lastDayKey: _dayText(day),
      });

  static String _dayText(DateTime day) =>
      CalendarDay.of(day).toIso8601String().substring(0, 10);

  /// Whether it has begun before [day], a date without a time, and is not over.
  bool isUnderway(DateTime day) {
    if (other.isEmpty || !DateTime(date.year, date.month, date.day).isBefore(day)) {
      return false;
    }
    final DateTime? last = lastDay;
    return last != null && !last.isBefore(day);
  }

  /// Its last day as an event of its own, for the widgets, which work out the
  /// days themselves and know of no span. It is never saved.
  EventModel? get atLastDay => switch (lastDay) {
        final DateTime last => copyWith(
            title: 'Last day of $title',
            date: last,
            mode: EventMode.countdown,
          ),
        null => null,
      };

  static const String _leapDayKey = 'leapDay';
  static const String _march = 'march';

  /// In [other] too, with the label of a milestone behind it: whether there is a
  /// reminder for it.
  static const String milestoneReminderKey = 'remind:';

  /// With what [older] says and this one does not, as versions before 1.6.3 lose
  /// it. It is always said once it was chosen, so none is no choice.
  EventModel withChoicesOf(EventModel older) {
    final Map<String, dynamic> lost = <String, dynamic>{
      for (final MapEntry<String, dynamic> e in older.other.entries)
        if ((e.key == _leapDayKey || e.key.startsWith(milestoneReminderKey)) &&
            !other.containsKey(e.key))
          e.key: e.value,
    };
    return lost.isEmpty
        ? this
        : copyWith(other: <String, dynamic>{...other, ...lost});
  }

  /// Whether what is on 29 February is on 1 March in the other years, and not on
  /// 28 February. Kept in [other]: there the versions since 1.6.3 leave it as it
  /// is.
  bool get isLeapDayInMarch =>
      other[_leapDayKey] == _march && isYearlyLeapDay;

  EventModel withLeapDay({required bool inMarch}) =>
      copyWith(other: <String, dynamic>{
        ...other,
        // Said also if it is the usual one: a version that lost the key could
        // not be told from a choice otherwise.
        _leapDayKey: inMarch ? _march : 'february',
      });

  /// [recurrence] for the widgets, which work out the days themselves.
  String get repeatName =>
      isLeapDayInMarch ? 'yearlyMarch' : recurrence.name;

  /// Whether this recurring event fires today.
  bool get isToday {
    final DateTime t = nextOccurrenceDate;
    final DateTime now = DateTime.now();
    return t.year == now.year && t.month == now.month && t.day == now.day;
  }

  /// The function parameters are for values that can also be set to null.
  EventModel copyWith({
    String? id,
    String? title,
    DateTime? date,
    String? category,
    int? color,
    String? emoji,
    String? notes,
    EventMode? mode,
    List<int>? reminderDays,
    EventCountUnit? countUnit,
    bool? isPinned,
    DateTime? createdAt,
    DateTime? updatedAt,
    EventRecurrence? recurrence,
    bool? liveNotification,
    String? Function()? mood,
    List<String>? checklist,
    List<String>? checklistDone,
    bool? requiresTravel,
    String? Function()? visualTheme,
    Duration? Function()? duration,
    String? Function()? folderId,
    Map<String, dynamic>? other,
  }) {
    return EventModel(
      id: id ?? this.id,
      title: title ?? this.title,
      date: date ?? this.date,
      category: category ?? this.category,
      color: color ?? this.color,
      emoji: emoji ?? this.emoji,
      notes: notes ?? this.notes,
      mode: mode ?? this.mode,
      reminderDays: reminderDays ?? this.reminderDays,
      countUnit: countUnit ?? this.countUnit,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      recurrence: recurrence ?? this.recurrence,
      liveNotification: liveNotification ?? this.liveNotification,
      mood: mood != null ? mood() : this.mood,
      checklist: checklist ?? this.checklist,
      checklistDone: checklistDone ?? this.checklistDone,
      requiresTravel: requiresTravel ?? this.requiresTravel,
      visualTheme: visualTheme != null ? visualTheme() : this.visualTheme,
      duration: duration != null ? duration() : this.duration,
      folderId: folderId != null ? folderId() : this.folderId,
      other: other ?? this.other,
      hasFolderField: folderId != null || hasFolderField,
    );
  }

  /// This event with what was changed between [before] and [after]. Keeps what a
  /// sync brought in while the form was open, or what two phones have changed.
  EventModel withEdits(EventModel before, EventModel after) {
    T pick<T>(T Function(EventModel) of) =>
        of(before) == of(after) ? of(this) : of(after);
    // Item by item, so that both sides can add and remove at the same time.
    List<T> pickList<T>(List<T> Function(EventModel) of) {
      final Set<T> old = of(before).toSet();
      final Set<T> edited = of(after).toSet();
      final Set<T> latest = of(this).toSet();
      if (setEquals(old, edited) &&
          of(before).length == of(after).length) {
        return of(this);
      }
      if (setEquals(old, latest)) return of(after);
      return <T>[
        for (final T item in latest)
          if (!old.contains(item) || edited.contains(item)) item,
        for (final T item in edited)
          if (!old.contains(item) && !latest.contains(item)) item,
      ];
    }

    final DateTime date = pick((EventModel e) => e.date);
    final EventRecurrence recurrence = pick((EventModel e) => e.recurrence);
    final List<String> items = pickList((EventModel e) => e.checklist);
    return copyWith(
      title: pick((EventModel e) => e.title),
      date: date,
      category: pick((EventModel e) => e.category),
      color: pick((EventModel e) => e.color),
      emoji: pick((EventModel e) => e.emoji),
      notes: pick((EventModel e) => e.notes),
      mode: modeFor(date, recurrence,
          // The mode of a one-time event is no choice, and can be outdated.
          countUp: pick((EventModel e) =>
              e.recurrence != EventRecurrence.once &&
              e.mode == EventMode.countup)),
      reminderDays: pickList((EventModel e) => e.reminderDays),
      countUnit: pick((EventModel e) => e.countUnit),
      isPinned: pick((EventModel e) => e.isPinned),
      recurrence: recurrence,
      liveNotification: pick((EventModel e) => e.liveNotification),
      mood: () => pick((EventModel e) => e.mood),
      checklist: items,
      checklistDone: pickList((EventModel e) => e.checklistDone)
          .where(items.contains)
          .toList(),
      requiresTravel: pick((EventModel e) => e.requiresTravel),
      visualTheme: () => pick((EventModel e) => e.visualTheme),
      duration: () => pick((EventModel e) => e.duration),
      folderId:
          before.folderId == after.folderId ? null : () => after.folderId,
      other: _otherWithEdits(before.other, after.other),
    );
  }

  /// [other] with what changed from [before] to [after]. Key by key, as one phone
  /// can change one of them and another phone another.
  Map<String, dynamic> _otherWithEdits(
      Map<String, dynamic> before, Map<String, dynamic> after) {
    final Map<String, dynamic> all = <String, dynamic>{...other};
    for (final String key in <String>{...before.keys, ...after.keys}) {
      if (jsonEncode(before[key]) == jsonEncode(after[key])) continue;
      after.containsKey(key) ? all[key] = after[key] : all.remove(key);
    }
    return all;
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      EventFields.id: id,
      EventFields.title: title,
      EventFields.date: date,
      EventFields.category: category,
      EventFields.color: color,
      EventFields.emoji: emoji,
      EventFields.notes: notes,
      EventFields.mode: mode.name,
      EventFields.reminderDays: reminderDays,
      EventFields.countUnit: countUnit.name,
      EventFields.isPinned: isPinned,
      EventFields.createdAt: createdAt,
      EventFields.updatedAt: updatedAt,
      EventFields.recurrence: recurrence.name,
      EventFields.liveNotification: liveNotification,
      EventFields.mood: mood,
      EventFields.checklist: checklist,
      EventFields.checklistDone: checklistDone,
      EventFields.requiresTravel: requiresTravel,
      EventFields.visualTheme: visualTheme,
      EventFields.durationMinutes: duration?.inMinutes,
      if (hasFolderField) EventFields.folderId: folderId,
    };
  }

  Map<String, dynamic> toFirestore() {
    return <String, dynamic>{
      EventFields.id: id,
      EventFields.title: title,
      EventFields.date: Timestamp.fromDate(date),
      EventFields.category: category,
      EventFields.color: color,
      EventFields.emoji: emoji,
      EventFields.notes: notes,
      EventFields.mode: mode.name,
      EventFields.reminderDays: reminderDays,
      EventFields.countUnit: countUnit.name,
      EventFields.isPinned: isPinned,
      EventFields.createdAt: Timestamp.fromDate(createdAt),
      EventFields.updatedAt: Timestamp.fromDate(updatedAt),
      EventFields.recurrence: recurrence.name,
      EventFields.liveNotification: liveNotification,
      EventFields.mood: mood,
      EventFields.checklist: checklist,
      EventFields.checklistDone: checklistDone,
      EventFields.requiresTravel: requiresTravel,
      EventFields.visualTheme: visualTheme,
      EventFields.durationMinutes: duration?.inMinutes,
      if (hasFolderField) EventFields.folderId: folderId,
    };
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      EventFields.id: id,
      EventFields.title: title,
      EventFields.date: CalendarDay.of(date).toIso8601String(),
      EventFields.category: category,
      EventFields.color: color,
      EventFields.emoji: emoji,
      EventFields.notes: notes,
      EventFields.mode: mode.name,
      EventFields.reminderDays: reminderDays,
      EventFields.countUnit: countUnit.name,
      EventFields.isPinned: isPinned,
      // In UTC, so that a file can be read in another time zone.
      EventFields.createdAt: createdAt.toUtc().toIso8601String(),
      EventFields.updatedAt: updatedAt.toUtc().toIso8601String(),
      EventFields.recurrence: recurrence.name,
      EventFields.liveNotification: liveNotification,
      EventFields.mood: mood,
      EventFields.checklist: checklist,
      EventFields.checklistDone: checklistDone,
      EventFields.requiresTravel: requiresTravel,
      EventFields.visualTheme: visualTheme,
      EventFields.durationMinutes: duration?.inMinutes,
      if (hasFolderField) EventFields.folderId: folderId,
      ...other,
    };
  }

  factory EventModel.fromMap(Map<dynamic, dynamic> map) {
    final dynamic modeValue = map[EventFields.mode];
    final List<dynamic> reminderRaw =
        (map[EventFields.reminderDays] as List<dynamic>?) ?? <dynamic>[];

    return EventModel(
      id: (map[EventFields.id] ?? '').toString(),
      title: (map[EventFields.title] ?? '').toString(),
      date: parseDay(map[EventFields.date]) ?? CalendarDay.of(DateTime.now()),
      category: (map[EventFields.category] ?? 'Other').toString(),
      color: (map[EventFields.color] as int?) ?? 0xFF2196F3,
      emoji: (map[EventFields.emoji] ?? '🗓️').toString(),
      notes: (map[EventFields.notes] ?? '').toString(),
      mode: _parseMode(modeValue),
      reminderDays: reminderRaw
          .map((dynamic e) => (e as num).toInt())
          .toList(growable: false),
      countUnit: _parseCountUnit(map[EventFields.countUnit]),
      isPinned: (map[EventFields.isPinned] as bool?) ?? false,
      createdAt: _parseMoment(map[EventFields.createdAt]) ?? DateTime.now(),
      // An unknown age must never replace a newer copy.
      updatedAt: _parseMoment(map[EventFields.updatedAt]) ?? DateTime(1970),
      recurrence: _parseRecurrence(map[EventFields.recurrence]),
      liveNotification: (map[EventFields.liveNotification] as bool?) ?? false,
      mood: map[EventFields.mood]?.toString(),
      checklist: _parseStrings(map[EventFields.checklist]),
      checklistDone: _parseStrings(map[EventFields.checklistDone]),
      requiresTravel: (map[EventFields.requiresTravel] as bool?) ?? false,
      visualTheme: map[EventFields.visualTheme]?.toString(),
      duration: map[EventFields.durationMinutes] != null
          ? Duration(minutes: (map[EventFields.durationMinutes] as num).toInt())
          : null,
      folderId: map[EventFields.folderId]?.toString(),
      other: <String, dynamic>{
        for (final MapEntry<dynamic, dynamic> field in map.entries)
          if (field.value != null && !EventFields._all.contains(field.key))
            field.key.toString(): field.value,
      },
      hasFolderField: map.containsKey(EventFields.folderId),
    );
  }

  factory EventModel.fromFirestore(Map<String, dynamic> map) =>
      EventModel.fromMap(map);

  factory EventModel.fromJson(Map<String, dynamic> json) =>
      EventModel.fromMap(json);

  /// The calendar day in a stored value, or null if it cannot be read.
  static DateTime? parseDay(dynamic value) {
    if (value is DateTime) return CalendarDay.of(value);
    if (value is Timestamp) return CalendarDay.of(value.toDate());
    return value is String ? CalendarDay.tryParse(value) : null;
  }

  static List<String> _parseStrings(dynamic value) => <String>[
        for (final dynamic item in (value as List<dynamic>?) ?? <dynamic>[])
          item.toString(),
      ];

  static DateTime? _parseMoment(dynamic value) {
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    return value is String ? DateTime.tryParse(value)?.toLocal() : null;
  }

  static EventMode _parseMode(dynamic value) {
    final String mode = (value ?? '').toString().toLowerCase();
    if (mode == EventMode.countup.name) return EventMode.countup;
    return EventMode.countdown;
  }

  static EventCountUnit _parseCountUnit(dynamic value) {
    final String unit = (value ?? '').toString().toLowerCase();
    for (final EventCountUnit item in EventCountUnit.values) {
      if (item.name == unit) return item;
    }
    return EventCountUnit.days;
  }

  static EventRecurrence _parseRecurrence(dynamic value) {
    final String r = (value ?? '').toString().toLowerCase();
    for (final EventRecurrence item in EventRecurrence.values) {
      if (item.name == r) return item;
    }
    return EventRecurrence.once;
  }
}

class EventModelAdapter extends TypeAdapter<EventModel> {
  @override
  final int typeId = 1;

  @override
  EventModel read(BinaryReader reader) {
    final int numOfFields = reader.readByte();
    final Map<int, dynamic> fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return EventModel(
      id: fields[0] as String,
      title: fields[1] as String,
      date: CalendarDay.fromStorage(fields[2] as DateTime),
      category: fields[3] as String,
      color: fields[4] as int,
      emoji: fields[5] as String,
      notes: fields[6] as String,
      mode: _valueAt(EventMode.values, fields[7]),
      reminderDays: (fields[8] as List).cast<int>(),
      countUnit: _valueAt(EventCountUnit.values, fields[11]),
      isPinned: (fields[12] as bool?) ?? false,
      createdAt: fields[9] as DateTime,
      updatedAt: fields[10] as DateTime,
      // field 13 added in v2 – default for older records
      recurrence: _valueAt(EventRecurrence.values, fields[13]),
      // field 14 added in v3 – default false for older records
      liveNotification: (fields[14] as bool?) ?? false,
      mood: fields[15] as String?,
      checklist: (fields[16] as List?)?.cast<String>() ?? const <String>[],
      requiresTravel: (fields[17] as bool?) ?? false,
      visualTheme: fields[18] as String?,
      duration:
          fields[19] == null ? null : Duration(minutes: fields[19] as int),
      // field 20 added in 1.2.0
      checklistDone: (fields[20] as List?)?.cast<String>() ?? const <String>[],
      // field 21 added in 1.5.0, and only there once a folder was chosen
      folderId: fields[21] as String?,
      hasFolderField: fields.containsKey(21),
      // field 22 added after 1.6.3, as JSON
      other: fields[22] == null
          ? const <String, dynamic>{}
          : jsonDecode(fields[22] as String) as Map<String, dynamic>,
    );
  }

  /// The first value if [index] is missing or from a newer version: an error
  /// here would make all events unreadable.
  static T _valueAt<T>(List<T> values, dynamic index) =>
      index is int && index >= 0 && index < values.length
          ? values[index]
          : values.first;

  @override
  void write(BinaryWriter writer, EventModel obj) {
    writer
      ..writeByte(21 + // total fields
          (obj.hasFolderField ? 1 : 0) +
          (obj.other.isEmpty ? 0 : 1))
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(CalendarDay.toStorage(obj.date))
      ..writeByte(3)
      ..write(obj.category)
      ..writeByte(4)
      ..write(obj.color)
      ..writeByte(5)
      ..write(obj.emoji)
      ..writeByte(6)
      ..write(obj.notes)
      ..writeByte(7)
      ..write(obj.mode.index)
      ..writeByte(8)
      ..write(obj.reminderDays)
      ..writeByte(9)
      ..write(obj.createdAt)
      ..writeByte(10)
      ..write(obj.updatedAt)
      ..writeByte(11)
      ..write(obj.countUnit.index)
      ..writeByte(12)
      ..write(obj.isPinned)
      ..writeByte(13)
      ..write(obj.recurrence.index)
      ..writeByte(14)
      ..write(obj.liveNotification)
      ..writeByte(15)
      ..write(obj.mood)
      ..writeByte(16)
      ..write(obj.checklist)
      ..writeByte(17)
      ..write(obj.requiresTravel)
      ..writeByte(18)
      ..write(obj.visualTheme)
      ..writeByte(19)
      ..write(obj.duration?.inMinutes)
      ..writeByte(20)
      ..write(obj.checklistDone);
    if (obj.hasFolderField) {
      writer
        ..writeByte(21)
        ..write(obj.folderId);
    }
    if (obj.other.isNotEmpty) {
      writer
        ..writeByte(22)
        ..write(jsonEncode(obj.other));
    }
  }
}
