import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/facts_engine.dart';
import 'package:event_counter/features/special/facts_file.dart';
import 'package:event_counter/features/widgets/kinds/month_widget.dart';
import 'package:event_counter/features/widgets/kinds/special_widget.dart';
import 'package:event_counter/features/widgets/kinds/wait_widget.dart';
import 'package:event_counter/features/widgets/widget_choices.dart';
import 'package:event_counter/features/widgets/widget_kind.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' as fake show event;

/// The widgets about days: what the user waits for, the month, and something
/// special today. DayWidgetsTest.kt tests Android with the same example.
void main() {
  final DateTime today = DateTime(2026, 12, 30);
  final FileFacts real = FileFacts(
      FactsFile.read(File('assets/facts/facts.json').readAsBytesSync()),
      now: () => today);

  EventModel event(String id, String title, DateTime date,
          {String emoji = '🎉',
          EventRecurrence recurrence = EventRecurrence.once}) =>
      fake.event(id, title: title).copyWith(
          date: date,
          emoji: emoji,
          recurrence: recurrence,
          createdAt: DateTime(2026, 12),
          updatedAt: DateTime(2026, 12));

  final EventModel wedding =
      event('wedding', 'Our wedding', DateTime(2024, 4, 7), emoji: '💍');
  final EventModel mum = event('mum', "Mum's birthday", DateTime(1966, 1, 5),
      emoji: '🎂', recurrence: EventRecurrence.yearly);
  final EventModel dentist =
      event('dentist', 'Dentist', DateTime(2026, 12, 31), emoji: '🦷');
  final EventModel over =
      event('over', 'Party', DateTime(2026, 12, 4), emoji: '🎈');
  final EventModel old =
      event('old', 'Marathon', DateTime(2026, 5, 1), emoji: '🏆');
  final EventModel loss = event(
      'loss', 'Grandpa passed away', DateTime(2024, 1, 8),
      recurrence: EventRecurrence.yearly);
  final EventModel reminder =
      event('#care:nails', "Cut Bruno's nails", DateTime(2027, 1, 16));

  WidgetInput input(List<List<String>> choices,
          {DayFacts? facts,
          FactChoice choice = const FactChoice(),
          List<EventModel> events = const <EventModel>[],
          bool isLocked = false}) =>
      WidgetInput(
        today: today,
        isLocked: isLocked,
        scheme: null,
        events: events,
        placed: <PlacedWidget>[
          for (final List<String> choice in choices)
            (kind: 'x', choice: choice),
        ],
        read: <T>(ProviderListenable<T> provider) {
          final Object asked = provider;
          return switch (asked) {
            _ when asked == dayFactsProvider => facts ?? real,
            _ when asked == factChoiceProvider => choice,
            _ when asked == remindersAheadProvider => <EventModel>[reminder],
            _ => throw StateError('Not listened to: $asked'),
          } as T;
        },
      );
  const List<List<String>> automatic = <List<String>>[<String>[]];

  Map<String, dynamic> daysOf(Object? board) =>
      ((jsonDecode(jsonEncode(board)) as Map<String, dynamic>)['days']
          as Map<String, dynamic>);
  Object? of(WidgetBoard? board, String id) =>
      (board!['of']! as Map<String, Object?>)[id];

  /// What Android takes for [day].
  Map<String, dynamic> on(Object? board, String day) {
    final Map<String, dynamic> days = daysOf(board);
    return days[days.keys.lastWhere((String key) => key.compareTo(day) <= 0)]
        as Map<String, dynamic>;
  }

  test('Android is tested with what is sent', () {
    final File file = File('test/features/widgets/day_boards.json');
    final Map<String, Object?> all = <String, Object?>{
      'wait': waitBoard(input(<List<String>>[
        <String>['pushkaralu-godavari'],
        <String>['kumbh-haridwar'],
      ])),
      'month': monthBoard(
          input(automatic, events: <EventModel>[wedding, mum, dentist, over])),
    };
    if (Platform.environment['WRITE'] == '1') {
      file.writeAsStringSync(
          '${const JsonEncoder.withIndent(' ').convert(all)}\n');
    }
    expect(jsonDecode(jsonEncode(all)), jsonDecode(file.readAsStringSync()));
  });

  group('What you wait for', () {
    test('a chosen one, and then its next time', () {
      final WidgetBoard? board =
          waitBoard(input(<List<String>>[<String>['ugadi'], <String>['gone']]));
      expect((board!['of']! as Map<String, Object?>).keys, <String>['ugadi']);
      final Object? ugadi = of(board, 'ugadi');
      final Map<String, dynamic> first = on(ugadi, '2026-12-29');
      expect(first['t'], 'Ugadi');
      expect(first['d'], '2027-04-07');
      expect(on(ugadi, '2027-04-07')['d'], '2027-04-07');
      expect(on(ugadi, '2027-04-08')['d'], '2028-03-27');
    });

    test('one of several days stays to its end, and an unknown day is a year', () {
      final Object? river = of(
          waitBoard(input(<List<String>>[<String>['pushkaralu-godavari']])),
          'pushkaralu-godavari');
      expect(on(river, '2027-07-07')['e'], '2027-07-07');
      final Map<String, dynamic> later = on(river, '2027-07-08');
      expect(later['y'], '2039');
      expect(later, isNot(contains('x')));
    });

    test('the last known one is over, and says so', () {
      final Object? board = of(
          waitBoard(input(<List<String>>[<String>['once']],
              facts: _One(<GreatDay>[_great('once', DateTime(2027, 1, 2))]))),
          'once');
      expect(on(board, '2027-01-02')['d'], '2027-01-02');
      expect(on(board, '2027-01-03'), <String, Object?>{'over': true});
      final Object? past = of(
          waitBoard(input(<List<String>>[<String>['once']],
              facts: _One(<GreatDay>[_great('once', DateTime(2026, 1, 2))]))),
          'once');
      expect(on(past, '2026-12-30'), <String, Object?>{'over': true});
    });

    test('by itself it takes the great ones, one after the other', () {
      final Object? board = of(waitBoard(input(automatic)), 'auto');
      expect(on(board, '2026-12-30')['t'], "New Year's Day");
      expect(on(board, '2027-01-02')['t'], 'Haridwar, Ardh Kumbh');
      // It lasts for months. Others come meanwhile.
      expect(on(board, '2027-01-15')['t'], 'Sankranti');
      final List<Object?> names = <Object?>[
        for (final Object? day in daysOf(board).values) (day! as Map<String, dynamic>)['t'],
      ];
      expect(names, containsAll(<String>['Ugadi', 'Diwali', 'Christmas']));
      expect(names, isNot(contains('Orionids')));
      expect(jsonEncode(board).length, lessThan(12000));
      // Before there is a widget, a few are enough.
      final Object? ahead =
          of(waitBoard(input(const <List<String>>[])), 'auto');
      expect(daysOf(ahead).length, lessThan(daysOf(board).length));
      expect(daysOf(ahead), isNotEmpty);
    });

    test('it leaves out what the user does not want to know', () {
      final Object? board = of(
          waitBoard(input(automatic,
              choice: const FactChoice(
                  kinds: <FactKind>{FactKind.festival},
                  groups: <FestivalGroup>{FestivalGroup.sikh}))),
          'auto');
      expect(on(board, '2026-12-30')['t'], 'Guru Nanak Jayanti');
      expect(
          on(
              of(
                  waitBoard(input(automatic,
                      choice: const FactChoice(kinds: <FactKind>{}))),
                  'auto'),
              '2026-12-30'),
          isEmpty);
    });

    test('while the app is locked only the days are left', () {
      final WidgetBoard? board = waitBoard(
          input(<List<String>>[<String>[], <String>['ugadi']], isLocked: true));
      for (final String id in <String>['auto', 'ugadi']) {
        for (final Object? day in daysOf(of(board, id)).values) {
          expect(<String>['d', 'e', 'y', 'w'],
              containsAll((day! as Map<String, dynamic>).keys));
        }
      }
    });

    test('nothing is sent before the facts are read', () {
      expect(waitBoard(input(automatic, facts: const NoFacts())), isNull);
      expect(specialBoard(input(automatic, facts: const NoFacts())), isNull);
      const Set<WidgetChoiceList> lists = <WidgetChoiceList>{
        WidgetChoiceList.great,
      };
      // Or what is chosen would seem to be gone.
      expect(
          widgetChoices(input(automatic, facts: const NoFacts()), lists), isEmpty);
      final List<Object?> great =
          widgetChoices(input(automatic), lists)['great']! as List<Object?>;
      final Map<String, Object?> ugadi = great
          .cast<Map<String, Object?>>()
          .singleWhere((Map<String, Object?> row) => row['i'] == 'ugadi');
      expect((ugadi['w']! as Map<String, Object?>)['d'], '2027-04-07');
    });
  });

  group('Something special today', () {
    test('there is one for every day, in short words', () {
      final Map<String, dynamic> days = daysOf(specialBoard(input(automatic)));
      expect(days, hasLength(121));
      expect(days.keys.first, '2026-12-29');
      String? before;
      for (final MapEntry<String, dynamic> e in days.entries) {
        final Map<String, dynamic> fact = e.value as Map<String, dynamic>;
        expect(fact['t'], isNotEmpty);
        expect(fluentNames.values, contains(fact['p']), reason: e.key);
        // It is about the day, and not about an event on it.
        expect(fact['t'], isNot(startsWith('You share')));
        expect(fact['t'], isNot(startsWith('It falls')));
        // The Kumbh Mela goes on for months.
        expect(fact['t'], isNot(before), reason: e.key);
        before = fact['t'] as String;
      }
      expect(jsonEncode(days).length, lessThan(40000));
      expect(daysOf(specialBoard(input(const <List<String>>[]))),
          hasLength(15));
    });

    test('the most special one of a day, and its page', () {
      final Map<String, Object?> ugadi =
          specialOf(real, const FactChoice(), DateTime(2027, 4, 7));
      expect(ugadi['h'], 'Today');
      expect(ugadi['t'], 'Ugadi');
      expect(ugadi['g'], 'ugadi-2027');
      final Map<String, Object?> kalam =
          specialOf(real, const FactChoice(), DateTime(2027, 10, 15));
      expect(kalam['h'], 'Born on this day');
      expect(kalam['t'], 'A. P. J. Abdul Kalam');
      expect(kalam, isNot(contains('g')));
    });

    test('only what the user wants to know', () {
      Map<String, Object?> only(DateTime day, Set<FactKind> kinds) =>
          specialOf(real, FactChoice(kinds: kinds), day);
      expect(
          only(DateTime(2027, 10, 15), <FactKind>{FactKind.sky})['h'],
          'In the sky');
      // On most days there is no festival: then the next one.
      final Map<String, Object?> next =
          only(DateTime(2027, 5, 1), <FactKind>{FactKind.festival});
      expect(next['h'], 'Next');
      expect(next['t'], 'Akshaya Tritiya');
      expect(only(DateTime(2027, 5, 1), <FactKind>{}), <String, Object?>{
        'h': 'Today', 't': 'Saturday 1 May', 'p': 'calendar', //
      });
      expect(only(DateTime(2028, 2, 29), <FactKind>{FactKind.fancy})['t'],
          '29 February');
    });

    test('on the day of a death there is no feast', () {
      final EventModel sad = loss.copyWith(date: DateTime(2020, 1, 15));
      final Map<String, dynamic> days =
          daysOf(specialBoard(input(automatic, events: <EventModel>[sad])));
      expect((days['2027-01-14'] as Map<String, dynamic>)['g'], isNotNull);
      expect((days['2027-01-15'] as Map<String, dynamic>)['h'], 'In the sky');
      expect(jsonEncode(days), isNot(contains('Grandpa')));
      expect(
          specialOf(real, const FactChoice(kinds: <FactKind>{FactKind.person}),
              DateTime(2027, 1, 15),
              isCalm: true)['t'],
          'Friday 15 January');
    });
  });

  group('The month', () {
    List<Map<String, Object?>> marksOf(WidgetBoard board) =>
        (board['marks']! as List<Object?>).cast<Map<String, Object?>>();
    List<Object?> idsOf(WidgetBoard board) => <Object?>[
          for (final Map<String, Object?> mark in marksOf(board)) mark['i'],
        ];

    test('events of this month and later, milestones and reminders', () {
      final WidgetBoard board = monthBoard(input(automatic,
          events: <EventModel>[wedding, mum, dentist, over, old, loss]));
      expect(
          idsOf(board),
          containsAll(<String>[
            'over', 'dentist', 'mum', 'loss', '#care:nails', //
            'wedding#milestone:1000 days',
          ]));
      expect(idsOf(board), isNot(contains('old')));
      // Nobody waits for a round number of days since then.
      expect(
          idsOf(board).where((Object? id) => '$id'.startsWith('loss#')), isEmpty);
      final Map<String, Object?> thousand = marksOf(board).singleWhere(
          (Map<String, Object?> mark) =>
              mark['i'] == 'wedding#milestone:1000 days');
      expect(thousand['d'], '2027-01-02');
      expect(thousand['t'], '1000 days: Our wedding');
    });

    test('while the app is locked no name is left', () {
      final WidgetBoard board = monthBoard(
          input(automatic, events: <EventModel>[wedding, mum], isLocked: true));
      expect(idsOf(board), contains('mum'));
      expect(jsonEncode(board), isNot(contains('Mum')));
      for (final Map<String, Object?> mark in marksOf(board)) {
        expect(mark.keys, unorderedEquals(<String>['i', 'd', 'r', 'n']));
      }
    });

    test('of very many it knows only the next weeks', () {
      final WidgetBoard board = monthBoard(input(automatic, events: <EventModel>[
        for (int i = 0; i < 400; i++)
          event('e$i', 'Appointment number $i',
              DateTime(2026, 12, 30 + (399 - i) ~/ 2)),
      ]));
      expect(marksOf(board), hasLength(220));
      expect(board['end'], '2027-04-17');
      // All of the days up to then.
      expect(
          marksOf(board)
              .where((Map<String, Object?> mark) => mark['d'] == '2027-04-17'),
          hasLength(2));
      expect(jsonEncode(board).length, lessThan(50000));
    });
  });
}

GreatDay _great(String series, DateTime start) => GreatDay(
    id: '$series-${start.year}',
    series: series,
    name: series,
    start: start,
    text: '',
    picture: 'sparkles',
    kind: FactKind.festival);

/// Knows only [days]. All else is not asked for.
class _One implements DayFacts {
  _One(this.days);
  final List<GreatDay> days;

  @override
  List<GreatDay> series(String series) => days;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
