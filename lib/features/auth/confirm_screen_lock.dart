import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pin_security_service.dart';

/// Asks for the fingerprint, face or screen lock of the phone before something
/// that nobody else may do while the phone is in their hands. True on a phone
/// without a screen lock: there is nothing to confirm with.
Future<bool> confirmScreenLock(BuildContext context, String reason) async {
  // Read up front: the screen can be gone by the time the user has answered.
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  final LocalAuthentication phone = LocalAuthentication();
  final StateController<bool> confirming =
      container.read(confirmingIdentityProvider.notifier);
  bool confirmed = false;
  bool asked = false;
  try {
    if (!await phone.isDeviceSupported()) return true;
    asked = confirming.state = true;
    confirmed = await phone.authenticate(
        localizedReason: reason, persistAcrossBackgrounding: true);
  } catch (e) {
    debugPrint('Confirming the identity failed: $e');
    final bool cancelled = e is LocalAuthException &&
        (e.code == LocalAuthExceptionCode.userCanceled ||
            e.code == LocalAuthExceptionCode.systemCanceled);
    if (!cancelled) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not confirm your identity. Nothing was '
              'changed.')));
    }
  } finally {
    if (asked) {
      confirming.state = false;
      // Locking was held back meanwhile, so the app may have been left.
      if (!confirmed &&
          container.read(pinSecurityServiceProvider).isAppLockEnabled) {
        container.read(appLockedProvider.notifier).state = true;
      }
    }
  }
  return confirmed;
}
