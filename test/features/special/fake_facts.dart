import 'dart:math' as math;

import 'package:event_counter/features/special/day_facts.dart';

/// The day on which the drawings were made.
final DateTime drawnDay = DateTime(2026, 12, 30);

GreatDay great(String series, String name, DateTime start,
        {DateTime? end,
        bool isExact = true,
        bool isOfficial = true,
        String? place,
        String text = 'Something great.',
        String picture = 'sparkles',
        FactKind kind = FactKind.festival,
        FestivalGroup? group,
        int? everyYears,
        int? last}) =>
    GreatDay(
        id: '$series-${start.year}',
        series: series,
        name: name,
        start: start,
        end: end,
        isExact: isExact,
        isOfficial: isOfficial,
        place: place,
        text: text,
        picture: picture,
        kind: kind,
        group: group,
        everyYears: everyYears,
        last: last == null ? null : DateTime(last));

GreatDay river(String slug, String name, DateTime start, DateTime end,
        {bool isExact = false, int? last}) =>
    great('pushkaralu-$slug', '$name Pushkaralu', start,
        end: end,
        isExact: isExact,
        isOfficial: isExact,
        text: 'Jupiter comes back to the river after twelve years.',
        picture: 'water_wave',
        group: FestivalGroup.india,
        everyYears: 12,
        last: last ?? start.year - 12);

/// The examples of the drawings, in place of the real facts.
class FakeFacts implements DayFacts {
  FakeFacts({List<GreatDay> more = const <GreatDay>[]})
      : days = <GreatDay>[..._drawn, ...more]
          ..sort((GreatDay a, GreatDay b) => a.start.compareTo(b.start));

  final List<GreatDay> days;

  /// How often a day was looked up.
  int asked = 0;

  static final List<GreatDay> _drawn = <GreatDay>[
    great('kumbh-haridwar', 'Haridwar, Ardh Kumbh', DateTime(2027, 1, 14),
        end: DateTime(2027, 4, 20),
        place: 'Haridwar',
        text: 'Pilgrims bathe in the Ganga.',
        picture: 'sunrise_over_mountains',
        everyYears: 6),
    great('maha-shivaratri', 'Maha Shivaratri', DateTime(2027, 3, 6),
        picture: 'crescent_moon', group: FestivalGroup.hindi),
    great('eid-al-fitr', 'Eid al-Fitr', DateTime(2027, 3, 10),
        isOfficial: false,
        picture: 'crescent_moon',
        group: FestivalGroup.islam),
    great('ugadi', 'Ugadi', DateTime(2027, 4, 7),
        text: 'The Telugu New Year.',
        picture: 'diya_lamp',
        group: FestivalGroup.telugu),
    river('godavari', 'Godavari', DateTime(2015, 7, 14), DateTime(2015, 7, 25),
        isExact: true),
    river('godavari', 'Godavari', DateTime(2027, 6, 26), DateTime(2027, 7, 7),
        isExact: true),
    river('godavari', 'Godavari', DateTime(2039, 6), DateTime(2039, 6, 30)),
    great('eclipse-sun', 'Total eclipse of the Sun', DateTime(2027, 8, 2),
        text: 'Over 6 minutes dark in Luxor',
        picture: 'sun',
        kind: FactKind.sky),
    great('kumbh-nashik', 'Kumbh Mela, Nashik', DateTime(2027, 8, 2),
        place: 'Nashik',
        text: 'The first great bath.',
        picture: 'sunrise_over_mountains',
        everyYears: 12,
        last: 2015),
    great('meteors-perseids', 'Perseids', DateTime(2027, 8, 12),
        text: 'Up to a hundred in an hour.',
        picture: 'glowing_star',
        kind: FactKind.sky),
    great('diwali', 'Diwali', DateTime(2027, 10, 29),
        group: FestivalGroup.india),
    great('christmas', 'Christmas', DateTime(2027, 12, 25),
        picture: 'christmas_tree', group: FestivalGroup.christian),
    great('kumbh-ujjain', 'Ujjain, Simhastha', DateTime(2028, 3, 27),
        end: DateTime(2028, 5, 27),
        place: 'Ujjain',
        picture: 'sunrise_over_mountains',
        everyYears: 12),
    river('krishna', 'Krishna', DateTime(2028, 7), DateTime(2028, 8, 31)),
    river('kaveri', 'Kaveri', DateTime(2029, 8), DateTime(2029, 8, 31)),
    river('bhima', 'Bhima', DateTime(2030, 9), DateTime(2030, 9, 30)),
    river('pushkaravahini', 'Pushkaravahini', DateTime(2031, 10),
        DateTime(2031, 10, 31)),
    great('kumbh-haridwar-full', 'Haridwar, full Kumbh', DateTime(2033),
        end: DateTime(2033, 12, 31),
        isExact: false,
        isOfficial: false,
        place: 'Haridwar',
        picture: 'sunrise_over_mountains',
        everyYears: 12,
        last: 2021),
  ];

  static const List<DayFact> _people = <DayFact>[
    DayFact(
        id: 'person-kalam',
        kind: FactKind.person,
        title: 'You share it with A. P. J. Abdul Kalam',
        text: 'Scientist and President of India, born 15 October 1931.',
        picture: 'rocket',
        weight: 3,
        year: 1931),
  ];

  static final List<DayFact> _history = <DayFact>[
    DayFact(
        id: 'first-vaccine',
        kind: FactKind.history,
        title: 'The first vaccine',
        text: 'Edward Jenner protects a boy from smallpox.',
        picture: 'syringe',
        day: DateTime(1796, 5, 14),
        year: 1796),
    DayFact(
        id: 'first-flight',
        kind: FactKind.history,
        title: 'The first flight',
        text: 'The Wright brothers stay in the air for 12 seconds.',
        picture: 'airplane',
        year: 1903),
    DayFact(
        id: 'moon-landing',
        kind: FactKind.history,
        title: 'The first people on the Moon',
        text: 'Neil Armstrong and Buzz Aldrin, 20 July 1969.',
        picture: 'rocket',
        weight: 3,
        year: 1969),
  ];

  @override
  List<DayFact> on(DateTime day,
      {DateTime? begin, FactChoice choice = const FactChoice()}) {
    asked++;
    final List<DayFact> found = <DayFact>[
      for (final GreatDay g in days)
        if (g.start == day)
          DayFact(
              id: g.id,
              kind: g.kind,
              title: 'It falls on ${g.name}!',
              text: g.text,
              picture: g.picture,
              weight: 3,
              group: g.group),
      ...people(day.month, day.day),
      if (day.month == 7 && day.day == 20) _history.last,
      if (day.year == 2024 && day.month == 4 && day.day == 7)
        const DayFact(
            id: 'eclipse-near',
            kind: FactKind.sky,
            title: 'An eclipse came the next day',
            text: 'On 8 April the Moon covered the Sun over North America.',
            picture: 'sun',
            weight: 3),
      if (day.month == 4 && day.day == 7)
        const DayFact(
            id: 'world-health',
            kind: FactKind.worldDay,
            title: 'World Health Day',
            text: 'Every year on 7 April.',
            picture: 'red_heart',
            weight: 2),
      if (begin != null)
        const DayFact(
            id: 'earth',
            kind: FactKind.sky,
            title: '2.6 billion km since then',
            text: 'That far has Earth carried you both around the Sun.',
            picture: 'globe_showing_asia_australia'),
      DayFact(
          id: 'moon',
          kind: FactKind.sky,
          title: moonOn(day).name,
          text: '${(moonOn(day).lit * 100).round()} percent lit.',
          picture: 'crescent_moon'),
    ];
    return <DayFact>[
      for (final DayFact fact in found)
        if (choice.kinds.contains(fact.kind) &&
            (fact.group == null || choice.groups.contains(fact.group)))
          fact,
    ]..sort((DayFact a, DayFact b) => b.weight.compareTo(a.weight));
  }

  @override
  List<GreatDay> greatDays(DateTime from, DateTime to,
          {FactChoice choice = const FactChoice()}) =>
      <GreatDay>[
        for (final GreatDay g in days)
          if (!(g.end ?? g.start).isBefore(from) &&
              !g.start.isAfter(to) &&
              choice.kinds.contains(g.kind) &&
              (g.groups.isEmpty || g.groups.any(choice.groups.contains)))
            g,
      ];

  @override
  List<GreatDay> series(String series) =>
      days.where((GreatDay g) => g.series == series).toList();

  @override
  GreatDay? greatDay(String id) =>
      days.where((GreatDay g) => g.id == id).firstOrNull;

  /// Counted from the new Moon of 8 April 2024.
  @override
  MoonNight moonOn(DateTime day) {
    const double round = 29.530588;
    final double age =
        (day.difference(DateTime(2024, 4, 8, 23)).inHours / 24) % round;
    final double lit = (1 - math.cos(age / round * 2 * math.pi)) / 2;
    return (
      lit: lit,
      isWaxing: age < round / 2,
      name: lit > 0.98
          ? 'Full Moon'
          : lit < 0.02
              ? 'Almost no Moon'
              : lit > 0.5
                  ? 'More than half a Moon'
                  : 'A thin crescent'
    );
  }

  @override
  List<DayFact> people(int month, int day) =>
      month == 10 && day == 15 ? _people : const <DayFact>[];

  @override
  List<DayFact> history(int month, int day) => const <DayFact>[];

  @override
  List<DayFact> all(FactKind kind) => switch (kind) {
        FactKind.person => _people,
        FactKind.history => _history,
        _ => const <DayFact>[],
      };

  @override
  ({List<GreatDay> days, List<DayFact> facts}) search(String words) {
    bool has(String name) => name.toLowerCase().contains(words.toLowerCase());
    return (
      days: days.where((GreatDay g) => has(g.name)).toList(),
      facts: <DayFact>[..._people, ..._history]
          .where((DayFact f) => has(f.title))
          .toList(),
    );
  }
}
