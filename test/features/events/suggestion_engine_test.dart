import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/models/suggestion_result.dart';
import 'package:event_counter/features/events/utils/event_rules_data.dart';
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

  /// The category an event with this name gets without asking.
  String category(String name) {
    final SuggestionResult? s = SuggestionEngine.analyze(name);
    return s != null && s.isWholeWord ? s.primaryCategory : 'Other';
  }

  test('a word inside another one is no hint', () {
    for (final String name in <String>[
      'Carpet fitter', // car, pet
      'Emily arrives', // emi
      'Scatter the ashes', // cat
      'Strip the paint', // trip
      'Meteor shower', // show
      'Upgrade my phone', // grad
      'Hotdogger', // dog
      'Raceway', // race
      'Zork',
    ]) {
      expect(category(name), 'Other', reason: name);
    }
  });

  test('ordinary names get the category one expects', () {
    const Map<String, List<String>> names = <String, List<String>>{
      'Birthday': <String>[
        "Mum's birthday",
        "Bill's birthday",
        'Birthday dinner at the restaurant',
        "Dad's 60th",
        'Noah was born',
      ],
      'Anniversary': <String>['Wedding anniversary', '50th anniversary'],
      'Travel': <String>['Train to Leeds', 'Airport pickup', 'Roadtrip'],
      'Health': <String>[
        'Dr appointment',
        'CAT scan',
        'Eye test',
        'Vaccination',
        'Flu shot',
        'Take my medicine',
        'Dental cleaning',
        'Blood pressure check',
        'Refill prescription',
      ],
      'Fitness': <String>['Morning run', 'Marathon training', 'Exercise bike'],
      'Work': <String>['Work', 'Hospital job starts', 'Project deadline'],
      'Finance': <String>[
        'Tax deadline',
        'Health insurance renewal',
        'Pay day'
      ],
      'Education': <String>[
        'First day of school',
        'Parents evening',
        'School interview',
        'Homework',
      ],
      'Home': <String>['Moved in', 'Housewarming', 'Plumber'],
      'Vehicle': <String>['Car insurance', 'Driving test', 'New tyres'],
      'Pet': <String>[
        "Cat's vaccination",
        'Pet insurance',
        "Bruno's deworming",
        'Deworm Bruno',
        'Tick treatment',
        'Flea drops',
        'Fleas and ticks',
        'Nail trimming',
        'Grooming appointment',
        'Rabies vaccination',
        'Vet for the dog',
        'Vet checkup',
        'Vet appointment',
        'Veterinarian',
        'Dog medicine',
        'Neutering',
      ],
      'Habit': <String>['No sugar'],
      'Personal': <String>[
        'Parents visit',
        'Baby shower',
        'Diwali',
        'Bank holiday',
        'School concert',
        'Visit Bill',
      ],
      'Food': <String>['Lunch with Bill', 'Hot dog day', 'Pizza night'],
    };
    names.forEach((String wanted, List<String> all) {
      for (final String name in all) {
        expect(category(name), wanted, reason: name);
      }
    });
  });

  test('mood, travel and tasks need whole words as well', () {
    final SuggestionResult brunch = SuggestionEngine.analyze('Brunch')!;
    expect(brunch.suggestedMood, isNull);
    expect(brunch.suggestedDuration, isNull);
    final SuggestionResult officer =
        SuggestionEngine.analyze('Dentist and police officer')!;
    expect(officer.requiresTravel, isFalse);
    expect(SuggestionEngine.analyze('Dinner on the strip')!.suggestedChecklist,
        isEmpty);
    final SuggestionResult hike = SuggestionEngine.analyze('Hike')!;
    expect(hike.suggestedVisualTheme, 'pine_trees');
    expect(SuggestionEngine.analyze('Gym')!.suggestedMood, 'High Energy');
  });

  test('phrases that mean something else than their words', () {
    const Map<String, String> names = <String, String>{
      'Trial period ends': 'Other',
      'Grace period over': 'Other',
      'River bank cleanup': 'Other',
      'Bank appointment': 'Finance',
      'Operations meeting': 'Work',
      'Car lease ends': 'Vehicle',
      'Lease renewal': 'Home',
      'Paint job on the car': 'Vehicle',
      'Carmen at the opera house': 'Personal',
      'Eye exam': 'Health',
      'Help with bill payment': 'Finance',
      'Done with bills': 'Finance',
      'Dinner with Bill': 'Food',
      'Bill visits': 'Personal',
      'Mothers day': 'Personal',
      'Team outing': 'Work',
      'NBA finals': 'Other',
      'Flea market': 'Personal',
      'Tick off my list': 'Other',
      'Nail the interview': 'Work',
      'Clawson opens': 'Other',
    };
    names.forEach((String name, String wanted) =>
        expect(category(name), wanted, reason: name));
  });

  test('tasks are only offered where they fit', () {
    for (final String name in <String>[
      'Passport renewal',
      'Annual leave starts',
      "Dad's retirement",
      'Nose job',
    ]) {
      expect(SuggestionEngine.analyze(name)!.suggestedChecklist, isEmpty,
          reason: name);
    }
    expect(SuggestionEngine.analyze('Trip to Rome')!.suggestedChecklist,
        contains('Passport'));
    expect(SuggestionEngine.analyze('Job interview')!.suggestedChecklist,
        contains('Take notes'));
  });

  test('a name is not ambiguous between a category and itself', () {
    for (final String name in <String>[
      "Dad's 60th birthday",
      'New job',
      'MRI scan',
    ]) {
      expect(SuggestionEngine.analyze(name)!.disambiguationOptions, isEmpty,
          reason: name);
    }
  });

  test('every rule can win', () {
    for (final CategoryRule rule in kEventRules) {
      final SuggestionResult s =
          SuggestionEngine.analyze('${rule.keyword} 2027')!;
      expect((s.isWholeWord, s.primaryCategory), (true, rule.categoryId),
          reason: rule.keyword);
    }
  });

  test('every keyword has one rule', () {
    final List<String> all =
        kEventRules.map((CategoryRule r) => r.keyword).toList();
    expect(all.toSet(), hasLength(all.length));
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

  test('a date in a name is the first one, and none if it is not clear', () {
    final DateTime now = DateTime.now();
    DateTime day(int by) => DateTime(now.year, now.month, now.day + by);
    DateTime next(int weekday) => day((weekday - now.weekday) % 7);
    final Map<String, DateTime?> dates = <String, DateTime?>{
      'Meeting today': day(0),
      'Meeting tomorrow': day(1),
      'Meeting the day after tomorrow': day(2),
      'Meeting in 10 days': day(10),
      'Meeting in 2 weeks': day(14),
      'Trip Friday to Monday': next(5),
      'Trip Monday to Friday': next(1),
      'Trip from Saturday to Sunday': next(6),
      'Conference Sunday until Wednesday': next(7),
      'Trip tomorrow until Sunday': day(1),
      'Plastic surgery Friday': next(5),
      'Marathon 10 km Friday': next(5),
      'Gym every Monday': next(1),
      'Yoga Mondays': next(1),
      '30th birthday party Friday at 7:30': next(5),
      'Exam next Monday':
          now.weekday == DateTime.monday ? day(7) : next(1),
      for (final String unclear in <String>[
        'Trip until Sunday',
        'Meeting before Friday',
        'Meeting the day after Friday',
        'Party last Friday',
        'Birthday party last Sunday',
        'Party Friday or Saturday',
        'Party today or tomorrow',
        'Party Friday in 3 weeks',
        'Party Friday next week',
        'Party next week Friday',
        'Party Friday 15 January',
        'Party Friday, January 15',
        'Friday the 13th party',
        'Party Friday 15/1',
        'Good Friday dinner',
        'Black Friday shopping trip',
        'Meeting first Monday of the month',
        'Exam yesterday',
        'Todays trip',
      ])
        unclear: null,
    };
    dates.forEach((String name, DateTime? date) => expect(
        SuggestionEngine.analyze(name)!.suggestedDate, date,
        reason: name));
  });

  test('a name can speak of a day that is not worked out', () {
    for (final String name in <String>[
      'Dentist 5 January', 'Dentist Jan 5th', 'Dentist 5/1', //
      'Dentist 2027-01-05', 'Dentist next week', 'Dentist Friday',
    ]) {
      expect(SuggestionEngine.mentionsDate(name), isTrue, reason: name);
    }
    for (final String name in <String>["Dad's 60th birthday", 'Room 12']) {
      expect(SuggestionEngine.mentionsDate(name), isFalse, reason: name);
    }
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
      expect(SuggestionEngine.analyze(name)!.disambiguationOptions, isEmpty,
          reason: name);
    }
  });

  test('a part of a word is known as such', () {
    final SuggestionResult s = SuggestionEngine.analyze('Birthda')!;
    expect(s.isWholeWord, isFalse);
    expect(s.primaryCategory, 'Birthday');
    expect(s.suggestedRecurrence, EventRecurrence.yearly);
  });
}
