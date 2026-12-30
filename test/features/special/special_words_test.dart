import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/great_day_events.dart';
import 'package:event_counter/features/special/great_day_words.dart';
import 'package:event_counter/features/special/my_days.dart';
import 'package:event_counter/features/special/pages/plan_visit_page.dart';
import 'package:event_counter/features/special/pages/pushkaralu_page.dart';
import 'package:event_counter/features/special/pages/sky_page.dart';
import 'package:event_counter/features/special/special_mornings.dart';
import 'package:event_counter/features/special/widgets/night_sky.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart' show contrast;
import 'fake_facts.dart';
import 'special_app.dart';

void main() {
  final FakeFacts facts = FakeFacts();
  final GreatDay godavari = facts.greatDay('pushkaralu-godavari-2027')!;

  test('a great day is never told more exactly than it is known', () {
    expect(whenOf(godavari), '26 June to 7 July 2027');
    expect(whenOf(facts.greatDay('ugadi-2027')!), 'Wed 7 April 2027');
    expect(whenOf(facts.greatDay('pushkaralu-krishna-2028')!),
        'July or August 2028');
    expect(whenOf(facts.greatDay('pushkaralu-kaveri-2029')!), 'August 2029');
    final GreatDay kumbh = facts.greatDay('kumbh-haridwar-full-2033')!;
    expect(whenOf(kumbh), '2033');
    expect(inWords(kumbh, drawnDay), 'in 2033');
    expect(countTo(kumbh, drawnDay), (number: '2033', unit: ''));
    expect(inWords(godavari, drawnDay), 'in 178 days');
    expect(inWords(godavari, DateTime(2027, 7)), 'now');
  });

  test('whose day it is', () {
    final EventModel wedding = ourWedding();
    final EventModel aarav = eventOn("Aarav's birthday", DateTime(2021, 10, 15),
        recurrence: EventRecurrence.yearly);
    expect(whoseDay(wedding, wedding.date), 'The day of your wedding');
    expect(whoseDay(wedding, DateTime(2027, 4, 7)),
        'Your 3rd wedding anniversary');
    expect(whoseDay(wedding, DateTime(2027, 1, 2), label: '1000 days'),
        '1000 days since your wedding');
    expect(whoseDay(aarav, aarav.date), 'The day Aarav was born');
    expect(whoseDay(aarav, DateTime(2027, 10, 15)), 'Aarav turns 6');
    // Written down with a day to come: nobody knows the year.
    final EventModel mum = eventOn("Mum's birthday", DateTime(2027, 1, 5),
        recurrence: EventRecurrence.yearly);
    expect(whoseDay(mum, mum.date), "Mum's birthday");
    expect(whoseDay(eventOn('Goa trip', DateTime(2027, 3, 12)),
            DateTime(2027, 3, 12)),
        'Goa trip');
  });

  test('a day that is not the one of the year is no birthday', () {
    final EventModel wedding = ourWedding();
    DateTime after(EventModel e, int days) =>
        DateTime(e.date.year, e.date.month, e.date.day + days);
    expect(whoseDay(wedding, after(wedding, 777)), '777 days since your wedding');
    expect(whoseDay(wedding, after(wedding, -111)), '111 days until your wedding');
    for (final EventRecurrence every in <EventRecurrence>[
      EventRecurrence.once, EventRecurrence.yearly, //
    ]) {
      final EventModel aarav =
          eventOn('Aarav was born', DateTime(2023, 12, 15), recurrence: every);
      expect(whoseDay(aarav, after(aarav, 1111)), 'Aarav is 1111 days old');
      expect(whoseDay(aarav, DateTime(2026, 12, 15)), 'Aarav turns 3');
      final EventModel trip =
          eventOn('Goa trip', DateTime(2024, 11, 13), recurrence: every);
      expect(whoseDay(trip, after(trip, 777)), '777 days: Goa trip');
      expect(whoseDay(trip, after(trip, -111)), '111 days until Goa trip');
    }
    // A birthday on 29 February is on the 28th in other years.
    final EventModel ira = eventOn("Ira's birthday", DateTime(2024, 2, 29),
        recurrence: EventRecurrence.yearly);
    expect(whoseDay(ira, ira.occurrenceOnOrAfter(DateTime(2027, 1, 1))),
        'Ira turns 3');
  });

  test('great days meet own days, but not those of a loss', () {
    List<String> met(EventModel event) => <String>[
          for (final Meeting m in meetingsOf(facts.days,
              myDays(<EventModel>[event], drawnDay, DateTime(2027, 12, 30))))
            '${m.great.name}: ${onWhoseDay(m.mine)}',
        ];
    expect(met(ourWedding()),
        <String>['Ugadi: On your 3rd wedding anniversary']);
    expect(met(eventOn('Goa trip', DateTime(2027, 6, 30))),
        <String>['Godavari Pushkaralu: Same day as Goa trip']);
    // Three months of a Kumbh Mela are nothing special for a day in them.
    expect(met(eventOn('Goa trip', DateTime(2027, 2, 2))), isEmpty);
    expect(
        met(eventOn('Grandpa passed away', DateTime(2020, 4, 7),
            recurrence: EventRecurrence.yearly)),
        isEmpty);
    expect(
        met(eventOn('Yoga', DateTime(2026, 4, 7),
            recurrence: EventRecurrence.weekly)),
        isEmpty);
  });

  test('round days are the milestones between two days', () {
    List<String> round(DateTime first, DateTime from, DateTime to) => <String>[
          for (final MyDay m in myDays(
              <EventModel>[eventOn('Our wedding', first)], from, to))
            if (m.label case final String label) '$label ${m.day.year}',
        ];
    expect(round(DateTime(2024, 4, 7), DateTime(2027), DateTime(2030, 1)),
        <String>['1000 days 2027', '2000 days 2029']);
    expect(round(DateTime(2026, 10), drawnDay, DateTime(2028, 12, 31)),
        <String>['100 days 2027', '500 days 2028']);
    expect(round(DateTime(2027, 2), drawnDay, DateTime(2028)), isEmpty);
  });

  test('a visit is proposed with what can still be done', () {
    expect(visitChecklist(godavari, drawnDay), <(String, String)>[
      ('Choose the days', '26 June to 7 July 2027'),
      ('Book the train', 'from 27 April'),
      ('Find a place to stay', 'before March'),
      ('Ask the family', ''),
    ]);
    List<int> days(DateTime today) => <int>[
          for (final (int days, _) in visitReminders(godavari.start, today)) days,
        ];
    expect(days(DateTime(2026, 12)), <int>[180, 60, 7, 1]);
    expect(days(drawnDay), <int>[60, 7, 1]);
    expect(days(DateTime(2027, 6, 20)), <int>[1]);
    expect(
        visitChecklist(godavari, drawnDay, visit: DateTime(2027, 7, 3))
            .take(2),
        <(String, String)>[
          ('Choose the days', 'Saturday 3 July 2027'),
          ('Book the train', 'from 4 May'),
        ]);
  });

  test('every river has its place in the wheel', () {
    expect(<int?>[for (final GreatDay g in facts.days) riverIndex(g)]
        .whereType<int>()
        .toSet(), <int>{4, 5, 6, 7, 8});
    expect(riverIndex(river('cauvery', 'Cauvery', DateTime(2029), DateTime(2029))),
        6);
    expect(riverIndex(facts.greatDay('ugadi-2027')!), isNull);
  });

  test('the lit part of the Moon is as large as it should be', () {
    double area(double lit) {
      final Path path = MoonPainter.litPath(lit, 100);
      int inside = 0;
      for (int x = 0; x < 100; x++) {
        for (int y = 0; y < 100; y++) {
          if (path.contains(Offset(x + 0.5, y + 0.5))) inside++;
        }
      }
      return inside / 7854;
    }

    for (final double lit in <double>[0.02, 0.31, 0.5, 0.59, 1]) {
      expect(area(lit), closeTo(lit, 0.02));
    }
    // One that grows is lit at its right.
    final Path crescent = MoonPainter.litPath(0.2, 100);
    expect(crescent.contains(const Offset(95, 50)), isTrue);
    expect(crescent.contains(const Offset(5, 50)), isFalse);
  });

  test('the next full Moon', () {
    final DateTime full = nextFullMoon(facts, drawnDay);
    expect(facts.moonOn(full).lit, greaterThan(0.99));
    expect(full.difference(drawnDay).inDays, lessThan(30));
  });

  test('white can be read on every card, and each is linked to a picture', () {
    for (final GreatDay day in facts.days) {
      expect(contrast(Colors.white, cardColour(colourOf(day))),
          greaterThanOrEqualTo(4.5));
    }
    expect(emojiOf(facts.greatDay('ugadi-2027')!), '🪔');
    expect(noteOf(godavari), '26 June to 7 July 2027.');
    expect(noteOf(facts.greatDay('eid-al-fitr-2027')!),
        'Expected on Wed 10 March 2027.');
  });

  test('special mornings are the next own days with something great', () {
    final List<String> said = <String>[
      for (final m in specialMornings(
          facts,
          const FactChoice(),
          <EventModel>[
            ourWedding(),
            eventOn("Aarav's birthday", DateTime(2021, 10, 15),
                recurrence: EventRecurrence.yearly),
            eventOn('Accident', DateTime(2027, 8, 2)),
          ],
          drawnDay))
        '${m.day.month}: ${m.title}. ${m.body}',
    ];
    expect(said, <String>[
      '4: Your 3rd wedding anniversary. It falls on Ugadi! '
          'The Telugu New Year.',
      '10: Aarav turns 6. You share this day with A. P. J. Abdul Kalam.',
    ]);
  });
}
