import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/pin_security_service.dart';
import '../../care/providers/care_provider.dart';
import '../../events/providers/events_provider.dart';
import '../../events/services/export_service.dart';
import '../../folders/providers/folders_provider.dart';
import '../../habits/providers/habits_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../import_backup.dart';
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
    final PinSecurityService pinSecurity = ref.read(pinSecurityServiceProvider);
    final BackupData backup = BackupData(
      events: ref.watch(eventsProvider),
      habits: ref.watch(habitsProvider),
      folders: ref.watch(foldersProvider),
      care: ref.watch(careProvider),
    );
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Backup and files',
      subtitle: 'Without an account, as a file you keep yourself',
      children: <Widget>[
        SettingsGroup(
          title: 'Save',
          children: <Widget>[
            SettingsTile(
              picture: 'inbox_tray',
              title: 'Export a backup',
              subtitle: backup.isEmpty
                  ? 'Nothing to export yet'
                  : describeBackup(backup.events.length, backup.habits.length,
                      backup.folders.length, backup.care.length),
              value: 'JSON',
              onTap: backup.isEmpty
                  ? null
                  : () => _export(() =>
                      _exportService.exportJson(backup, security: pinSecurity)),
            ),
            SettingsTile(
              picture: 'clipboard',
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
              picture: 'file_folder',
              title: 'Import',
              subtitle: 'A backup or a table',
              onTap: _import,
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

  Future<void> _import() async {
    if (_isMovingData) return;
    _isMovingData = true;
    try {
      await importBackup(context, _exportService);
    } finally {
      _isMovingData = false;
    }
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
