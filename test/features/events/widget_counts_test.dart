import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

/// WidgetScheduleTest.kt tests the widgets with the same examples.
void main() {
  final List<dynamic> examples = (jsonDecode(
          File('test/features/events/widget_counts.json').readAsStringSync())
      as Map<String, dynamic>)['counts'] as List<dynamic>;

  test('the app counts what the widgets show', () {
    for (final dynamic example in examples) {
      final DateTime today = DateTime.parse(example['today'] as String);
      final DateTime first = DateTime.parse(example['first'] as String);
      final DateTime next = EventModel(
        id: 'e',
        title: 'Event',
        date: first,
        category: 'Other',
        color: 0xFF2196F3,
        emoji: '',
        notes: '',
        mode: EventMode.countdown,
        reminderDays: const <int>[],
        countUnit: EventCountUnit.days,
        recurrence:
            EventRecurrence.values.byName(example['repeats'] as String),
        createdAt: first,
        updatedAt: first,
      ).occurrenceOnOrAfter(today);
      expect(next, DateTime.parse(example['next'] as String),
          reason: '$example');
      expect(
          next == today
              ? 'today'
              : next.isAfter(today)
                  ? 'left'
                  : 'since',
          example['is'],
          reason: '$example');

      final int days = DateHelpers.daysBetween(today, next).abs();
      // From the earlier day, as the app does.
      final DateBreakdown exact = next.isBefore(today)
          ? DateHelpers.breakdownBetween(next, today)
          : DateHelpers.breakdownBetween(today, next);
      final int months = exact.totalMonths;
      String count(int number, String unit) =>
          DateHelpers.plural(number, unit);
      expect(count(days, 'day'), example['days'], reason: '$example');
      expect(months > 0 ? count(months, 'month') : count(days, 'day'),
          example['months'],
          reason: '$example');
      expect(
          exact.years > 0
              ? count(exact.years, 'year')
              : months > 0
                  ? count(months, 'month')
                  : count(days, 'day'),
          example['years'],
          reason: '$example');
    }
  });
}
