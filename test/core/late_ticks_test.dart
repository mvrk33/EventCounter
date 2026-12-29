import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/events_provider.dart';
import 'package:event_counter/features/events/services/home_widget_service.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/habits/providers/habits_provider.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/widgets/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

import 'fake_devices.dart';

/// What was ticked in a widget or a notification is saved when the app is opened,
/// which can be long after. Meanwhile another phone may have changed something.
void main() {
  useFakeDevices();

  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);

  Future<Device> device() async {
    final Device d = await newDevice(isQuick: true);
    await d.sync.markRestoreScreenCompleted();
    return d;
  }

  /// Two phones that have the same, and the time of a tick on the first one,
  /// which is offline and whose app is closed.
  Future<(Device, Device, DateTime)> phones(
      Future<void> Function(Device d) add) async {
    final Device a = await device();
    await add(a);
    await settle();
    final Device b = await device();
    a.connectivity.online = false;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final DateTime at = DateTime.now();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return (a, b, at);
  }

  Future<void> meet(Device a, Device b) async {
    await settle();
    a.connectivity.online = true;
    for (final Device d in <Device>[a, b, a, b]) {
      expect(await d.sync.synchronize(), isTrue);
    }
  }

  Future<void> tickHabit(Device d, DateTime at) async {
    final HabitsNotifier habits = HabitsNotifier(
        box: d.habits, syncService: d.sync, uuid: const Uuid());
    await habits.takeOver(
        'h',
        HabitTick('1',
                habitId: 'h',
                day: today,
                isDone: true,
                at: at.millisecondsSinceEpoch)
            .on);
    habits.dispose();
  }

  Future<void> tickEvent(Device d, DateTime at) async {
    final EventsNotifier events = EventsNotifier(
        box: d.events,
        syncService: d.sync,
        notificationService: NotificationService(),
        homeWidgetService: EventHomeWidgetService(),
        uuid: const Uuid());
    await events.tickChecklistItem('e', 'Cake', at);
    events.dispose();
  }

  Future<void> addHabit(Device d) => d.sync.syncHabit(habit('h'));
  Future<void> addEvent(Device d) => d.sync.syncEvent(
      event('e', title: 'Party').copyWith(checklist: <String>['Cake']));

  test('a habit keeps its new name and gets the tick', () async {
    final (Device a, Device b, DateTime at) = await phones(addHabit);
    await b.sync.syncHabit(b.habits
        .get('h')!
        .copyWith(title: 'Read 20 pages', updatedAt: DateTime.now()));
    await tickHabit(a, at);
    await meet(a, b);
    for (final Device d in <Device>[a, b]) {
      final HabitModel h = d.habits.get('h')!;
      expect(h.title, 'Read 20 pages');
      expect(h.isCheckedOn(today), isTrue);
    }
  });

  test('a habit that was deleted later stays deleted', () async {
    final (Device a, Device b, DateTime at) = await phones(addHabit);
    await b.sync.deleteHabit('h');
    await tickHabit(a, at);
    await meet(a, b);
    expect(a.habits.isEmpty && b.habits.isEmpty, isTrue);
  });

  test('an event keeps its new name and gets the tick', () async {
    final (Device a, Device b, DateTime at) = await phones(addEvent);
    await b.sync.syncEvent(b.events
        .get('e')!
        .copyWith(title: 'Big party', updatedAt: DateTime.now()));
    await tickEvent(a, at);
    await meet(a, b);
    for (final Device d in <Device>[a, b]) {
      final EventModel e = d.events.get('e')!;
      expect(e.title, 'Big party');
      expect(e.checklistDone, <String>['Cake']);
    }
  });

  test('an event that was deleted later stays deleted', () async {
    final (Device a, Device b, DateTime at) = await phones(addEvent);
    await b.sync.deleteEvent('e');
    await tickEvent(a, at);
    await meet(a, b);
    expect(a.events.isEmpty && b.events.isEmpty, isTrue);
  });
}
