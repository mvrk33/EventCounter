import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/pin_security_service.dart';
import '../../../core/sync_service.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../care/providers/care_provider.dart';
import '../../events/providers/events_provider.dart';
import '../../events/services/export_service.dart';
import '../../folders/providers/folders_provider.dart';
import '../../habits/providers/habits_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../widgets/settings_tiles.dart';

/// Hands files to another app.
typedef ShareFilesCallback = Future<void> Function(List<XFile> files);

/// Saves everything in a file, and brings it back.
class FilesScreen extends ConsumerStatefulWidget {
  const FilesScreen({super.key, this.exportService, this.shareFiles});

  final ExportService? exportService;
  final ShareFilesCallback? shareFiles;

  @override
  ConsumerState<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends ConsumerState<FilesScreen> {
  late final ExportService _exportService =
      widget.exportService ?? const ExportService();
  late final ShareFilesCallback _shareFiles = widget.shareFiles ??
      (List<XFile> files) =>
          SharePlus.instance.share(ShareParams(files: files));

  /// A second tap would open a second file picker or sheet.
  bool _isMovingData = false;

  @override
  Widget build(BuildContext context) {
    final SyncService syncService = ref.read(syncServiceProvider);
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    final BackupData backup = BackupData(
      events: ref.watch(eventsProvider),
      habits: ref.watch(habitsProvider),
      folders: ref.watch(foldersProvider),
      care: ref.watch(careProvider),
    );
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Backup files',
      subtitle: 'Without an account, as a file you keep yourself',
      children: <Widget>[
        SettingsGroup(
          title: 'Save',
          children: <Widget>[
            SettingsTile(
              picture: 'download',
              title: 'Export a backup',
              subtitle: backup.isEmpty
                  ? 'Nothing to export yet'
                  : _describeBackup(backup.events.length, backup.habits.length,
                      backup.folders.length, backup.care.length),
              value: 'JSON',
              onTap: backup.isEmpty
                  ? null
                  : () => _export(() =>
                      _exportService.exportJson(backup, security: pinSecurity)),
            ),
            SettingsTile(
              picture: 'table',
              title: 'Export a table',
              subtitle: 'For spreadsheets',
              value: 'CSV',
              onTap: backup.isEmpty
                  ? null
                  : () => _export(() => _exportService.exportCsv(backup)),
            ),
          ],
        ),
        SettingsGroup(
          title: 'Bring back',
          children: <Widget>[
            SettingsTile(
              picture: 'file',
              title: 'Import',
              subtitle: 'A backup or a table',
              onTap: () => _import(syncService, pinSecurity),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _export(Future<File> Function() write) async {
    if (_isMovingData) return;
    _isMovingData = true;
    try {
      final File file = await write();
      if (mounted) _showExportOptions(context, file);
    } catch (e) {
      _showExportFailed(e);
    } finally {
      _isMovingData = false;
    }
  }

  void _showExportFailed(Object error) {
    debugPrint('Export failed: $error');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not export. Check that the phone has free '
            'storage and try again.')));
  }

  Future<void> _import(
      SyncService syncService, PinSecurityService pinSecurity) async {
    if (_isMovingData) return;
    _isMovingData = true;
    // Read up front: this screen can be gone by the time the picker or the
    // import finishes.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final EventsNotifier eventsNotifier = ref.read(eventsProvider.notifier);
    final HabitsNotifier habitsNotifier = ref.read(habitsProvider.notifier);
    final FoldersNotifier foldersNotifier = ref.read(foldersProvider.notifier);
    final CareNotifier careNotifier = ref.read(careProvider.notifier);
    try {
      final BackupData? imported =
          await _exportService.importFromPicker(security: pinSecurity);
      if (imported == null) return;
      final String leftOut = imported.unreadable == 0
          ? ''
          : ' ${DateHelpers.plural(imported.unreadable, 'item')} left out '
              'because they could not be read. If you edited the '
              'file, keep dates like 2026-12-31.';
      if (imported.isEmpty) {
        messenger.showSnackBar(SnackBar(
            content: Text(leftOut.isNotEmpty
                ? 'Nothing imported.$leftOut'
                : 'This file is not a backup of Event Counter.')));
        return;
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
      messenger.showSnackBar(
        SnackBar(
          content: Text(
              '${events + habits + folders + care == 0 ? 'Nothing to import. What is on this phone is the same or newer.' : 'Imported ${_describeBackup(events, habits, folders, care)}.'}$leftOut'),
        ),
      );
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      debugPrint('Import failed: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not import this file. Please try again.')));
    } finally {
      _isMovingData = false;
    }
  }

  String _describeBackup(int events, int habits, int folders, int care) {
    final List<String> parts = <String>[
      DateHelpers.plural(events, 'event'),
      DateHelpers.plural(habits, 'habit'),
      if (folders > 0) DateHelpers.plural(folders, 'folder'),
      if (care > 0) DateHelpers.plural(care, 'reminder'),
    ];
    return '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
  }

  Future<void> _showExportOptions(BuildContext context, File file) async {
    if (!mounted) return;
    final filename = file.path.split('/').last;
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Export: $filename',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded),
                title: const Text('Share'),
                subtitle: const Text('Send via email, messaging, etc.'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    await _shareFiles(<XFile>[XFile(file.path)]);
                  } catch (e) {
                    _showExportFailed(e);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.save_rounded),
                title: const Text('Save to device'),
                subtitle: const Text('Choose where to save this backup file'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await _saveToDevice(file);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveToDevice(File sourceFile) async {
    try {
      final String filename = sourceFile.path.split('/').last;
      final Uint8List bytes = await sourceFile.readAsBytes();

      final Uri? saved = await FilePicker.saveFile(
        dialogTitle: 'Save backup file',
        fileName: filename,
        bytes: bytes,
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved backup: $filename')),
        );
      }
    } catch (e) {
      debugPrint('Saving the backup failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save the file. Try again, or choose '
                'another place.')));
      }
    }
  }
}
