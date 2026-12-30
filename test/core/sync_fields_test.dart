import 'dart:math';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_devices.dart';

/// Two phones that change different parts of the same event.
void main() {
  useFakeDevices();

  Future<Device> device() async {
    final Device d = await newDevice(isQuick: true);
    await d.sync.markRestoreScreenCompleted();
    return d;
  }

  /// Two phones with the same event.
  Future<(Device, Device)> phones() async {
    final Device a = await device();
    await a.sync.syncEvent(event('e1', title: 'Trip')
        .copyWith(checklist: <String>['Passport', 'Tickets', 'Bag']));
    await settle();
    return (a, await device());
  }

  /// Also makes sure that the next change has a later time.
  Future<void> change(
      Device d, EventModel Function(EventModel) edit) async {
    await Future<void>.delayed(const Duration(milliseconds: 3));
    await d.sync.syncEvent(
        edit(d.events.get('e1')!).copyWith(updatedAt: DateTime.now()));
    await settle();
  }

  EventModel Function(EventModel) tick(String item) =>
      (EventModel e) => e.copyWith(checklistDone: <String>[
            for (final String other in e.checklistDone)
              if (other != item) other,
            if (!e.checklistDone.contains(item)) item,
          ]);
  EventModel Function(EventModel) name(String title) =>
      (EventModel e) => e.copyWith(title: title);
  EventModel pin(EventModel e) => e.copyWith(isPinned: !e.isPinned);

  /// Closes and opens the app, as what it remembers must not be lost.
  Future<void> goOnline(Device d) async {
    d.connectivity.online = true;
    d.restart();
    expect(await d.sync.synchronize(), isTrue);
  }

  /// Until every phone has what the others did.
  Future<EventModel> meet(List<Device> all) async {
    for (final Device d in <Device>[...all, ...all]) {
      await goOnline(d);
    }
    final EventModel first = all.first.events.get('e1')!;
    for (final Device d in <Device>[...all, await device()]) {
      final EventModel here = d.events.get('e1')!;
      expect(here.updatedAt.millisecondsSinceEpoch,
          first.updatedAt.millisecondsSinceEpoch);
      expect(here.toJson()..remove('updatedAt'),
          first.toJson()..remove('updatedAt'));
      expect(d.meta.get('pending_sync'), isNot(isTrue));
    }
    return first;
  }

  for (final bool aIsFirst in <bool>[true, false]) {
    test('keep both, if the one ${aIsFirst ? 'before' : 'after'} is sent first',
        () async {
      final (Device a, Device b) = await phones();
      a.connectivity.online = b.connectivity.online = false;
      await change(a, tick('Passport'));
      await change(a, name('Trip to Rome'));
      await change(b, tick('Tickets'));
      await change(b, pin);
      final EventModel e =
          await meet(aIsFirst ? <Device>[a, b] : <Device>[b, a]);
      expect(e.title, 'Trip to Rome');
      expect(e.isPinned, isTrue);
      expect(e.checklistDone.toSet(), <String>{'Passport', 'Tickets'});
    });
  }

  test('go by the later one where both changed the same', () async {
    for (final bool aIsFirst in <bool>[true, false]) {
      useCloud();
      final (Device a, Device b) = await phones();
      a.connectivity.online = b.connectivity.online = false;
      await change(a, (EventModel e) => e.copyWith(title: 'A', notes: 'Note'));
      await change(b, name('B'));
      final EventModel e =
          await meet(aIsFirst ? <Device>[a, b] : <Device>[b, a]);
      expect(e.title, 'B');
      expect(e.notes, 'Note');
    }
  });

  test('also keep both if a phone changes something during the upload',
      () async {
    final (Device a, Device b) = await phones();
    a.connectivity.online = false;
    await change(a, name('Trip to Rome'));
    await change(b, tick('Tickets'));
    a.connectivity.online = true;
    // This takes back what is being uploaded.
    a.pin.whileEncrypting('Rome', () => a.sync.syncEvent(
        name('Trip')(a.events.get('e1')!).copyWith(updatedAt: DateTime.now())));
    await a.sync.synchronize();
    await settle();
    final EventModel e = await meet(<Device>[a, b]);
    expect(e.title, 'Trip');
    expect(e.checklistDone, <String>['Tickets']);
  });

  test('do not bring back what was undone after it was sent', () async {
    final (Device a, Device b) = await phones();
    await change(a, pin);
    a.connectivity.online = false;
    await b.sync.synchronize();
    await change(b, tick('Bag'));
    await change(a, pin);
    expect((await meet(<Device>[a, b])).checklistDone, <String>['Bag']);
    expect(a.events.get('e1')!.isPinned, isFalse);
  });

  test('a change that arrived without an answer is this phone\'s own',
      () async {
    final (Device a, _) = await phones();
    a.connectivity.online = false;
    await change(a, pin);
    final Map<dynamic, dynamic> before =
        Map<dynamic, dynamic>.of(a.meta.toMap());
    a.connectivity.online = true;
    await a.sync.synchronize();
    a.connectivity.online = false;
    await a.meta.deleteAll(a.meta.keys.toList());
    await a.meta.putAll(before);
    await change(a, pin);
    expect((await meet(<Device>[a])).isPinned, isFalse);
  });

  test('a phone that has 1.4.3 takes part', () async {
    final (Device a, _) = await phones();
    await change(a, (EventModel e) => e.copyWith(folderId: () => 'trips'));
    final Device old = await oldDevice(isQuick: true);
    await old.sync.markRestoreScreenCompleted();
    a.connectivity.online = false;
    await change(a, tick('Passport'));
    await Future<void>.delayed(const Duration(milliseconds: 3));
    await old.sync.syncEvent(old.events
        .get('e1')!
        .copyWith(title: 'Old phone', updatedAt: DateTime.now()));
    await settle();
    await goOnline(a);
    await goOnline(old);
    await goOnline(a);
    for (final Device d in <Device>[a, old]) {
      expect(d.events.get('e1')!.title, 'Old phone');
      expect(d.events.get('e1')!.checklistDone, <String>['Passport']);
    }
    expect(a.events.get('e1')!.folderId, 'trips');
  });

  test('a phone that has 1.4.3 takes no choice for a leap day or a milestone',
      () async {
    final (Device a, Device b) = await phones();
    EventModel choose(EventModel e) => withMilestoneReminder(
            e.withLeapDay(inMarch: true),
            (label: '1000 days', day: DateTime(2030)),
            false);
    await change(a, choose);
    await b.sync.synchronize();
    final Device old = await oldDevice(isQuick: true);
    await old.sync.markRestoreScreenCompleted();
    Future<void> renameThere(String title) async {
      await old.sync.syncEvent(old.events
          .get('e1')!
          .copyWith(title: title, updatedAt: DateTime.now()));
      await settle();
    }

    await renameThere('Old phone');
    final EventModel first = await meet(<Device>[a, b]);
    expect(first.title, 'Old phone');
    expect(first.other,
        <String, dynamic>{'leapDay': 'march', 'remind:1000 days': false});

    // Also if something was changed here at the same time.
    await goOnline(old);
    a.connectivity.online = false;
    await change(a, pin);
    await Future<void>.delayed(const Duration(milliseconds: 3));
    await renameThere('Old phone again');
    final EventModel second = await meet(<Device>[a, b]);
    expect((second.title, second.isPinned), ('Old phone again', true));
    expect(second.other, first.other);
  });

  test('what a newer version has added is changed there and kept here',
      () async {
    final (Device a, Device b) = await phones();
    EventModel Function(EventModel) go(String place) =>
        (EventModel e) => e.copyWith(other: <String, dynamic>{'place': place});
    await change(a, go('Rome'));
    await b.sync.synchronize();
    a.connectivity.online = b.connectivity.online = false;
    await change(a, go('Oslo'));
    await change(b, name('Renamed'));
    final EventModel e = await meet(<Device>[a, b]);
    expect(e.title, 'Renamed');
    expect(e.other, <String, dynamic>{'place': 'Oslo'});
  });

  test('with encryption, both are kept as well', () async {
    final (Device a, Device b) = await phones();
    expect(await a.sync.enableEncryption(passphrase), isTrue);
    await b.sync.synchronize();
    await b.sync.unlockEncryption(passphrase);
    await b.sync.synchronize();
    a.connectivity.online = b.connectivity.online = false;
    await change(a, name('Trip to Rome'));
    await change(b, tick('Tickets'));
    await goOnline(a);
    await goOnline(b);
    await goOnline(a);
    for (final Device d in <Device>[a, b]) {
      expect(d.events.get('e1')!.title, 'Trip to Rome');
      expect(d.events.get('e1')!.checklistDone, <String>['Tickets']);
    }
    expect((await cloudEvent('e1'))['encVersion'], 3);
  });

  test('an older version that fills a cleared backup changes nothing',
      () async {
    final (Device a, Device b) = await phones();
    b.connectivity.online = false;
    await change(a, name('New name'));
    expect(await a.sync.clearCloudBackup(), isTrue);
    a.connectivity.online = false;
    await change(a, tick('Bag'));
    await goOnline(b);
    await goOnline(a);
    final EventModel e = await meet(<Device>[a, b]);
    expect(e.title, 'New name');
    expect(e.checklistDone, <String>['Bag']);
  });

  test('nothing of the event is left once the items were removed', () async {
    final (Device a, _) = await phones();
    a.connectivity.online = false;
    await change(a, name('Private'));
    await a.sync.signOut(
        removeLocalItems: true, signOut: () async => a.auth.uid = null);
    expect('${a.meta.toMap()}', isNot(contains('Trip')));
    expect('${a.meta.toMap()}', isNot(contains('e1')));
  });

  /// Each phone changes other parts of one event, back and forth. So whatever it
  /// did last must be left in the end. To try more: --dart-define=SEEDS=500
  ///
  /// If answers get lost, nothing is changed back: once another phone has built on
  /// a change whose answer was lost, taking that back cannot be told from never
  /// having made it.
  for (final (String how, bool overlaps, bool fails) in <(String, bool, bool)>[
    ('', false, false),
    (' also during uploads', true, false),
    (' also if answers get lost', false, true),
  ]) {
    test('nobody undoes what another phone did,$how', () async {
      const int seeds = int.fromEnvironment('SEEDS', defaultValue: 25);
      const int first = int.fromEnvironment('FIRST');
      for (int seed = first; seed < first + seeds; seed++) {
        useCloud();
        final Random random = Random(seed);
        final (Device a, Device b) = await phones();
        final List<Device> all = <Device>[a, b, await device()];
        final List<String> log = <String>[];
        final List<Future<void>> running = <Future<void>>[];
        final List<String> texts = <String>['Trip', '', 'Other'];
        final Set<String> done = <String>{};
        for (int step = 0; step < 50; step++) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          final int i = random.nextInt(3);
          final Device d = all[i];
          final int choice = random.nextInt(10);
          log.add('$step phone $i: $choice');
          if (choice < 5) {
            final String value =
                'Text ${fails ? step : random.nextInt(2)}';
            final String item = <String>['Passport', 'Tickets', 'Bag'][i];
            final bool ticks = !fails && random.nextBool();
            if (ticks && !done.remove(item)) done.add(item);
            if (!ticks) texts[i] = value;
            final EventModel e = d.events.get('e1')!;
            await d.sync.syncEvent((ticks
                    ? tick(item)(e)
                    : i == 0
                        ? e.copyWith(title: value)
                        : i == 1
                            ? e.copyWith(notes: value)
                            : e.copyWith(category: value))
                .copyWith(updatedAt: DateTime.now()));
          } else if (choice < 7) {
            d.connectivity.online = !d.connectivity.online;
          } else if (choice < 8) {
            // Otherwise the old service would go on beside the new one.
            if (!overlaps) d.restart();
          } else if (d.connectivity.online) {
            if (fails) cloud.losesAnswer = () => random.nextInt(3) == 0;
            final Future<bool> syncing = d.sync.synchronize();
            overlaps ? running.add(syncing) : await syncing;
          }
          if (!overlaps) await settle();
          cloud.losesAnswer = null;
        }
        await Future.wait(running);
        await settle();
        final EventModel e = await meet(all);
        expect(
            <String>[
              e.title, e.notes, e.category, ...e.checklistDone.toList()..sort(), //
            ],
            <String>[...texts, ...done.toList()..sort()],
            reason: 'seed $seed\n${log.join('\n')}');
      }
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
