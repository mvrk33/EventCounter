import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/auth_service.dart';
import '../../../shared/utils/links.dart';
import '../../looks/app_icon_picture.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../widgets/email_auth_dialog.dart';

/// The first screen: start right away, or sign in to back up.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _busy = false;

  void _startAsGuest() {
    ref.read(guestModeProvider.notifier).state = true;
    context.go('/home');
  }

  Future<void> _signIn(String provider, Future<bool> Function() signIn) async {
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    bool signedIn = false;
    try {
      signedIn = await signIn();
      // Android also reports some setup mistakes as cancelled, so say something
      // instead of leaving a button that seems dead.
      if (!signedIn) {
        messenger.showSnackBar(SnackBar(
            content: Text('$provider sign-in did not finish. You can also '
                'start without an account.')));
      }
    } catch (e) {
      debugPrint('$provider sign-in failed: $e');
      messenger.showSnackBar(SnackBar(
          content: Text('$provider sign-in did not work. Try again, or start '
              'without an account.')));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (signedIn) context.go('/restore');
  }

  @override
  Widget build(BuildContext context) {
    final AuthService auth = ref.read(authServiceProvider);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final bool offersApple = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(style.ground),
      child: Scaffold(
        backgroundColor: style.ground,
        // Fills the screen, and scrolls where it is too small.
        body: CustomScrollView(
          slivers: <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            // The one on the home screen, so that it is clear
                            // at once which app this is.
                            const ExcludeSemantics(
                                child: AppIconPicture(AppIcon.classic,
                                    size: 148)),
                            const SizedBox(height: 28),
                            Text(
                              'Every day that counts',
                              textAlign: TextAlign.center,
                              style: text.headlineLarge
                                  ?.copyWith(color: style.ink),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Events, habits and reminders in one place',
                              textAlign: TextAlign.center,
                              style:
                                  text.bodyLarge?.copyWith(color: style.dim),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          FilledButton(
                            onPressed: _busy ? null : _startAsGuest,
                            style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(54)),
                            child: const Text('Start without an account',
                                textAlign: TextAlign.center),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your events stay on this phone. You can sign in '
                            'later to back them up.',
                            textAlign: TextAlign.center,
                            style: text.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _signIn(
                                    'Google',
                                    () async =>
                                        await auth.signInWithGoogle() != null),
                            icon: const GoogleIcon(),
                            label: const Text('Continue with Google'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () async {
                                    if (await showEmailAuthDialog(
                                            context, auth) &&
                                        context.mounted) {
                                      context.go('/restore');
                                    }
                                  },
                            icon: const Icon(Icons.email_outlined, size: 20),
                            label: const Text('Continue with email'),
                          ),
                          if (offersApple) ...<Widget>[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _signIn(
                                      'Apple',
                                      () async =>
                                          await auth.signInWithApple() != null),
                              icon: const Icon(Icons.apple_rounded, size: 22),
                              label: const Text('Continue with Apple'),
                            ),
                          ],
                          TextButton(
                            onPressed: () =>
                                openLink(context, privacyPolicyUrl),
                            child: const Text('Privacy policy'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GoogleIcon extends StatelessWidget {
  const GoogleIcon({super.key});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(18, 18), painter: _GoogleLogoPainter());
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const double width = 3.6;
    final Rect rect = Offset.zero & size;
    final Rect ring = rect.deflate(width / 2);
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    void arc(double from, double sweep, int color) => canvas.drawArc(
        ring, from, sweep, false, paint..color = Color(color));
    arc(-2.55, 1.8, 0xFFEA4335);
    arc(2.6, 1.15, 0xFFFBBC05);
    arc(0.75, 1.9, 0xFF34A853);
    arc(0, 0.8, 0xFF4285F4);
    canvas.drawRect(
      Rect.fromLTRB(rect.center.dx, rect.center.dy - width / 2, rect.right,
          rect.center.dy + width / 2),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
