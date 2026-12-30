import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/hive_boxes.dart';
import '../events/providers/events_provider.dart';
import '../looks/look_views.dart';
import '../looks/pages/look_parts.dart';
import '../looks/views/quiet_parts.dart';
import 'notification_service.dart';

/// Whether the phone shows notifications at all. Null while it is not known.
/// Asked again when the app returns to the front, for example from the settings
/// of the phone.
final AutoDisposeFutureProvider<bool> notificationsAllowedProvider =
    FutureProvider.autoDispose<bool>((Ref ref) {
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.read(notificationServiceProvider).hasNotificationPermission();
});

/// Asks the phone for them. Opens its settings if it no longer asks.
Future<void> allowNotifications(BuildContext context) async {
  // Outlives the page, which may be closed while the phone asks.
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  final EventsNotifier events = container.read(eventsProvider.notifier);
  try {
    if (await container.read(notificationServiceProvider).requestPermissions()) {
      // They were left out until now.
      await events.refreshReminders();
    }
  } catch (e) {
    debugPrint('Asking for notifications failed: $e');
  }
  container.invalidate(notificationsAllowedProvider);
}

/// Whether this phone tells about anything at all. Not synced, as another phone of
/// the same account may be the one that is to remind.
final NotifierProvider<PhoneSwitch, bool> notificationsOnProvider =
    NotifierProvider<PhoneSwitch, bool>(
        () => PhoneSwitch(NotificationService.allKey));

/// Whether it shows the reminders of events, if [notificationsOnProvider].
final NotifierProvider<PhoneSwitch, bool> eventRemindersOnProvider =
    NotifierProvider<PhoneSwitch, bool>(
        () => PhoneSwitch(NotificationService.eventRemindersKey));

/// Whether it shows those of milestones, if [notificationsOnProvider].
final NotifierProvider<PhoneSwitch, bool> milestoneRemindersOnProvider =
    NotifierProvider<PhoneSwitch, bool>(
        () => PhoneSwitch(NotificationService.milestoneRemindersKey));

class PhoneSwitch extends Notifier<bool> {
  PhoneSwitch(this.key);

  final String key;

  @override
  bool build() => NotificationService.isSwitchedOn(key);

  Future<void> set(bool isOn) async {
    if (isOn == state) return;
    await Hive.box<dynamic>(HiveBoxes.settings).put(key, isOn);
    state = isOn;
    final NotificationService service = ref.read(notificationServiceProvider);
    await ref.read(eventsProvider.notifier).refreshReminders();
    if (key == NotificationService.allKey) {
      await service.scheduleDailyReminders();
      if (!isOn) await service.syncSpecialMornings(const <SpecialMorning>[]);
    }
  }
}

/// One slim line where notifications would be missed, that leads to allowing
/// them. Nothing while they are allowed.
class NotificationsOffLine extends ConsumerWidget {
  const NotificationsOffLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isAllowed =
        ref.watch(notificationsAllowedProvider).valueOrNull ?? true;
    if (isAllowed && ref.watch(notificationsOnProvider)) {
      return const SizedBox.shrink();
    }
    final LookStyle style = LookStyle.of(context);
    final Color sign = readableOn(
        style.card, Theme.of(context).colorScheme.error,
        contrast: 4.5);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LookCard(children: <Widget>[
        Semantics(
          container: true,
          button: true,
          child: InkWell(
            onTap: () => isAllowed
                ? ref.read(notificationsOnProvider.notifier).set(true)
                : allowNotifications(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                child: Row(
                  spacing: 12,
                  children: <Widget>[
                    Icon(Icons.notifications_off_outlined,
                        size: 22, color: sign),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        children: <Widget>[
                          Text('Notifications are off.',
                              style: quietText(context, 15,
                                  weight: FontWeight.w600, height: 1.3)),
                          Text(
                              isAllowed
                                  ? 'Tap to turn them on'
                                  : 'Tap to allow them',
                              style: quietText(context, 15,
                                  height: 1.3, color: style.dim)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: style.dim),
                  ],
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// While everything is switched off, where something else than a reminder would
/// be missed. Nothing otherwise.
class AllNotificationsOff extends ConsumerWidget {
  const AllNotificationsOff({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(notificationsOnProvider)
          ? const SizedBox.shrink()
          : _SwitchedOff(
              text: 'All notifications of the app are off on this phone.',
              onTurnOn: () =>
                  ref.read(notificationsOnProvider.notifier).set(true));
}

/// Asks whether all may be turned on again, as the user has switched them off in
/// the settings. Returns whether they are on now.
Future<bool> offerNotifications(BuildContext context, WidgetRef ref) async {
  final PhoneSwitch all = ref.read(notificationsOnProvider.notifier);
  if (ref.read(notificationsOnProvider)) return true;
  final bool? on = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('All notifications are off'),
      content: const Text('You switched them off for this phone in Settings, '
          'under Notifications.'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Leave them off'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Turn them on'),
        ),
      ],
    ),
  );
  if (on != true) return false;
  await all.set(true);
  return true;
}

class _SwitchedOff extends StatelessWidget {
  const _SwitchedOff({required this.text, required this.onTurnOn});

  final String text;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: <Widget>[
            Text(text),
            OutlinedButton(
                onPressed: onTurnOn, child: const Text('Turn them on')),
          ],
        ),
      );
}

/// On an event with reminders, while those of all events are switched off.
class EventRemindersOff extends ConsumerWidget {
  const EventRemindersOff({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool areOn = ref.watch(notificationsOnProvider);
    if (areOn && ref.watch(eventRemindersOnProvider)) {
      return const SizedBox.shrink();
    }
    return _SwitchedOff(
      text: areOn
          ? 'Reminders of events are off on this phone.'
          : 'All notifications of the app are off on this phone.',
      onTurnOn: () async {
        final PhoneSwitch all = ref.read(notificationsOnProvider.notifier);
        await ref.read(eventRemindersOnProvider.notifier).set(true);
        if (!areOn) await all.set(true);
      },
    );
  }
}
