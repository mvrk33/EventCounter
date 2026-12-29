import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pin_security_service.dart';
import '../events/providers/events_provider.dart';

/// Turns the app lock on or off, after the phone has asked who it is. Says why
/// if that is not possible. True if it is done. Must not be called again before
/// it has answered: a second prompt would fail and lock the app.
Future<bool> changeAppLock(BuildContext context, bool enabled) async {
  // Read up front: the page can be gone by the time the user has answered.
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  final PinSecurityService pinSecurity =
      container.read(pinSecurityServiceProvider);
  final EventsNotifier events = container.read(eventsProvider.notifier);
  final LocalAuthentication localAuth = LocalAuthentication();
  // What was said about the last try.
  ScaffoldMessenger.of(context).clearSnackBars();
  void say(String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // Without a screen lock there is nothing to confirm with. The app lock must
  // still be possible to turn off then, or it would lock its owner out.
  final bool canAuth = (enabled && await localAuth.canCheckBiometrics) ||
      await localAuth.isDeviceSupported();
  if (enabled || canAuth) {
    if (!canAuth) {
      say('Set up a screen lock in the settings of your phone first.');
      return false;
    }
    // Also for turning it off: the phone may be in someone else's hands.
    final StateController<bool> confirming =
        container.read(confirmingIdentityProvider.notifier);
    final StateController<bool> locked =
        container.read(appLockedProvider.notifier);
    bool confirmed = false;
    confirming.state = true;
    try {
      confirmed = await localAuth.authenticate(
        localizedReason: enabled
            ? 'Confirm your identity to enable app lock'
            : 'Confirm your identity to turn off app lock',
        persistAcrossBackgrounding: true,
      );
      if (!confirmed) {
        say('That was not confirmed, so nothing was changed.');
        return false;
      }
    } on LocalAuthException catch (e) {
      final bool cancelled = e.code == LocalAuthExceptionCode.userCanceled ||
          e.code == LocalAuthExceptionCode.systemCanceled;
      if (!cancelled) {
        say('Could not confirm your identity. Check that a screen lock is set '
            'up.');
      }
      return false;
    } finally {
      confirming.state = false;
      // Locking was held back meanwhile, so the app may have been left.
      if (!enabled && !confirmed) locked.state = true;
    }
  }

  await pinSecurity.setAppLockEnabled(enabled);
  // The widget's list of events is only for an app without a lock.
  events.refreshOutsideViews();
  return true;
}
