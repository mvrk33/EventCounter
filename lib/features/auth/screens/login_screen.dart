import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/auth_service.dart';
import '../../../shared/utils/links.dart';
import '../widgets/email_auth_dialog.dart';

/// The first screen: start right away, or sign in to back up.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const Color _navy = Color(0xFF1E2A78);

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
    final TextTheme text = Theme.of(context).textTheme;
    final bool offersApple = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // Fills the screen, and scrolls where it is too small.
        body: CustomScrollView(
          slivers: <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: ColoredBox(
                      color: _navy,
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              const _SamplePage(),
                              const SizedBox(height: 24),
                              Text(
                                'Every moment counted',
                                textAlign: TextAlign.center,
                                style: text.headlineLarge
                                    ?.copyWith(color: Colors.white),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Countdowns and habits in one place',
                                textAlign: TextAlign.center,
                                style: text.bodyLarge?.copyWith(
                                    color: const Color(0xFFDFE3FF)),
                              ),
                            ],
                          ),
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
                            icon: const _GoogleIcon(),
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

/// A page of a calendar, which shows at once what the app is for.
class _SamplePage extends StatelessWidget {
  const _SamplePage();

  @override
  Widget build(BuildContext context) {
    TextStyle style(double size, FontWeight weight, Color color) =>
        GoogleFonts.plusJakartaSans(
            fontSize: size, fontWeight: weight, color: color, height: 1.1);
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: Container(
          width: 160,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: <Widget>[
              Container(
                width: double.infinity,
                color: const Color(0xFFC42F45),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text('✈️ Holiday',
                    textAlign: TextAlign.center,
                    style: style(16, FontWeight.w800, Colors.white)),
              ),
              const SizedBox(height: 8),
              Text('23',
                  style: style(68, FontWeight.w800, const Color(0xFF171A2E))),
              Text('days to go',
                  style: style(15, FontWeight.w600, const Color(0xFF555B75))),
              const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoogleIcon extends StatelessWidget {
  const _GoogleIcon();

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
