import 'package:daymark/features/events/models/event_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime.now();
  final DateTime past = DateTime(now.year - 30, 5, 5);
  final DateTime future = DateTime(now.year + 1, 5, 5);

  EventModel saved(DateTime date, String recurrence, String mode) =>
      EventModel.fromMap(<String, dynamic>{
        'id': 'e',
        'date': date.toIso8601String(),
        'recurrence': recurrence,
        'mode': mode,
      });

  test('one-time events follow their date', () {
    expect(EventModel.modeFor(past, EventRecurrence.once), EventMode.countup);
    expect(
        EventModel.modeFor(future, EventRecurrence.once), EventMode.countdown);
  });

  test('repeating events count down, also from a past date', () {
    expect(
        EventModel.modeFor(past, EventRecurrence.yearly), EventMode.countdown);
  });

  test('editing something else keeps the direction', () {
    for (final EventMode mode in EventMode.values) {
      expect(
        EventModel.modeFor(past, EventRecurrence.yearly,
            existing: saved(past, 'yearly', mode.name)),
        mode,
      );
    }
    expect(
      EventModel.modeFor(past, EventRecurrence.yearly,
          existing: saved(past, 'once', 'countup')),
      EventMode.countdown,
    );
  });
}
