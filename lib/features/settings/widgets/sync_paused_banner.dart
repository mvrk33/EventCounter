import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../auth/screens/restore_data_screen.dart';
import '../../looks/look_views.dart';
import 'encryption_dialogs.dart';

/// Asks what happens to items of another account, if there are any. Returns
/// whether this account can be synced now.
Future<bool> resolveOtherAccount(BuildContext context, SyncService sync) async {
  if (!sync.hasOtherAccountData) return true;
  await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const RestoreDataScreen()));
  // The user may have put off the question about the backup, which follows.
  return !sync.hasOtherAccountData && sync.hasCompletedRestoreScreen;
}

/// Stays until sync works again: without it, a phone could go without backup
/// for months unnoticed.
class SyncPausedBanner extends ConsumerWidget {
  const SyncPausedBanner({super.key});

  static bool isPaused(SyncService sync) =>
      sync.hasOtherAccountData || sync.encryptionStatus.pausesSync;

  Future<void> _resolve(BuildContext context, SyncService sync) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (sync.hasOtherAccountData) {
      await resolveOtherAccount(context, sync);
    } else if (await resolveEncryptionPause(context, sync)) {
      await syncAgain(messenger, sync);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SyncService sync = ref.read(syncServiceProvider);
    final double side = LookStyle.maybeOf(context)?.sideSpace ?? 16;
    // Signing in with another account changes this, but not the box.
    ref.watch(authStateChangesProvider);
    return ValueListenableBuilder<Box<dynamic>>(
      valueListenable: Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
      builder: (_, __, ___) => !isPaused(sync)
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.fromLTRB(side, 0, side, 8),
              child: Material(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(Icons.cloud_off_rounded,
                      color: scheme.onErrorContainer),
                  title: const Text('Cloud backup paused'),
                  subtitle: Text(sync.hasOtherAccountData
                      ? 'This phone has items from another account. Tap to '
                          'choose what happens to them.'
                      : sync.encryptionStatus == CloudEncryptionStatus.missing
                          ? sync.itemsWereMoved
                              ? 'Your items were encrypted in your other '
                                  'account. Tap to choose what to do.'
                              : 'The encryption of your backup was removed. '
                                  'Tap to choose what to do.'
                          : 'Tap to enter your passphrase.'),
                  textColor: scheme.onErrorContainer,
                  onTap: () => _resolve(context, sync),
                ),
              ),
            ),
    );
  }
}
