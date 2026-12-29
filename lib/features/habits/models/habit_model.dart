import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../shared/utils/calendar_day.dart';
import '../../../shared/utils/date_helpers.dart';

class HabitFields {
  const HabitFields._();

  static const String id = 'id';
  static const String title = 'title';
  static const String color = 'color';
  static const String emoji = 'emoji';
  static const String checkIns = 'checkIns';
  static const String dayLog = 'dayLog';
  static const String currentStreak = 'currentStreak';
  static const String longestStreak = 'longestStreak';
  static const String createdAt = 'createdAt';
  static const String updatedAt = 'updatedAt';

  static const Set<String> _all = <String>{
    id, title, color, emoji, checkIns, dayLog, currentStreak, longestStreak, //
    createdAt, updatedAt,
  };
}

class HabitModel {
  const HabitModel({
    required this.id,
    required this.title,
    required this.color,
    required this.emoji,
    required this.checkIns,
    required this.currentStreak,
    required this.longestStreak,
    required this.createdAt,
    required this.updatedAt,
    this.dayLog = const <String, int>{},
    this.hasDayLog = true,
    this.other = const <String, dynamic>{},
  });

  final String id;
  final String title;
  final int color;
  final String emoji;
  final List<DateTime> checkIns;
  final int currentStreak;
  final int longestStreak;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When days were last checked in or undone, by date, in milliseconds since
  /// 1970. Undone days are negative. Lets two devices agree on the latest
  /// action. Only covers recent days; without an entry, a check-in just counts.
  final Map<String, int> dayLog;

  /// False for data written by a version before 1.2.0, which loses [dayLog].
  /// Only set while reading; any copy has it again.
  final bool hasDayLog;

  /// What a newer version of the app has added. It is kept and written back, so
  /// that nothing gets lost.
  final Map<String, dynamic> other;

  HabitModel copyWith({
    String? id,
    String? title,
    int? color,
    String? emoji,
    List<DateTime>? checkIns,
    int? currentStreak,
    int? longestStreak,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, int>? dayLog,
    bool hasDayLog = true,
  }) {
    return HabitModel(
      id: id ?? this.id,
      title: title ?? this.title,
      color: color ?? this.color,
      emoji: emoji ?? this.emoji,
      checkIns: checkIns ?? this.checkIns,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      dayLog: dayLog ?? this.dayLog,
      hasDayLog: hasDayLog,
      other: other,
    );
  }

  /// Replaces the check-ins and works out the streaks they add up to.
  HabitModel withCheckIns(Iterable<DateTime> days) {
    final List<DateTime> sorted = days.map(CalendarDay.of).toSet().toList()
      ..sort();
    int longest = 0;
    int run = 0;
    for (int i = 0; i < sorted.length; i++) {
      final bool continues =
          i > 0 && DateHelpers.daysBetween(sorted[i - 1], sorted[i]) == 1;
      run = continues ? run + 1 : 1;
      if (run > longest) longest = run;
    }
    final HabitModel updated =
        copyWith(checkIns: sorted, longestStreak: longest);
    return updated.copyWith(
        currentStreak: updated.currentStreakOn(DateTime.now()));
  }

  static String _dayKey(DateTime day) =>
      CalendarDay.of(day).toIso8601String().substring(0, 10);

  bool isCheckedOn(DateTime day) =>
      checkIns.any((DateTime d) => DateHelpers.sameDay(d, day));

  static const int _loggedDays = 60;

  /// Older entries are dropped to keep the habit small. All devices must drop
  /// the same ones, or they would keep telling each other about them.
  static Map<String, int> _recent(Map<String, int> log) {
    final DateTime now = DateTime.now();
    final String oldest =
        _dayKey(DateTime(now.year, now.month, now.day - _loggedDays));
    return <String, int>{
      for (final MapEntry<String, int> day in log.entries)
        if (day.key.compareTo(oldest) >= 0) day.key: day.value,
    };
  }

  /// Checks in on [day], or takes that back if it is checked already.
  HabitModel toggled(DateTime day) {
    final bool checked = isCheckedOn(day);
    final String key = _dayKey(day);
    // Later than the last action, even if the clock was set back.
    final int time = math.max(
        DateTime.now().millisecondsSinceEpoch, (dayLog[key] ?? 0).abs() + 1);
    return withCheckIns(<DateTime>[
      for (final DateTime d in checkIns)
        if (!DateHelpers.sameDay(d, day)) d,
      if (!checked) day,
    ]).copyWith(
        dayLog: _recent(<String, int>{...dayLog, key: checked ? -time : time}));
  }

  /// This habit with the check-ins of [other] added. For a day that was undone
  /// on one side, the latest action counts. Returns this object itself if
  /// nothing changes.
  HabitModel mergedWith(HabitModel other) {
    final Set<DateTime> mine = checkIns.map(CalendarDay.of).toSet();
    final Set<DateTime> theirs = other.checkIns.map(CalendarDay.of).toSet();
    final Set<DateTime> days = mine.union(theirs);
    final Map<String, int> log = <String, int>{};
    for (final String key in <String>{...dayLog.keys, ...other.dayLog.keys}) {
      final int a = dayLog[key] ?? 0;
      final int b = other.dayLog[key] ?? 0;
      int latest = a.abs() == b.abs()
          ? math.max(a, b)
          : a.abs() > b.abs()
              ? a
              : b;
      final DateTime day = CalendarDay.tryParse(key)!;
      // An older version cannot say when it checked in. Its whole habit is
      // newer than the undo, so take that; otherwise both would go on
      // correcting each other.
      for (final (HabitModel habit, Set<DateTime> checked)
          in <(HabitModel, Set<DateTime>)>[(this, mine), (other, theirs)]) {
        final int saved = habit.updatedAt.millisecondsSinceEpoch;
        if (!habit.hasDayLog && checked.contains(day) && saved > latest.abs()) {
          latest = saved;
        }
      }
      log[key] = latest;
      if (latest < 0) {
        days.remove(day);
      } else {
        days.add(day);
      }
    }
    final Map<String, int> recent = _recent(log);
    if (setEquals(days, mine) && mapEquals(recent, _recent(dayLog))) {
      return this;
    }
    return withCheckIns(days).copyWith(dayLog: recent);
  }

  /// The streak as of [today]. The stored [currentStreak] is only right on the
  /// day it was saved: a streak ends when a whole day passes without check-in.
  int currentStreakOn(DateTime today) {
    final Set<int> days = checkIns.map(_dayNumber).toSet();
    int day = _dayNumber(today);
    // Today can still be checked in, so yesterday keeps the streak alive.
    if (!days.contains(day)) day--;
    int streak = 0;
    while (days.contains(day)) {
      streak++;
      day--;
    }
    return streak;
  }

  /// Days since 1970. Local dates are slow to make, and this is worked out for
  /// years of check-ins whenever an event or a habit changes.
  static int _dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      HabitFields.id: id,
      HabitFields.title: title,
      HabitFields.color: color,
      HabitFields.emoji: emoji,
      HabitFields.checkIns: checkIns,
      HabitFields.dayLog: dayLog,
      HabitFields.currentStreak: currentStreak,
      HabitFields.longestStreak: longestStreak,
      HabitFields.createdAt: createdAt,
      HabitFields.updatedAt: updatedAt,
    };
  }

  Map<String, dynamic> toFirestore() {
    return <String, dynamic>{
      HabitFields.id: id,
      HabitFields.title: title,
      HabitFields.color: color,
      HabitFields.emoji: emoji,
      HabitFields.checkIns:
          checkIns.map(Timestamp.fromDate).toList(growable: false),
      HabitFields.dayLog: dayLog,
      HabitFields.currentStreak: currentStreak,
      HabitFields.longestStreak: longestStreak,
      HabitFields.createdAt: Timestamp.fromDate(createdAt),
      HabitFields.updatedAt: Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      HabitFields.id: id,
      HabitFields.title: title,
      HabitFields.color: color,
      HabitFields.emoji: emoji,
      HabitFields.checkIns: checkIns
          .map((DateTime e) => CalendarDay.of(e).toIso8601String())
          .toList(growable: false),
      HabitFields.dayLog: dayLog,
      HabitFields.currentStreak: currentStreak,
      HabitFields.longestStreak: longestStreak,
      // In UTC, so that a file can be read in another time zone.
      HabitFields.createdAt: createdAt.toUtc().toIso8601String(),
      HabitFields.updatedAt: updatedAt.toUtc().toIso8601String(),
      ...other,
    };
  }

  factory HabitModel.fromMap(Map<dynamic, dynamic> map) {
    final List<dynamic> rawCheckIns =
        (map[HabitFields.checkIns] as List<dynamic>?) ?? <dynamic>[];

    return HabitModel(
      id: (map[HabitFields.id] ?? '').toString(),
      title: (map[HabitFields.title] ?? '').toString(),
      color: (map[HabitFields.color] as int?) ?? 0xFF4CAF50,
      emoji: (map[HabitFields.emoji] ?? '✅').toString(),
      checkIns: rawCheckIns
          .map(parseDay)
          .whereType<DateTime>()
          .toList(growable: false),
      currentStreak: (map[HabitFields.currentStreak] as int?) ?? 0,
      longestStreak: (map[HabitFields.longestStreak] as int?) ?? 0,
      createdAt: _parseMoment(map[HabitFields.createdAt]) ?? DateTime.now(),
      // An unknown age must never replace a newer copy.
      updatedAt: _parseMoment(map[HabitFields.updatedAt]) ?? DateTime(1970),
      hasDayLog: map[HabitFields.dayLog] != null,
      other: <String, dynamic>{
        for (final MapEntry<dynamic, dynamic> field in map.entries)
          if (field.value != null && !HabitFields._all.contains(field.key))
            field.key.toString(): field.value,
      },
      dayLog: <String, int>{
        for (final MapEntry<dynamic, dynamic> day
            in ((map[HabitFields.dayLog] as Map<dynamic, dynamic>?) ??
                    <dynamic, dynamic>{})
                .entries)
          if (CalendarDay.tryParse(day.key.toString()) != null)
            day.key.toString(): (day.value as num).toInt(),
      },
    );
  }

  factory HabitModel.fromFirestore(Map<String, dynamic> map) {
    return HabitModel.fromMap(map);
  }

  factory HabitModel.fromJson(Map<String, dynamic> json) {
    return HabitModel.fromMap(json);
  }

  /// The calendar day in a stored value, or null if it cannot be read.
  static DateTime? parseDay(dynamic value) {
    if (value is DateTime) return CalendarDay.of(value);
    if (value is Timestamp) return CalendarDay.of(value.toDate());
    return value is String ? CalendarDay.tryParse(value) : null;
  }

  static DateTime? _parseMoment(dynamic value) {
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    return value is String ? DateTime.tryParse(value)?.toLocal() : null;
  }
}

class HabitModelAdapter extends TypeAdapter<HabitModel> {
  @override
  final int typeId = 2;

  @override
  HabitModel read(BinaryReader reader) {
    final int numOfFields = reader.readByte();
    final Map<int, dynamic> fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return HabitModel(
      id: fields[0] as String,
      title: fields[1] as String,
      color: fields[2] as int,
      emoji: fields[3] as String,
      checkIns: (fields[4] as List)
          .cast<DateTime>()
          .map(CalendarDay.fromStorage)
          .toList(growable: false),
      currentStreak: fields[5] as int,
      longestStreak: fields[6] as int,
      createdAt: fields[7] as DateTime,
      updatedAt: fields[8] as DateTime,
      // field 9 added in 1.2.0
      hasDayLog: fields[9] != null,
      // field 10 added after 1.6.3, as JSON
      other: fields[10] == null
          ? const <String, dynamic>{}
          : jsonDecode(fields[10] as String) as Map<String, dynamic>,
      dayLog: (fields[9] as Map?)?.cast<String, int>() ?? const <String, int>{},
    );
  }

  @override
  void write(BinaryWriter writer, HabitModel obj) {
    writer
      ..writeByte(obj.other.isEmpty ? 10 : 11)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.color)
      ..writeByte(3)
      ..write(obj.emoji)
      ..writeByte(4)
      ..write(obj.checkIns.map(CalendarDay.toStorage).toList(growable: false))
      ..writeByte(5)
      ..write(obj.currentStreak)
      ..writeByte(6)
      ..write(obj.longestStreak)
      ..writeByte(7)
      ..write(obj.createdAt)
      ..writeByte(8)
      ..write(obj.updatedAt)
      ..writeByte(9)
      ..write(obj.dayLog);
    if (obj.other.isNotEmpty) {
      writer
        ..writeByte(10)
        ..write(jsonEncode(obj.other));
    }
  }
}
