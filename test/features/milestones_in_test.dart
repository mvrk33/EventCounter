import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/share/share_words.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final EventModel begun = EventModel(
    id: 'm',
    title: 'Married',
    date: DateTime(2024, 1, 31),
    category: 'Anniversary',
    color: 0,
    emoji: '',
    notes: '',
    mode: EventMode.countup,
    reminderDays: const <int>[],
    countUnit: EventCountUnit.days,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
  final DateTime today = DateTime(2026, 12, 30);
  List<String> labels(EventModel event, CountIn unit) => <String>[
        for (final Milestone m
            in milestonesIn(event, today, unit, before: 2, after: 3))
          m.label,
      ];

  test('every month, also after a short one', () {
    final List<Milestone> months =
        milestonesIn(begun, today, CountIn.months, before: 2, after: 3);
    expect(labels(begun, CountIn.months),
        <String>['33 months', '34 months', '35 months', '36 months', '37 months']);
    expect(months.first.day, DateTime(2026, 10, 31));
    expect(months[1].day, DateTime(2026, 11, 30));
    expect(months.last.day, DateTime(2027, 2, 28));
    expect(milestoneOf(begun, '1 month')!.day, DateTime(2024, 2, 29));
  });

  test('every 500 days, and every year', () {
    expect(labels(begun, CountIn.days),
        <String>['500 days', '1000 days', '1500 days', '2000 days', '2500 days']);
    expect(labels(begun, CountIn.years),
        <String>['1 year', '2 years', '3 years', '4 years', '5 years']);
  });

  test('of a death only the years', () {
    final EventModel loss = begun.copyWith(title: 'Death of Grandpa');
    expect(labels(loss, CountIn.months), isEmpty);
    expect(labels(loss, CountIn.days), isEmpty);
    expect(labels(loss, CountIn.years), isNotEmpty);
  });

  test('a month is shared as one', () {
    expect(milestoneToShare(begun, 'm#milestone:36 months', today),
        (label: '36 months', day: DateTime(2027, 1, 31)));
  });
}
