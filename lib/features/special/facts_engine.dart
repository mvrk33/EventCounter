import 'dart:math' as math;

import '../../shared/utils/date_helpers.dart';
import 'day_facts.dart';
import 'facts_file.dart';
import 'moon_phase.dart';
import 'search_words.dart';

/// What a [FactsFile] and the sky say of days.
class FileFacts implements DayFacts {
  FileFacts(this._file, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final FactsFile _file;
  final DateTime Function() _now;

  /// The day on which the file was made, as 20261230.
  int get version => _file.version;

  @override
  MoonNight moonOn(DateTime day) => moonOfNight(day);

  @override
  List<DayFact> people(int month, int day) =>
      List<DayFact>.unmodifiable(_file.people[month * 100 + day] ?? _none);

  @override
  List<DayFact> history(int month, int day) =>
      List<DayFact>.unmodifiable(_file.history[month * 100 + day] ?? _none);

  static const List<DayFact> _none = <DayFact>[];

  // ---------------------------------------------------------------------------
  // One day
  // ---------------------------------------------------------------------------

  @override
  List<DayFact> on(DateTime day,
      {DateTime? begin, FactChoice choice = const FactChoice()}) {
    final DateTime date = DateHelpers.normalizeDay(day);
    final DateTime? first =
        begin == null ? null : DateHelpers.normalizeDay(begin);
    final DateTime today = DateHelpers.normalizeDay(_now());
    final bool isPast = date.isBefore(today);
    final List<DayFact> persons = <DayFact>[
      for (final DayFact p in people(date.month, date.day))
        _with(p, title: 'You share it with ${p.title}'),
    ];
    final List<DayFact> found = <DayFact>[
      if (choice.kinds.contains(FactKind.festival) ||
          choice.kinds.contains(FactKind.sky))
        ..._timed(date, isPast, first, choice),
      if (choice.kinds.contains(FactKind.person)) ...persons.take(2),
      if (choice.kinds.contains(FactKind.history))
        for (final DayFact h in history(date.month, date.day))
          h.year == date.year
              ? _with(h,
                  text: 'On this very day. ${h.text}',
                  weight: h.weight > 1 ? 3 : 2)
              : _with(h, text: '${h.year}: ${h.text}'),
      for (final YearDay y
          in _file.yearDays[date.month * 100 + date.day] ?? const <YearDay>[])
        if (choice.kinds.contains(y.fact.kind) &&
            (y.group == null || choice.groups.contains(y.group)))
          y.fact.kind == FactKind.festival
              ? _with(y.fact, title: 'It ${_falls(isPast)} on ${y.fact.title}')
              : y.fact,
      if (choice.kinds.contains(FactKind.sky)) ...<DayFact>[
        ..._star(first ?? date, today, isThisDay: first == null || first == date),
        _moon(date, isPast),
        if (first != null) ..._since(first, date),
      ],
      // On some days there are ten: the others come at the end.
      if (choice.kinds.contains(FactKind.person))
        for (final DayFact p in persons.skip(2)) _with(p, weight: 1),
    ];
    // Sorting alone would mix those of the same weight.
    final List<(int, DayFact)> order = <(int, DayFact)>[
      for (int i = 0; i < found.length; i++) (i, found[i]),
    ]..sort(((int, DayFact) a, (int, DayFact) b) {
        final int more = b.$2.weight - a.$2.weight;
        return more != 0 ? more : a.$1 - b.$1;
      });
    return <DayFact>[for (final (_, DayFact fact) in order) fact];
  }

  static String _falls(bool isPast) => isPast ? 'fell' : 'falls';

  static bool _isWanted(TimedDay t, FactChoice choice) =>
      choice.kinds.contains(t.day.kind) &&
      (t.groups.isEmpty || t.groups.any(choice.groups.contains));

  /// Festivals and the sky on [date] and close to it.
  List<DayFact> _timed(
      DateTime date, bool isPast, DateTime? begin, FactChoice choice) {
    final List<DayFact> found = <DayFact>[];
    // The best known one that is not on the day but near.
    ({TimedDay near, int days})? near;
    TimedDay? main;
    for (final TimedDay t in _around(date, 370, 3)) {
      final GreatDay g = t.day;
      if (t.weight == 0 || !g.isExact || !_isWanted(t, choice)) continue;
      final int days = DateHelpers.daysBetween(date, g.start);
      final bool isEclipse = g.series.startsWith('eclipse');
      if (days == 0) {
        if (g.kind == FactKind.festival &&
            (main == null || t.weight > main.weight)) {
          main = t;
        }
        found.add(_onDay(t, isPast));
      } else if (days < 0 && g.end != null && !g.end!.isBefore(date)) {
        found.add(DayFact(
            id: 'during-${g.id}',
            kind: g.kind,
            title: 'During ${g.name}',
            text: '${g.text} Day ${1 - days} of '
                '${DateHelpers.daysBetween(g.start, g.end!) + 1}.',
            picture: g.picture,
            weight: g.everyYears == null ? 1 : 2,
            group: g.group,
            source: g.source));
      } else if (isEclipse && days.abs() == 1 && t.weight > 1) {
        found.add(_nearEclipse(t, days, isPast));
      } else if (g.kind == FactKind.festival &&
          t.weight == 3 &&
          days.abs() <= 3 &&
          (near == null || days.abs() < near.days.abs())) {
        near = (near: t, days: days);
      }
    }
    if (main == null && near != null) {
      final GreatDay g = near.near.day;
      final int days = near.days.abs();
      found.add(DayFact(
          id: 'near-festival',
          kind: FactKind.festival,
          title: '${g.name} ${isPast ? 'was' : 'is'} ${switch (near.days) {
            1 => 'the next day',
            -1 => 'the day before',
            > 0 => '$days days later',
            _ => '$days days before',
          }}',
          text: '${g.text} ${shortDate(g.start)}.',
          picture: g.picture,
          group: g.group,
          source: g.source));
    }
    if (begin != null &&
        begin.isBefore(date) &&
        begin.month == date.month &&
        begin.day == date.day) {
      if (main != null) found.addAll(_then(main, begin));
      if (choice.kinds.contains(FactKind.festival)) {
        found.addAll(_follows(date, choice));
      }
    }
    return found;
  }

  DayFact _onDay(TimedDay t, bool isPast) {
    final GreatDay g = t.day;
    // Dates and days of the past are known, only the future is expected.
    final String text = isPast && g.series.startsWith('eclipse')
        ? _past(g.text)
        : isPast || g.isOfficial
            ? g.text
            : t.isAround
                ? '${g.text} Expected: the Moon decides, so it can be a day '
                    'earlier or later.'
                : '${g.text} Expected on this day.';
    return DayFact(
        id: g.id,
        kind: g.kind,
        title: g.kind == FactKind.festival
            ? g.end == null
                ? 'It ${_falls(isPast)} on ${g.name}'
                : '${g.name} ${isPast ? 'began' : 'begins'}'
            : g.name,
        text: text,
        picture: g.picture,
        weight: t.weight,
        group: g.group,
        source: g.source);
  }

  /// What is said of an eclipse, for one that is over.
  static String _past(String text) => text
      .replaceFirst(' covers ', ' covered ')
      .replaceFirst(' leaves ', ' left ')
      .replaceFirst(' turns ', ' turned ')
      .replaceFirst(' throws ', ' threw ')
      .replaceFirst(' is covered', ' was covered');

  static DayFact _nearEclipse(TimedDay t, int days, bool isPast) {
    final GreatDay g = t.day;
    final String what =
        g.series == 'eclipse-sun' || g.series == 'eclipse-moon'
            ? 'A total eclipse'
            : 'An eclipse';
    return DayFact(
        id: 'near-${g.id}',
        kind: FactKind.sky,
        title: '$what ${isPast ? 'came' : 'comes'} '
            '${days > 0 ? 'the next day' : 'the day before'}',
        text: '${shortDate(g.start)}: ${isPast ? _past(g.text) : g.text}',
        picture: g.picture,
        // Total ones of the Sun are rare enough for the day next to them.
        weight: g.series == 'eclipse-sun' ? 3 : 1);
  }

  /// "In 2024, Ugadi was 2 days later": where the festival on the day was in
  /// the year in which it began.
  List<DayFact> _then(TimedDay festival, DateTime begin) {
    final GreatDay g = festival.day;
    final GreatDay? then = _file.series[g.series]
        ?.map((TimedDay t) => t.day)
        .where((GreatDay d) =>
            d.start.year == begin.year &&
            d.isExact &&
            DateHelpers.daysBetween(begin, d.start).abs() <= 40)
        .firstOrNull;
    if (then == null) return const <DayFact>[];
    final int days = DateHelpers.daysBetween(begin, then.start);
    return <DayFact>[
      DayFact(
          id: 'festival-then',
          kind: FactKind.festival,
          title: days == 0
              ? 'In ${begin.year} it was the same'
              : 'In ${begin.year}, ${g.name} was '
                  '${DateHelpers.plural(days.abs(), 'day')} '
                  '${days > 0 ? 'later' : 'earlier'}',
          text: festival.isAround
              ? '${g.name} comes about 11 days earlier every year.'
              : '${shortDate(then.start)} ${begin.year}.',
          picture: 'calendar',
          group: g.group),
    ];
  }

  /// "Godavari Pushkaralu follows": the next rare festival, if it comes within
  /// four months.
  List<DayFact> _follows(DateTime date, FactChoice choice) {
    for (final TimedDay t in _around(date, -1, 120)) {
      final GreatDay g = t.day;
      if ((g.everyYears ?? 1) < 6 ||
          !g.isExact ||
          g.kind != FactKind.festival ||
          !_isWanted(t, choice)) {
        continue;
      }
      return <DayFact>[
        DayFact(
            id: 'follows-next',
            kind: FactKind.festival,
            title: '${g.name} follows',
            text: '${longDate(g.start)}'
                '${g.last == null ? '' : ', for the first time since ${g.last!.year}'}.',
            picture: g.picture,
            group: g.group,
            source: g.source),
      ];
    }
    return const <DayFact>[];
  }

  DayFact _moon(DateTime date, bool isPast) {
    final MoonNight moon = moonOn(date);
    final int percent = (moon.lit * 100).round();
    final bool isFull = moon.name == 'Full Moon';
    final bool isDark = percent <= 4;
    return DayFact(
        id: isFull ? 'moon-full' : 'moon',
        kind: FactKind.sky,
        title: isDark && moon.name != 'New Moon' ? 'Almost no Moon' : moon.name,
        text: isFull
            ? 'It ${isPast ? 'shone' : 'shines'} all night.'
            : isDark
                ? '${moon.name == 'New Moon' ? '' : '${moon.name}, $percent percent lit. '}'
                    'A dark night, full of stars.'
                : '$percent percent lit, seen '
                    '${moon.isWaxing ? moon.lit < 0.6 ? 'in the evening' : 'until late at night' : moon.lit < 0.4 ? 'before sunrise' : 'from late in the evening'}.',
        picture: 'crescent_moon');
  }

  /// The way of Earth, and what the Moon has done since.
  static List<DayFact> _since(DateTime begin, DateTime day) {
    final int days = DateHelpers.daysBetween(begin, day);
    if (days < 30) return const <DayFact>[];
    final double rounds = days / 365.25636;
    // 940 million km for one.
    final double millions = rounds * 940;
    final int moons = fullMoonsBetween(begin, day);
    final String times = rounds < 10
        ? rounds.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')
        : rounds.toStringAsFixed(0);
    return <DayFact>[
      DayFact(
          id: 'around-the-sun',
          kind: FactKind.sky,
          title: times == '1'
              ? 'Once around the Sun'
              : '$times times around the Sun',
          text: 'Earth has carried us '
              '${millions < 1000 ? '${(millions / 10).round() * 10} million' : '${(millions / 1000).toStringAsFixed(1)} billion'}'
              ' km since then.',
          picture: 'globe_showing_asia_australia'),
      if (moons > 0)
        DayFact(
            id: 'nights-since',
            kind: FactKind.sky,
            title: DateHelpers.plural(moons, 'full Moon'),
            text: 'So many have shone since then.',
            picture: 'glowing_star'),
    ];
  }

  /// A star whose light needs as many years as have gone by since [day], which is
  /// not always the one that is shown.
  List<DayFact> _star(DateTime day, DateTime today, {required bool isThisDay}) {
    final double years = DateHelpers.daysBetween(day, today) / 365.25;
    if (years < 4 || _file.stars.isEmpty) return const <DayFact>[];
    final FarStar star = _file.stars.reduce((FarStar a, FarStar b) =>
        (b.years - years).abs() < (a.years - years).abs() ? b : a);
    if ((star.years - years).abs() > math.max(0.8, years * 0.02)) {
      return const <DayFact>[];
    }
    return <DayFact>[
      DayFact(
          id: 'star-${star.name.toLowerCase().replaceAll(' ', '-')}',
          kind: FactKind.sky,
          title: '${isThisDay ? 'A star as old as this day' : 'A star of the '
              'same age'}: ${star.name}',
          text: 'About ${star.years.round()} light years away. Its light of '
              'tonight left around ${isThisDay ? 'this day' : longDate(day)}.',
          picture: 'glowing_star',
          weight: 2),
    ];
  }

  static DayFact _with(DayFact fact,
          {String? title, String? text, int? weight}) =>
      DayFact(
          id: fact.id,
          kind: fact.kind,
          title: title ?? fact.title,
          text: text ?? fact.text,
          picture: fact.picture,
          weight: weight ?? fact.weight,
          group: fact.group,
          year: fact.year,
          day: fact.day,
          source: fact.source);

  // ---------------------------------------------------------------------------
  // Great days
  // ---------------------------------------------------------------------------

  /// Those that begin at most [before] days before [day], or [after] after it.
  Iterable<TimedDay> _around(DateTime day, int before, int after) sync* {
    final List<TimedDay> all = _file.days;
    final DateTime end = DateTime(day.year, day.month, day.day + after);
    for (int i = _from(DateTime(day.year, day.month, day.day - before));
        i < all.length && !all[i].day.start.isAfter(end);
        i++) {
      yield all[i];
    }
  }

  /// The place of the first one that does not begin before [day].
  int _from(DateTime day) {
    int low = 0;
    int high = _file.days.length;
    while (low < high) {
      final int middle = (low + high) >> 1;
      if (_file.days[middle].day.start.isBefore(day)) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  @override
  List<GreatDay> greatDays(DateTime from, DateTime to,
      {FactChoice choice = const FactChoice()}) {
    final DateTime first = DateHelpers.normalizeDay(from);
    final DateTime last = DateHelpers.normalizeDay(to);
    final List<GreatDay> found = <GreatDay>[];
    // None lasts longer than a year.
    for (int i = _from(DateTime(first.year, first.month, first.day - 370));
        i < _file.days.length;
        i++) {
      final TimedDay t = _file.days[i];
      if (t.day.start.isAfter(last)) break;
      if ((t.day.end ?? t.day.start).isBefore(first) ||
          !_isWanted(t, choice) ||
          _isHardlySeen(t.day, t.weight)) {
        continue;
      }
      found.add(t.day);
    }
    return found;
  }

  @override
  List<GreatDay> series(String series) => <GreatDay>[
        for (final TimedDay t in _file.series[series] ?? const <TimedDay>[])
          t.day,
      ];

  @override
  GreatDay? greatDay(String id) => _file.byId[id];

  @override
  List<DayFact> all(FactKind kind) => List<DayFact>.unmodifiable(
      _all[kind] ??= switch (kind) {
        FactKind.person => _inTime(_file.people),
        FactKind.history => _inTime(_file.history),
        FactKind.worldDay || FactKind.festival => <DayFact>[
            for (final int date in _file.yearDays.keys.toList()..sort())
              for (final YearDay y in _file.yearDays[date]!)
                if (y.fact.kind == kind) y.fact,
          ],
        FactKind.sky || FactKind.fancy => const <DayFact>[],
      });
  final Map<FactKind, List<DayFact>> _all = <FactKind, List<DayFact>>{};

  /// From the earliest year to the latest, and in the year by day.
  static List<DayFact> _inTime(Map<int, List<DayFact>> facts) {
    final List<(int, DayFact)> list = <(int, DayFact)>[
      for (final MapEntry<int, List<DayFact>> e in facts.entries)
        for (final DayFact f in e.value) (f.year! * 10000 + e.key, f),
    ]..sort(((int, DayFact) a, (int, DayFact) b) => a.$1 - b.$1);
    return <DayFact>[for (final (_, DayFact fact) in list) fact];
  }

  /// What the names are looked up in: this runs with every letter.
  final Map<String, SearchText> _texts = <String, SearchText>{};

  @override
  ({List<GreatDay> days, List<DayFact> facts}) search(String words) {
    final SearchWords wanted = SearchWords(words);
    if (wanted.isEmpty) return const NoFacts().search(words);
    final DateTime today = DateHelpers.normalizeDay(_now());
    final Set<String> seen = <String>{};
    final Map<String, bool> known = <String, bool>{};
    bool has(String key, String Function() text, {int? year}) =>
        known[year == null ? key : '$key $year'] ??= wanted
            .isInText(_texts[key] ??= SearchText(text()), year: year);
    return (
      // The next time of each, by date, or the one in the year that is asked for.
      days: <GreatDay>[
        for (int i = _from(DateTime(today.year, today.month, today.day - 370));
            i < _file.days.length;
            i++)
          if (_file.days[i] case TimedDay(day: final GreatDay g, :final int weight)
              when !(g.end ?? g.start).isBefore(today) &&
                  !_isHardlySeen(g, weight) &&
                  !seen.contains(g.series) &&
                  has(
                      '${g.series} ${g.name}',
                      () => '${g.name}, ${g.place ?? ''}, '
                          '${namesOfSeries(g.series)}',
                      year: wanted.hasYear ? g.start.year : null) &&
                  seen.add(g.series))
            g,
      ],
      facts: <DayFact>[
        for (final FactKind kind in const <FactKind>[
          FactKind.person,
          FactKind.history,
          FactKind.worldDay,
        ])
          for (final DayFact fact in all(kind))
            if (has(fact.id, () => fact.title)) fact,
      ].take(60).toList(),
    );
  }

  /// An eclipse that hardly anybody sees is nothing to wait for.
  static bool _isHardlySeen(GreatDay day, int weight) =>
      day.series.endsWith('-part') && weight == 1;
}
