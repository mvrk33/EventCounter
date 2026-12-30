import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/special/fancy.dart';

/// The day of the pictures in the design.
final DateTime fancyToday = DateTime(2026, 12, 30);

EventModel fancyEvent(String title, DateTime date,
        {EventRecurrence recurrence = EventRecurrence.once,
        EventMode mode = EventMode.countup,
        String category = 'Other',
        DateTime? createdAt}) =>
    EventModel(
      id: title,
      title: title,
      date: date,
      category: category,
      color: 0xFF2196F3,
      emoji: '',
      notes: '',
      mode: mode,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      createdAt: createdAt ?? fancyToday,
      updatedAt: fancyToday,
      recurrence: recurrence,
    );

/// One card of each kind, in the order of [FancyKind].
List<(Fancy, EventModel)> fancyCards() {
  (Fancy, EventModel) found(FancyKind kind, EventModel event) => (
        fancyOf(event, today: fancyToday)
            .firstWhere((Fancy f) => f.kind == kind),
        event
      );
  (Fancy, EventModel) fact(
          FancyKind kind, EventModel event, DateTime day, String title,
          [String text = '', List<String> numbers = const <String>[]]) =>
      (
        fancyFromFact(kind,
            event: event, day: day, title: title, text: text, numbers: numbers)!,
        event
      );
  const EventRecurrence yearly = EventRecurrence.yearly;
  final EventModel wedding = fancyEvent('Our wedding', DateTime(2024, 4, 4));
  return <(Fancy, EventModel)>[
    found(FancyKind.leapDay,
        fancyEvent("Ira's birthday", DateTime(2004, 2, 29), recurrence: yearly)),
    found(FancyKind.sameNumbers, fancyEvent('Our house', DateTime(2012, 12, 12))),
    found(FancyKind.dayIsMonth, wedding),
    found(FancyKind.mirror, fancyEvent('Anu and Ravi', DateTime(2022, 2, 22))),
    found(FancyKind.countingUp,
        fancyEvent('Our first flat', DateTime(2012, 11, 10))),
    found(
        FancyKind.fancyCount,
        milestoneEvent(fancyEvent('Our wedding', DateTime(2024, 4, 7)),
            (label: '1234 days', day: DateTime(2027, 8, 24)))),
    fact(
        FancyKind.eclipse,
        fancyEvent("Ravi's birthday", DateTime(1990, 8, 2), recurrence: yearly),
        DateTime(2027, 8, 2),
        'The Moon covers the Sun',
        'Total eclipse on 2 August 2027'),
    fact(FancyKind.fullMoon, fancyEvent('Our first date', DateTime(2021, 8, 22)),
        DateTime(2021, 8, 22), 'A full Moon that night'),
    found(
        FancyKind.shootingStars,
        fancyEvent("Priya's birthday", DateTime(1995, 12, 14),
            recurrence: yearly)),
    found(FancyKind.longestDay, fancyEvent('Our new home', DateTime(2021, 6, 21))),
    fact(
        FancyKind.moonLanding,
        fancyEvent('Aarav was born', DateTime(2023, 8, 23)),
        DateTime(2023, 8, 23),
        'India landed on the Moon',
        'Chandrayaan-3, 23 August 2023'),
    found(
        FancyKind.piDay,
        fancyEvent("Kabir's birthday", DateTime(2015, 3, 14),
            recurrence: yearly)),
    fact(
        FancyKind.pushkaralu,
        fancyEvent('Our family is going', DateTime(2027, 6, 26)),
        DateTime(2027, 6, 26),
        'Godavari Pushkaralu',
        'After 12 years, the river calls'),
    fact(FancyKind.ugadi, wedding, DateTime(2027, 4, 7), 'Ugadi',
        'and your 3rd anniversary'),
    fact(
        FancyKind.bornWith,
        fancyEvent('Aarav was born', DateTime(2021, 10, 15)),
        DateTime(2021, 10, 15),
        'A. P. J. Abdul Kalam',
        'Scientist, President, teacher',
        <String>['15 October 1931', 'rocket']),
    fact(
        FancyKind.firstSteps,
        fancyEvent('Grandpa got married', DateTime(1969, 7, 6)),
        DateTime(1969, 7, 20),
        'The first steps on the Moon',
        'July 1969'),
  ];
}
