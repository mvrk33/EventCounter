import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import '../../core/pin_security_service.dart';
import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/events_provider.dart';
import '../events/providers/filtered_events_provider.dart';
import '../folders/models/folder.dart';
import '../folders/providers/folders_provider.dart';
import '../looks/colour_scheme.dart';
import '../looks/look_colours.dart';
import '../notifications/inbox_sync.dart';
import '../notifications/notification_service.dart';
import '../notifications/notifications_allowed.dart';
import 'live_cards.dart';
import 'live_notifications.dart';

/// Which events are kept in view now, as Android said last.
final StateProvider<LiveDays> liveDaysProvider =
    StateProvider<LiveDays>((Ref ref) => const LiveDays());

/// Keeps the live notifications of Android up to date and saves what was ticked
/// in them. To be read once when the app starts.
final Provider<LiveSync> liveSyncProvider = Provider<LiveSync>((Ref ref) {
  final LiveSync sync = LiveSync(ref);
  ref.onDispose(sync.dispose);
  if (!ref.read(liveNotificationsProvider).isSupported) return sync;

  ref.listen(eventsProvider, (_, __) => sync.runSoon());
  ref.listen(foldersProvider, (_, __) => sync.runSoon());
  ref.listen(todayProvider, (_, __) => sync.runSoon());
  ref.listen(notificationsOnProvider, (_, __) => sync.runSoon());
  final Listenable? lockChanges =
      ref.read(pinSecurityServiceProvider).appLockChanges;
  lockChanges?.addListener(sync.runSoon);
  ref.onDispose(() => lockChanges?.removeListener(sync.runSoon));
  // The ordinary ones also depend on the switches in the settings, and all on the
  // colours of the app.
  final NotificationService notifications =
      ref.read(notificationServiceProvider)..onLiveProgress = sync.runSoon;
  ref.onDispose(() => notifications.onLiveProgress = null);
  ref.listen(lookColoursProvider, (_, __) => sync.runSoon());
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: sync.run, onInactive: sync.hurry);
  ref.onDispose(listener.dispose);
  // What Android tells comes through CareReminders.start, as the channel can
  // only have one listener.
  sync.run();
  return sync;
});

class LiveSync extends InboxSync<LiveTick> {
  LiveSync(this._ref);

  final Ref _ref;

  LiveNotifications get _live => _ref.read(liveNotificationsProvider);
  Box<EventModel> get _events => Hive.box<EventModel>(HiveBoxes.events);
  final SavedIds _saved = SavedIds('live_ticks_saved');

  /// Shows the event, which must be today, until the day is over. Returns whether
  /// that worked.
  Future<bool> start(String eventId) async {
    // Its card may not have been sent yet.
    await run();
    _take(await _live.start(eventId));
    return _ref.read(liveDaysProvider).running.contains(eventId);
  }

  Future<void> end(String eventId) async => _take(await _live.end(eventId));

  @override
  Future<List<LiveTick>?> readInbox() => _live.readInbox();

  @override
  Future<bool> save(LiveTick tick) async {
    if (_saved.contains(tick.id)) return true;
    await _ref
        .read(eventsProvider.notifier)
        .tickChecklistItem(tick.eventId, tick.item, tick.at);
    // Android forgets it after this, so it has to survive an empty battery.
    await _events.flush();
    await _saved.add(tick.id);
    return true;
  }

  @override
  Future<bool> confirm(List<LiveTick> ticks) => _live.confirm(ticks);

  @override
  Future<bool> sendPlan() async {
    final DateTime today = DateHelpers.normalizeDay(DateTime.now());
    final bool isAppLocked =
        _ref.read(pinSecurityServiceProvider).isAppLockEnabled;
    final Tint? tint = _ref.read(lookColoursProvider).accent;
    final ColourScheme? scheme =
        tint == null ? null : ColourScheme.of(tint.hue, tint.strength);
    // From the boxes, as the providers follow a moment later.
    final Iterable<EventModel> events = _events.values;
    final LiveDays? days = await _live.send(
      liveCards(
        events: events,
        folders: Hive.box<Folder>(HiveBoxes.folders).values,
        today: today,
        isAppLocked: isAppLocked,
        oldNotification: NotificationService.liveProgressId,
        scheme: scheme,
        areOn: NotificationService.areOn,
      ),
      !NotificationService.areOn
          ? const <LiveKeep>[]
          : liveKeeps(
              events: events,
              today: today,
              isAppLocked: isAppLocked,
              notification: NotificationService.liveProgressId,
              scheme: scheme,
            ),
    );
    _take(days);
    // Those that the user has started go as well.
    if (days != null && !NotificationService.areOn) {
      for (final String id in days.running) {
        await end(id);
      }
    }
    return days != null;
  }

  void _take(LiveDays? days) {
    if (days == null || isDisposed || days == _ref.read(liveDaysProvider)) {
      return;
    }
    // First, so that no ordinary notification comes beside it.
    _ref.read(notificationServiceProvider).liveDays = days;
    _ref.read(liveDaysProvider.notifier).state = days;
    // The others give way to it, or come back on the next day.
    _ref.read(eventsProvider.notifier).refreshOutsideViews();
  }
}

/// See [LiveNotifications.isPromotionOff]. Asked again when the app returns to
/// the front, for example from the settings.
final AutoDisposeFutureProvider<bool> livePromotionOffProvider =
    FutureProvider.autoDispose<bool>((Ref ref) {
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.read(liveNotificationsProvider).isPromotionOff();
});
