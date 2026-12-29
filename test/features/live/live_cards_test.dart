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

  test('the phone gets what it is tested with', () {
    final List<LiveCard> all = cards(event(<String, dynamic>{
      'liveNotification': true,
      'recurrence': 'once',
      'date': '2026-12-29',
      'notes': '\n Table at seven \nBring a coat',
      'checklist': <String>['Cake', 'Candles'],
      'checklistDone': <String>['Cake'],
    }));
    expect(
        jsonDecode(jsonEncode(<String, dynamic>{
          'cards': <dynamic>[for (final LiveCard card in all) card.toJson()],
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

  test('after the day, the ordinary one has the next date', () {
    final EventModel weekly = event(<String, dynamic>{
      'date': '2026-12-01',
      'recurrence': 'weekly',
      'liveNotification': true,
    });
    final List<LiveCard> all = cards(weekly);
    expect(all.first.rests[today]!.text, 'Tuesday 5 January 2027');
    expect(all.last.rests[DateTime(2027, 1, 5)]!.text,
        'Tuesday 12 January 2027');
    expect(all.last.rests, hasLength(8));
    expect(cards(event(<String, dynamic>{})).single.rests, isEmpty);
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
    expect(sent, isNot(contains('Mum')));
    expect(sent, isNot(contains('Secret')));
    expect(sent, contains('"hidden":true'));
  });
}
