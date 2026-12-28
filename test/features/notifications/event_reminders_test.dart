import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EventModel event(String date, String recurrence,
          {List<int> reminderDays = const <int>[1]}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': 'e',
        'title': 'Rent',
        'date': date,
        'recurrence': recurrence,
        'reminderDays': reminderDays,
      });

  List<DateTime> times(EventModel e, int daysBefore, DateTime now) =>
      eventReminders(e, daysBefore, now)
          .where((EventReminder r) => !r.isExtra)
          .map((EventReminder r) => r.at)
          .toList();

  test('repeating events get several rounds', () {
    expect(times(event('2026-01-31', 'monthly'), 1, DateTime(2026, 2, 10)),
        <DateTime>[
          DateTime(2026, 2, 27, 9),
          DateTime(2026, 3, 30, 9),
          DateTime(2026, 4, 29, 9),
        ]);
    expect(times(event('2026-01-05', 'weekly'), 0, DateTime(2026, 1, 5, 10)),
        <DateTime>[
          for (final int day in <int>[12, 19, 26]) DateTime(2026, 1, day, 9),
          DateTime(2026, 2, 2, 9),
          DateTime(2026, 2, 9, 9),
        ]);
    expect(times(event('2020-02-29', 'yearly'), 0, DateTime(2026, 3)),
        <DateTime>[DateTime(2027, 2, 28, 9), DateTime(2028, 2, 29, 9)]);
  });

  test('one-time events get one, until it has passed', () {
    final EventModel e = event('2026-05-10', 'once');
    expect(times(e, 1, DateTime(2026, 5, 9, 8)),
        <DateTime>[DateTime(2026, 5, 9, 9)]);
    expect(times(e, 1, DateTime(2026, 5, 9, 9)), isEmpty);
  });

  test('a round keeps its id after the previous one has passed', () {
    final EventModel e = event('2026-01-05', 'weekly');
    final List<EventReminder> before =
        eventReminders(e, 0, DateTime(2026, 1, 5, 8));
    final List<EventReminder> after =
        eventReminders(e, 0, DateTime(2026, 1, 5, 10));
    expect(after.first.id, before[1].id);
    expect(after.first.payload, before[1].payload);
    expect(before.map((EventReminder r) => r.id).toSet().length, before.length);
  });

  test('says the day, which is right whenever it is read', () {
    String text(int daysBefore) =>
        eventReminders(event('2026-05-10', 'once'), daysBefore, DateTime(2025))
            .single
            .body;
    expect(text(0), 'On Sunday, May 10');
    expect(text(1), 'On Sunday, May 10');
    // Which May would not be clear.
    expect(text(365), 'On Sunday, May 10, 2026');
  });

  test('the alert for today respects the reminder choice', () {
    bool wants(List<int> days) => NotificationService.wantsTodayAlert(
        event('2026-01-05', 'once', reminderDays: days));
    expect(wants(<int>[]), isFalse);
    expect(wants(<int>[0, 1]), isFalse);
    expect(wants(<int>[7]), isTrue);
  });
}
