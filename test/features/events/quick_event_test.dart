import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/quick_event.dart';
import 'package:event_counter/features/widgets/quick_event_main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  /// The next [month] and [day] from today on.
  DateTime next(int month, int day) {
    final DateTime date = DateTime(now.year, month, day);
    return date.isBefore(today) ? DateTime(now.year + 1, month, day) : date;
  }

  ({EventModel event, bool hasDate})? read(String line,
          {bool dayFirst = true, DateTime? date}) =>
      readQuickEvent(line, id: 'id', dayFirst: dayFirst, date: date);

  test('one line gives the name, the category, the day and every year', () {
    final EventModel event = read("mum's birthday 5 jan")!.event;
    expect(event.title, "Mum's birthday");
    expect(event.category, 'Birthday');
    expect(event.date, next(1, 5));
    expect(event.recurrence, EventRecurrence.yearly);
    expect(event.reminderDays, containsAll(<int>[0, 1]));
  });

  test('a day can be written in many ways', () {
    <String, DateTime>{
      'party today': today,
      'party tomorrow': inDays(1),
      'party in 3 weeks': inDays(21),
      'party 5 jan': next(1, 5),
      'party jan 5': next(1, 5),
      'party on 5 january 2031': DateTime(2031, 1, 5),
      'party 5/1': next(1, 5),
      'party 5/1/2031': DateTime(2031, 1, 5),
      'party 5.1.31': DateTime(2031, 1, 5),
      'party 25/12': next(12, 25),
      // Only one of them can be the month.
      'party 12/25': next(12, 25),
    }.forEach((String line, DateTime day) {
      final ({EventModel event, bool hasDate}) party = read(line)!;
      expect(party.event.date, day, reason: line);
      expect(party.hasDate, isTrue, reason: line);
      expect(party.event.title, 'Party', reason: line);
      expect(party.event.recurrence, EventRecurrence.once, reason: line);
    });
    expect(read('party 5/1', dayFirst: false)!.event.date, next(5, 1));
  });

  test('a weekday is the next one, also if it is short', () {
    for (final String line in <String>[
      'dentist friday', 'dentist on friday', 'dentist fri', 'dentist on Fri', //
    ]) {
      final EventModel event = read(line)!.event;
      expect(event.date.weekday, DateTime.friday, reason: line);
      expect(event.date.isBefore(today), isFalse, reason: line);
      expect(event.title, 'Dentist', reason: line);
    }
    expect(read('sun cream')!.hasDate, isFalse);
    expect(read('Study for SAT')!.hasDate, isFalse);
  });

  test('a year of birth stays', () {
    final EventModel event = read("Anna's birthday 5/1/60")!.event;
    expect(event.date, DateTime(1960, 1, 5));
    expect(event.recurrence, EventRecurrence.yearly);
    expect(read('wedding anniversary 3 may 2015')!.event.recurrence,
        EventRecurrence.yearly);
  });

  test('without a clear day it says so, and the chosen one counts', () {
    for (final String line in <String>[
      'paris trip', 'party 31/2', 'party friday or saturday', 'top 10 films', //
    ]) {
      expect(read(line)!.hasDate, isFalse, reason: line);
    }
    final ({EventModel event, bool hasDate}) chosen =
        read('party 5 jan', date: DateTime(2030, 7, 1))!;
    expect(chosen.event.date, DateTime(2030, 7, 1));
    expect(chosen.hasDate, isTrue);
    // The words for another day are gone all the same.
    expect(chosen.event.title, 'Party');
  });

  test('without a name there is no event', () {
    for (final String line in <String>['', '  ', '5 jan', 'tomorrow', '5/1']) {
      expect(read(line), isNull, reason: line);
    }
  });

  test('a name that would be broken without its day is kept whole', () {
    expect(read('trip until sunday')!.event.title, 'Trip until sunday');
  });

  test('the sheet gets what it shows and saves', () {
    final Map<String, Object?> answer = readForSheet(<Object?, Object?>{
      'line': "mum's birthday 5 jan",
      'dayFirst': true,
    })!;
    expect(answer['title'], "Mum's birthday");
    expect(answer['when'], contains('5 January'));
    expect(answer['repeats'], 'every year');
    expect(answer['picture'], 'birthday_cake');
    final EventModel event = EventModel.fromJson(
        (answer['event']! as Map<String, dynamic>));
    expect(event.date, next(1, 5));
    expect((answer['entry']! as Map<String, Object?>)['i'], event.id);
    final Map<dynamic, dynamic> row = answer['row']! as Map<dynamic, dynamic>;
    expect(row['i'], event.id);
    expect(row['t'], "Mum's birthday");
    expect(row, isNot(contains('n')));
    for (final dynamic reminder in answer['reminders']! as List<dynamic>) {
      expect(reminder['at'], endsWith('T09:00'));
      expect(reminder['title'], contains("Mum's birthday"));
    }
    expect(readForSheet(<Object?, Object?>{'line': '5 jan', 'dayFirst': true}),
        isNull);
    // An accent of the user changes the colours of the cards.
    expect(
        readForSheet(<Object?, Object?>{
          'line': "mum's birthday 5 jan",
          'dayFirst': true,
          'hue': 210,
          'strength': 80,
        })!['color'],
        isNot(answer['color']));
  });
}
