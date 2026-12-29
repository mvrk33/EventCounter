import '../../features/events/models/event_model.dart';
import '../../features/events/utils/calm.dart';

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

  static int monthsBetween(DateTime from, DateTime to) {
    final DateBreakdown breakdown = breakdownBetween(from, to);
    return breakdown.sign * breakdown.totalMonths;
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
    final DateTime first = sign < 0 ? end : start;
    final DateTime last = sign < 0 ? start : end;

    // Always counted from the first day: going month by month, a 31st would
    // become a 28th in February and stay one.
    int months = (last.year - first.year) * 12 + last.month - first.month;
    if (_addMonthsClamped(first, months).isAfter(last)) months -= 1;

    return DateBreakdown(
      sign: sign,
      years: months ~/ 12,
      months: months % 12,
      days: daysBetween(_addMonthsClamped(first, months), last),
    );
  }

  /// The date an event counts towards (countdown) or from (count-up).
  /// Recurring countdowns target their next occurrence, not the original date.
  static DateTime effectiveDate(EventModel event) {
    return event.mode == EventMode.countdown
        ? event.nextOccurrenceDate
        : event.date;
  }

  /// False once a one-time countdown has passed: it then counts up instead of
  /// showing a negative number of days left. What is still ahead always counts
  /// down, as the stored mode can be older than the date.
  static bool isCountingDown(EventModel event) {
    final int days = daysBetween(DateTime.now(), effectiveDate(event));
    return days > 0 || (days == 0 && event.mode == EventMode.countdown);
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

  /// Whether the app counts in months and years instead of days. One choice for
  /// all events, so that they can be compared; see countsInMonthsProvider.
  static bool countsInMonths = false;

  /// The unit in which the app shows [event]: days, or the largest that is not
  /// zero. The widgets have their own, see [eventDisplayUnit].
  static EventCountUnit shownUnit(EventModel event) => countsInMonths
      ? eventDisplayUnit(event.copyWith(countUnit: EventCountUnit.years))
      : EventCountUnit.days;

  /// "12 days", or "2 months" if the app counts in months and years. [from] is
  /// today.
  static String daysAhead(int days, {DateTime? from}) {
    if (countsInMonths) {
      final DateTime start = normalizeDay(from ?? DateTime.now());
      final int months = monthsBetween(
          start, DateTime(start.year, start.month, start.day + days));
      if (months >= 12) return plural(months ~/ 12, 'year');
      if (months > 0) return plural(months, 'month');
    }
    return plural(days, 'day');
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
    final String phrase = eventCountPhrase(event.copyWith(
        countUnit: countsInMonths ? EventCountUnit.years : EventCountUnit.days));
    final String suffix = !isCountingDown(event)
        ? 'since'
        : isLoss(event)
            ? 'until'
            : 'to go';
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
