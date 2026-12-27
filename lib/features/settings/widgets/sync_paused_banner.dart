import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../auth/screens/restore_data_screen.dart';
import 'encryption_dialogs.dart';

/// Stays until sync works again: without it, a phone could go without backup
/// for months unnoticed.
class SyncPausedBanner extends ConsumerWidget {
  const SyncPausedBanner({super.key});

  static bool isPaused(SyncService sync) =>
      sync.hasOtherAccountData ||
      sync.encryptionStatus == CloudEncryptionStatus.locked;

  Future<void> _resolve(BuildContext context, SyncService sync) async {
    if (sync.hasOtherAccountData) {
      await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(builder: (_) => const RestoreDataScreen()));
    } else if (await showUnlockDialog(context, sync)) {
      await sync.synchronize();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SyncService sync = ref.read(syncServiceProvider);
    return ValueListenableBuilder<Box<dynamic>>(
      valueListenable: Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
      builder: (_, __, ___) => !isPaused(sync)
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
                      : 'Tap to enter your passphrase.'),
                  textColor: scheme.onErrorContainer,
                  onTap: () => _resolve(context, sync),
                ),
              ),
            ),
    );
  }
}
