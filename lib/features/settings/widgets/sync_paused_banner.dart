import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sync_service.dart';
import '../../auth/screens/restore_data_screen.dart';
import '../../looks/pages/look_parts.dart';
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

/// Comes back with every start until sync works again: without it, a phone could
/// go without backup for months unnoticed.
class SyncPausedBanner extends ConsumerWidget {
  const SyncPausedBanner({super.key, required this.onClose});

  final VoidCallback onClose;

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
    final SyncService sync = ref.read(syncServiceProvider);
    return LookNotice(
      icon: Icons.cloud_off_rounded,
      title: 'Cloud backup paused',
      text: sync.hasOtherAccountData
          ? 'This phone has items from another account'
          : sync.encryptionStatus == CloudEncryptionStatus.missing
              ? 'Tap to choose what to do'
              : 'Tap to enter your passphrase',
      onTap: () => _resolve(context, sync),
      onClose: onClose,
    );
  }
}
