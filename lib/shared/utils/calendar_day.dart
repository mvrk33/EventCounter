/// A calendar day is a [DateTime] at local midnight. It means the same date in
/// every time zone, unlike a moment such as `updatedAt`.
class CalendarDay {
  const CalendarDay._();

  static final RegExp _leadingDate = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?!\d)');

  static DateTime of(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// Local storage keeps moments, so a local midnight would become another date
  /// after travelling. Midnight in UTC does not.
  static DateTime toStorage(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day);

  /// Reads the day written by [toStorage], or by versions before 1.1.1, which
  /// stored local time.
  static DateTime fromStorage(DateTime stored) {
    // A local midnight that is no longer one was saved in another time zone.
    // Times with seconds are not midnights: some old dates had a time.
    final bool isMovedMidnight = !stored.isUtc &&
        stored.hour * 60 + stored.minute != 0 &&
        stored.second == 0 &&
        stored.millisecond == 0;
    return of(
        isMovedMidnight ? stored.add(const Duration(hours: 12)) : stored);
  }

  /// Reads the date as it is written, ignoring any time and time zone. Returns
  /// null if it is not a date in ISO format.
  static DateTime? tryParse(String text) {
    final RegExpMatch? match = _leadingDate.firstMatch(text.trim());
    if (match == null) return null;
    final int year = int.parse(match[1]!);
    final int month = int.parse(match[2]!);
    final int day = int.parse(match[3]!);
    final DateTime date = DateTime(year, month, day);
    // DateTime turns February 31 into a day in March.
    return date.month == month && date.day == day ? date : null;
  }
}
