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
        "Anna's 30th",
        'Tom’s 21st party',
        "Priya's 18th on 14 March",
        "Priya's 18th 14 March",
      ],
      'Anniversary': <String>[
        'Wedding anniversary',
        '50th anniversary',
        'Got married',
        'Married',
        'Together since 14 March',
        'Started dating',
        'The day we met',
      ],
      'Travel': <String>['Train to Leeds', 'Airport pickup', 'Roadtrip', 'Fly to Delhi', 'Skiing', 'Disneyland'],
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
        'Stopped smoking',
        'Smoke free',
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
        'Raksha Bandhan',
        'Durga Puja',
        'Onam',
        'Hairdresser',
        'Gender reveal',
        'Grandpa passed away',
        'World Cup',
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

  test('the beginning or the end of something comes once', () {
    for (final String name in <String>[
      'Loan ends', 'Mortgage paid off', 'Rent increase', //
      'Netflix subscription ends', 'Gym membership expires', //
      'Started yoga', 'Yoga since 14 March', 'Diet starts', //
      'First rent', 'Last therapy',
    ]) {
      expect(repeats(name), EventRecurrence.once, reason: name);
    }
    expect(repeats('Rent on the first of the month'), EventRecurrence.monthly);
    expect(repeats('Gym every last Friday'), EventRecurrence.weekly);
    // These have to be renewed.
    expect(repeats('Car insurance expires'), EventRecurrence.yearly);
  });

  test('the number of a day is no birthday', () {
    for (final String name in <String>[
      'Exam 30th March', "Valentine's 14th February", 'Party on the 21st', //
      "Tom's 21st lesson",
    ]) {
      expect(category(name), isNot('Birthday'), reason: name);
    }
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

  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);

  /// The first such day from today on.
  DateTime next(int month, int day) => <DateTime>[
        for (int i = 0; i <= 8; i++) DateTime(now.year + i, month, day),
      ].firstWhere((DateTime d) => d.day == day && !d.isBefore(today));

  /// The last such day up to today.
  DateTime last(int month, int day) => <DateTime>[
        for (int i = 0; i <= 8; i++) DateTime(now.year - i, month, day),
      ].firstWhere((DateTime d) => d.day == day && !d.isAfter(today));

  DateTime? dateIn(String name, {bool comesBack = false}) =>
      SuggestionEngine.dateIn(name, comesBack: comesBack).$1;

  test('a date that is written in a name is found', () {
    <String, DateTime>{
      for (final String name in <String>[
        'Anniversary 28 Feb', 'Anniversary 28 february', //
        'Anniversary 28 FEB.', 'Anniversary Feb 28', 'Anniversary Feb. 28th', //
        'Anniversary 28th February', 'Anniversary 28th of February', //
        'Anniversary on the 28th of February', '28 Feb anniversary', //
        'Anniversary February the 28th', 'Anniversary (28 Feb)', //
        'Anniversary 28Feb', 'Anniversary 28-Feb', 'Anniversary, 28 Feb!', //
        '28 Feb', 'Goa 28 Feb', 'Goa 28 Feb - 3 March', 'Goa 28 Feb to 3 Mar', //
        'Goa Feb 28 - March 3', 'Goa from 28 Feb until 3 March', //
        'Visa ends by 28 Feb', 'Days until 28 Feb', 'Dinner 28 Feb 19:30', //
        'Dinner Feb 28 at 7pm', 'Dinner 28 Feb 7:30pm', 'Dinner at 7 28 Feb', //
        '30th birthday 28 Feb', 'Class 10 exam 28 Feb',
      ])
        name: next(2, 28),
      'Exam 14 March': next(3, 14),
      'Exam 14 Sept': next(9, 14),
      'Lunch with May 14 June': next(6, 14),
      'May 5 to June 8': next(5, 5),
      'Trip 5-8 March': next(3, 5),
      'Trip 5 – 8 March': next(3, 5),
      'Trip 5 to 8 March': next(3, 5),
      'Trip March 5-8': next(3, 5),
      'Trip March 5 and 6': next(3, 5),
      'Trip 5th & 6th March': next(3, 5),
      'Trip March 5-8, 2030': DateTime(2030, 3, 5),
      "St Patrick's 17 March road trip": next(3, 17),
      'Started 10 February 2019': DateTime(2019, 2, 10),
      'Started February 10th, 2019': DateTime(2019, 2, 10),
      'Started 10-Feb-2019': DateTime(2019, 2, 10),
      'Started 10 Feb, 2019 in Rome': DateTime(2019, 2, 10),
      'Finish 2027-03-14': DateTime(2027, 3, 14),
      'Finish 2027-3-4': DateTime(2027, 3, 4),
      'Finish 25/12/2027': DateTime(2027, 12, 25),
      'Finish 12/25/2027': DateTime(2027, 12, 25),
      'Finish 25.12.2027': DateTime(2027, 12, 25),
      'Finish 5/5/2027': DateTime(2027, 5, 5),
      'World Cup 2030 8 June 2030': DateTime(2030, 6, 8),
      'Leap day 29 Feb 2028': DateTime(2028, 2, 29),
      'Friday 14 March 2031': DateTime(2031, 3, 14),
      'Fri 14 March 2031': DateTime(2031, 3, 14),
    }.forEach((String name, DateTime date) =>
        expect(dateIn(name), date, reason: name));
  });

  test('what is no date, or not a clear one, gives none', () {
    for (final String name in <String>[
      'May', 'May 5 years old', 'Lunch with May', 'March with Sam', //
      'March 10 km', 'Walk in May 10 miles', 'June 2 weeks in Rome', //
      'Dinner in June 5 pm', 'Meet June 5:30', 'May 2019', 'Since May 2019', //
      'Top 10 Mar', 'Top 10 March songs', 'Room 12 December Ave', //
      '12 December Ave', 'Move to 12 May Street', 'Version 2.5', //
      'Version 2.5 Mar', 'Version 1.2.2027', 'Grade 10 March test', //
      'Plan 2 may change', "May 30th birthday", 'Covid-19 March', //
      '2 Maria', '5 Mars bars', '12 Marches', '10 maré', '5 decks', //
      'Dentist 3/4', 'Dentist 25/12', 'Dentist 3/4/2027', 'Score 3-4', //
      'Dentist 31 Feb', 'Dentist 31 February 2028', 'Dentist 30 Feb', //
      'Dentist 31 April', 'Dentist 29 Feb 2027', 'Dentist 29 Feb 2100', //
      'Dentist 0 March', 'Dentist 32 March', 'Dentist 2027-02-30', //
      'Dentist 2027-13-01', 'Dentist 31/02/2027', 'Boeing 737 March', //
      'Dentist 5 March 0019', 'Dentist 5 March 9999', //
      'Dentist 5 March 19', "Dentist 5 March '19", 'Dentist 5 March 202', //
      'Dentist 5 or 6 March', 'Dentist 5 March or 6 April', //
      'Dentist March 5 or 6', 'Dentist 5 March or Friday', //
      'Dentist 5, 6 and 7 March', 'Trip 28 to 3 March', //
      'After 5 March', 'The day before 5 March', 'Not 5 March', //
      'World Cup 1998 8 June', 'Saturday 14 March 2031', //
      'Sat 14 March 2031', 'Dentist 14 March 2031 tomorrow', //
      '1234567890 March', '5 5 5', '', ' ',
    ]) {
      expect(dateIn(name), isNull, reason: name);
    }
  });

  test('without a year, the past is only meant where the name says so', () {
    for (final String name in <String>[
      'Noah was born 14 March', 'Since 14 March', 'Started gym 14 March', //
      'Quit smoking 14 March', 'We met on 14 March', 'Got married 14 March', //
    ]) {
      expect(dateIn(name), last(3, 14), reason: name);
    }
    for (final String name in <String>[
      'Getting married 14 March', 'Wedding 14 March', 'Exam 14 March', //
    ]) {
      expect(dateIn(name), next(3, 14), reason: name);
    }
    // Today is not over.
    final String name = 'Party ${now.day} ${<String>[
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ][now.month - 1]}';
    expect(dateIn(name), today);
  });

  test('February 29 is the next one, or every year for a birthday', () {
    expect(dateIn('Party 29 Feb'), next(2, 29));
    final SuggestionResult s =
        SuggestionEngine.analyze("Mum's birthday 29 Feb")!;
    expect(s.suggestedDate, last(2, 29));
    // The app celebrates it on the 28th if there is no 29th.
    expect(
        EventModel.fromMap(<String, dynamic>{
          'date': s.suggestedDate,
          'recurrence': s.suggestedRecurrence.name,
        }).nextOccurrenceDate.difference(today).inDays,
        lessThan(367));
  });

  test('the name without its date', () {
    <String, String?>{
      'Anniversary 28 Feb': 'Anniversary',
      'Anniversary on the 28th of February 2027': 'Anniversary',
      'Dentist by Fri, 14 March 2031 at 5pm': 'Dentist',
      'Dentist Friday 14 March 2031': 'Dentist',
      '28 Feb': null,
      'Started 2019-02-10 with Sam': 'Started with Sam',
    }.forEach((String name, String? rest) =>
        expect(SuggestionEngine.dateIn(name).$2, rest, reason: name));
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
