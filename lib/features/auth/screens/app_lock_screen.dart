import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../looks/app_icon_picture.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';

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
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Also lies over the page about damaged data, which has no look.
    final LookStyle? style = theme.extension<LookStyle>();
    final Color ground = style?.ground ?? theme.scaffoldBackgroundColor;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(ground),
      child: Scaffold(
        backgroundColor: ground,
        body: SafeArea(
          // Centred, and scrolls where the screen is too small.
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: CustomScrollView(
                slivers: <Widget>[
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            const ExcludeSemantics(
                              child: Center(
                                  child: AppIconPicture(AppIcon.classic,
                                      size: 96)),
                            ),
                            const SizedBox(height: 20),
                            Semantics(
                              header: true,
                              child: Text(
                                'Event Counter is locked',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                    color: theme.colorScheme.onSurface),
                              ),
                            ),
                            if (_errorMessage
                                case final String error) ...<Widget>[
                              const SizedBox(height: 10),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  error,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                      color: readableOn(
                                          ground, theme.colorScheme.error,
                                          contrast: 4.5)),
                                ),
                              ),
                            ],
                            const SizedBox(height: 28),
                            FilledButton(
                              onPressed:
                                  _isAuthenticating ? null : _authenticate,
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(54)),
                              child: const Text('Unlock'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
