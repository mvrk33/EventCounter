import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pin_security_service.dart';
import '../events/models/event_model.dart';
import '../events/providers/events_provider.dart';
import '../events/providers/filtered_events_provider.dart';
import '../looks/pages/event_page.dart' show LookSection, NotificationsOff;
import '../notifications/notification_service.dart';
import '../notifications/notifications_allowed.dart';
import 'live_cards.dart';
import 'live_notifications.dart';
import 'live_provider.dart';

/// Keeps [event] in the notifications while it is going on. Only on its day, or
/// that of a milestone, and only on Android.
class TodaySection extends ConsumerStatefulWidget {
  const TodaySection({super.key, required this.event});

  final EventModel event;

  @override
  ConsumerState<TodaySection> createState() => _TodaySectionState();
}

class _TodaySectionState extends ConsumerState<TodaySection> {
  bool _isBusy = false;

  /// Whether the user was asked for the permission and did not give it.
  bool _isRefused = false;

  Future<void> _start() async {
    // The page may be closed while the phone asks.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NotificationService notifications =
        ref.read(notificationServiceProvider);
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    final LiveSync sync = ref.read(liveSyncProvider);
    setState(() => _isBusy = true);
    bool isAllowed = false;
    bool isShown = false;
    try {
      final bool wasAllowed = await notifications.hasNotificationPermission();
      isAllowed = wasAllowed ||
          await notifications.requestPermissions(openSettings: false);
      if (isAllowed) isShown = await sync.start(widget.event.id);
      if (!wasAllowed && isAllowed) await events.refreshReminders();
    } catch (e) {
      debugPrint('Keeping an event in view failed: $e');
    }
    if (isAllowed && !isShown) {
      messenger.showSnackBar(const SnackBar(
          content: Text('It could not be shown. "In view today" may be off in '
              'the notification settings of your phone.')));
    }
    if (mounted) {
      setState(() {
        _isBusy = false;
        _isRefused = !isAllowed;
      });
    }
  }

  Future<void> _stop() async {
    setState(() => _isBusy = true);
    await ref.read(liveSyncProvider).end(widget.event.id);
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final LiveNotifications live = ref.watch(liveNotificationsProvider);
    if (!live.isSupported ||
        liveTitle(widget.event, ref.watch(todayProvider)) == null) {
      return const SizedBox.shrink();
    }
    final bool isRunning = ref.watch(liveDaysProvider
        .select((LiveDays days) => days.running.contains(widget.event.id)));
    final bool isPromotionOff = isRunning &&
        (ref.watch(livePromotionOffProvider).valueOrNull ?? false);
    final bool isLocked =
        ref.watch(pinSecurityServiceProvider).isAppLockEnabled;
    final EventModel event = widget.event;
    // One that is finished already does not end it. Without names, Android does
    // not know of it.
    final bool isOpen = !isLocked &&
        event.checklist.any((String i) => !event.checklistDone.contains(i));
    return LookSection(
      title: 'Today',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: <Widget>[
          Text(<String>[
            isRunning
                ? 'In your notifications now.'
                : 'Stays in your notifications until the day is over'
                    '${isOpen ? ', or shortly after all is ticked' : ''}.',
            if (isLocked)
              'The app is locked, so it does not say which event it is.'
            else if (!isRunning && isOpen)
              'You can tick the checklist there.',
          ].join(' ')),
          // While all are off, it would be taken away at once.
          if (!isRunning && !ref.watch(notificationsOnProvider))
            const AllNotificationsOff()
          else OutlinedButton(
            onPressed: _isBusy
                ? null
                : isRunning
                    ? _stop
                    : _start,
            child: Text(isRunning ? 'Stop showing it' : 'Keep it in view'),
          ),
          if (isPromotionOff)
            TextButton(
              onPressed: live.openPromotionSettings,
              child: const Text('Show it at the top of the screen too'),
            ),
          if (_isRefused && !isRunning) const NotificationsOff(),
        ],
      ),
    );
  }
}
