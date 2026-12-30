import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/folders/providers/folders_provider.dart';
import 'package:event_counter/features/looks/look_board.dart';
import 'package:event_counter/features/widgets/kinds/folder_widget.dart';
import 'package:event_counter/features/widgets/kinds/line_widget.dart';
import 'package:event_counter/features/widgets/widget_choices.dart';
import 'package:event_counter/features/widgets/widget_events.dart';
import 'package:event_counter/features/widgets/widget_kind.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' as fake show event;
import '../../core/fake_devices.dart' show careTask;

/// The widgets that show events: the line of milestones, a photo, three side by
/// side and a folder. WidgetEventTest.kt tests Android with the same example.
void main() {
  final DateTime today = DateTime(2026, 12, 30);

  EventModel event(String id, String title, DateTime date,
          {String emoji = '🎉',
          EventRecurrence recurrence = EventRecurrence.once,
          EventMode mode = EventMode.countdown,
          String category = 'Other',
          String? folder}) =>
      fake.event(id, title: title).copyWith(
          date: date,
          emoji: emoji,
          recurrence: recurrence,
          mode: mode,
          category: category,
          createdAt: DateTime(2026, 12),
          updatedAt: DateTime(2026, 12),
          folderId: () => folder);

  final EventModel wedding = event('wedding', 'Our wedding', DateTime(2024, 4, 7),
      emoji: '💍', recurrence: EventRecurrence.yearly, mode: EventMode.countup);
  final EventModel mum = event('mum', 'Mum', DateTime(1966, 1, 5),
      emoji: '🎂',
      recurrence: EventRecurrence.yearly,
      category: 'Birthday');
  final EventModel trip =
      event('trip', 'Goa trip', DateTime(2027, 3, 12), emoji: '✈️');
  final EventModel over =
      event('over', 'Marathon', DateTime(2026, 5, 1), emoji: '🏆');
  final EventModel loss = event('loss', 'Grandpa passed away', DateTime(2020, 1, 8),
      emoji: '🎂', recurrence: EventRecurrence.yearly);
  final List<EventModel> events = <EventModel>[wedding, trip, over, mum];

  WidgetInput input(List<List<String>> choices,
          {List<EventModel>? of,
          bool isLocked = false,
          List<Folder> folders = const <Folder>[]}) =>
      WidgetInput(
        today: today,
        isLocked: isLocked,
        scheme: null,
        events: of ?? events,
        placed: <PlacedWidget>[
          for (final List<String> choice in choices)
            (kind: 'x', choice: choice),
        ],
        read: <T>(ProviderListenable<T> provider) {
          final Object asked = provider;
          return switch (asked) {
            _ when asked == foldersProvider => folders,
            _ when asked == remindersAheadProvider => <EventModel>[
                event('#care:nails', 'Cut nails', DateTime(2027, 1, 3)),
                event('#care:other', 'Water plants', DateTime(2027, 1, 3)),
              ],
            _ when asked == careOfFolderProvider('a') => <DatedCare>[
                (task: careTask('nails'), status: const CareStatus(CareState.upcoming)),
              ],
            _ => <DatedCare>[],
          } as T;
        },
      );

  Map<String, dynamic> sent(WidgetBoard board) =>
      jsonDecode(jsonEncode(board)) as Map<String, dynamic>;
  List<Object?> idsOf(Object? list) => <Object?>[
        for (final Object? e in list! as List<Object?>)
          (e! as Map<String, Object?>)['i'],
      ];

  test('Android is tested with what is sent', () {
    final File file = File('test/features/widgets/event_boards.json');
    final Map<String, Object?> all = <String, Object?>{
      'three': eventsBoard(input(<List<String>>[<String>[], <String>['over']])),
      'line': lineBoard(input(<List<String>>[<String>['wedding']])),
    };
    if (Platform.environment['WRITE'] == '1') {
      file.writeAsStringSync(
          '${const JsonEncoder.withIndent(' ').convert(all)}\n');
    }
    expect(sent(all), jsonDecode(file.readAsStringSync()));
  });

  test('only what was chosen, and what comes next if one moves on', () {
    final WidgetBoard chosen =
        eventsBoard(input(<List<String>>[<String>['over', 'deleted']]));
    expect((chosen['of']! as Map<String, Object?>).keys, <String>['over']);
    expect(chosen, isNot(contains('next')));
    final WidgetBoard next = eventsBoard(input(<List<String>>[<String>[]]));
    expect(next['of'], isEmpty);
    expect(idsOf(next['next']), <String>['mum', 'trip', 'wedding']);
  });

  test('each event is counted as the user wants it', () {
    addTearDown(() => DateHelpers.countInOf = const <String, CountIn>{});
    DateHelpers.countInOf = const <String, CountIn>{
      'mum': CountIn.months,
      'trip': CountIn.exact,
    };
    final WidgetInput all = input(const <List<String>>[]);
    expect(widgetEvent(mum, all)['n'], 'months');
    expect(widgetEvent(trip, all)['n'], 'years');
    expect(widgetEvent(over, all)['n'], 'days');
    expect(widgetEvent(wedding, all)['up'], isTrue);
    expect(widgetEvent(mum, all), isNot(contains('up')));
  });

  test('while the app is locked, there are days and nothing else', () {
    final Folder folder = _folder('a', 'Family');
    final WidgetInput locked = input(
        <List<String>>[<String>[], <String>['wedding'], <String>['a']],
        isLocked: true, folders: <Folder>[folder]);
    for (final WidgetBoard board in <WidgetBoard>[
      eventsBoard(locked),
      lineBoard(locked),
      folderBoard(locked),
      widgetChoices(locked, <WidgetChoiceList>{
        WidgetChoiceList.event,
        WidgetChoiceList.folder,
      }),
    ]) {
      final String text = jsonEncode(board);
      for (final String word in <String>[
        'Our', 'Mum', 'Goa', 'Family', 'birthday_cake', '"c"', '"p"', '"t"', //
      ]) {
        expect(text, isNot(contains(word)));
      }
    }
  });

  group('the line', () {
    test('changes on the right days, as if worked out for each', () {
      final DateTime end = DateTime(2030);
      for (final EventModel e in <EventModel>[
        wedding,
        loss,
        event('old', 'We married', DateTime(1994, 2, 3)),
        event('ten', 'Moved in', DateTime(2017, 3, 1)),
        event('soon', 'Our wedding', DateTime(2027, 2, 3)),
        event('none', 'Dentist', DateTime(2027, 2, 3)),
      ]) {
        final List<(DateTime, List<Milestone>)> lines = linesOf(e, today, end);
        int at = 0;
        for (DateTime day = today;
            !day.isAfter(end);
            day = DateTime(day.year, day.month, day.day + 1)) {
          while (at + 1 < lines.length && !lines[at + 1].$1.isAfter(day)) {
            at++;
          }
          expect(lines[at].$2, timelineOf(e, day, before: 2, after: 4),
              reason: '${e.title} on $day');
        }
        expect(lines.length, lessThan(80));
      }
    });

    test('moves on to the event whose milestone is next', () {
      final EventModel run =
          event('run', 'Started running', DateTime(2026, 9, 25));
      final Map<String, dynamic> board = sent(lineBoard(input(
          <List<String>>[<String>[]],
          of: <EventModel>[wedding, run, loss, trip])));
      final Map<String, dynamic> auto =
          (board['of'] as Map<String, dynamic>)['auto'] as Map<String, dynamic>;
      final Map<String, dynamic> days = auto['days'] as Map<String, dynamic>;
      String on(String day) {
        final String key = days.keys
            .where((String k) => k.compareTo(day) <= 0)
            .reduce((String a, String b) => a.compareTo(b) > 0 ? a : b);
        return (days[key] as Map<String, dynamic>)['e'] as String;
      }

      // 1000 days on 2 January, 100 days on the next.
      expect(on('2026-12-30'), 'wedding');
      expect(on('2027-01-02'), 'wedding');
      expect(on('2027-01-03'), 'run');
      expect(on('2027-01-04'), 'wedding');
      expect((board['events'] as Map<String, dynamic>).keys,
          unorderedEquals(<String>['wedding', 'run']));
      expect(auto['end'], '2028-02-02');
    });

    test('is empty without one, and small with many', () {
      final Map<String, dynamic> none = sent(lineBoard(
          input(<List<String>>[<String>[]], of: <EventModel>[loss, trip])));
      expect(((none['of'] as Map<String, dynamic>)['auto']
              as Map<String, dynamic>)['days'],
          <String, dynamic>{
            '2026-12-29': <String, dynamic>{},
            '2026-12-30': <String, dynamic>{},
          });
      final String many = jsonEncode(lineBoard(input(<List<String>>[
        <String>[],
      ], of: <EventModel>[
        for (int i = 0; i < 300; i++)
          event('id-of-an-event-$i', 'Started $i', DateTime(2020, 1, 1 + i * 5)),
      ])));
      expect(many.length, lessThan(90000));
    });

    test('of a death has no days and is marked as calm', () {
      final Map<String, dynamic> board =
          sent(lineBoard(input(<List<String>>[<String>['loss']],
              of: <EventModel>[loss])));
      expect(jsonEncode(board['of']), isNot(contains(' days')));
      expect(((board['events'] as Map<String, dynamic>)['loss']
          as Map<String, dynamic>)['q'], isTrue);
    });
  });

  test('a folder has what is ahead in it', () {
    final List<Folder> folders = <Folder>[
      _folder('b', 'Birthdays', categories: <String>['Birthday']),
      _folder('a', 'Travel'),
    ];
    final WidgetInput all = input(
        <List<String>>[<String>[], <String>['a'], <String>['deleted']],
        folders: folders,
        of: <EventModel>[
          mum,
          trip.copyWith(folderId: () => 'a'),
          over.copyWith(folderId: () => 'a'),
          wedding,
        ]);
    final Map<String, Object?> of =
        folderBoard(all)['of']! as Map<String, Object?>;
    expect(of.keys, unorderedEquals(<String>['a', 'auto']));
    final Map<String, Object?> auto = of['auto']! as Map<String, Object?>;
    expect(auto['i'], 'b');
    expect(auto['t'], 'Birthdays');
    expect(idsOf(auto['next']), <String>['mum']);
    expect(idsOf((of['a']! as Map<String, Object?>)['next']),
        <String>['#care:nails', 'trip']);
    expect(folderBoard(input(<List<String>>[<String>[]]))['of'], isEmpty);
    // Enough to draw it before the app has run again.
    final Map<String, Object?> choice = (widgetChoices(all, <WidgetChoiceList>{
      WidgetChoiceList.folder,
    })['folder']! as List<Object?>)
        .first! as Map<String, Object?>;
    expect((choice['w']! as Map<String, Object?>)['t'], 'Birthdays');
  });
}

Folder _folder(String id, String name,
        {List<String> categories = const <String>[]}) =>
    Folder(
      id: id,
      name: name,
      emoji: '🎂',
      color: 0xFFE91E63,
      kindName: 'own',
      categories: categories,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
