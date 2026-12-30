import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/live/live_cards.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' show folder;

void main() {
  final DateTime today = DateTime(2026, 12, 29);

  EventModel event(Map<String, dynamic> fields) =>
      EventModel.fromMap(<String, dynamic>{
        'id': 'a',
        'title': "Mum's birthday",
        'date': '1960-12-29',
        'createdAt': '1970-01-01',
        'recurrence': 'yearly',
        'emoji': '🎂',
        ...fields,
      });

  List<LiveCard> cards(EventModel event,
          {bool isLocked = false,
          DateTime? on,
          List<Folder> folders = const <Folder>[]}) =>
      liveCards(
        events: <EventModel>[event],
        folders: folders,
        today: on ?? today,
        isAppLocked: isLocked,
        oldNotification: (_) => 500001,
      );

  LiveKeep keep(EventModel event, {bool isLocked = false}) => liveKeeps(
        events: <EventModel>[event],
        today: today,
        isAppLocked: isLocked,
        notification: (_) => 500001,
      ).single;

  test('the phone gets what it is tested with', () {
    final EventModel birthday = event(<String, dynamic>{
      'liveNotification': true,
      'notes': '\n Table at seven \nBring a coat',
      'checklist': <String>['Cake', 'Candles'],
      'checklistDone': <String>['Cake'],
    });
    expect(
        jsonDecode(jsonEncode(<String, dynamic>{
          'cards': <dynamic>[cards(birthday).first.toJson()],
          'keeps': <dynamic>[keep(birthday).toJson()],
        })),
        jsonDecode(
            File('test/features/live/live_cards.json').readAsStringSync()));
  });

  test('only what is today can be kept in view', () {
    expect(liveTitle(event(<String, dynamic>{}), today),
        "Today: Mum's birthday");
    expect(liveTitle(event(<String, dynamic>{}), DateTime(2026, 12, 28)), null);
    expect(cards(event(<String, dynamic>{'date': '1960-12-30'})), isEmpty);
    final LiveCard card = cards(event(<String, dynamic>{})).single;
    expect(card.startsItself, isFalse);
    expect(card.days, <DateTime>[today]);
  });

  test('a milestone counts as well, but does not start by itself', () {
    final EventModel wedding = event(<String, dynamic>{
      'title': 'Wedding',
      'date': '2024-04-04',
      'createdAt': '2024-05-01',
      'recurrence': 'once',
      'liveNotification': true,
    });
    final DateTime milestone = DateTime(2024, 4, 4 + 1000);
    expect(liveTitle(wedding, milestone), 'Wedding: 1000 days today');
    final LiveCard card = cards(wedding, on: milestone).single;
    expect(card.startsItself, isFalse);
    expect(liveTitle(wedding, DateTime(2026, 4, 4)), 'Wedding: 2 years today');
  });

  String kind(LiveCard card) => card.startsItself ? 'auto' : 'asked';

  test('those that start by themselves are planned ahead', () {
    List<String> days(String recurrence, String date) => <String>[
          for (final LiveCard card in cards(event(<String, dynamic>{
            'recurrence': recurrence,
            'date': date,
            'liveNotification': true,
          }))) ...<String>[
            kind(card),
            for (final dynamic day in card.toJson()['days'] as List<dynamic>)
              day as String,
          ],
        ];
    expect(days('yearly', '1960-12-29'),
        <String>['auto', '2026-12-29', 'auto', '2027-12-29', '2028-12-29']);
    expect(days('monthly', '2026-01-31'),
        <String>['auto', '2026-12-31', '2027-01-31', '2027-02-28']);
    expect(days('weekly', '2026-12-30'), hasLength(9));
    expect(days('once', '2027-03-01'), <String>['auto', '2027-03-01']);
    expect(days('once', '2026-12-28'), isEmpty);
  });

  test('the large words say what the day is', () {
    String? head(Map<String, dynamic> fields, [DateTime? day]) =>
        liveHead(event(fields), day ?? today);
    const Map<String, dynamic> wedding = <String, dynamic>{
      'title': 'Our wedding',
      'date': '2024-04-04',
      'createdAt': '2025-05-01',
      'emoji': '💍',
    };
    expect(head(<String, dynamic>{}), 'Turns 66');
    expect(head(<String, dynamic>{'createdAt': '1960-12-29'}), null);
    expect(head(wedding, DateTime(2027, 4, 4)), '3 years');
    expect(head(wedding, DateTime(2024, 4, 4 + 1000)), '1000 days');
    expect(
        head(<String, dynamic>{
          'title': 'Goa trip',
          'date': '2026-12-29',
          'recurrence': 'once',
        }),
        null);
    // Nobody turns 66 after a death.
    expect(head(<String, dynamic>{'title': "Dad's heavenly birthday"}), null);
    expect(head(<String, dynamic>{'title': "Dad's death anniversary"}),
        '66 years');
  });

  test('it looks as the card in the app, and calm if there is no joy', () {
    final LiveCard wedding = cards(
        event(<String, dynamic>{
          'title': 'Our wedding',
          'date': '2024-04-04',
          'createdAt': '2024-05-01',
          'recurrence': 'once',
          'emoji': '💍',
        }),
        on: DateTime(2024, 4, 4 + 1000)).single;
    expect(wedding.isMilestone, isTrue);
    expect(wedding.look!.color, 0xA92440);
    expect(wedding.look!.picture, 'ring');
    expect(wedding.look!.scene, 'love');
    final LiveCard death =
        cards(event(<String, dynamic>{'title': "Dad's death anniversary"}))
            .single;
    expect(death.look!.isQuiet, isTrue);
    expect(death.look!.picture, 'candle');
    expect(death.look!.beside, '');
    expect(death.isMilestone, isFalse);
  });

  test('the ordinary one knows its next dates, or since when', () {
    List<Object?> of(Map<String, dynamic> fields) {
      final Map<String, dynamic> sent = keep(event(<String, dynamic>{
        'liveNotification': true,
        ...fields,
      })).toJson();
      final List<dynamic> dates = sent['dates'] as List<dynamic>;
      return <Object?>[
        dates.firstOrNull, dates.length, sent['from'], sent['since'], //
      ];
    }

    expect(of(<String, dynamic>{'recurrence': 'weekly', 'date': '2026-12-01'}),
        <Object?>['2026-12-29', 27, '2026-12-22', null]);
    expect(of(<String, dynamic>{'recurrence': 'monthly', 'date': '2026-01-31'}),
        <Object?>['2026-12-31', 13, '2026-12-01', null]);
    expect(
        of(<String, dynamic>{
          'recurrence': 'once',
          'date': '2027-03-01',
          'createdAt': '2026-12-01',
        }),
        <Object?>['2027-03-01', 1, '2026-12-01', '2027-03-01']);
    expect(of(<String, dynamic>{'recurrence': 'once', 'date': '2026-12-01'}),
        <Object?>[null, 0, null, '2026-12-01']);
    // Counts up from the first date, as in the app.
    expect(of(<String, dynamic>{'mode': 'countup'}),
        <Object?>[null, 0, null, '1960-12-29']);
  });

  test('only those that are to stay have an ordinary one', () {
    expect(
        liveKeeps(
          events: <EventModel>[event(<String, dynamic>{})],
          today: today,
          isAppLocked: false,
          notification: (_) => 1,
        ),
        isEmpty);
  });

  test('without a checklist it names the folder if there are no notes', () {
    final Folder family = folder('f', name: 'Family');
    expect(
        cards(event(<String, dynamic>{'folderId': 'f'}),
            folders: <Folder>[family]).single.detail,
        'Family');
    expect(
        cards(event(<String, dynamic>{'notes': '🎂' * 200})).single.detail,
        '${'🎂' * 99}…');
  });

  test('while the app is locked no names leave it', () {
    final String sent = jsonEncode(<dynamic>[
      for (final LiveCard card in cards(
        event(<String, dynamic>{
          'liveNotification': true,
          'notes': 'Secret',
          'folderId': 'f',
          'checklist': <String>['Secret'],
        }),
        isLocked: true,
        folders: <Folder>[folder('f', name: 'Secret')],
      ))
        card.toJson(),
    ]);
    expect(sent, isNot(contains('look')));
    expect(sent, isNot(contains('Turns')));
    final String kept = jsonEncode(keep(
            event(<String, dynamic>{
              'liveNotification': true,
              'checklist': <String>['Secret'],
            }),
            isLocked: true)
        .toJson());
    expect(kept, isNot(anyOf(contains('Mum'), contains('Secret'))));
    expect(kept, isNot(contains('look')));
    expect(sent, isNot(contains('Mum')));
    expect(sent, isNot(contains('Secret')));
    expect(sent, contains('"hidden":true'));
  });
}
