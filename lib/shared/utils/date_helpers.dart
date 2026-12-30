import '../../features/events/models/event_model.dart';
import '../../features/events/utils/calm.dart';
import '../../features/events/utils/milestones.dart' show savedEventId;

/// How the app counts, for all events or for one of them. The names must never
/// change, as they are saved.
enum CountIn {
  days('Days'),
  months('Months'),
  years('Years'),

  /// "2 years 8 months 23 days".
  exact('Exact');

  const CountIn(this.label);
  final String label;
}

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

  static int monthsBetween(DateTime from, DateTime to,
      {bool isLeapDayInMarch = false}) {
    final DateBreakdown breakdown =
        breakdownBetween(from, to, isLeapDayInMarch: isLeapDayInMarch);
    return breakdown.sign * breakdown.totalMonths;
  }

  static int yearsBetween(DateTime from, DateTime to) {
    return monthsBetween(from, to) ~/ 12;
  }

  /// With [isLeapDayInMarch], a year from 29 February is full on 1 March, and not
  /// on 28 February.
  static DateBreakdown breakdownBetween(DateTime from, DateTime to,
      {bool isLeapDayInMarch = false}) {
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
    DateTime after(int months) {
      final DateTime day = _addMonthsClamped(first, months);
      return isLeapDayInMarch && first.day == 29 && day.day == 28
          ? DateTime(day.year, DateTime.march)
          : day;
    }

    int months = (last.year - first.year) * 12 + last.month - first.month;
    if (after(months).isAfter(last)) months -= 1;

    return DateBreakdown(
      sign: sign,
      years: months ~/ 12,
      months: months % 12,
      days: daysBetween(after(months), last),
    );
  }

  /// The date an event counts towards (countdown) or from (count-up).
  /// Recurring countdowns target their next occurrence, not the original date.
  /// What goes on for several days counts towards its last one once it has begun.
  static DateTime effectiveDate(EventModel event) {
    return event.mode == EventMode.countdown || isUnderway(event)
        ? event.nextOccurrenceDate
        : event.date;
  }

  /// Whether [event] has begun before today and goes on.
  static bool isUnderway(EventModel event) =>
      event.isUnderway(normalizeDay(DateTime.now()));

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

  /// How the app counts. One choice for all events, so that they can be
  /// compared; see countInProvider.
  static CountIn countIn = CountIn.days;

  /// The events for which the user wants another one, by their id.
  static Map<String, CountIn> countInOf = const <String, CountIn>{};

  /// Whether the app counts in something else than days.
  static bool get countsInMonths => countIn != CountIn.days;

  /// A milestone has that of its event, unless it was given its own.
  static CountIn countInFor(EventModel event) =>
      countInOf[event.id] ?? countInOf[savedEventId(event.id)] ?? countIn;

  /// The unit in which the app shows [event], or the next smaller one while the
  /// count is still zero in it. The widgets have their own, see
  /// [eventDisplayUnit].
  static EventCountUnit shownUnit(EventModel event, {CountIn? countIn}) =>
      switch (countIn ?? countInFor(event)) {
        CountIn.days => EventCountUnit.days,
        CountIn.months =>
          eventDisplayUnit(event.copyWith(countUnit: EventCountUnit.months)),
        CountIn.years ||
        CountIn.exact =>
          eventDisplayUnit(event.copyWith(countUnit: EventCountUnit.years)),
      };

  /// "12 days", or "2 months" if the app counts in months and years. [from] is
  /// today.
  static String daysAhead(int days, {DateTime? from}) {
    if (countsInMonths) {
      final DateTime start = normalizeDay(from ?? DateTime.now());
      final int months = monthsBetween(
          start, DateTime(start.year, start.month, start.day + days));
      if (months >= 12 && countIn != CountIn.months) return plural(months ~/ 12, 'year');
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
        countUnit: switch (countInFor(event)) {
      CountIn.days => EventCountUnit.days,
      CountIn.months => EventCountUnit.months,
      CountIn.years || CountIn.exact => EventCountUnit.years,
    }));
    final String suffix = !isCountingDown(event)
        ? 'since'
        : isLoss(event)
            ? 'until'
            : isUnderway(event)
                ? 'left'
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
        : breakdownBetween(date, now,
            isLeapDayInMarch: event.isLeapDayInMarch);
  }

  /// So many whole months after [date]: from 31 January, one is 28 February.
  static DateTime monthsAfter(DateTime date, int months) =>
      _addMonthsClamped(date, months);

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
