import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/facts_engine.dart';
import 'package:event_counter/features/special/facts_file.dart';
import 'package:event_counter/features/special/moon_phase.dart';
import 'package:event_counter/shared/widgets/fluent_names.dart';
import 'package:event_counter/features/special/search_words.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List bytes = File('assets/facts/facts.json').readAsBytesSync();
final DateTime drawnDay = DateTime(2026, 12, 30);

void main() {
  final FactsFile file = FactsFile.read(bytes);
  final FileFacts facts = FileFacts(file, now: () => drawnDay);

  DayFact? find(List<DayFact> list, String id) =>
      list.where((DayFact f) => f.id.startsWith(id)).firstOrNull;

  group('Known days', () {
    test('7 April 2024: hardly a Moon, and an eclipse the next day', () {
      final List<DayFact> on = facts.on(DateTime(2024, 4, 7));
      expect(find(on, 'moon')!.title, 'Almost no Moon');
      expect(find(on, 'moon')!.text, startsWith('A thin crescent, 2 percent'));
      final DayFact eclipse = find(on, 'near-eclipse-sun')!;
      expect(eclipse.title, 'A total eclipse came the next day');
      expect(eclipse.text,
          startsWith('8 April: The Moon covered the Sun over North America'));
      expect(eclipse.weight, 3);
      expect(on.first, eclipse);
      expect(on.map((DayFact f) => f.title), contains('World Health Day'));
      expect(find(on, 'near-festival')!.title, 'Ugadi was 2 days later');
    });

    test('15 October: A. P. J. Abdul Kalam', () {
      final DayFact first = facts.on(DateTime(2021, 10, 15)).firstWhere(
          (DayFact f) => f.kind == FactKind.person);
      expect(first.title, 'You share it with A. P. J. Abdul Kalam');
      expect(first.text,
          'Scientist and President of India, born 15 October 1931.');
      expect(first.weight, 3);
      expect(facts.people(10, 15).first.title, 'A. P. J. Abdul Kalam');
    });

    test('A wedding of 7 April 2024 meets Ugadi in 2027', () {
      final List<DayFact> on =
          facts.on(DateTime(2027, 4, 7), begin: DateTime(2024, 4, 7));
      expect(on.first.id, 'ugadi-2027');
      expect(on.first.title, 'It falls on Ugadi');
      expect(find(on, 'festival-then')!.title,
          'In 2024, Ugadi was 2 days later');
      expect(find(on, 'follows-next')!.title, 'Godavari Pushkaralu follows');
      expect(find(on, 'follows-next')!.text,
          '26 June 2027, for the first time since 2015.');
      expect(find(on, 'around-the-sun')!.title, '3 times around the Sun');
      expect(find(on, 'nights-since')!.title, '37 full Moons');
    });

    test('How far Earth has come: 2.7 times and 2.6 billion km', () {
      final List<DayFact> on =
          facts.on(drawnDay, begin: DateTime(2024, 4, 7));
      expect(find(on, 'around-the-sun')!.title, '2.7 times around the Sun');
      expect(find(on, 'around-the-sun')!.text, contains('2.6 billion km'));
    });

    test('A birthday of 5 January 1967', () {
      final List<DayFact> on = facts.on(DateTime(1967, 1, 5));
      expect(find(on, 'moon')!.text, '28 percent lit, seen before sunrise.');
      final DayFact star = find(on, 'star')!;
      expect(star.title, startsWith('A star as old as this day: '));
      expect(star.text, matches('About (59|60) light years away'));
      expect(star.text, endsWith('left around this day.'));
      // On a later birthday it is still the day of birth that counts.
      final DayFact later = find(
          facts.on(DateTime(2027, 1, 5), begin: DateTime(1967, 1, 5)), 'star')!;
      expect(later.title, startsWith('A star of the same age: '));
      expect(later.text, endsWith('left around 5 January 1967.'));
    });

    test('The eclipse of 2 August 2027', () {
      final DayFact eclipse =
          find(facts.on(DateTime(2027, 8, 2)), 'eclipse-sun-20270802')!;
      expect(eclipse.weight, 3);
      expect(eclipse.title, 'Total eclipse of the Sun');
      expect(eclipse.text, contains('North Africa for up to 6 minutes'));
      expect(eclipse.text, contains('In India'));
      expect(eclipse.text.contains('Not seen'), isFalse);
      expect(facts.series('eclipse-sun').map((GreatDay g) => g.start),
          contains(DateTime(2027, 8, 2)));
    });

    test('What happened on the very day', () {
      final DayFact landing = find(
          facts.on(DateTime(1969, 7, 20)), 'first-moon-landing')!;
      expect(landing.text, startsWith('On this very day.'));
      expect(landing.weight, 3);
      expect(find(facts.on(DateTime(2011, 4, 2)), 'history-20110402')!.weight,
          3);
    });
  });

  group('Festivals and rivers', () {
    DateTime? of(String series, int year) => facts
        .series(series)
        .where((GreatDay g) => g.start.year == year)
        .firstOrNull
        ?.start;

    test('are on the days that were announced', () {
      expect(of('ugadi', 2027), DateTime(2027, 4, 7));
      expect(of('diwali', 2024), DateTime(2024, 10, 31));
      expect(of('diwali', 2027), DateTime(2027, 10, 29));
      expect(of('maha-shivaratri', 2027), DateTime(2027, 3, 6));
      expect(of('sankranti', 2026), DateTime(2026, 1, 15));
      expect(of('ganesh-chaturthi', 2023), DateTime(2023, 9, 18));
      expect(of('bonalu', 2025), DateTime(2025, 7, 21));
      expect(of('bathukamma', 2020), DateTime(2020, 10, 17));
      expect(of('eid-al-fitr', 2025), DateTime(2025, 3, 31));
      expect(of('eid-al-fitr', 2027), DateTime(2027, 3, 10));
      expect(of('easter', 2038), DateTime(2038, 4, 25));
      expect(of('onam', 2018), DateTime(2018, 8, 25));
      expect(of('vishu', 2026), DateTime(2026, 4, 15));
    });

    test('A river, with the last time before and the next one', () {
      final GreatDay godavari =
          facts.greatDay('pushkaralu-godavari-2027')!;
      expect(godavari.start, DateTime(2027, 6, 26));
      expect(godavari.end, DateTime(2027, 7, 7));
      expect(godavari.isOfficial, isTrue);
      expect(godavari.last!.year, 2015);
      expect(godavari.everyYears, 12);
      final GreatDay krishna = facts.greatDay('pushkaralu-krishna-2028')!;
      expect(krishna.isExact, isFalse);
      expect(krishna.isOfficial, isFalse);
      expect(krishna.start, DateTime(2028, 7));
      expect(krishna.end, DateTime(2028, 7, 31));
      for (final String river in <String>[
        'ganga', 'narmada', 'saraswati', 'yamuna', 'godavari', 'krishna', //
        'kaveri', 'bhima', 'pushkaravahini', 'tungabhadra', 'sindhu',
        'pranahita',
      ]) {
        expect(facts.series('pushkaralu-$river').length, greaterThan(1),
            reason: river);
      }
    });

    test('Kumbh Mela at four places', () {
      final GreatDay haridwar = facts.greatDay('kumbh-haridwar-2027')!;
      expect(haridwar.start, DateTime(2027, 1, 14));
      expect(haridwar.end, DateTime(2027, 4, 20));
      expect(haridwar.last!.year, 2016);
      expect(facts.greatDay('kumbh-nashik-2027')!.start, DateTime(2027, 8, 2));
      expect(facts.greatDay('kumbh-ujjain-2028')!.start, DateTime(2028, 3, 27));
      final GreatDay full = facts.greatDay('kumbh-haridwar-2033')!;
      expect(full.last!.year, 2021);
      expect((full.start, full.end),
          (DateTime(2033), DateTime(2033, 12, 31)));
    });

    test('What is not exact ends with its month or year', () {
      for (final TimedDay t in file.days) {
        final GreatDay g = t.day;
        if (g.isExact) continue;
        expect(g.start.day, 1, reason: g.id);
        expect(
            g.end,
            anyOf(DateTime(g.start.year, g.start.month + 1, 0),
                DateTime(g.start.year, 12, 31)),
            reason: g.id);
      }
    });

    test('Only what nobody has to announce is official far ahead', () {
      for (final TimedDay t in file.days) {
        final GreatDay g = t.day;
        if (g.start.year < 2029 || !g.isOfficial) continue;
        expect(
            g.kind != FactKind.festival ||
                const <String>{
                  'christmas', 'easter', 'good-friday', 'mothers-day', //
                  'fathers-day', 'friendship-day', 'hanukkah',
                  'parsi-new-year', 'lunar-new-year',
                }.contains(g.series),
            isTrue,
            reason: g.id);
      }
      expect(facts.greatDay('christmas-2035')!.isOfficial, isTrue);
      expect(facts.greatDay('eclipse-sun-20340320')!.isOfficial, isTrue);
      expect(facts.greatDay('eid-al-fitr-2027')!.isOfficial, isFalse);
    });

    test('are by date, not over, and of the kinds and groups chosen', () {
      final List<GreatDay> all =
          facts.greatDays(drawnDay, DateTime(2027, 12, 31));
      expect(all.length, greaterThan(60));
      DateTime before = DateTime(2000);
      for (final GreatDay g in all) {
        expect((g.end ?? g.start).isBefore(drawnDay), isFalse, reason: g.id);
        expect(g.start.isBefore(before), isFalse);
        before = g.start;
      }
      expect(
          facts.greatDays(DateTime(2027, 7), DateTime(2027, 7, 2)).map(
              (GreatDay g) => g.id),
          contains('pushkaralu-godavari-2027'));
      final List<GreatDay> kannada = facts.greatDays(
          drawnDay, DateTime(2027, 12, 31),
          choice: const FactChoice(
              kinds: <FactKind>{FactKind.festival},
              groups: <FestivalGroup>{FestivalGroup.kannada}));
      expect(kannada.map((GreatDay g) => g.series), contains('ugadi'));
      expect(kannada.map((GreatDay g) => g.series), isNot(contains('onam')));
      expect(
          facts.on(DateTime(2027, 4, 7),
              choice: const FactChoice(kinds: <FactKind>{})),
          isEmpty);
    });

    test('A festival belongs to all of its groups', () {
      final List<GreatDay> days =
          facts.greatDays(DateTime(2027), DateTime(2027, 12, 31));
      Set<String> of(FestivalGroup group) => <String>{
            for (final GreatDay day in days)
              if (day.groups.contains(group)) day.series,
          };
      expect(of(FestivalGroup.kannada), containsAll(<String>[
        'ugadi', 'varalakshmi-vratam', 'pushkaralu-godavari', 'karnataka-day', //
      ]));
      expect(of(FestivalGroup.marathi), containsAll(<String>[
        'gudi-padwa', 'kumbh-nashik', 'bhai-dooj', 'anant-chaturdashi', //
      ]));
    });

    test('Search finds the next of each', () {
      expect(facts.search('ugadi').days.single.start, DateTime(2027, 4, 7));
      expect(facts.search('godavari').days.single.id,
          'pushkaralu-godavari-2027');
      expect(facts.search('kalam').facts.map((DayFact f) => f.title),
          contains('A. P. J. Abdul Kalam'));
      expect(facts.search('dvorak').facts.single.title, contains('Dvořák'));
      expect(facts.search(' ').days, isEmpty);
    });

    test('Search takes other names, other orders and other spellings', () {
      List<String> found(String words) => <String>[
            for (final GreatDay g in facts.search(words).days) g.id,
          ];
      // The one that begins in 15 days, and not that of 2037.
      for (final String words in <String>['Kumbh Mela', 'kumbh', 'Mela kumb']) {
        expect(found(words).take(4), <String>[
          'kumbh-haridwar-2027',
          'kumbh-nashik-2027',
          'kumbh-ujjain-2028',
          'kumbh-prayagraj-2031',
        ]);
      }
      for (final String words in <String>[
        'solar eclipse', 'Surya Grahan', 'eclipse of the sun', 'eclipse sun', //
      ]) {
        expect(found(words), contains('eclipse-sun-20270802'), reason: words);
        expect(found(words).where((String id) => id.contains('moon')), isEmpty);
      }
      expect(found('chandra grahan').first, startsWith('eclipse-moon'));
      expect(facts.search('lunar eclipse').days.first.text,
          contains('Seen from India'));
      for (final (String words, String series) in const <(String, String)>[
        ('deepavali', 'diwali'),
        ('Dussehra', 'dasara'),
        ('makar sankranthi', 'sankranti'),
        ('ramzan', 'ramadan'),
        ('bakrid', 'eid-al-adha'),
        ('eid ul-fitr', 'eid-al-fitr'),
        ('shivratri', 'maha-shivaratri'),
        ('vinayaka chaviti', 'ganesh-chaturthi'),
      ]) {
        expect(found(words).map((String id) => id.replaceAll(RegExp(r'-\d+$'), '')),
            contains(series), reason: words);
      }
      expect(found('maha kumbh').first, 'kumbh-haridwar-2027');
      expect(found('diwali 2027'), contains('diwali-2027'));
      expect(found('Diwali 2028'), contains('diwali-2028'));
      expect(found('godavari 2027'), <String>['pushkaralu-godavari-2027']);
      // Not everybody of whom a text has "and" in it.
      final int all = facts.all(FactKind.person).length;
      final SearchWords ann = SearchWords('Ann');
      expect(
          facts.all(FactKind.person).where(
              (DayFact f) => ann.isIn('${f.title} ${f.text}')).length,
          lessThan(all ~/ 20));
      expect(found('pushkaram').first, 'pushkaralu-godavari-2027');
      expect(found('qwerty'), isEmpty);
      for (final String words in <String>[
        'APJ Abdul Kalam', 'a.p.j. abdul', 'kalam abdul', 'abdulkalam', //
      ]) {
        expect(facts.search(words).facts.map((DayFact f) => f.title),
            contains('A. P. J. Abdul Kalam'), reason: words);
      }
      final DayFact pi = facts.search('pi day').facts.first;
      expect((pi.title, pi.day!.month, pi.day!.day), ('Pi Day', 3, 14));
      expect(
          facts.search('chandrayaan').facts.every((DayFact f) =>
              f.day != null && f.day!.year == f.year),
          isTrue);
    });
  });

  group('Ids', () {
    // A card with a scene is chosen by these words.
    const List<String> words = <String>[
      'eclipse', 'full', 'moon', 'meteor', 'shooting', 'solstice', 'ugadi', //
      'pushkar',
    ];

    test('have the words for a scene only where they belong', () {
      for (final FactKind kind in FactKind.values) {
        for (final DayFact f in facts.all(kind)) {
          if (f.id == 'first-moon-landing') continue;
          expect(words.where(f.id.contains), isEmpty, reason: f.id);
        }
      }
      for (final TimedDay t in file.days) {
        final Set<String> found =
            words.where(t.day.id.contains).toSet();
        final bool isRight = switch (t.day.series) {
          'ugadi' => found.length == 1,
          final String s when s.startsWith('pushkaralu-') =>
            found.length == 1,
          'eclipse-sun' || 'eclipse-sun-ring' || 'eclipse-sun-part' =>
            found.length == 1,
          'eclipse-moon' || 'eclipse-moon-part' => found.length == 2,
          'solstice-june' || 'solstice-december' => found.length == 1,
          final String s when s.startsWith('meteors-') => found.length == 1,
          _ => found.isEmpty,
        };
        expect(isRight, isTrue, reason: t.day.id);
      }
    });

    test('are all different on every day, and the Moon begins its own', () {
      for (int i = 0; i < 3000; i++) {
        final List<DayFact> on = facts.on(DateTime(2020, 1, 1 + i),
            begin: DateTime(2010, 6, 15));
        expect(on.map((DayFact f) => f.id).toSet().length, on.length);
        expect(on.where((DayFact f) => f.id.startsWith('moon')).length, 1);
      }
    });
  });

  test('The star comes to a card on one day in six to ten', () {
    int count = 0;
    int days = 0;
    for (DateTime day = DateTime(2000);
        day.year < 2041;
        day = DateTime(day.year, day.month, day.day + 1)) {
      days++;
      if (facts.on(day).any((DayFact f) => f.weight == 3)) count++;
    }
    // ignore: avoid_print
    print('A star on one day in ${(days / count).toStringAsFixed(1)}');
    expect(days / count, inInclusiveRange(6, 10));
  });

  test('What is said is short, whole and has a picture', () {
    void check(String title, String text, String picture) {
      expect(title.length, lessThan(70), reason: title);
      expect(text.length, inInclusiveRange(8, 190), reason: text);
      expect(text, matches(RegExp(r'[.!?]$')), reason: text);
      expect(text, isNot(contains('  ')));
      expect(File('assets/fluent/$picture.webp').existsSync(), isTrue,
          reason: picture);
      expect(fluentNames.values, contains(picture));
    }

    for (int i = 0; i < 366 * 4; i++) {
      for (final DayFact f in facts.on(DateTime(2024, 1, 1 + i),
          begin: DateTime(2014, 2, 3))) {
        check(f.title, f.text, f.picture);
      }
    }
    for (final TimedDay t in file.days) {
      check(t.day.name, t.day.text, t.day.picture);
    }
  });

  test('A day is answered in a few milliseconds', () {
    final Stopwatch watch = Stopwatch()..start();
    for (int i = 0; i < 1000; i++) {
      facts.on(DateTime(2027, 1, 1 + i), begin: DateTime(1990, 5, 17));
    }
    // ignore: avoid_print
    print('${watch.elapsedMicroseconds / 1000} microseconds for a day');
    expect(watch.elapsedMilliseconds / 1000, lessThan(3));
  });

  test('The Moon is as astronomy-engine has it, to one percent', () {
    final Map<String, dynamic> known = jsonDecode(
        File('test/features/special/moon_known.json').readAsStringSync())
        as Map<String, dynamic>;
    double worst = 0;
    for (final MapEntry<String, dynamic> e in known.entries) {
      final MoonNight moon = moonOfNight(DateTime.parse(e.key));
      final List<dynamic> right = e.value as List<dynamic>;
      final double off = (moon.lit - (right[0] as num)).abs();
      if (off > worst) worst = off;
      expect(off, lessThan(0.01), reason: e.key);
      if (moon.lit > 0.01 && moon.lit < 0.99) {
        expect(moon.isWaxing, right[1] == 1, reason: e.key);
      }
    }
    // ignore: avoid_print
    print('Off by at most $worst in ${known.length} nights');
    expect(fullMoonsBetween(DateTime(1967, 1, 5), drawnDay), 742);
    // One full Moon in every round.
    int full = 0;
    for (int i = 0; i < 2953; i++) {
      if (moonOfNight(DateTime(2020, 1, 1 + i)).name == 'Full Moon') full++;
    }
    expect(full, 100);
  });

  group('A file that is not right', () {
    Uint8List changed(void Function(Map<String, dynamic> json) change) {
      final Map<String, dynamic> json =
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      change(json);
      return utf8.encode(jsonEncode(json));
    }

    void refused(void Function(Map<String, dynamic> json) change) => expect(
        () => FactsFile.read(changed(change)), throwsA(isA<FormatException>()));

    test('is refused as a whole', () {
      expect(() => FactsFile.read(Uint8List(0)), throwsFormatException);
      expect(() => FactsFile.read(utf8.encode('[]')), throwsFormatException);
      expect(() => FactsFile.read(utf8.encode('{"form":1,"version":0}')),
          throwsFormatException);
      expect(() => FactsFile.read(Uint8List.sublistView(bytes, 0, 9000)),
          throwsFormatException);
      expect(() => FactsFile.read(Uint8List(FactsFile.maxBytes + 1)),
          throwsFormatException);
      expect(() => FactsFile.read(Uint8List.fromList(<int>[0xFF, 0xFE])),
          throwsFormatException);
      refused((Map<String, dynamic> j) => j['form'] = 2);
      refused((Map<String, dynamic> j) => j['version'] = 'new');
      refused((Map<String, dynamic> j) => j.remove('stars'));
      refused((Map<String, dynamic> j) => j['people'] = <dynamic>[]);
      refused((Map<String, dynamic> j) => j['people'][3][1] = 19990231);
      refused((Map<String, dynamic> j) => j['people'][3][2] = 'a' * 500);
      refused((Map<String, dynamic> j) =>
          j['people'][3][2] = 'See https://example.com');
      refused((Map<String, dynamic> j) => j['people'][3][2] = '<b>bold</b>');
      refused((Map<String, dynamic> j) => j['people'][3][2] = 'back\u202Ewards');
      refused((Map<String, dynamic> j) => j['people'][3][5] = 'javascript:x');
      refused((Map<String, dynamic> j) => j['history'][0][4] = 9);
      refused((Map<String, dynamic> j) => j['series'][0][0] = '../up');
      refused((Map<String, dynamic> j) =>
          j['series'][0][11] = <int>[20270407, 20260319]);
      refused((Map<String, dynamic> j) => j['events'][0][3] = 20991231);
      refused((Map<String, dynamic> j) => j['suns'][0] = 5);
      refused((Map<String, dynamic> j) => j['year'][0][0] = 1332);
    });

    test('A picture and a group of a later version do no harm', () {
      final FactsFile later =
          FactsFile.read(changed((Map<String, dynamic> j) {
        j['series'][0][3] = 'telugu martian';
        j['series'][0][4] = '../../secret';
      }));
      final GreatDay ugadi = later.byId['ugadi-2027']!;
      expect(ugadi.picture, 'sparkles');
      expect(ugadi.group, FestivalGroup.telugu);
    });
  });
}
