import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/learned_choices.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const EventRecurrence once = EventRecurrence.once;
  const EventRecurrence monthly = EventRecurrence.monthly;
  const EventRecurrence yearly = EventRecurrence.yearly;

  test('everyday names repeat as people expect', () {
    const Map<String, EventRecurrence> names = <String, EventRecurrence>{
      'Annual checkup': yearly,
      'Eye checkup': once,
      'Monthly checkup': monthly,
      'Yoga class every week': EventRecurrence.weekly,
      'Yoga every friday': EventRecurrence.weekly,
      'Checkup every 3 months': once,
      'Annual leave': once,
      'Death anniversary of Grandpa': yearly,
      'Republic Day': yearly,
      'Independence Day': yearly,
      "Teacher's day": yearly,
      "Women's day": yearly,
      'House rent': monthly,
      'Rent': monthly,
      'Netflix': monthly,
      'Domain renewal': yearly,
      'Bike service': yearly,
      'PUC': yearly,
      // The day moves from year to year.
      'Diwali': once,
      "Mother's day": once,
      'Wedding of Priya': once,
      'Priya weds Arjun': once,
      'Gruhapravesam': once,
      'Naming ceremony': once,
      'Farewell': once,
    };
    for (final MapEntry<String, EventRecurrence> e in names.entries) {
      expect(SuggestionEngine.analyze(e.key)?.suggestedRecurrence ?? once,
          e.value,
          reason: e.key);
    }
  });

  test('days of two people come back once they have been', () {
    for (final String name in <String>[
      'We met', 'First kiss', 'Proposal day', 'Got engaged', 'Priya weds Arjun',
    ]) {
      final String? category = SuggestionEngine.analyze(name)?.primaryCategory;
      expect(SuggestionEngine.isEveryYear(category, DateTime(2020, 5, 4)), isTrue,
          reason: name);
      expect(SuggestionEngine.isEveryYear(category, DateTime(2100)), isFalse,
          reason: name);
    }
  });

  group('learning', () {
    EventModel event(String title,
            {String category = 'Health',
            String emoji = '🦷',
            EventRecurrence recurrence = once,
            List<int> reminderDays = const <int>[0, 1],
            int updated = 1}) =>
        EventModel(
          id: title,
          title: title,
          date: DateTime(2099, 3, updated),
          category: category,
          color: 5,
          emoji: emoji,
          notes: '',
          mode: EventMode.countdown,
          reminderDays: reminderDays,
          recurrence: recurrence,
          countUnit: EventCountUnit.days,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026, 1, updated),
        );
    Lesson? learn(String title, List<EventModel> events) {
      final guess = SuggestionEngine.analyze(title);
      return lessonFor(
          title, guess != null && guess.isWholeWord ? guess : null, events);
    }

    test('the same name is made the same way, the latest counts', () {
      final Lesson lesson = learn('Chit fund', <EventModel>[
        event('Chit fund', category: 'Finance', updated: 1),
        event('Chit Fund 2025',
            category: 'Personal',
            recurrence: monthly,
            reminderDays: <int>[3],
            updated: 2),
      ])!;
      expect(lesson.from, 'Chit Fund 2025');
      expect(lesson.category, 'Personal');
      expect(lesson.recurrence, monthly);
      expect(lesson.reminderDays, <int>[3]);
    });

    test('only what was changed counts for others of its kind', () {
      final Lesson lesson = learn('Dentist with Mum', <EventModel>[
        event('Dentist', recurrence: yearly),
      ])!;
      expect(lesson.recurrence, yearly);
      expect(lesson.category, isNull);
      expect(lesson.color, isNull);
      // It was right as it was guessed.
      expect(learn('Dentist with Mum', <EventModel>[event('Dentist')]), isNull);
      expect(learn('Car wash', <EventModel>[event('Dentist')]), isNull);
    });

    test('an unknown word needs two that agree', () {
      final EventModel one =
          event('Zorbing in Goa', category: 'Sports', emoji: '🎯');
      expect(learn('Zorbing again', <EventModel>[one]), isNull);
      final Lesson lesson = learn('Zorbing again', <EventModel>[
        one,
        event('Zorbing at camp',
            category: 'Sports', emoji: '🎳', reminderDays: <int>[7], updated: 2),
      ])!;
      expect(lesson.category, 'Sports');
      expect(lesson.emoji, isNull);
      expect(lesson.reminderDays, isNull);
    });

    test('nothing is learned from a death', () {
      expect(
          learn('Death of Grandpa',
              <EventModel>[event('Death of Grandpa', recurrence: yearly)]),
          isNull);
    });
  });
}
