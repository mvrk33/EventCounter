import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/special/moon_phase.dart';
import 'package:event_counter/features/widgets/kinds/moon_widget.dart';
import 'package:event_counter/features/widgets/widget_choices.dart';
import 'package:event_counter/features/widgets/widget_kind.dart';
import 'package:event_counter/features/widgets/widget_kinds.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' show event;

void main() {
  final Map<String, dynamic> example =
      jsonDecode(File('test/features/widgets/widget_boards.json')
          .readAsStringSync()) as Map<String, dynamic>;
  final DateTime today = DateTime.parse(example['today'] as String);

  WidgetInput input(
          {List<PlacedWidget> placed = const <PlacedWidget>[],
          List<EventModel> events = const <EventModel>[],
          bool isLocked = false,
          DateTime? on}) =>
      WidgetInput(
        today: on ?? today,
        isLocked: isLocked,
        scheme: null,
        events: events,
        placed: placed,
        read: <T>(_) => throw StateError('Nothing to read here'),
      );
  WidgetKind kind(String name,
          {bool isAlwaysSent = false,
          bool isReady = true,
          required WidgetBoard? Function(WidgetInput) board}) =>
      WidgetKind(
          name: name,
          title: name,
          text: '',
          picture: '',
          color: 0,
          isAlwaysSent: isAlwaysSent,
          isReady: isReady,
          board: board);

  test('Android has the same kinds, and only what is built is offered', () {
    const String main = 'android/app/src/main';
    final String kotlin = File('$main/kotlin/com/mvrk/event_counter/'
            'WidgetKinds.kt')
        .readAsStringSync();
    expect(
        RegExp(r'^ {4}[A-Z]+\("([a-z]+)", ', multiLine: true)
            .allMatches(kotlin)
            .map((RegExpMatch m) => m[1]),
        unorderedEquals(<String>[
          for (final WidgetKind kind in widgetKinds) kind.name,
        ]));
    for (final WidgetKind kind in widgetKinds) {
      final String words =
          File('$main/res/values/widget_${kind.name}.xml').readAsStringSync();
      expect(words, contains('_ready">${kind.isReady}</bool>'),
          reason: kind.name);
      expect(File('$main/res/xml/widget_${kind.name}_info.xml').readAsStringSync(),
          kind.choices == null
              ? isNot(contains('android:configure'))
              : contains('WidgetChoiceActivity'));
    }
    for (final WidgetKind kind in <WidgetKind>[...widgetKinds, ...olderWidgets]) {
      expect(fluentNames.values, contains(kind.picture));
    }
  });

  test('the Moon is what Android is tested with', () {
    final Map<String, dynamic> sent =
        jsonDecode(jsonEncode(moonBoard(input()))) as Map<String, dynamic>;
    final Map<String, dynamic> expected = (example['boards']
        as Map<String, dynamic>)['moon'] as Map<String, dynamic>;
    final Map<String, dynamic> days = sent['days'] as Map<String, dynamic>;
    for (final MapEntry<String, dynamic> day
        in (expected['days'] as Map<String, dynamic>).entries) {
      expect(days[day.key], day.value);
    }
    // From yesterday on, for whoever travels west.
    expect(days, hasLength(401));
    expect(days, contains('2026-12-29'));
    expect(sent['end'], days.keys.reduce((String a, String b) => a.compareTo(b) > 0 ? a : b));
    expect(jsonEncode(sent).length, lessThan(45000));
  });

  test('every night names the next full Moon', () {
    final Map<String, Object?> days =
        moonBoard(input())['days']! as Map<String, Object?>;
    for (final MapEntry<String, Object?> e in days.entries) {
      final DateTime day = DateTime.parse(e.key);
      final Map<String, Object?> night = e.value! as Map<String, Object?>;
      final DateTime full = <DateTime>[
        for (int i = 1; i < 32; i++) DateTime(day.year, day.month, day.day + i),
      ].firstWhere((DateTime d) => moonOfNight(d).name == 'Full Moon');
      expect(night['next'], endsWith(' ${full.day} ${<String>[
        'January', 'February', 'March', 'April', 'May', 'June', 'July', //
        'August', 'September', 'October', 'November', 'December',
      ][full.month - 1]}'));
      expect((night['name']! as String).length, lessThan(16));
      expect((night['next']! as String).startsWith('Full again'),
          night['name'] == 'Full Moon');
    }
  });

  test('a board names only the days on which something changes', () {
    expect(
        boardOfDays(<DateTime, Map<String, Object?>>{
          DateTime(2026, 12, 30): <String, Object?>{'a': 1},
          DateTime(2027, 1, 2): <String, Object?>{'a': 2},
        }, end: DateTime(2027, 2, 1)),
        <String, Object?>{
          'days': <String, Object?>{
            '2026-12-30': <String, Object?>{'a': 1},
            '2027-01-02': <String, Object?>{'a': 2},
          },
          'end': '2027-02-01',
        });
  });

  test('nothing is worked out for widgets that are not there', () {
    final List<String> asked = <String>[];
    WidgetBoard? board(WidgetInput input) {
      asked.add('${input.chosen.toList()} ${input.hasAutomatic}');
      return <String, Object?>{'x': 1};
    }

    final Map<String, WidgetBoard?> boards = widgetBoards(
      <WidgetKind>[
        kind('there', board: board),
        kind('missing', board: board),
        kind('always', isAlwaysSent: true, board: board),
        kind('unready', isAlwaysSent: true, isReady: false, board: board),
        kind('broken', isAlwaysSent: true, board: (_) => throw StateError('x')),
        kind('waiting', isAlwaysSent: true, board: (_) => null),
      ],
      placed: const <PlacedWidget>[
        (kind: 'there', choice: <String>['a']),
        (kind: 'there', choice: <String>['a', 'b']),
        (kind: 'there', choice: <String>[]),
      ],
      input: (List<PlacedWidget> own) => input(placed: own),
    );
    expect(asked, <String>['[a, b] true', '[] false']);
    // Null keeps what Android has.
    expect(boards, <String, Object?>{
      'there': <String, Object?>{'x': 1},
      'always': <String, Object?>{'x': 1},
      'broken': null,
      'waiting': null,
    });
  });

  test('events to choose from, and none while the app is locked', () {
    final List<EventModel> events = <EventModel>[
      event('past', title: 'Marathon')
          .copyWith(date: DateTime(2026, 5, 1), emoji: '🏆'),
      event('trip', title: 'Goa')
          .copyWith(date: DateTime(2027, 1, 2), emoji: '✈️'),
    ];
    const Set<WidgetChoiceList> lists = <WidgetChoiceList>{
      WidgetChoiceList.event,
    };
    expect(
        jsonDecode(jsonEncode(widgetChoices(input(events: events), lists))),
        (example['boards'] as Map<String, dynamic>)['choices']);
    expect(widgetChoices(input(events: events, isLocked: true), lists),
        <String, Object?>{'event': isEmpty});
  });
}
