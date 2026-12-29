import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../shared/utils/calendar_day.dart';

// The names of all values here must never change, as they are saved.

/// What the rhythm of a task is counted in.
enum CareUnit { hours, days, weeks, months, years }

/// Where the rhythm of a task is counted from.
enum CareFrom {
  /// The calendar: every Monday, whether it was done or not.
  plan,

  /// The day it was done: three weeks after the last time.
  done,
}

/// When to remind once more of what is not done.
enum CareAgain { off, halfHour, daily }

enum CareAction {
  done('d'),
  skipped('s'),
  undone('u');

  const CareAction(this.letter);

  /// How it is saved.
  final String letter;
}

/// Something the user did about a task.
@immutable
class CareEntry {
  const CareEntry(this.id, this.time, this.slot, this.action, this.doneAt);

  /// `<ms>-<4 characters>`, different for every tick on any phone.
  final String id;

  /// When it was entered, in milliseconds since 1970. Later than all entries
  /// this phone knew, also if its clock was set back.
  final int time;

  /// The name of the time it is for, see CareSlot.
  final String slot;

  /// Null if a newer version of the app knows more of them.
  final CareAction? action;

  /// When it was done, which can be before it was entered.
  final DateTime doneAt;

  /// 1970 to 9999. Others would be an error later on.
  static int? _moment(String text) {
    final int? value = int.tryParse(text);
    return value != null && value >= 0 && value < 253402300800000
        ? value
        : null;
  }

  static int timeOf(String id) => _moment(id.split('-').first) ?? 0;

  /// Null if it cannot be read.
  static CareEntry? tryParse(String id, String value) {
    final List<String> parts = value.split('|');
    final int? doneAt = parts.length < 3 ? null : _moment(parts[2]);
    if (doneAt == null) return null;
    CareAction? action;
    for (final CareAction known in CareAction.values) {
      if (known.letter == parts[1]) action = known;
    }
    return CareEntry(id, timeOf(id), parts[0], action,
        DateTime.fromMillisecondsSinceEpoch(doneAt));
  }

  /// The oldest first, and the same order on every phone.
  static int compareIds(String a, String b) {
    final int byTime = timeOf(a).compareTo(timeOf(b));
    return byTime != 0 ? byTime : a.compareTo(b);
  }
}

class CareFields {
  const CareFields._();

  static const String id = 'id';
  static const String folderId = 'folderId';
  static const String title = 'title';
  static const String emoji = 'emoji';
  static const String color = 'color';
  static const String notes = 'notes';
  static const String every = 'every';
  static const String unit = 'unit';
  static const String from = 'from';
  static const String start = 'start';
  static const String since = 'since';
  static const String times = 'times';
  static const String until = 'until';
  static const String remind = 'remind';
  static const String again = 'again';
  static const String paused = 'paused';
  static const String log = 'log';
  static const String createdAt = 'createdAt';
  static const String editedAt = 'editedAt';
  static const String updatedAt = 'updatedAt';
  static const String needs = 'needs';

  // Since 1.6.1, and kept in [CareTask.other]: there version 1.6.0 and its
  // files keep them as well.
  static const String chosenAt = 'chosenAt';
  static const String without = 'without';

  /// Without one of these, nobody can say when a task is due.
  static const List<String> _rhythm = <String>[
    every, unit, from, start, times, until, log, //
  ];
}

/// Something to do again and again, such as taking a medicine. When it is due is
/// not stored, but worked out by careStatus from the rhythm and the [log].
class CareTask {
  const CareTask({
    required this.id,
    this.folderId = '',
    required this.title,
    required this.emoji,
    required this.color,
    this.notes = '',
    required this.every,
    required this.unitName,
    required this.fromName,
    required this.start,
    this.since,
    this.times = const <int>[],
    this.until,
    this.remind = true,
    this.againName = 'off',
    this.paused = false,
    this.log = const <String, String>{},
    required this.createdAt,
    required this.editedAt,
    required this.updatedAt,
    this.needs = 1,
    this.other = const <String, dynamic>{},
  });

  final String id;

  /// Empty for no folder. An id without a folder counts as none, too.
  final String folderId;
  final String title;
  final String emoji;
  final int color;
  final String notes;

  /// Every so many [unit]s.
  final int every;

  /// The name of a [CareUnit], or one that only a newer version knows.
  final String unitName;

  /// The name of a [CareFrom], or one that only a newer version knows.
  final String fromName;

  /// The first day. For hours, the moment of the first time.
  final DateTime start;

  /// What was due before does not count as missed, as the task did not exist or
  /// had another rhythm then. By the clock, wherever the phone is. Only used if
  /// the rhythm follows the calendar.
  final DateTime? since;

  /// In minutes after midnight, in order. Empty for some time that day.
  final List<int> times;

  /// The last day, for example of a course of medicine.
  final DateTime? until;
  final bool remind;
  final String againName;
  final bool paused;

  /// What was done, skipped and undone: the id of a [CareEntry] and
  /// `<slot>|<action>|<ms done>`. Every tick is an entry of its own, so nothing
  /// gets lost if two phones tick something.
  final Map<String, String> log;
  final DateTime createdAt;

  /// When something other than the [log] was changed. So a tick on one phone does
  /// not undo a new title or rhythm from another one.
  final DateTime editedAt;

  /// When anything was changed, for the sync.
  final DateTime updatedAt;

  /// The lowest [format] that can edit this task.
  final int needs;

  /// What this version cannot read. It is kept and written back, so that nothing
  /// from a newer version gets lost. Also what version 1.6.0 cannot read, see
  /// [chosenAt] and [without].
  final Map<String, dynamic> other;

  /// Raise this when older versions would do harm by editing a task.
  static const int format = 1;

  static const int _maxEvery = 9999;

  /// About four months at three a day.
  static const int maxLog = 400;

  /// When the user chose [start] as the next time, in milliseconds since 1970.
  /// What was ticked until then no longer decides when the task is due. Null if
  /// they never did, or if version 1.6.0 has changed [start] since. Only used if
  /// the rhythm counts from the last time.
  int? get chosenAt {
    final dynamic saved = other[CareFields.chosenAt];
    if (saved is! String) return null;
    final List<String> parts = saved.split('|');
    return parts.length == 2 && parts[1] == _startText(unit, start)
        ? CareEntry._moment(parts[0])
        : null;
  }

  /// The names of slots that never count: their time was over already when it
  /// was added to a task that was still open.
  Set<String> get without => switch (other[CareFields.without]) {
        final List<dynamic> names => names.whereType<String>().toSet(),
        _ => const <String>{},
      };

  CareUnit? get unit => CareUnit.values.asNameMap()[unitName];

  /// Hours always count from the last time.
  CareFrom? get from => unit == CareUnit.hours
      ? CareFrom.done
      : CareFrom.values.asNameMap()[fromName];

  CareAgain get again =>
      CareAgain.values.asNameMap()[againName] ?? CareAgain.off;

  /// Whether it comes once a week at most.
  bool get isSeldom => switch (unitName) {
        'days' => every >= 7,
        'weeks' || 'months' || 'years' => true,
        _ => false,
      };

  /// Whether this version can tell when the task is due. If not, it counts as
  /// paused and cannot be ticked.
  bool get isUnderstood =>
      unit != null &&
      from != null &&
      every >= 1 &&
      every <= _maxEvery &&
      !CareFields._rhythm.any(other.containsKey);

  /// If false, the app has to be updated to change this task. Ticking it is
  /// possible as long as it [isUnderstood].
  bool get canEdit => needs <= format && isUnderstood;

  /// The [log], the oldest entry first.
  List<CareEntry> get entries => <CareEntry>[
        for (final String id in log.keys.toList()..sort(CareEntry.compareIds))
          if (CareEntry.tryParse(id, log[id]!) case final CareEntry entry)
            entry,
      ];

  /// The last thing that was done about each slot. What was undone is left out,
  /// as if it had never been ticked.
  Map<String, CareEntry> get handled {
    final Map<String, CareEntry> last = <String, CareEntry>{
      for (final CareEntry entry in entries)
        if (entry.action != null) entry.slot: entry,
    };
    return last
      ..removeWhere((_, CareEntry e) => e.action == CareAction.undone);
  }

  /// When [slot] was done. More than one if two phones ticked it, which the user
  /// should know of a medicine.
  List<DateTime> ticksOf(String slot) => ticks[slot] ?? const <DateTime>[];

  /// What [ticksOf] says of every slot in the [log]. Reads the whole log, so ask
  /// for it once when it is about many slots.
  Map<String, List<DateTime>> get ticks {
    final Map<String, List<DateTime>> ticks = <String, List<DateTime>>{};
    for (final CareEntry entry in entries) {
      if (entry.action == null) continue;
      final List<DateTime> own = ticks[entry.slot] ??= <DateTime>[];
      entry.action == CareAction.done ? own.add(entry.doneAt) : own.clear();
    }
    return ticks;
  }

  /// This task with one more entry in its [log]. With an [entryId] that is there
  /// already, this object itself: a tick from a notification can come twice.
  CareTask withEntry(
    CareAction action,
    String slot, {
    required DateTime now,
    DateTime? doneAt,
    String? entryId,
  }) {
    final int latest = log.keys.map(CareEntry.timeOf).fold(0, math.max);
    final String entry =
        '$slot|${action.letter}|${(doneAt ?? now).millisecondsSinceEpoch}';
    if (entryId != null) {
      if (log.containsKey(entryId)) return this;
      final int own = log.entries
          .where((MapEntry<String, String> e) => e.value.startsWith('$slot|'))
          .map((MapEntry<String, String> e) => CareEntry.timeOf(e.key))
          .fold(0, math.max);
      // A clock was ahead when this slot was undone, so the tick would count as
      // the earlier one of both. The same tick gets the same id again.
      if (own > now.millisecondsSinceEpoch) {
        final String end = entryId.substring(entryId.lastIndexOf('-'));
        if (log.entries.any((MapEntry<String, String> e) =>
            e.key.endsWith(end) && e.value == entry)) {
          return this;
        }
        entryId = '${own + 1}$end';
      }
    }
    // Later than the latest one, even if the clock was set back.
    final String id = entryId ??
        '${math.max(now.millisecondsSinceEpoch, latest + 1)}-${_random4()}';
    final Map<String, String> updated = _newest(<String, String>{
      ...log,
      id: entry,
    });
    return mapEquals(updated, log)
        ? this
        : copyWith(
            log: updated,
            // A tick from a notification can wait for days until the app is
            // opened. It must not win over a deletion that came after it.
            updatedAt: entryId != null && doneAt != null && doneAt.isBefore(now)
                ? doneAt
                : now);
  }

  static String _random4() {
    const String characters = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final math.Random random = math.Random();
    return String.fromCharCodes(<int>[
      for (int i = 0; i < 4; i++)
        characters.codeUnitAt(random.nextInt(characters.length)),
    ]);
  }

  /// Older entries are dropped to keep the task small. As every phone keeps the
  /// same ones, whatever comes first, they do not go on telling each other about
  /// the others.
  static Map<String, String> _newest(Map<String, String> log) {
    if (log.length <= maxLog) return log;
    final List<String> ids = log.keys.toList()..sort(CareEntry.compareIds);
    return <String, String>{
      for (final String id in ids.skip(ids.length - maxLog)) id: log[id]!,
    };
  }

  /// The version that was edited last, with the ticks of both. Returns this
  /// object itself if [other] adds nothing.
  CareTask mergedWith(CareTask other) {
    final CareTask edited =
        _isAfter(other.editedAt, editedAt) ? other : this;
    final Map<String, String> all = _newest(<String, String>{
      ...log,
      for (final MapEntry<String, String> entry in other.log.entries)
        // The same id with something else is damage. Any will do, but the same
        // one everywhere.
        if ((log[entry.key] ?? '').compareTo(entry.value) < 0)
          entry.key: entry.value,
    });
    if (identical(edited, this) && mapEquals(all, log)) return this;
    return edited.copyWith(log: all, updatedAt: updatedAt);
  }

  /// This task with another time of its last change, which no edit can be later
  /// than.
  CareTask changedAt(DateTime time) => copyWith(
      updatedAt: time, editedAt: _isAfter(editedAt, time) ? time : editedAt);

  /// In milliseconds, which is all that is kept of a time in the cloud.
  static bool _isAfter(DateTime a, DateTime b) =>
      a.millisecondsSinceEpoch > b.millisecondsSinceEpoch;

  /// The function parameters are for values that can also be set to null.
  CareTask copyWith({
    String? id,
    String? folderId,
    String? title,
    String? emoji,
    int? color,
    String? notes,
    int? every,
    CareUnit? unit,
    CareFrom? from,
    DateTime? start,
    DateTime? Function()? since,
    List<int>? times,
    DateTime? Function()? until,
    bool? remind,
    CareAgain? again,
    bool? paused,
    Map<String, String>? log,
    DateTime? editedAt,
    DateTime? updatedAt,
    int? Function()? chosenAt,
    Set<String>? without,
  }) {
    return CareTask(
      id: id ?? this.id,
      folderId: folderId ?? this.folderId,
      title: title ?? this.title,
      emoji: emoji ?? this.emoji,
      color: color ?? this.color,
      notes: notes ?? this.notes,
      every: every ?? this.every,
      unitName: unit?.name ?? unitName,
      fromName: from?.name ?? fromName,
      start: start ?? this.start,
      since: since == null ? this.since : since(),
      times: times ?? this.times,
      until: until == null ? this.until : until(),
      remind: remind ?? this.remind,
      againName: again?.name ?? againName,
      paused: paused ?? this.paused,
      log: log ?? this.log,
      createdAt: createdAt,
      editedAt: editedAt ?? this.editedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      needs: needs,
      other: chosenAt == null && without == null
          ? other
          : _otherWith(
              switch (chosenAt == null ? this.chosenAt : chosenAt()) {
                null => null,
                final int time =>
                  '$time|${_startText(unit ?? this.unit, start ?? this.start)}',
              },
              without ?? this.without),
    );
  }

  Map<String, dynamic> _otherWith(String? chosenAt, Set<String> without) =>
      <String, dynamic>{
        for (final MapEntry<String, dynamic> field in other.entries)
          if (field.key != CareFields.chosenAt &&
              field.key != CareFields.without)
            field.key: field.value,
        if (chosenAt != null) CareFields.chosenAt: chosenAt,
        if (without.isNotEmpty) CareFields.without: without.toList(),
      };

  static String _startText(CareUnit? unit, DateTime start) =>
      unit == CareUnit.hours
          ? start.toUtc().toIso8601String()
          : _day(start);

  static String _day(DateTime day) =>
      CalendarDay.of(day).toIso8601String().substring(0, 10);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      CareFields.id: id,
      CareFields.folderId: folderId,
      CareFields.title: title,
      CareFields.emoji: emoji,
      CareFields.color: color,
      CareFields.notes: notes,
      CareFields.every: every,
      CareFields.unit: unitName,
      CareFields.from: fromName,
      CareFields.start: _startText(unit, start),
      // Without a time zone, as it is what the clock says.
      CareFields.since: since == null
          ? null
          : '${_day(since!)}T${since!.toIso8601String().substring(11, 16)}',
      CareFields.times: times,
      CareFields.until: until == null ? null : _day(until!),
      CareFields.remind: remind,
      CareFields.again: againName,
      CareFields.paused: paused,
      CareFields.log: log,
      // In UTC, so that a file can be read in another time zone.
      CareFields.createdAt: createdAt.toUtc().toIso8601String(),
      CareFields.editedAt: editedAt.toUtc().toIso8601String(),
      CareFields.updatedAt: updatedAt.toUtc().toIso8601String(),
      CareFields.needs: needs,
      ...other,
    };
  }

  /// Reads whatever it can. An error here would stop the sync of the events as
  /// well, or make all tasks unreadable.
  factory CareTask.fromMap(Map<dynamic, dynamic> map) {
    final Map<String, dynamic> other = <String, dynamic>{
      for (final MapEntry<dynamic, dynamic> field in map.entries)
        if (field.value != null) field.key.toString(): field.value,
    };
    // Leaves in [other] what it cannot read.
    T? take<T extends Object>(String field, [T? Function(Object)? read]) {
      final Object? raw = other[field];
      final T? value = raw == null
          ? null
          : read != null
              ? read(raw)
              : raw is T
                  ? raw
                  : null;
      if (value != null) other.remove(field);
      return value;
    }

    DateTime? readMoment(Object raw) =>
        raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    DateTime? readDay(Object raw) =>
        raw is String ? CalendarDay.tryParse(raw) : null;
    List<int>? readTimes(Object raw) => raw is List &&
            raw.every((dynamic t) => t is int && t >= 0 && t < 24 * 60)
        ? (raw.cast<int>().toSet().toList()..sort())
        : null;
    Map<String, String>? readLog(Object raw) =>
        raw is Map && raw.values.every((dynamic value) => value is String)
            ? <String, String>{
                for (final MapEntry<dynamic, dynamic> entry in raw.entries)
                  entry.key.toString(): entry.value as String,
              }
            : null;

    // An unknown age must never replace a newer copy.
    final DateTime updatedAt =
        take(CareFields.updatedAt, readMoment) ?? DateTime(1970);
    final DateTime editedAt =
        take(CareFields.editedAt, readMoment) ?? updatedAt;
    final String id = (other[CareFields.id] ?? '').toString();
    final String unitName = take<String>(CareFields.unit) ?? '';
    // Something has to be there, or the next copy would say when it is due.
    other.putIfAbsent(CareFields.start, () => '');
    final CareTask task = CareTask(
      id: id,
      folderId: take<String>(CareFields.folderId) ?? '',
      title: take<String>(CareFields.title) ?? '',
      emoji: take<String>(CareFields.emoji) ?? '🔔',
      color: take<int>(CareFields.color) ?? 0xFF43A047,
      notes: take<String>(CareFields.notes) ?? '',
      every: take<int>(CareFields.every) ?? 0,
      unitName: unitName,
      fromName: take<String>(CareFields.from) ?? '',
      start: switch (CareUnit.values.asNameMap()[unitName]) {
            // What it is depends on the unit.
            null => null,
            CareUnit.hours => take(CareFields.start, readMoment),
            _ => take(CareFields.start, readDay),
          } ??
          DateTime(1970),
      since: take(CareFields.since,
          (Object raw) => readDay(raw) == null ? null : readMoment(raw)),
      times: take(CareFields.times, readTimes) ?? const <int>[],
      until: take(CareFields.until, readDay),
      remind: take<bool>(CareFields.remind) ?? true,
      againName: take<String>(CareFields.again) ?? CareAgain.off.name,
      paused: take<bool>(CareFields.paused) ?? false,
      log: take(CareFields.log, readLog) ?? const <String, String>{},
      createdAt: take(CareFields.createdAt, readMoment) ?? updatedAt,
      editedAt: _isAfter(editedAt, updatedAt) ? updatedAt : editedAt,
      updatedAt: updatedAt,
      needs: take<int>(CareFields.needs) ?? 1,
      other: other,
    );
    // In [other], these would replace the right ones when it is saved. The time
    // of a document in the cloud could not even be saved.
    for (final String field in <String>[
      CareFields.id,
      CareFields.editedAt,
      CareFields.updatedAt,
      // Damage, and not something a newer version means by it.
      if (task.canEdit) ...<String>[
        CareFields.folderId,
        CareFields.title,
        CareFields.emoji,
        CareFields.color,
        CareFields.notes,
        CareFields.since,
        CareFields.remind,
        CareFields.again,
        CareFields.paused,
        CareFields.createdAt,
        CareFields.needs,
      ],
    ]) {
      other.remove(field);
    }
    return task;
  }
}

/// Saves a task as JSON in a single field, as that already keeps what a newer
/// version has added.
class CareTaskAdapter extends TypeAdapter<CareTask> {
  @override
  final int typeId = 4;

  @override
  CareTask read(BinaryReader reader) {
    final int numOfFields = reader.readByte();
    final Map<int, dynamic> fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CareTask.fromMap(
        jsonDecode(fields[0] as String) as Map<String, dynamic>);
  }

  @override
  void write(BinaryWriter writer, CareTask obj) {
    writer
      ..writeByte(1)
      ..writeByte(0)
      ..write(jsonEncode(obj.toJson()));
  }
}
