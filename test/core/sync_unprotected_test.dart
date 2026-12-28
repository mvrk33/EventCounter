import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import 'fake_devices.dart';

/// With end-to-end encryption, whoever has only the password of the account must
/// not be able to add or change anything.
void main() {
  useFakeDevices();

  DocumentReference<Map<String, dynamic>> doc(String id,
          {String collection = 'events'}) =>
      cloud.doc('users/user-1/$collection/$id');

  Future<Map<String, dynamic>?> read(String id,
          {String collection = 'events'}) async =>
      (await doc(id, collection: collection).get()).data();

  Future<void> syncAll(List<Device> devices, {int rounds = 2}) async {
    for (int round = 0; round < rounds; round++) {
      for (final Device d in devices) {
        expect(await d.sync.synchronize(), isTrue);
      }
    }
  }

  /// A device with an event, a habit and a reminder in an encrypted account.
  Future<Device> encryptedDevice() async {
    final Device d = await newDevice();
    await d.sync.syncEvent(event('e1'));
    await d.sync.syncHabit(habit('h1'));
    await d.sync.syncCare(careTask('t1'));
    await settle();
    expect(await d.sync.enableEncryption(passphrase), isTrue);
    return d;
  }

  Future<Device> unlocked() async {
    final Device d = await newDevice();
    expect(await d.sync.unlockEncryption(passphrase), UnlockResult.success);
    expect(await d.sync.synchronize(), isTrue);
    return d;
  }

  /// What somebody can write who has the password: items that are encrypted only
  /// with the key made from the account ID, taken from an account without a
  /// passphrase but with the same ID.
  Future<Map<String, Map<String, dynamic>>> forge(DateTime at) async {
    final FakeCloud real = cloud;
    cloud = FakeCloud();
    try {
      final Device d = await newDevice();
      final EventModel e =
          event('e1', title: 'Forged').copyWith(updatedAt: at);
      await d.sync.syncEvent(e);
      await d.sync.syncEvent(e.copyWith(id: 'new'));
      await d.sync.syncHabit(habit('h1', checkIns: <DateTime>[DateTime.now()])
          .copyWith(title: 'Forged', updatedAt: at));
      final CareTask t = careTask('t1', title: 'Forged')
          .copyWith(editedAt: at, updatedAt: at);
      await d.sync.syncCare(t);
      await d.sync.syncCare(t.copyWith(id: 'new'));
      await settle();
      return <String, Map<String, dynamic>>{
        for (final String id in <String>['e1', 'new', 'care~t1', 'care~new'])
          'events/$id': (await read(id))!,
        'habits/h1': (await read('h1', collection: 'habits'))!,
      };
    } finally {
      cloud = real;
    }
  }

  void expectUntouched(Device d) {
    expect(d.events.keys, <String>['e1']);
    expect(d.events.get('e1')!.title, 'Secret party');
    expect(d.habits.get('h1')!.title, 'Read');
    expect(d.habits.get('h1')!.checkIns, isEmpty);
    expect(d.care.keys, <String>['t1']);
    expect(d.care.get('t1')!.title, 'Pills');
  }

  for (final (String name, Duration after) in <(String, Duration)>[
    ('newer', const Duration(minutes: 5)),
    ('older', const Duration(minutes: -5)),
  ]) {
    for (final bool isPlain in <bool>[false, true]) {
      test(
          'forged items that are $name${isPlain ? ' and readable' : ''} '
          'add and change nothing', () async {
        final Device a = await encryptedDevice();
        final Device b = await unlocked();
        final DateTime at = DateTime.now().add(after);
        final Map<String, Map<String, dynamic>> forged = await forge(at);
        for (final MapEntry<String, Map<String, dynamic>> f in forged.entries) {
          await cloud.doc('users/user-1/${f.key}').set(isPlain
              ? <String, dynamic>{
                  ...f.key.startsWith('habits')
                      ? habit('h1').copyWith(title: 'Forged').toJson()
                      : f.key.contains('care')
                          ? careTask('x', title: 'Forged').toJson()
                          : event('x', title: 'Forged').toJson(),
                  'id': f.value['id'],
                  'updatedAt': f.value['updatedAt'],
                }
              : f.value);
        }
        await syncAll(<Device>[a, b]);
        expectUntouched(a);
        expectUntouched(b);
        expect(a.sync.unprotectedCount, after.isNegative ? 2 : 5);
        // Left as they are where nothing newer is here.
        expect((await read('new'))!['encVersion'], isPlain ? null : 2);
        expect((await read('care~new'))!['encVersion'], isPlain ? null : 2);
        expect((await read('e1'))!['encVersion'],
            after.isNegative ? 3 : (isPlain ? null : 2));

        // Also not with an upload of one item, or through a new phone.
        await a.sync.syncHabit(a.habits.get('h1')!);
        await settle();
        await a.sync.synchronize();
        expect(a.habits.get('h1')!.checkIns, isEmpty);
        final Device c = await unlocked();
        expect(c.events.values.map((EventModel e) => e.title),
            isNot(contains('Forged')));
        expect(c.care.values.map((CareTask t) => t.title),
            isNot(contains('Forged')));
        await syncAll(<Device>[c, a, b]);
        expectUntouched(a);
        expectUntouched(b);
      });
    }
  }

  test('a number that only looks like another version does not help', () async {
    final Device a = await encryptedDevice();
    final Map<String, Map<String, dynamic>> forged =
        await forge(DateTime.now().add(const Duration(minutes: 1)));
    for (final Object version in <Object>[2.5, 0, -1, 1, 4]) {
      await doc('e1').set(<String, dynamic>{
        ...forged['events/e1']!,
        'encVersion': version,
      });
      await a.sync.synchronize();
      expect(a.events.get('e1')!.title, 'Secret party', reason: '$version');
    }
  });

  test('a forged item does not undo a deletion', () async {
    final Device a = await encryptedDevice();
    final Map<String, Map<String, dynamic>> forged =
        await forge(DateTime.now().add(const Duration(minutes: 1)));
    a.connectivity.online = false;
    await a.sync.deleteEvent('e1');
    await settle();
    a.connectivity.online = true;
    await doc('e1').set(forged['events/e1']!);
    await syncAll(<Device>[a]);
    expect(a.events.isEmpty, isTrue);
    expect((a.meta.get('deleted_events') as Map<dynamic, dynamic>).keys,
        <String>['e1']);
  });

  group('honest items without the key', () {
    test('come in from a phone that still has them', () async {
      final Device a = await newDevice();
      await a.sync.syncCare(careTask('t1'));
      await settle();
      final Device old = await oldDevice();
      expect(await old.sync.enableEncryption(passphrase), isTrue);
      expect((await read('care~t1'))!['encVersion'], 2);

      final Device b = await unlocked();
      expect(b.care.isEmpty, isTrue);
      expect(b.sync.unprotectedCount, 1);

      expect(await a.sync.synchronize(), isFalse);
      await a.sync.unlockEncryption(passphrase);
      await syncAll(<Device>[a, b]);
      expect(b.care.keys, <String>['t1']);
      expect(b.sync.unprotectedCount, 0);
      expect((await read('care~t1'))!['encVersion'], 3);
    });

    Future<Device> leftBehind() async {
      final Device a = await newDevice();
      await a.sync.syncCare(careTask('t1'));
      await settle();
      final Device old = await oldDevice();
      await old.sync.enableEncryption(passphrase);
      return unlocked();
    }

    test('can be taken by the user when no phone has them any more', () async {
      final Device b = await leftBehind();
      expect(b.sync.unprotectedCount, 1);
      expect(await b.sync.takeUnprotectedItems(), isTrue);
      expect(b.care.keys, <String>['t1']);
      expect(b.sync.unprotectedCount, 0);
      expect((await read('care~t1'))!['encVersion'], 3);
      // That was once.
      final Map<String, Map<String, dynamic>> forged =
          await forge(DateTime.now().add(const Duration(minutes: 1)));
      await doc('care~t1').set(forged['events/care~t1']!);
      await b.sync.synchronize();
      expect(b.care.get('t1')!.title, 'Pills');
    });

    test('come in when encryption is turned off', () async {
      final Device b = await leftBehind();
      expect(await b.sync.disableEncryption(), isTrue);
      expect(b.care.keys, <String>['t1']);
      expect(b.sync.unprotectedCount, 0);
    });

    test('are all encrypted although turning it on was interrupted', () async {
      final Device a = await newDevice();
      final Device b = await newDevice();
      await a.sync.syncEvent(event('old'));
      await a.sync.syncHabit(habit('old'));
      await settle();
      // It ignores them, so they are nowhere but in the cloud.
      await b.sync.startFresh();
      int left = 1;
      b.pin.beforeEach = () async {
        if (left-- <= 0) throw StateError('failure');
      };
      expect(await b.sync.enableEncryption(passphrase), isFalse);
      b.pin.beforeEach = null;
      b.restart();
      expect(b.sync.encryptionStatus, CloudEncryptionStatus.on);
      expect(await b.sync.synchronize(), isTrue);
      expect((await read('old'))!['encVersion'], 3);
      expect((await read('old', collection: 'habits'))!['encVersion'], 3);
      expect((b.meta.get('e2e_key_user-1') as Map<dynamic, dynamic>).keys,
          isNot(contains('converting')));
    });

    test('are encrypted again if turning it off was interrupted', () async {
      final Device a = await encryptedDevice();
      await a.sync.startFresh();
      int commits = 0;
      cloud.onTransaction = () => cloud.isDown = ++commits > 1;
      expect(await a.sync.disableEncryption(), isFalse);
      cloud.onTransaction = null;
      cloud.isDown = false;
      expect((await read('e1'))!['encVersion'], 2);
      expect(await a.sync.synchronize(), isTrue);
      expect((await read('e1'))!['encVersion'], 3);
      expect(a.sync.unprotectedCount, 0);
    });
  });

  test('ticks and edits still meet while encryption is on', () async {
    final Device a = await encryptedDevice();
    final Device b = await unlocked();
    final CareNotifier care = CareNotifier(
        box: b.care, syncService: b.sync, uuid: const Uuid());
    addTearDown(care.dispose);
    await care.done('t1', slot: '20260503');
    final HabitModel h = b.habits.get('h1')!;
    await b.sync.syncHabit(
        h.toggled(DateTime.now()).copyWith(updatedAt: DateTime.now()));
    await settle();
    await syncAll(<Device>[a, b]);
    expect(a.care.get('t1')!.handled.keys, <String>['20260503']);
    expect(a.habits.get('h1')!.checkIns.length, 1);
  });
}
