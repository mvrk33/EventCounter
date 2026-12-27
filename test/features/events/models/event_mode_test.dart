import 'package:event_counter/features/events/models/event_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime.now();
  final DateTime past = DateTime(now.year - 30, 5, 5);
  final DateTime future = DateTime(now.year + 1, 5, 5);

  test('one-time events follow their date', () {
    expect(EventModel.modeFor(past, EventRecurrence.once), EventMode.countup);
    expect(
        EventModel.modeFor(future, EventRecurrence.once), EventMode.countdown);
  });

  test('repeating events count down, also from a past date', () {
    expect(
        EventModel.modeFor(past, EventRecurrence.yearly), EventMode.countdown);
  });

  test('repeating events can count up once they have started', () {
    EventMode mode(DateTime date) =>
        EventModel.modeFor(date, EventRecurrence.yearly, countUp: true);
    expect(mode(past), EventMode.countup);
    expect(mode(future), EventMode.countdown);
  });

  test('values can be cleared', () {
    final EventModel event = EventModel.fromMap(<String, dynamic>{
      'id': 'e',
      'date': '2026-01-01',
      'mood': 'High Energy',
      'durationMinutes': 90,
    });
    expect(event.copyWith(title: 'x').mood, 'High Energy');
    expect(event.copyWith(mood: () => null).mood, isNull);
    expect(event.copyWith(duration: () => null).duration, isNull);
  });
}
