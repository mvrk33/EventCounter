import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pin_security_service.dart';
import '../../core/sync_service.dart';
import '../../shared/utils/date_helpers.dart';
import '../care/providers/care_provider.dart';
import '../events/providers/events_provider.dart';
import '../events/services/export_service.dart';
import '../folders/providers/folders_provider.dart';
import '../habits/providers/habits_provider.dart';

/// Lets the user choose a backup, takes in what is in it and says what that was.
/// True if it was a backup, also if all of it was there already.
Future<bool> importBackup(BuildContext context, ExportService files) async {
  // Read up front: the page can be gone by the time the picker or the import
  // finishes.
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final ProviderContainer container =
      ProviderScope.containerOf(context, listen: false);
  final SyncService syncService = container.read(syncServiceProvider);
  final EventsNotifier eventsNotifier = container.read(eventsProvider.notifier);
  final HabitsNotifier habitsNotifier = container.read(habitsProvider.notifier);
  final FoldersNotifier foldersNotifier =
      container.read(foldersProvider.notifier);
  final CareNotifier careNotifier = container.read(careProvider.notifier);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    final BackupData? imported = await files.importFromPicker(
        security: container.read(pinSecurityServiceProvider));
    if (imported == null) return false;
    final String leftOut = imported.unreadable == 0
        ? ''
        : ' ${DateHelpers.plural(imported.unreadable, 'item')} left out '
            'because they could not be read. If you edited the '
            'file, keep dates like 2026-12-31.';
    if (imported.isEmpty) {
      say(leftOut.isNotEmpty
          ? 'Nothing imported.$leftOut'
          : 'This file is not a backup of Event Counter.');
      return false;
    }
    // First, so that events are never shown outside of their folder.
    final int folders = await foldersNotifier.importFolders(imported.folders);
    final int events = await eventsNotifier.importEvents(imported.events);
    final int care = await careNotifier.importTasks(imported.care);
    final int habits = await habitsNotifier.importHabits(imported.habits);
    // Otherwise it is uploaded once the user has said what happens to the
    // backup in the cloud.
    if (syncService.hasCompletedRestoreScreen) {
      unawaited(syncService.synchronize());
    }
    say('${events + habits + folders + care == 0 ? 'Nothing to import. What is on this phone is the same or newer.' : 'Imported ${describeBackup(events, habits, folders, care)}.'}$leftOut');
    return true;
  } on FormatException catch (e) {
    say(e.message);
  } catch (e) {
    debugPrint('Import failed: $e');
    say('Could not import this file. Please try again.');
  }
  return false;
}

/// "3 events and 2 habits".
String describeBackup(int events, int habits, int folders, int care) {
  final List<String> parts = <String>[
    DateHelpers.plural(events, 'event'),
    DateHelpers.plural(habits, 'habit'),
    if (folders > 0) DateHelpers.plural(folders, 'folder'),
    if (care > 0) DateHelpers.plural(care, 'reminder'),
  ];
  return '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
}
