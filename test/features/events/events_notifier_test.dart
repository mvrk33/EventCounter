import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useFakeDevices();

  test('a page that shows an old version of an event does not bring it back',
      () async {
    final Box<EventModel> box = await Hive.openBox<EventModel>(HiveBoxes.events,
        bytes: Uint8List(0));
    final SyncService sync = serviceFor(
        FakeAuth()..uid = null,
        FakeConnectivity(),
        box,
        await Hive.openBox(HiveBoxes.habits, bytes: Uint8List(0)),
        await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: Uint8List(0)));
    final ProviderContainer container =
        ProviderContainer(overrides: <Override>[
      syncServiceProvider.overrideWithValue(sync),
      pinSecurityServiceProvider
          .overrideWithValue(PinSecurityService(settingsBox: null)),
    ]);
    addTearDown(container.dispose);
    final EventsNotifier events = container.read(eventsProvider.notifier);

    final EventModel old = event('e', title: 'Old');
    await box.put('e', old.copyWith(title: 'New', checklist: <String>['A']));
    await events.togglePinned(old);
    await events.addChecklistItem(old, 'B');
    await events.toggleChecklistItem(old, 'B');
    final EventModel saved = box.get('e')!;
    expect(saved.title, 'New');
    expect(saved.isPinned, isTrue);
    expect(saved.checklist, <String>['A', 'B']);
    expect(saved.checklistDone, <String>['B']);

    // Deleted by a sync.
    await box.delete('e');
    await events.togglePinned(old);
    await events.addChecklistItem(old, 'C');
    await events.toggleChecklistItem(old, 'B');
    expect(box.isEmpty, isTrue);
  });
}
