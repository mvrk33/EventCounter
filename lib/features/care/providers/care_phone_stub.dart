// Stand-ins for what this phone does with the reminders. To be replaced by the
// real ones, which have the same names.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/care_reminders.dart' show careRemindersProvider;

/// Whether this phone reminds of what is due. Not synced.
final StateProvider<bool> careRemindersOnProvider =
    StateProvider<bool>((Ref ref) => true);

Future<void> setCareRemindersOn(WidgetRef ref, bool on) async =>
    ref.read(careRemindersOnProvider.notifier).state = on;

/// The id of a reminder whose notification was tapped. Set it to null once it is
/// handled.
final StateProvider<String?> openedCareTaskProvider =
    StateProvider<String?>((Ref ref) => null);

/// Whether reminders come on the minute. Asked again when the app returns to the
/// front, as it is allowed on a page of Android.
final AutoDisposeFutureProvider<bool> careExactProvider =
    FutureProvider.autoDispose<bool>((Ref ref) {
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.read(careRemindersProvider).canBeExact();
});

Future<void> openExactSettings(WidgetRef ref) =>
    ref.read(careRemindersProvider).openExactSettings();
