import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/pin_security_service.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/pages/wave_page.dart';
import '../change_app_lock.dart';

const String _lockStepKey = 'lock_step';

Box<dynamic>? get _settings => Hive.isBoxOpen(HiveBoxes.settings)
    ? Hive.box<dynamic>(HiveBoxes.settings)
    : null;

/// Whether someone new still has to see the [LockStepScreen].
bool get hasLockStep => _settings?.get(_lockStepKey) == true;

/// To be called at every start, before anything else is saved. Only a new
/// installation has nothing at all, so nobody who has used the app before is
/// asked.
Future<void> prepareLockStep(Iterable<Box<dynamic>> all) async {
  final bool canLock = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  if (canLock && all.every((Box<dynamic> box) => box.isEmpty)) {
    await _settings?.put(_lockStepKey, true);
  }
}

/// The last step of the start, once: whether the app should have a lock.
class LockStepScreen extends ConsumerStatefulWidget {
  const LockStepScreen({super.key});

  @override
  ConsumerState<LockStepScreen> createState() => _LockStepScreenState();
}

class _LockStepScreenState extends ConsumerState<LockStepScreen> {
  /// While the phone asks who it is.
  bool _isAsking = false;

  Future<void> _change(bool enabled) async {
    if (_isAsking) return;
    setState(() => _isAsking = true);
    try {
      await changeAppLock(context, enabled);
    } catch (e) {
      debugPrint('Changing the app lock failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('The app lock could not be changed. Please try '
                'again.')));
      }
    } finally {
      if (mounted) setState(() => _isAsking = false);
    }
  }

  Future<void> _finish() async {
    await _settings?.delete(_lockStepKey);
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) => WavePage(
        top: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Last step',
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(fontSize: 14.5, color: Colors.white)),
            SizedBox(height: isTight(context) ? 14 : 36),
            const FingerSign(size: 100),
            const SizedBox(height: 26),
            const WaveWords(
              title: 'Lock the app?',
              text:
                  'Only if you want to. You can turn it on later in Settings.',
            ),
          ],
        ),
        sheet: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              decoration: LookStyle.of(context).boxOf(22),
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: LookRow(
                title: 'Fingerprint, face or phone PIN',
                subtitle: 'Uses the lock of your phone',
                trailing: <Widget>[
                  Switch(
                    value:
                        ref.read(pinSecurityServiceProvider).isAppLockEnabled,
                    onChanged: _change,
                  ),
                ],
              ),
            ),
            SizedBox(
                height: (MediaQuery.sizeOf(context).height * 0.13)
                    .clamp(20, 140)
                    .toDouble()),
            FilledButton(
              onPressed: _isAsking ? null : _finish,
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56)),
              child: const Text('Finish'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
}
