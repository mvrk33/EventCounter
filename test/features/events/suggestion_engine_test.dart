import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/models/suggestion_result.dart';
import 'package:event_counter/features/events/utils/suggestion_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// How an event with this name repeats without asking, as in the looks.
  EventRecurrence repeats(String name) {
    final SuggestionResult? s = SuggestionEngine.analyze(name);
    return s != null && s.isWholeWord
        ? s.suggestedRecurrence
        : EventRecurrence.once;
  }

  test('a part of a word sets no repetition', () {
    for (final String name in <String>[
      'Parents visit',
      'Parents evening',
      'Semifinal',
      'Billy arrives',
      'Emily arrives',
      'Taxi to airport',
      'Passport renewal',
      'First steps',
      'Work',
      'Home visit',
      'Film premiere',
      'Academic year',
      'Apprentice starts',
      'Billiards with Tom',
      'Rental car',
      'Loaned books back',
      'Dietrich visits',
      'Spreading the ashes',
      'Gymnastics final',
      'Performance',
      'Trip to Rome',
      'Wedding',
      'Sweet sixteen',
      'Dentist',
      'Zork',
    ]) {
      expect(repeats(name), EventRecurrence.once, reason: name);
    }
  });

  test('renting a car is a trip, not a monthly payment', () {
    final SuggestionResult s = SuggestionEngine.analyze('Rent a car')!;
    expect(s.suggestedRecurrence, EventRecurrence.once);
    expect(s.primaryCategory, 'Travel');
  });

  test('a whole word sets the repetition, also in the plural', () {
    const Map<EventRecurrence, List<String>> names =
        <EventRecurrence, List<String>>{
      EventRecurrence.weekly: <String>['Gym', 'Yoga class', 'Weight lifting'],
      EventRecurrence.monthly: <String>[
        'Pay rent',
        'Rent payment',
        'Rent!',
        'RENT',
        'Pay the bills',
        'Phone bill',
        'Loans',
        'Salaries',
        'EMI',
        'Mortgage',
      ],
      EventRecurrence.yearly: <String>[
        "Mum's birthday",
        'Mum’s birthday',
        'Mums birthday',
        'Birthdays',
        'Birthday party for Anna',
        'Tom bday',
        'B-day Tom',
        'Our anniversary',
        'Our anniv',
        'Wedding anniversary',
        'Anniversaries',
        'Taxes',
        'Car service',
        'Insurance renewal',
        "Valentine's day",
        "New Year's Eve",
        'New years party',
        'Xmas',
      ],
    };
    names.forEach((EventRecurrence recurrence, List<String> all) {
      for (final String name in all) {
        expect(repeats(name), recurrence, reason: name);
      }
    });
  });

  test('a whole word is preferred to a part of another one', () {
    // "quit" is worth less than the beginning of "quit smoking".
    final SuggestionResult quit = SuggestionEngine.analyze('Quit sugar')!;
    expect(quit.isWholeWord, isTrue);
    expect(SuggestionEngine.analyze('First bonus')!.primaryCategory, 'Work');
    expect(SuggestionEngine.analyze('Coffee with my parents')!.primaryCategory,
        'Food');
    // A name is not ambiguous because a longer phrase holds a shorter one.
    for (final String name in <String>['Wedding anniversary', 'Car service']) {
      expect(SuggestionEngine.analyze(name)!.isAmbiguous, isFalse,
          reason: name);
    }
  });

  test('Classic can still offer what a part of a word suggests', () {
    final SuggestionResult s = SuggestionEngine.analyze('Birthda')!;
    expect(s.isWholeWord, isFalse);
    expect(s.primaryCategory, 'Birthday');
    expect(s.suggestedRecurrence, EventRecurrence.yearly);
    expect(s.copyWith(emoji: '🎈').isWholeWord, isFalse);
  });
}
