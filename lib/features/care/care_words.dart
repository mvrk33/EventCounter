import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../shared/utils/date_helpers.dart';
import 'care_status.dart';
import 'models/care_task.dart';

/// Writes a time of day, given in minutes after midnight, as the phone does.
typedef CareClock = String Function(int minutes);

/// "8:00" and "20:00".
String clock24(int minutes) =>
    '${minutes ~/ 60}:${'${minutes % 60}'.padLeft(2, '0')}';

/// "8:00, 14:00 and 20:00".
String careTimes(List<int> times, CareClock clock) {
  final List<String> parts = times.map(clock).toList();
  return parts.length < 2
      ? parts.join()
      : '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
}

/// "3 weeks", or "week" for one.
String _span(int every, CareUnit unit) {
  final String one = unit.name.substring(0, unit.name.length - 1);
  return every == 1 ? one : '$every ${unit.name}';
}

/// "every 3 weeks" or "twice a day". Empty if this version does not know it.
String shortRhythm(CareTask task) {
  final CareUnit? unit = task.unit;
  if (!task.isUnderstood || unit == null) return '';
  if (unit == CareUnit.days && task.every == 1 && task.times.length > 1) {
    return task.times.length == 2 ? 'twice a day' : '${task.times.length} times a day';
  }
  return 'every ${_span(task.every, unit)}';
}

/// "Every 3 weeks on Monday at 8:00", or "Every 3 weeks, counted from the last
/// time". Empty if this version does not know it.
String fullRhythm(CareTask task, CareClock clock) {
  final CareUnit? unit = task.unit;
  if (!task.isUnderstood || unit == null) return '';
  final String every = 'Every ${_span(task.every, unit)}';
  final String at =
      task.times.isEmpty ? '' : ' at ${careTimes(task.times, clock)}';
  // The first day that comes round again says it all.
  return task.from == CareFrom.done
      ? '$every$at, counted from the last time'
      : '$every${fixedDay(task)}$at';
}

/// " on Monday", " on the 5th" or " on 4 January": the day on which a rhythm by
/// the calendar comes round. Empty where there is none.
String fixedDay(CareTask task) {
  final DateTime start = task.start;
  return switch (task.unit) {
    CareUnit.weeks => ' on ${DateFormat('EEEE').format(start)}',
    CareUnit.months => ' on the ${_ordinal(start.day)}'
        '${start.day > 28 ? ' or the last day' : ''}',
    CareUnit.years => ' on ${DateFormat('d MMMM').format(start)}',
    _ => '',
  };
}

String _ordinal(int day) => switch (day) {
      1 || 21 || 31 => '${day}st',
      2 || 22 => '${day}nd',
      3 || 23 => '${day}rd',
      _ => '${day}th',
    };

/// When something is due: "Today, 8:00", "3 days late" or "in 12 days".
String careDue(CareStatus status, DateTime now, CareClock clock) {
  final CareSlot? slot = status.slot;
  if (slot == null) {
    return status.state == CareState.finished ? 'Finished' : 'Paused';
  }
  final int days = DateHelpers.daysBetween(now, slot.at);
  final String? time = slot.hasTime
      ? clock(slot.at.hour * 60 + slot.at.minute)
      : null;
  if (status.state == CareState.overdue) {
    return switch (-days) {
      0 => 'Late since $time',
      1 when time != null => 'Late since yesterday, $time',
      final int late => '${DateHelpers.plural(late, 'day')} late',
    };
  }
  return switch (days) {
    // Due since shortly before midnight.
    < 0 => 'Yesterday, $time',
    0 => <String>['Today', if (time != null) time].join(', '),
    1 => <String>['Tomorrow', if (time != null) time].join(', '),
    _ => 'in ${DateHelpers.daysAhead(days)}',
  };
}

/// The same with the day itself: "Today at 20:00", "Fri 1 Jan" or "3 days late".
/// Without "Today" and "Late" [inToday], below a heading that says it: "20:00",
/// or nothing if there is no time.
String careWhen(CareStatus status, DateTime now, CareClock clock,
    {bool inToday = false}) {
  final CareSlot? slot = status.slot;
  if (slot == null) return careDue(status, now, clock);
  final int days = DateHelpers.daysBetween(now, slot.at);
  final String? time = slot.hasTime
      ? clock(slot.at.hour * 60 + slot.at.minute)
      : null;
  if (status.state == CareState.overdue || days < 0) {
    return careDue(status, now, clock);
  }
  if (inToday && days == 0) return time ?? '';
  // "8 Jan" is the next one. Only a day that could be another one has its year.
  final String day = switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => DateFormat(slot.at.year == now.year || days < 330
            ? 'EEE d MMM'
            : 'EEE d MMM y')
        .format(slot.at),
  };
  return time == null ? day : '$day at $time';
}

/// "Every month on the 5th at 8:00, first today at 8:00": the rhythm and the
/// next time in one line. Empty if this version does not know the rhythm.
String careInShort(CareTask task, CareStatus status, DateTime now,
    CareClock clock, {bool isNew = false}) {
  final String rhythm = fullRhythm(task, clock)
      .replaceFirst(', counted from the last time', '');
  if (rhythm.isEmpty || status.slot == null) return rhythm;
  final String when = careWhen(status, now, clock);
  final bool isDay = DateHelpers.daysBetween(now, status.slot!.at) > 1;
  return status.state == CareState.overdue
      ? '$rhythm, ${asPart(when)}'
      : '$rhythm, ${isNew ? 'first' : 'next'} '
          '${isDay ? 'on $when' : asPart(when)}';
}

/// How much of the time from one to the next is over, from 0 to 1.
double careProgress(CareTask task, CareStatus status, DateTime now) {
  final CareSlot? slot = status.slot;
  final CareUnit? unit = task.unit;
  if (slot == null || unit == null) return 0;
  final double hours = task.every *
      switch (unit) {
        CareUnit.hours => 1,
        CareUnit.days => 24 / math.max(1, task.times.length),
        CareUnit.weeks => 7 * 24,
        CareUnit.months => 30.4 * 24,
        CareUnit.years => 365.25 * 24,
      };
  return (1 - slot.at.difference(now).inMinutes / 60 / hours).clamp(0, 1);
}

/// The same with the thing to know in large: "12" and "days to go".
({String large, String small}) careDueLarge(
    CareStatus status, DateTime now, CareClock clock) {
  final CareSlot? slot = status.slot;
  if (slot == null) return (large: careDue(status, now, clock), small: '');
  final int days = DateHelpers.daysBetween(now, slot.at);
  final String? time = slot.hasTime
      ? clock(slot.at.hour * 60 + slot.at.minute)
      : null;
  final bool isLate = status.state == CareState.overdue;
  return switch (days) {
    0 when time != null => (
        large: time,
        small: isLate ? 'today, not done yet' : 'today'
      ),
    0 => (large: 'Today', small: ''),
    -1 when time != null => (
        large: time,
        small: isLate ? 'yesterday, not done yet' : 'yesterday'
      ),
    1 when time != null => (large: time, small: 'tomorrow'),
    1 => (large: 'Tomorrow', small: ''),
    < 0 => (large: '${-days}', small: days == -1 ? 'day late' : 'days late'),
    _ => (large: '$days', small: 'days to go'),
  };
}

/// "today, 8:02", for the middle of a sentence.
String careMoment(DateTime moment, DateTime now, CareClock clock) {
  final int days = DateHelpers.daysBetween(moment, now);
  final String day = switch (days) {
    0 => 'today',
    1 => 'yesterday',
    _ => DateFormat(moment.year == now.year ? 'EEE d MMM' : 'EEE d MMM y')
        .format(moment),
  };
  return '$day, ${clock(moment.hour * 60 + moment.minute)}';
}

/// With a capital letter at the start.
String asSentence(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

/// "Today, 8:00" for the middle of a sentence.
String asPart(String text) =>
    text.isEmpty ? text : '${text[0].toLowerCase()}${text.substring(1)}';

/// "At the time, and again after 30 minutes": when there is a notification.
String careNotifies(CareTask task, CareClock clock) {
  if (!task.remind) return 'None';
  final String when = task.unit == CareUnit.hours || task.times.isNotEmpty
      ? 'At the time'
      : 'At ${clock(careDayReminder)}';
  return switch (task.again) {
    CareAgain.off => when,
    CareAgain.halfHour => '$when, and again after 30 minutes',
    CareAgain.daily => '$when, and again every day until it is done',
  };
}
