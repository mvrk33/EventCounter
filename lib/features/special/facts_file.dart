import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../shared/widgets/fluent_names.dart';
import 'day_facts.dart';

/// A [GreatDay] with what the engine needs to know of it.
@immutable
class TimedDay {
  const TimedDay(this.day, this.weight, this.groups,
      {this.isAround = false, this.moves = false});

  final GreatDay day;
  final int weight;

  /// Whose it is. Empty if it is everybody's.
  final Set<FestivalGroup> groups;

  /// Whether it depends on when the Moon is seen, so that it can be a day
  /// earlier or later.
  final bool isAround;

  /// Whether it is on another day every year.
  final bool moves;
}

/// A day of every year, with whose it is.
typedef YearDay = ({DayFact fact, FestivalGroup? group});

/// A star and how many years its light needs to us.
typedef FarStar = ({String name, double years});

/// What is in a facts.json, ready for use. Made by tool/facts/build.py, see
/// docs/facts.md.
class FactsFile {
  FactsFile._({
    required this.version,
    required this.days,
    required this.people,
    required this.history,
    required this.yearDays,
    required this.stars,
  }) {
    for (final TimedDay t in days) {
      (series[t.day.series] ??= <TimedDay>[]).add(t);
      byId[t.day.id] = t.day;
    }
  }

  /// The day on which it was made, as 20261230.
  final int version;

  /// By date.
  final List<TimedDay> days;
  final Map<String, List<TimedDay>> series = <String, List<TimedDay>>{};
  final Map<String, GreatDay> byId = <String, GreatDay>{};

  /// By month and day, as 1015, the best known first.
  final Map<int, List<DayFact>> people;
  final Map<int, List<DayFact>> history;
  final Map<int, List<YearDay>> yearDays;

  /// By distance.
  final List<FarStar> stars;

  static const int maxBytes = 1500 * 1024;

  /// Reads a file, also one that has come from the internet: anything that is
  /// not as expected makes it a [FormatException]. Nothing in it is ever opened
  /// or run, it is only shown.
  static FactsFile read(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const FormatException('Too long');
    try {
      return _Reader(jsonDecode(utf8.decode(bytes))).read();
    } on FormatException {
      rethrow;
      // ignore: avoid_catching_errors
    } on Error catch (e) {
      // Of another form: a word where a number should be.
      throw FormatException('Not a file with facts: $e');
    }
  }
}

class _Reader {
  _Reader(dynamic json) : _json = json as Map<String, dynamic>;

  final Map<String, dynamic> _json;
  final List<TimedDay> _days = <TimedDay>[];
  final Set<String> _ids = <String>{};

  static final Set<String> _pictures = fluentNames.values.toSet();

  FactsFile read() {
    if (_json['form'] != 1) throw const FormatException('Another form');
    final int version = _json['version'] as int;
    _date(version);

    _rows('series', 30, 200).forEach(_readSeries);
    _rows('events', 20, 1000).forEach(_readEvent);
    _rows('suns', 100, 1000).forEach(_readSun);
    _rows('moons', 100, 1000).forEach(_readMoon);
    _readSeasons(_json['seasons'] as Map<String, dynamic>);
    _rows('meteors', 1, 20).forEach(_readMeteor);
    _rows('meetings', 0, 200).forEach(_readMeeting);
    _rows('transits', 0, 50).forEach(_readTransit);
    final Map<int, List<YearDay>> yearDays = _readYear();

    final Map<int, List<DayFact>> people = <int, List<DayFact>>{};
    for (final List<dynamic> row in _rows('people', 500, 10000)) {
      final DateTime born = _date(row[1]);
      final String text = _text(row[2]);
      (people[born.month * 100 + born.day] ??= <DayFact>[]).add(DayFact(
          id: _newId('person-${_wikidata(row[5]) ?? _text(row[0])}'),
          kind: FactKind.person,
          title: _text(row[0]),
          text: '${text.replaceFirst(RegExp(r'\.$'), '')}, born '
              '${longDate(born)}.',
          picture: _picture(row[3], 'crown'),
          weight: _weight(row[4]),
          year: born.year,
          day: born,
          source: _wikidata(row[5])));
    }

    final Map<int, List<DayFact>> history = <int, List<DayFact>>{};
    for (final List<dynamic> row in _rows('history', 100, 5000)) {
      final DateTime day = _date(row[0]);
      (history[day.month * 100 + day.day] ??= <DayFact>[]).add(DayFact(
          // Cards with a scene are chosen by the id.
          id: _newId(row[0] == 19690720
              ? 'first-moon-landing'
              : 'history-${row[0]}'),
          kind: FactKind.history,
          title: _text(row[1]),
          text: _text(row[2]),
          picture: _picture(row[3], 'rocket'),
          weight: _weight(row[4]),
          year: day.year,
          day: day,
          source: _wikidata(row[5])));
    }

    final List<FarStar> stars = <FarStar>[
      for (final List<dynamic> row in _rows('stars', 10, 500))
        (name: _text(row[0]), years: _between(row[1] as num, 4, 200).toDouble()),
    ]..sort((FarStar a, FarStar b) => a.years.compareTo(b.years));

    // Sorting does not keep the order of the file for days of the same date.
    final List<(int, TimedDay)> sorted = <(int, TimedDay)>[
      for (int i = 0; i < _days.length; i++) (i, _days[i]),
    ]..sort(((int, TimedDay) a, (int, TimedDay) b) {
        final int order = a.$2.day.start.compareTo(b.$2.day.start);
        return order != 0 ? order : a.$1 - b.$1;
      });
    return FactsFile._(
        version: version,
        days: <TimedDay>[for (final (_, TimedDay day) in sorted) day],
        people: people,
        history: history,
        yearDays: yearDays,
        stars: stars);
  }

  void _readSeries(List<dynamic> row) {
    final String series = _name(row[0]);
    final Set<FestivalGroup> groups = _groups(row[3]);
    final int span = _between(row[6] as int, 1, 60).toInt();
    final bool isAround = row[7] == 1;
    final DateTime until = _date(row[10]);
    final List<dynamic> dates = row[11] as List<dynamic>;
    if (dates.length > 200) throw const FormatException('Too many days');
    DateTime? last;
    for (final dynamic date in dates) {
      final DateTime start = _date(date);
      if (last != null && !start.isAfter(last)) {
        throw const FormatException('Days are not in order');
      }
      _add(
          TimedDay(
              GreatDay(
                  id: '$series-${start.year}',
                  series: series,
                  name: _text(row[1]),
                  start: start,
                  end: span == 1 ? null : _plus(start, span - 1),
                  isOfficial: !start.isAfter(until),
                  text: _text(row[8]),
                  picture: _picture(row[4], 'sparkles'),
                  kind: FactKind.festival,
                  group: groups.firstOrNull,
                  groups: groups,
                  last: last,
                  source: _source(row[9])),
              _weight(row[5]),
              groups,
              isAround: isAround,
              moves: true));
      last = start;
    }
  }

  /// The begin of each, by series, for "last in 2015".
  final Map<String, List<DateTime>> _before = <String, List<DateTime>>{};

  void _readEvent(List<dynamic> row) {
    final String series = _name(row[0]);
    final DateTime start = _date(row[2]);
    final DateTime? end = row[3] == 0 ? null : _date(row[3]);
    if (end != null &&
        (end.isBefore(start) || end.difference(start).inDays > 366)) {
      throw const FormatException('It ends too early or too late');
    }
    final Set<FestivalGroup> groups = _groups(row[10]);
    final int every = _between(row[11] as int, 0, 1000).toInt();
    final String place = row[6] as String;
    final List<DateTime> before = _before[series] ??= <DateTime>[];
    _add(
        TimedDay(
            GreatDay(
                id: '$series-${start.year}',
                series: series,
                name: _text(row[1]),
                start: start,
                end: end,
                isExact: row[4] == 1,
                isOfficial: row[5] == 1,
                place: place.isEmpty ? null : _text(place),
                text: _text(row[7]),
                picture: _picture(row[8], 'sparkles'),
                kind: FactKind.values[_between(row[9] as int, 0, 4).toInt()],
                group: groups.firstOrNull,
                groups: groups,
                everyYears: every == 0 ? null : every,
                // The half Kumbh is in between, and Jupiter can be a year early.
                last: before
                        .where((DateTime d) =>
                            (d.year + every - start.year).abs() <= 1)
                        .firstOrNull ??
                    before.lastOrNull,
                source: _source(row[12])),
            3,
            groups));
    before.add(start);
  }

  void _readSun(List<dynamic> row) {
    final DateTime day = _date(row[0]);
    final int india = _between(row[2] as int, 0, 100).toInt();
    final String where = row[3] as String;
    final int minutes = (_between(row[4] as int, 0, 900) / 60).floor();
    final (String series, String name, String text) = switch (row[1]) {
      'T' => (
          'eclipse-sun',
          'Total eclipse of the Sun',
          'The Moon covers the Sun '
              '${where.isEmpty ? 'near one of the poles' : 'over ${_text(where)}'}'
              '${minutes > 1 ? ' for up to $minutes minutes' : ''}.'
        ),
      'A' => (
          'eclipse-sun-ring',
          'Ring of fire',
          'The Moon leaves a bright ring of the Sun'
              '${where.isEmpty ? '' : ' over ${_text(where)}'}.'
        ),
      'P' => (
          'eclipse-sun-part',
          'Partial eclipse of the Sun',
          'The Moon covers a part of the Sun.'
        ),
      _ => throw const FormatException('What eclipse?'),
    };
    _sky(day, series, name,
        india == 0
            ? '$text Not seen from India.'
            : '$text In India, up to ${india < 5 ? 'a few' : india} percent '
                'of the Sun is covered.',
        'sun',
        weight: row[1] == 'T' || row[1] == 'A' && india > 50
            ? 3
            : row[1] == 'A' || india > 0
                ? 2
                : 1);
  }

  void _readMoon(List<dynamic> row) {
    final bool isTotal = switch (row[1]) {
      'T' => true,
      'P' => false,
      _ => throw const FormatException('What eclipse?'),
    };
    final bool isSeen = row[2] == 1;
    _sky(
        _date(row[0]),
        isTotal ? 'eclipse-moon' : 'eclipse-moon-part',
        isTotal ? 'Total eclipse of the Moon' : 'Partial eclipse of the Moon',
        '${isTotal ? 'The Moon turns red in the shadow of Earth.' : 'Earth throws its shadow on a part of the Moon.'}'
            ' ${isSeen ? 'Seen from India.' : 'Not seen from India.'}',
        'crescent_moon',
        weight: isTotal && isSeen
            ? 3
            : isTotal || isSeen
                ? 2
                : 1);
  }

  void _readSeasons(Map<String, dynamic> seasons) {
    const Map<String, (String, String, int)> texts =
        <String, (String, String, int)>{
      'equinox-march': (
        'Day and night are equal',
        'Spring begins in the north, autumn in the south.',
        1
      ),
      'solstice-june': (
        'The longest day of the year',
        'In India and all of the north, the Sun is up longest.',
        2
      ),
      'equinox-september': (
        'Day and night are equal',
        'Autumn begins in the north, spring in the south.',
        1
      ),
      'solstice-december': (
        'The shortest day of the year',
        'From now on, the days grow again in India and all of the north.',
        2
      ),
    };
    for (final MapEntry<String, (String, String, int)> e in texts.entries) {
      final List<dynamic> days = seasons[e.key] as List<dynamic>;
      if (days.length > 300) throw const FormatException('Too many days');
      for (final dynamic day in days) {
        _sky(_date(day), e.key, e.value.$1, e.value.$2,
            e.key.endsWith('june') ? 'sun' : 'sunrise_over_mountains',
            weight: e.value.$3);
      }
    }
  }

  void _readMeteor(List<dynamic> row) {
    final String key = _name(row[0]);
    final List<dynamic> days = row[3] as List<dynamic>;
    if (days.length > 200) throw const FormatException('Too many days');
    for (final dynamic day in days) {
      _sky(_date(day), 'meteors-$key', _text(row[1]),
          'Shooting stars: ${_small(_text(row[2]))}', 'shooting_star',
          weight: key == 'geminids' || key == 'perseids' ? 2 : 1);
    }
  }

  void _readMeeting(List<dynamic> row) {
    final String a = _text(row[1]);
    final String b = _text(row[2]);
    _sky(
        _date(row[0]),
        'meeting-${_name(a.toLowerCase())}-${_name(b.toLowerCase())}',
        '$a and $b meet',
        'The two planets stand closer together than the Moon is wide.',
        'ringed_planet',
        weight: 2);
  }

  void _readTransit(List<dynamic> row) {
    final String planet = _text(row[1]);
    _sky(_date(row[0]), 'transit-${_name(planet.toLowerCase())}',
        '$planet before the Sun',
        'The planet crosses the Sun as a small dark dot.', 'sun',
        weight: 2);
  }

  void _sky(DateTime day, String series, String name, String text,
      String picture,
      {required int weight}) {
    _add(TimedDay(
        GreatDay(
            id: '$series-${_number(day)}',
            series: series,
            name: name,
            start: day,
            isOfficial: true,
            text: text,
            picture: picture,
            kind: FactKind.sky),
        weight,
        const <FestivalGroup>{}));
  }

  /// Those that are great days of every year as well, with a name for it.
  static const Map<String, String> _fixed = <String, String>{
    'New Year\'s Day': 'new-year',
    'Republic Day of India': 'republic-day',
    'Independence Day of India': 'independence-day',
    'Gandhi Jayanti': 'gandhi-jayanti',
    'Ambedkar Jayanti': 'ambedkar-jayanti',
    'Christmas': 'christmas',
    'Telangana Formation Day': 'telangana-day',
    'Andhra Pradesh Formation Day': 'andhra-pradesh-day',
    'Kannada Rajyotsava': 'karnataka-day',
    'Kerala Piravi': 'kerala-day',
    'Maharashtra Day': 'maharashtra-day',
    'International Women\'s Day': 'womens-day',
    'International Day of Yoga': 'yoga-day',
    'Valentine\'s Day': 'valentines-day',
    'Children\'s Day in India': 'childrens-day',
    'Teachers\' Day in India': 'teachers-day',
  };

  Map<int, List<YearDay>> _readYear() {
    final Map<int, List<YearDay>> result = <int, List<YearDay>>{};
    for (final List<dynamic> row in _rows('year', 20, 2000)) {
      final int date = row[0] as int;
      // Of a leap year.
      _date(20240000 + date);
      final FestivalGroup? group = _groups(row[5]).firstOrNull;
      final String title = _text(row[1]);
      final DayFact fact = DayFact(
          id: _newId('day-$date-${_wikidata(row[6]) ?? 0}'),
          kind: title == 'Christmas' ? FactKind.festival : FactKind.worldDay,
          title: title,
          text: _text(row[2]),
          picture: _picture(row[3], 'globe_showing_asia_australia'),
          weight: _weight(row[4]),
          group: group,
          day: DateTime(2024, date ~/ 100, date % 100),
          source: _wikidata(row[6]));
      (result[date] ??= <YearDay>[]).add((fact: fact, group: group));
      final String? series = _fixed[title];
      if (series == null) continue;
      for (int year = 2000; year <= 2040; year++) {
        _add(TimedDay(
            GreatDay(
                id: '$series-$year',
                series: series,
                name: title,
                start: DateTime(year, date ~/ 100, date % 100),
                isOfficial: true,
                text: fact.text,
                picture: fact.picture,
                kind: fact.kind,
                group: group,
                source: fact.source),
            // Told as a day of the year already.
            0,
            <FestivalGroup>{if (group != null) group}));
      }
    }
    return result;
  }

  void _add(TimedDay day) {
    if (_days.length > 20000) throw const FormatException('Too many days');
    final GreatDay d = day.day;
    String id = d.id;
    // Eid can come twice in a year.
    for (int i = 2; !_ids.add(id); i++) {
      if (i > 9) throw const FormatException('Too many of one kind');
      id = '${d.id}-$i';
    }
    _days.add(id == d.id
        ? day
        : TimedDay(_renamed(d, id), day.weight, day.groups,
            isAround: day.isAround, moves: day.moves));
  }

  static GreatDay _renamed(GreatDay d, String id) => GreatDay(
      id: id,
      series: d.series,
      name: d.name,
      start: d.start,
      end: d.end,
      isExact: d.isExact,
      isOfficial: d.isOfficial,
      place: d.place,
      text: d.text,
      picture: d.picture,
      kind: d.kind,
      group: d.group,
      groups: d.groups,
      everyYears: d.everyYears,
      last: d.last,
      source: d.source);

  String _newId(String wanted) {
    String id = wanted;
    for (int i = 2; !_ids.add(id); i++) {
      id = '$wanted-$i';
    }
    return id;
  }

  Iterable<List<dynamic>> _rows(String key, int least, int most) {
    final List<dynamic> rows = _json[key] as List<dynamic>;
    if (rows.length < least || rows.length > most) {
      throw FormatException('${rows.length} of $key');
    }
    return rows.cast<List<dynamic>>();
  }

  /// 20271029 as a day that there is.
  static DateTime _date(dynamic number) {
    final int n = number as int;
    final DateTime day = DateTime(n ~/ 10000, n ~/ 100 % 100, n % 100);
    if (n < 10000101 || n > 21001231 || _number(day) != n) {
      throw FormatException('No day: $n');
    }
    return day;
  }

  static int _number(DateTime day) =>
      day.year * 10000 + day.month * 100 + day.day;

  static DateTime _plus(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  static num _between(num value, num least, num most) =>
      value >= least && value <= most
          ? value
          : throw FormatException('$value is out of place');

  static int _weight(dynamic weight) => _between(weight as int, 1, 3).toInt();

  static final RegExp _odd =
      RegExp('[<>\u0000-\u001F\u007F-\u009F\u200B-\u200F\u2028-\u202E'
          '\u2066-\u2069\uFEFF]|://');

  static String _text(dynamic text) {
    final String s = text as String;
    if (s.isEmpty || s.length > 160 || _odd.hasMatch(s)) {
      throw const FormatException('An odd text');
    }
    return s;
  }

  static final RegExp _plain = RegExp(r'^[a-z][a-z0-9-]{0,49}$');

  static String _name(dynamic name) => _plain.hasMatch(name as String)
      ? name
      : throw const FormatException('An odd name');

  static final RegExp _address = RegExp(r"^[a-z0-9.-]+/[A-Za-z0-9_/.,%'()-]*$");

  /// It is shown at most, never opened.
  static String? _source(dynamic source) {
    final String s = source as String;
    if (s.isEmpty) return null;
    if (s.length > 200 || !_address.hasMatch(s)) {
      throw const FormatException('An odd source');
    }
    return s;
  }

  static final RegExp _item = RegExp(r'^Q\d{1,12}$');

  static String? _wikidata(dynamic id) {
    final String s = id as String;
    if (s.isEmpty) return null;
    if (!_item.hasMatch(s)) throw const FormatException('An odd source');
    return s;
  }

  /// One that a later version of the app has is not known to this one.
  static String _picture(dynamic name, String instead) =>
      _pictures.contains(name as String) ? name : instead;

  static final Map<String, FestivalGroup> _groupNames =
      FestivalGroup.values.asNameMap();

  static Set<FestivalGroup> _groups(dynamic names) => <FestivalGroup>{
        for (final String name in (names as String).split(' '))
          if (_groupNames[name] case final FestivalGroup group) group,
      };

  static String _small(String text) => RegExp('^[A-Z][a-z ]').hasMatch(text)
      ? text[0].toLowerCase() + text.substring(1)
      : text;
}

const List<String> _months = <String>[
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// "15 October 1931".
String longDate(DateTime day) =>
    '${day.day} ${_months[day.month - 1]} ${day.year}';

/// "8 April".
String shortDate(DateTime day) => '${day.day} ${_months[day.month - 1]}';
