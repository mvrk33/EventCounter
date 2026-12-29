import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

/// Items that something is wrong with, or that a newer version has saved.
void main() {
  useFakeDevices();

  Future<Device> device() async {
    final Device d = await newDevice(isQuick: true);
    await d.sync.markRestoreScreenCompleted();
    return d;
  }

  EventModel large(String id, int size) =>
      event(id, title: 'Diary').copyWith(notes: 'x' * size);

  test('an item that is too large for the cloud does not stop the others',
      () async {
    final Device a = await device();
    a.connectivity.online = false;
    await a.sync.syncEvent(event('e1'));
    await a.sync.syncEvent(large('e2', 900 * 1024));
    await a.sync.syncEvent(event('e3'));
    await a.sync.syncHabit(habit('h1'));
    await settle();
    a.connectivity.online = true;

    // It is not said to be backed up.
    expect(await a.sync.synchronize(), isFalse);
    expect(a.sync.tooLargeTitle, 'Diary');
    expect(a.sync.mayHaveUnsyncedItems, isTrue);
    final Device b = await device();
    expect(b.events.keys, <String>['e1', 'e3']);
    expect(b.habits.keys, <String>['h1']);

    // Encryption can still be turned on and off.
    await a.sync.enableEncryption(passphrase);
    expect((await cloudEvent('e1'))['encVersion'], 3);
    expect(await a.sync.disableEncryption(), isTrue);
    expect((await cloudEvent('e1'))['encVersion'], 2);

    await a.sync.syncEvent(a.events.get('e2')!
        .copyWith(notes: 'Short', updatedAt: DateTime.now()));
    await settle();
    expect(await a.sync.synchronize(), isTrue);
    expect(a.sync.tooLargeTitle, isNull);
    expect(a.meta.get('pending_sync'), isFalse);
    await b.sync.synchronize();
    expect(b.events.get('e2')!.notes, 'Short');
  });

  test('many large items are uploaded in several parts', () async {
    final Device a = await device();
    await a.sync.importEvents(<EventModel>[
      for (int i = 0; i < 20; i++) large('e$i', 600 * 1024),
    ]);
    expect(await a.sync.synchronize(), isTrue);
    expect((await device()).events.length, 20);
  });

  test('an event that cannot be read does not stop the others', () async {
    final Device a = await device();
    await a.sync.syncEvent(event('e1'));
    await settle();
    await cloud.doc('users/user-1/events/odd').set(<String, dynamic>{
      'id': 'odd',
      'title': 'Odd',
      'color': 'red',
      'updatedAt': Timestamp.now(),
    });
    final Device b = await device();
    expect(b.events.keys, <String>['e1']);
    await b.sync.syncEvent(event('e2'));
    await settle();
    expect(await b.sync.synchronize(), isTrue);
    expect((await cloudEvent('odd'))['title'], 'Odd');
  });

  test('a file with an impossible time does not stop every sync', () async {
    final Device a = await device();
    await a.sync.importEvents(<EventModel>[
      EventModel.fromJson(<String, dynamic>{
        ...event('e1').toJson(),
        'updatedAt': '0000-00-00T00:00:00.000Z',
      }),
    ]);
    expect(await a.sync.synchronize(), isTrue);
    expect((await device()).events.keys, <String>['e1']);
  });

  test('what a newer version has added to an item is kept', () async {
    final Device a = await device();
    await a.sync.importEvents(<EventModel>[
      EventModel.fromJson(<String, dynamic>{
        ...event('e1').toJson(),
        'place': <String, dynamic>{'name': 'Rome'},
      }),
    ]);
    await a.sync.importHabits(<HabitModel>[
      HabitModel.fromJson(<String, dynamic>{
        ...habit('h1').toJson(),
        'goal': 3,
      }),
    ]);
    expect(await a.sync.synchronize(), isTrue);

    final Device b = await device();
    await b.sync.syncEvent(b.events.get('e1')!
        .copyWith(title: 'Edited', updatedAt: DateTime.now()));
    await b.sync.syncHabit(b.habits.get('h1')!
        .toggled(DateTime.now())
        .copyWith(updatedAt: DateTime.now()));
    await settle();
    final Device c = await device();
    expect(c.events.get('e1')!.title, 'Edited');
    expect(c.events.get('e1')!.toJson()['place'], <String, dynamic>{
      'name': 'Rome',
    });
    expect(c.habits.get('h1')!.checkIns, hasLength(1));
    expect(c.habits.get('h1')!.toJson()['goal'], 3);
  });
}
