import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../looks/app_icon_picture.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/wave_page.dart';

/// Full-screen lock overlay shown when app lock is enabled.
/// Calls [onUnlocked] when the user successfully authenticates.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({required this.onUnlocked, super.key});

  final VoidCallback onUnlocked;

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  static const String _noScreenLock =
      'Set up a screen lock in the settings of your phone, then try again.';
  static const String _failed = 'Could not unlock. Try again.';

  final LocalAuthentication _auth = LocalAuthentication();
  bool _isAuthenticating = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Automatically prompt on load.
    WidgetsBinding.instance.addPostFrameCallback((_) => _authenticate());
  }

  void _stop([String? error]) {
    if (!mounted) return;
    setState(() {
      _errorMessage = error;
      _isAuthenticating = false;
    });
  }

  Future<void> _authenticate() async {
    if (_isAuthenticating || !mounted) return;
    setState(() {
      _isAuthenticating = true;
      _errorMessage = null;
    });

    try {
      final bool canCheck =
          await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canCheck) return _stop(_noScreenLock);

      final bool authenticated = await _auth.authenticate(
        localizedReason: 'Unlock Event Counter',
        persistAcrossBackgrounding: true,
      );
      if (!mounted) return;
      if (authenticated) {
        widget.onUnlocked();
      } else {
        _stop(_failed);
      }
    } on LocalAuthException catch (e) {
      _stop(switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled =>
          null,
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          _noScreenLock,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          'Too many attempts. Try again later.',
        _ => _failed,
      });
    } catch (e) {
      debugPrint('Unlocking failed: $e');
      _stop(_failed);
    }
  }

  @override
  Widget build(BuildContext context) => WavePage(
        top: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExcludeSemantics(
              child: CalendarPicture(
                  width: 104,
                  ground: pageShade(Theme.of(context).extension<LookStyle>())),
            ),
            const SizedBox(height: 24),
            WaveWords(
              title: 'Welcome back',
              text: _errorMessage ?? 'Your phone asks for your finger or face',
              isAlert: _errorMessage != null,
            ),
            const SizedBox(height: 40),
            FingerSign(size: 110, onTap: _authenticate),
          ],
        ),
        bottom: FilledButton(
          onPressed: _isAuthenticating ? null : _authenticate,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1F1A17),
            // While the phone asks. It must still be seen on the colour.
            disabledBackgroundColor: Colors.white70,
            disabledForegroundColor: const Color(0xFF1F1A17),
          ),
          child: const Text('Unlock'),
        ),
      );
}
