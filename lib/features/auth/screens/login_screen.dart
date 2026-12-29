import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/auth_service.dart';
import '../../../shared/utils/links.dart';
import '../../events/services/export_service.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/pages/wave_page.dart';
import '../../looks/views/quiet_parts.dart';
import '../../settings/import_backup.dart';
import '../widgets/email_auth_dialog.dart';
import '../widgets/google_icon.dart';

/// The first screen: start right away, or sign in to back up.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.exportService = const ExportService()});

  /// Reads a backup file.
  final ExportService exportService;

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

  /// What is in a file is on this phone then, so there is no need for an account.
  Future<void> _startWithFile() async {
    setState(() => _busy = true);
    final bool isIn = await importBackup(context, widget.exportService);
    if (!mounted) return;
    setState(() => _busy = false);
    if (isIn) _startAsGuest();
  }

  @override
  Widget build(BuildContext context) => WavePage(
        top: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const ExcludeSemantics(child: _Cards()),
            const SizedBox(height: 24),
            const WaveWords(
              title: 'Every day that counts',
              text: 'Events, habits and reminders in one place',
            ),
          ],
        ),
        sheet: _choices(context),
      );

  Widget _choices(BuildContext context) {
    final AuthService auth = ref.read(authServiceProvider);
    final LookStyle style = LookStyle.of(context);
    final bool offersApple = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);
    // The colours that Google asks for, by day and by night.
    final ButtonStyle account = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF1F1F1F),
      disabledForegroundColor: const Color(0xFF1F1F1F),
      side: const BorderSide(color: Color(0xFF747775), width: 1.5),
    );
    final Widget privacy = TextButton(
      onPressed: () => openLink(context, privacyPolicyUrl),
      style: TextButton.styleFrom(
        foregroundColor: style.dim,
        textStyle: quietText(context, 13),
      ),
      child: const Text('Privacy policy'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _signIn('Google',
                  () async => await auth.signInWithGoogle() != null),
          style: account,
          icon: const GoogleIcon(),
          label: const Text('Continue with Google'),
        ),
        if (offersApple) ...<Widget>[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _signIn(
                    'Apple', () async => await auth.signInWithApple() != null),
            style: account,
            icon: const Icon(Icons.apple_rounded, size: 24),
            label: const Text('Continue with Apple'),
          ),
        ],
        const SizedBox(height: 8),
        Text('Keeps a backup, also for a new phone',
            textAlign: TextAlign.center,
            style: quietText(context, 13.5, height: 1.35, color: style.dim)),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy ? null : _startAsGuest,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: Color.alphaBlend(
                style.accent.withValues(alpha: 0.13), style.card),
            foregroundColor: style.ink,
          ),
          child: const Text('Start without an account',
              textAlign: TextAlign.center),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  if (await showEmailAuthDialog(context, auth) &&
                      context.mounted) {
                    context.go('/restore');
                  }
                },
          child: const Text('Continue with email'),
        ),
        TextButton(
          onPressed: _busy ? null : _startWithFile,
          child: const Text('I have a backup file'),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text('No ads and no tracking',
                style: quietText(context, 13, color: style.dim)),
            privacy,
          ],
        ),
      ],
    );
  }
}

/// Three cards as those in the app, one on the other.
class _Cards extends StatelessWidget {
  const _Cards();

  static const Size _size = Size(212, 140);

  static Widget _card(Color color, double turn, [Widget? child]) =>
      Transform.rotate(
        angle: turn * math.pi / 180,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(24)),
            boxShadow: <BoxShadow>[
              BoxShadow(
                  color: Color(0x30000000),
                  blurRadius: 18,
                  offset: Offset(0, 8)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: CustomPaint(
              painter: WavePainter(color),
              child: SizedBox.fromSize(size: _size, child: child),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final double height = MediaQuery.sizeOf(context).height;
    Text words(String text, double size, FontWeight weight) => Text(text,
        // As a part of a picture.
        textScaler: TextScaler.noScaling,
        style:
            quietText(context, size, weight: weight, height: 1.1, color: Colors.white));
    return SizedBox(
      // Smaller where the words and buttons need the room.
      height: isTight(context) || height < 600
          ? 110
          : (height * 0.27).clamp(130, 226).toDouble(),
      child: FittedBox(
        child: SizedBox(
          width: 278,
          height: 226,
          child: Stack(
            children: <Widget>[
              Positioned(
                  left: 20,
                  top: 24,
                  child: _card(const Color(0xFF2F68CE), -13)),
              Positioned(
                  left: 32,
                  top: 38,
                  child: _card(const Color(0xFFE0592F), -4)),
              Positioned(
                left: 46,
                top: 58,
                child: _card(
                  const Color(0xFFB53A80),
                  5,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                words('3', 62, FontWeight.w700),
                                words('days to go', 15, FontWeight.w600),
                              ],
                            ),
                          ),
                        ),
                        const FluentPicture('birthday_cake', 88),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
