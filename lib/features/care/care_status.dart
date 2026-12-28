import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'models/care_task.dart';

/// Turns what the clock says into moments. Tests use another time zone.
class CareZone {
  const CareZone();

  /// A time that does not exist, as the clock is put forward, is an hour later.
  @protected
  DateTime local(int year, int month, int day, int hour, int minute) =>
      DateTime(year, month, day, hour, minute);

  DateTime momentOf(int milliseconds) =>
      DateTime.fromMillisecondsSinceEpoch(milliseconds);

  /// When the clock shows [minutes] after midnight on [day]. If it does so
  /// twice, as it is put back, the first time.
  DateTime at(DateTime day, int minutes) {
    final DateTime moment =
        local(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    // By an hour, or by half an hour on Lord Howe Island.
    for (final int change in const <int>[60, 30]) {
      final DateTime earlier =
          momentOf(moment.millisecondsSinceEpoch - change * 60000);
      if (earlier.hour * 60 + earlier.minute == minutes) return earlier;
    }
    return moment;
  }

  /// The day of [moment] as midnight in UTC, which is safe to count with.
  DateTime dayOf(DateTime moment) {
    final DateTime local = momentOf(moment.millisecondsSinceEpoch);
    return DateTime.utc(local.year, local.month, local.day);
  }
}

/// A time at which something is to be done.
@immutable
class CareSlot {
  const CareSlot._(this.name, this.at, this.remindAt, this._day, this._minutes);

  /// The same on every phone: `202612280800` for a day and time, `20261228` for
  /// some time that day, and `h29448000` for hours, in minutes since 1970.
  final String name;

  /// The start of the day if there is no time.
  final DateTime at;

  /// The same as [at], or [careDayReminder] if there is no time.
  final DateTime remindAt;

  final DateTime _day;
  final int? _minutes;

  /// If false, it is to be done some time that day.
  bool get hasTime => _minutes != null;

  static String _two(int number) => '$number'.padLeft(2, '0');

  /// [day] is a midnight in UTC.
  factory CareSlot._of(DateTime day, int? minutes, CareZone zone) {
    final String name =
        '${'${day.year}'.padLeft(4, '0')}${_two(day.month)}${_two(day.day)}';
    final DateTime at = zone.at(day, minutes ?? 0);
    return CareSlot._(
      minutes == null
          ? name
          : '$name${_two(minutes ~/ 60)}${_two(minutes % 60)}',
      at,
      // Not worked out twice, as that is slow.
      minutes == null ? zone.at(day, careDayReminder) : at,
      day,
      minutes,
    );
  }

  /// [minutes] are counted from 1970.
  factory CareSlot._hours(int minutes, CareZone zone) {
    final DateTime at = zone.momentOf(minutes * 60000);
    return CareSlot._(
        'h$minutes', at, at, zone.dayOf(at), at.hour * 60 + at.minute);
  }

  static final RegExp _hoursName = RegExp(r'^h(\d{1,12})$');
  static final RegExp _dayName =
      RegExp(r'^(\d{4})(\d\d)(\d\d)(?:([01]\d|2[0-3])([0-5]\d))?$');

  /// The slot with this [name], for example of a [CareEntry]. Null if there can
  /// be none.
  static CareSlot? tryParse(String name, {CareZone zone = const CareZone()}) {
    if (_hoursName.firstMatch(name) case final RegExpMatch match) {
      final int minutes = int.parse(match[1]!);
      return minutes * 60000 < 253402300800000
          ? CareSlot._hours(minutes, zone)
          : null;
    }
    final RegExpMatch? match = _dayName.firstMatch(name);
    if (match == null) return null;
    final int month = int.parse(match[2]!);
    final DateTime day =
        DateTime.utc(int.parse(match[1]!), month, int.parse(match[3]!));
    if (day.month != month || day.day != int.parse(match[3]!)) return null;
    return CareSlot._of(
        day,
        match[4] == null
            ? null
            : int.parse(match[4]!) * 60 + int.parse(match[5]!),
        zone);
  }

  @override
  bool operator ==(Object other) =>
      other is CareSlot && other.name == name && other.at == at;

  @override
  int get hashCode => Object.hash(name, at);

  @override
  String toString() => name;
}

enum CareState { upcoming, due, overdue, paused, finished }

@immutable
class CareStatus {
  const CareStatus(this.state, {this.slot, this.changesAt});

  final CareState state;

  /// What [CareAction.done] is about now. Null if the task is paused or
  /// finished.
  final CareSlot? slot;

  /// When this will be different, if nobody does anything. Null for never.
  final DateTime? changesAt;

  /// Whether it should have been done by now.
  bool get isOpen => state == CareState.due || state == CareState.overdue;
}

/// Something with a time is due for so long before it counts as overdue. Without
/// a time, it is due all day.
const Duration careGrace = Duration(minutes: 30);

/// When to remind of something that has no time, in minutes after midnight: at
/// 9:00, like the events.
const int careDayReminder = 9 * 60;

/// What is to be done next for [task], or should have been done already.
///
/// If the rhythm follows the calendar, this is about the latest time that has
/// come, or else about the next one. So a time counts as missed once the one
/// after it has come. That is worked out and never saved, as each phone would
/// save it again. If the rhythm counts from the last time, there is only ever
/// one, which waits until it is done.
CareStatus careStatus(CareTask task, DateTime now,
    {CareZone zone = const CareZone()}) {
  if (task.paused || !task.isUnderstood) {
    return const CareStatus(CareState.paused);
  }
  final (:CareSlot? open, :CareSlot? next) = task.from == CareFrom.done
      ? _openFromDone(task, now, zone)
      : _Plan(task, zone).open(now);
  final DateTime? lastDay = _utcDay(task.until);
  // The end of a course also ends the wait for its last time.
  final bool isLast =
      lastDay != null && next != null && next._day.isAfter(lastDay);
  if (open == null ||
      (lastDay != null && open._day.isAfter(lastDay)) ||
      (isLast && !next.at.isAfter(now))) {
    return const CareStatus(CareState.finished);
  }
  if (open.at.isAfter(now)) {
    return CareStatus(CareState.upcoming, slot: open, changesAt: open.at);
  }
  final DateTime overdueAt = open.hasTime
      ? open.at.add(careGrace)
      : zone.at(open._day.add(const Duration(days: 1)), 0);
  final bool isOverdue = !overdueAt.isAfter(now);
  final DateTime? replacedAt =
      task.from == CareFrom.plan || isLast ? next?.at : null;
  return CareStatus(
    isOverdue ? CareState.overdue : CareState.due,
    slot: open,
    changesAt: isOverdue ||
            (replacedAt != null && replacedAt.isBefore(overdueAt))
        ? replacedAt
        : overdueAt,
  );
}

/// The times from [from] and before [to] at which to remind of [task], the
/// soonest first. What is handled already is left out, for example a medicine
/// that was taken before its time.
///
/// If the rhythm counts from the last time, there is at most one: the ones after
/// it depend on when it is done, see [careSlotAfterDone]. What is overdue is not
/// in here, as its time was before [from]; that is up to [careStatus].
List<CareSlot> careReminders(CareTask task, DateTime from, DateTime to,
    {CareZone zone = const CareZone()}) {
  if (!task.remind || task.paused || !task.isUnderstood) {
    return const <CareSlot>[];
  }
  bool isWanted(CareSlot slot) =>
      !slot.remindAt.isBefore(from) && slot.remindAt.isBefore(to);
  if (task.from == CareFrom.done) {
    final CareSlot? slot = careStatus(task, from, zone: zone).slot;
    return <CareSlot>[if (slot != null && isWanted(slot)) slot];
  }
  final DateTime? until = _utcDay(task.until);
  final DateTime end = zone.dayOf(to);
  final DateTime lastDay = until != null && until.isBefore(end) ? until : end;
  return <CareSlot>[
    for (final CareSlot slot
        in _Plan(task, zone).openFrom(zone.dayOf(from), lastDay))
      if (isWanted(slot)) slot,
  ]..sort((CareSlot a, CareSlot b) {
      final int byTime = a.remindAt.compareTo(b.remindAt);
      return byTime != 0 ? byTime : a.name.compareTo(b.name);
    });
}

/// Whether there is anything to remind of from [from] on, however late. Only for
/// a rhythm that follows the calendar.
bool hasCareReminders(CareTask task, DateTime from,
    {CareZone zone = const CareZone()}) {
  if (!task.remind || task.paused || !task.isUnderstood) return false;
  final DateTime lastDay = _utcDay(task.until) ?? DateTime.utc(9999, 12, 31);
  return _Plan(task, zone)
      .openFrom(zone.dayOf(from), lastDay)
      .any((CareSlot slot) => !slot.remindAt.isBefore(from));
}

/// When a course that is not ticked any more ends for good: at what would have
/// been the time after its last one, from which on [careStatus] says finished.
/// Null without a last day, or if there was no time up to it. Only for a rhythm
/// that follows the calendar.
DateTime? careOver(CareTask task, {CareZone zone = const CareZone()}) {
  final DateTime? lastDay = _utcDay(task.until);
  return lastDay == null || !task.isUnderstood
      ? null
      : _Plan(task, zone).firstAfter(lastDay)?.at;
}

/// The next time if [task] is done at [doneAt]. Only for a rhythm that counts
/// from the last time.
CareSlot careSlotAfterDone(CareTask task, DateTime doneAt,
        {CareZone zone = const CareZone()}) =>
    task.unit == CareUnit.hours
        ? CareSlot._hours(_minutesOf(doneAt) + task.every * 60, zone)
        : CareSlot._of(_dayOfRhythm(task, zone.dayOf(doneAt), 1),
            task.times.firstOrNull, zone);

int _minutesOf(DateTime moment) => moment.millisecondsSinceEpoch ~/ 60000;

DateTime? _utcDay(DateTime? day) =>
    day == null ? null : DateTime.utc(day.year, day.month, day.day);

/// The day that is [n] times the rhythm after [day].
DateTime _dayOfRhythm(CareTask task, DateTime day, int n) {
  final int count = task.every * n;
  return switch (task.unit!) {
    CareUnit.weeks => DateTime.utc(day.year, day.month, day.day + 7 * count),
    CareUnit.months => _clampedDay(day.year, day.month + count, day.day),
    CareUnit.years => _clampedDay(day.year + count, day.month, day.day),
    CareUnit.days ||
    CareUnit.hours =>
      DateTime.utc(day.year, day.month, day.day + count),
  };
}

DateTime _clampedDay(int year, int month, int day) {
  final int lastDay = DateTime.utc(year, month + 1, 0).day;
  return DateTime.utc(year, month, day <= lastDay ? day : lastDay);
}

typedef _Open = ({CareSlot? open, CareSlot? next});

_Open _openFromDone(CareTask task, DateTime now, CareZone zone) {
  final Map<String, CareEntry> handled = task.handled;
  // The user has said when it is next, whatever was done until then.
  final int? chosenAt = task.chosenAt;
  if (chosenAt != null) {
    handled.removeWhere((_, CareEntry entry) => entry.time < chosenAt);
  }
  // Ticked while the clock of a phone was wrong, this would hide the task for
  // years.
  final DateTime tooLate = now.add(const Duration(days: 1));
  DateTime? last;
  for (final CareEntry entry in handled.values) {
    if (entry.doneAt.isBefore(tooLate) &&
        (last == null || entry.doneAt.isAfter(last))) {
      last = entry.doneAt;
    }
  }
  final CareSlot first = task.unit == CareUnit.hours
      ? CareSlot._hours(_minutesOf(task.start), zone)
      : CareSlot._of(_utcDay(task.start)!, task.times.firstOrNull, zone);
  // Before version 1.6.1, a start after the last time was the next time.
  final bool startsLater = last == null ||
      (chosenAt == null &&
          !handled.containsKey(first.name) &&
          (task.unit == CareUnit.hours
              ? task.start.isAfter(last)
              : first._day.isAfter(zone.dayOf(last))));
  final CareSlot open =
      startsLater ? first : careSlotAfterDone(task, last, zone: zone);
  return (open: open, next: careSlotAfterDone(task, open.at, zone: zone));
}

/// All times of a rhythm that follows the calendar, by their number.
class _Plan {
  _Plan(this.task, this.zone)
      : _times = task.times.isEmpty ? const <int?>[null] : task.times,
        _start = _utcDay(task.start)!,
        _handled = task.handled.keys.toSet(),
        _without = task.without;

  final CareTask task;
  final CareZone zone;
  final List<int?> _times;
  final DateTime _start;
  final Set<String> _handled;
  final Set<String> _without;

  // Always counted from the first day. Going month by month, a 31st would
  // become a 28th in February and stay one.
  CareSlot _slot(int number) => CareSlot._of(
      _dayOfRhythm(task, _start, number ~/ _times.length),
      _times[number % _times.length],
      zone);

  /// The number of the first time on the last day that is not after [day].
  /// Negative if there is none.
  int _numberOn(DateTime day) {
    if (day.isBefore(_start)) return -_times.length;
    final int count = switch (task.unit!) {
      CareUnit.years => day.year - _start.year,
      CareUnit.months =>
        (day.year - _start.year) * 12 + day.month - _start.month,
      CareUnit.weeks => day.difference(_start).inDays ~/ 7,
      CareUnit.days || CareUnit.hours => day.difference(_start).inDays,
    };
    int n = count ~/ task.every;
    if (_dayOfRhythm(task, _start, n).isAfter(day)) n--;
    return n * _times.length;
  }

  /// The number of the first time from which on they count, see
  /// [CareTask.since].
  late final int _first = () {
    final DateTime? since = task.since;
    if (since == null) return 0;
    final DateTime day = _utcDay(since)!;
    final int minutes = since.hour * 60 + since.minute;
    int number = _numberOn(day);
    if (number < 0) return 0;
    CareSlot slot = _slot(number);
    while (slot._day.isBefore(day) ||
        (slot._day == day && (slot._minutes ?? minutes) < minutes)) {
      slot = _slot(++number);
    }
    return number;
  }();

  bool _isHandled(int number) => _handled.contains(_slot(number).name);

  bool _counts(int number) =>
      _without.isEmpty || !_without.contains(_slot(number).name);

  /// The number of the time after that with this [number].
  int _after(int number) {
    do {
      number++;
    } while (!_counts(number));
    return number;
  }

  _Open open(DateTime now) {
    int number = _numberOn(zone.dayOf(now)) + _times.length - 1;
    while (number >= _first &&
        (_slot(number).at.isAfter(now) || !_counts(number))) {
      number--;
    }
    if (number < _first) {
      number = _after(_first - 1);
    } else if (!_isHandled(number) && !_isHandled(_after(number))) {
      return (open: _slot(number), next: _slot(_after(number)));
    } else {
      number = _after(number);
    }
    while (_isHandled(number)) {
      number = _after(number);
    }
    return (open: _slot(number), next: _slot(_after(number)));
  }

  /// The first time after [day], or null if the rhythm only begins then.
  CareSlot? firstAfter(DateTime day) {
    final int number = _numberOn(day);
    return number < 0 ? null : _slot(_after(number + _times.length - 1));
  }

  Iterable<CareSlot> openFrom(DateTime day, DateTime lastDay) sync* {
    int number = _numberOn(day);
    if (number < _first) number = _first;
    for (CareSlot slot = _slot(number);
        !slot._day.isAfter(lastDay);
        slot = _slot(++number)) {
      if (!_handled.contains(slot.name) && !_without.contains(slot.name)) {
        yield slot;
      }
    }
  }
}

/// [task], which is new, from tomorrow on if the time of its first day is over
/// already. Only for one that counts from the last time: for the calendar there
/// is [CareTask.since].
CareTask withFirstTimeAhead(CareTask task, DateTime now,
    {CareZone zone = const CareZone()}) {
  if (task.from != CareFrom.done ||
      task.unit == CareUnit.hours ||
      task.times.isEmpty ||
      careStatus(task, now, zone: zone).slot?.at.isAfter(now) != false) {
    return task;
  }
  return task.copyWith(start: DateTime(now.year, now.month, now.day + 1));
}

/// [task] with another rhythm. What was due before does not become missed by it,
/// and what is already overdue stays so if only the [times] are others.
///
/// Without a [start], one that follows the calendar begins today. If it counts
/// from the last time, it goes on from there. With one, that is the next time,
/// also if it was ticked already.
CareTask withRhythm(
  CareTask task,
  DateTime now, {
  int? every,
  CareUnit? unit,
  CareFrom? from,
  DateTime? start,
  List<int>? times,
  CareZone zone = const CareZone(),
}) {
  final CareTask changed = task.copyWith(
    every: every,
    unit: unit,
    from: unit == CareUnit.hours ? CareFrom.done : from,
    start: start,
    times: times,
  );
  // Several times a day only make sense by the calendar, and hours have none.
  final CareTask cleaned = changed.copyWith(
      times: changed.unit == CareUnit.hours
          ? const <int>[]
          : (changed.times.toSet().toList()..sort())
              .take(changed.from == CareFrom.done ? 1 : 24 * 60)
              .toList());
  final bool isSameRhythm = cleaned.every == task.every &&
      cleaned.unit == task.unit &&
      cleaned.from == task.from;
  final bool isSameStart = start == null ||
      (cleaned.unit == CareUnit.hours
          ? _minutesOf(start) == _minutesOf(task.start)
          : _utcDay(start) == _utcDay(task.start));
  final bool hasOtherTimesOnly = isSameRhythm && isSameStart;
  final CareStatus before = careStatus(task.copyWith(paused: false), now,
      zone: zone);
  // It can have been ticked since it began, and is to begin then once more.
  final bool isNextAlready = start == null ||
      cleaned.from != CareFrom.done ||
      (cleaned.unit == CareUnit.hours
          ? before.slot?.at == zone.momentOf(_minutesOf(start) * 60000)
          : before.slot?._day == _utcDay(start));
  if (hasOtherTimesOnly &&
      isNextAlready &&
      listEquals(cleaned.times, task.times)) {
    return task;
  }
  if (cleaned.from == CareFrom.done) {
    if (start != null) {
      return cleaned.copyWith(
          chosenAt: () => _afterTicks(task, now), without: const <String>{});
    }
    // What is due some time today has no hour from which to count.
    if (cleaned.unit == CareUnit.hours &&
        task.unit != CareUnit.hours &&
        task.handled.isEmpty) {
      final CareSlot? slot = before.slot;
      return cleaned.copyWith(
          start: slot != null && (slot.hasTime || slot.at.isAfter(now))
              ? slot.at
              : now);
    }
    return task.from == cleaned.from || task.handled.isNotEmpty
        ? cleaned
        // What was next stays next.
        : cleaned.copyWith(start: before.slot?.at ?? now);
  }
  final DateTime today = DateTime(now.year, now.month, now.day);
  if (hasOtherTimesOnly && before.isOpen) {
    final CareSlot open = before.slot!;
    final DateTime day = open._day;
    final DateTime opened = DateTime(day.year, day.month, day.day);
    final DateTime? since = task.since;
    final CareTask kept = cleaned.copyWith(
        since: () => since != null && since.isAfter(opened) ? since : opened);
    // If its time was replaced, it is late since the new one.
    if (!cleaned.times.contains(open._minutes)) return kept;
    // Those that were added after it and are over already never were to be done.
    return kept.copyWith(without: <String>{
      ...task.without,
      for (final CareSlot slot
          in _Plan(kept, zone).openFrom(day, zone.dayOf(now)))
        if (slot.at.isAfter(open.at) && !slot.at.isAfter(now)) slot.name,
    });
  }
  return cleaned.copyWith(
    start: start ?? (hasOtherTimesOnly ? null : today),
    since: () =>
        (hasOtherTimesOnly ? _afterReplaced(task, cleaned, now, zone) : null) ??
        now,
    chosenAt: () => null,
    without: const <String>{},
  );
}

/// [now], but later than all ticks so far. One of a phone whose clock is days
/// ahead does not count, or the next ones would be earlier.
int _afterTicks(CareTask task, DateTime now) {
  final int tooLate =
      now.add(const Duration(days: 1)).millisecondsSinceEpoch;
  return task.log.keys
      .map(CareEntry.timeOf)
      .where((int time) => time < tooLate)
      .fold(now.millisecondsSinceEpoch,
          (int latest, int time) => math.max(latest, time + 1));
}

/// If a time was replaced by a later one, but was already ticked for that day,
/// the moment after the new one: a medicine is not due twice because its time
/// was moved. Null if there is no such time, or if another one that is still to
/// be done comes before it.
DateTime? _afterReplaced(
    CareTask task, CareTask changed, DateTime now, CareZone zone) {
  List<int?> timesOf(CareTask task) =>
      task.times.isEmpty ? const <int?>[null] : task.times;
  final List<int?> removed = <int?>[
    for (final int? time in timesOf(task))
      if (!timesOf(changed).contains(time)) time,
  ];
  final List<int?> added = <int?>[
    for (final int? time in timesOf(changed))
      if (!timesOf(task).contains(time)) time,
  ];
  final DateTime today = zone.dayOf(now);
  CareSlot? last;
  final Set<String> replaced = <String>{};
  for (int i = 0; i < removed.length && i < added.length; i++) {
    for (final String name in task.handled.keys) {
      final CareSlot? slot = CareSlot.tryParse(name, zone: zone);
      if (slot == null ||
          name.startsWith('h') ||
          slot._minutes != removed[i] ||
          slot._day.isBefore(today)) {
        continue;
      }
      final CareSlot moved = CareSlot._of(slot._day, added[i], zone);
      // One without a time is due from the start of its day.
      if (added[i] != null && !moved.at.isAfter(now)) continue;
      replaced.add(moved.name);
      if (last == null || moved.at.isAfter(last.at)) last = moved;
    }
  }
  if (last == null) return null;
  final CareSlot end = last;
  final bool skipsOthers = _Plan(changed.copyWith(since: () => now), zone)
      .openFrom(today, end._day)
      .any((CareSlot slot) =>
          !replaced.contains(slot.name) && slot.at.isBefore(end.at));
  if (skipsOthers) return null;
  final int? minutes = end._minutes;
  return minutes == null
      ? DateTime(end._day.year, end._day.month, end._day.day + 1)
      : DateTime(end._day.year, end._day.month, end._day.day, minutes ~/ 60,
          minutes % 60 + 1);
}
