import '../../features/events/models/event_model.dart';

class DateBreakdown {
  const DateBreakdown({
    required this.sign,
    required this.years,
    required this.months,
    required this.days,
  });

  final int sign;
  final int years;
  final int months;
  final int days;

  int get totalMonths => years * 12 + months;
}

class DateHelpers {
  const DateHelpers._();

  static DateTime normalizeDay(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  static int daysBetween(DateTime from, DateTime to) {
    // UTC days are always 24h, so DST changes cannot shorten the difference.
    final DateTime start = DateTime.utc(from.year, from.month, from.day);
    final DateTime end = DateTime.utc(to.year, to.month, to.day);
    return end.difference(start).inDays;
  }

  static bool sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  static int countdownDays(DateTime target) {
    return daysBetween(DateTime.now(), target);
  }

  static int countupDays(DateTime startDate) {
    return daysBetween(startDate, DateTime.now());
  }

  static int monthsBetween(DateTime from, DateTime to) {
    if (sameDay(from, to)) {
      return 0;
    }
    if (from.isAfter(to)) {
      return -monthsBetween(to, from);
    }

    int months = (to.year - from.year) * 12 + (to.month - from.month);
    if (to.day < from.day) {
      months -= 1;
    }
    return months;
  }

  static int yearsBetween(DateTime from, DateTime to) {
    return monthsBetween(from, to) ~/ 12;
  }

  static DateBreakdown breakdownBetween(DateTime from, DateTime to) {
    final DateTime start = normalizeDay(from);
    final DateTime end = normalizeDay(to);
    if (sameDay(start, end)) {
      return const DateBreakdown(sign: 1, years: 0, months: 0, days: 0);
    }

    final int sign = start.isAfter(end) ? -1 : 1;
    DateTime cursor = sign < 0 ? end : start;
    final DateTime target = sign < 0 ? start : end;

    int years = 0;
    while (true) {
      final DateTime next = _addYearsClamped(cursor, 1);
      if (next.isAfter(target)) {
        break;
      }
      years += 1;
      cursor = next;
    }

    int months = 0;
    while (true) {
      final DateTime next = _addMonthsClamped(cursor, 1);
      if (next.isAfter(target)) {
        break;
      }
      months += 1;
      cursor = next;
    }

    final int days = daysBetween(cursor, target);
    return DateBreakdown(sign: sign, years: years, months: months, days: days);
  }

  /// The date an event counts towards (countdown) or from (count-up).
  /// Recurring countdowns target their next occurrence, not the original date.
  static DateTime effectiveDate(EventModel event) {
    return event.mode == EventMode.countdown
        ? event.nextOccurrenceDate
        : event.date;
  }

  /// False once a one-time countdown has passed: it then counts up instead of
  /// showing a negative number of days left.
  static bool isCountingDown(EventModel event) {
    return event.mode == EventMode.countdown &&
        daysBetween(DateTime.now(), event.nextOccurrenceDate) >= 0;
  }

  static int eventCountValue(EventModel event, {EventCountUnit? unit}) {
    final DateBreakdown breakdown = _eventBreakdown(event);

    switch (unit ?? event.countUnit) {
      case EventCountUnit.days:
        return breakdown.sign * _eventTotalDays(event);
      case EventCountUnit.months:
        return breakdown.sign * breakdown.totalMonths;
      case EventCountUnit.years:
        return breakdown.sign * breakdown.years;
    }
  }

  /// The unit to show next to a single count number: the event's own unit, or
  /// the next smaller one while the count is still zero in that unit.
  static EventCountUnit eventDisplayUnit(EventModel event) {
    final DateBreakdown breakdown = _eventBreakdown(event);
    EventCountUnit unit = event.countUnit;
    if (unit == EventCountUnit.years && breakdown.years == 0) {
      unit = EventCountUnit.months;
    }
    if (unit == EventCountUnit.months && breakdown.totalMonths == 0) {
      unit = EventCountUnit.days;
    }
    return unit;
  }

  static String unitLabel(EventCountUnit unit, int value) {
    final bool singular = value.abs() == 1;
    switch (unit) {
      case EventCountUnit.days:
        return singular ? 'day' : 'days';
      case EventCountUnit.months:
        return singular ? 'month' : 'months';
      case EventCountUnit.years:
        return singular ? 'year' : 'years';
    }
  }

  /// Formats [count] with [noun], adding an "s" unless the count is one.
  static String plural(int count, String noun) {
    return '$count $noun${count.abs() == 1 ? '' : 's'}';
  }

  static String eventCountDescription(EventModel event) {
    final String phrase = eventCountPhrase(event);
    final String suffix = isCountingDown(event) ? 'left' : 'since';
    return '$phrase $suffix';
  }

  static String eventCountPhrase(EventModel event) {
    final DateBreakdown breakdown = _eventBreakdown(event);
    final String sign = breakdown.sign < 0 ? '-' : '';

    switch (event.countUnit) {
      case EventCountUnit.days:
        final int totalDays = _eventTotalDays(event);
        return '$sign$totalDays ${unitLabel(EventCountUnit.days, totalDays)}';
      case EventCountUnit.months:
        return '$sign${_joinParts(<(int, EventCountUnit)>[
          (breakdown.totalMonths, EventCountUnit.months),
          (breakdown.days, EventCountUnit.days),
        ])}';
      case EventCountUnit.years:
        return '$sign${_joinParts(<(int, EventCountUnit)>[
          (breakdown.years, EventCountUnit.years),
          (breakdown.months, EventCountUnit.months),
          (breakdown.days, EventCountUnit.days),
        ])}';
    }
  }

  /// Joins the non-zero parts, e.g. "1 year 3 days"; "0 days" if all are zero.
  static String _joinParts(List<(int, EventCountUnit)> parts) {
    final String joined = parts
        .where(((int, EventCountUnit) p) => p.$1 != 0)
        .map(((int, EventCountUnit) p) => '${p.$1} ${unitLabel(p.$2, p.$1)}')
        .join(' ');
    return joined.isEmpty ? '0 days' : joined;
  }

  static String eventCountCompactDescription(EventModel event) {
    final DateBreakdown breakdown = _eventBreakdown(event);
    final String sign = breakdown.sign < 0 ? '-' : '';
    final String suffix = isCountingDown(event) ? 'left' : 'since';
    switch (event.countUnit) {
      case EventCountUnit.days:
        final int totalDays = _eventTotalDays(event);
        return '$sign${totalDays}d $suffix';
      case EventCountUnit.months:
        return '$sign${breakdown.totalMonths}m ${breakdown.days}d $suffix';
      case EventCountUnit.years:
        return '$sign${breakdown.years}y ${breakdown.months}m ${breakdown.days}d $suffix';
    }
  }

  static List<DateTime> lastNDays(int days) {
    final DateTime today = normalizeDay(DateTime.now());
    return List<DateTime>.generate(
      days,
      (int i) => DateTime(today.year, today.month, today.day - (days - i - 1)),
      growable: false,
    );
  }

  static int _eventTotalDays(EventModel event) {
    return daysBetween(DateTime.now(), effectiveDate(event)).abs();
  }

  static DateBreakdown _eventBreakdown(EventModel event) {
    final DateTime now = DateTime.now();
    final DateTime date = effectiveDate(event);
    return isCountingDown(event)
        ? breakdownBetween(now, date)
        : breakdownBetween(date, now);
  }

  static DateTime _addYearsClamped(DateTime date, int years) {
    final int nextYear = date.year + years;
    final int day = _clampDay(nextYear, date.month, date.day);
    return DateTime(nextYear, date.month, day);
  }

  static DateTime _addMonthsClamped(DateTime date, int months) {
    final int yearOffset = (date.month - 1 + months) ~/ 12;
    final int targetYear = date.year + yearOffset;
    final int targetMonth = ((date.month - 1 + months) % 12) + 1;
    final int day = _clampDay(targetYear, targetMonth, date.day);
    return DateTime(targetYear, targetMonth, day);
  }

  static int _clampDay(int year, int month, int day) {
    final int lastDay = DateTime(year, month + 1, 0).day;
    return day <= lastDay ? day : lastDay;
  }
}
