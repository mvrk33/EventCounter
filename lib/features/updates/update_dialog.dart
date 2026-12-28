import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/utils/links.dart';
import '../events/providers/events_provider.dart';
import '../habits/providers/habits_provider.dart';
import 'update_service.dart';

/// Says what is new in [update], and downloads and installs it. Does nothing if
/// something else has been opened over the page of [context].
Future<void> showUpdateDialog(
    BuildContext context, UpdateService updates, AppUpdate update) async {
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
  await showDialog<void>(
    context: context,
    // A tap beside it must not end a download.
    barrierDismissible: false,
    builder: (_) => UpdateDialog(updates: updates, update: update),
  );
  await updates.markShown(update);
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.updates, required this.update});

  final UpdateService updates;
  final AppUpdate update;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isLoading = false;
  int _bytes = 0;
  File? _file;
  String? _message;

  UpdateFile? get _apk => widget.update.apk;

  static String _megabytes(int bytes) => (bytes / 1000000).toStringAsFixed(0);

  Future<void> _download() async {
    final UpdateFile apk = _apk!;
    setState(() {
      _isLoading = true;
      _bytes = 0;
      _message = null;
    });
    try {
      final File file = await widget.updates.download(
        apk,
        isCancelled: () => !mounted,
        onProgress: (int bytes) {
          // One step for every percent is enough to look at.
          if (mounted && (bytes - _bytes) * 100 >= apk.size) {
            setState(() => _bytes = bytes);
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _file = file;
      });
      await _install();
    } catch (e) {
      debugPrint('Downloading the update failed: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _message = 'The download failed. Check your connection and that the '
            'phone has free storage, then try again.';
      });
    }
  }

  Future<void> _install() async {
    String? message;
    try {
      final InstallStart start = await widget.updates.install(_file!);
      // For example because Android has cleared it away. Then load it again.
      if (start == InstallStart.refused) _file = null;
      message = switch (start) {
        InstallStart.started => null,
        InstallStart.needsPermission =>
          'Allow Event Counter to install updates, come back and tap Install.',
        InstallStart.refused => 'This file cannot be installed as an update.',
      };
    } catch (e) {
      debugPrint('Installing the update failed: $e');
      message = 'Android could not open the update.';
    }
    if (mounted) setState(() => _message = message);
  }

  @override
  Widget build(BuildContext context) {
    final AppUpdate update = widget.update;
    final UpdateFile? apk = _apk;
    return AlertDialog(
      title: Text('Version ${update.version} is available'),
      content: SingleChildScrollView(
        // Back to the top, where something new is shown.
        key: ValueKey<(bool, String?)>((_isLoading, _message)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_message != null) ...<Widget>[
              Text(_message!,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
            ],
            if (_isLoading) ...<Widget>[
              Text('Downloading, ${_megabytes(_bytes)} of '
                  '${_megabytes(apk!.size)} MB'),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _bytes / apk.size),
              const SizedBox(height: 12),
            ],
            Text('Your events and settings are kept.'
                '${update.notes.isEmpty ? '' : '\n\n${update.notes}'}'),
            if (!_isLoading)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => openLink(context, update.page),
                  child: const Text('Open in the browser'),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          // Closing the dialog also ends the download.
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_isLoading ? 'Cancel' : 'Later'),
        ),
        if (apk != null)
          FilledButton(
            onPressed: _isLoading
                ? null
                : _file == null
                    ? _download
                    : _install,
            child: Text(_file == null
                ? 'Update (${_megabytes(apk.size)} MB)'
                : 'Install'),
          ),
      ],
    );
  }
}

/// Asks whether the app may look for updates, and remembers the answer.
Future<void> _askForConsent(BuildContext context, UpdateService updates) async {
  final bool? agreed = await showDialog<bool>(
    context: context,
    // The answer counts, so not by a tap beside it.
    barrierDismissible: false,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text('Look for updates?'),
      content: const SingleChildScrollView(
        child: Text(
          'Event Counter can ask GitHub about once a day whether there is a new '
          'version. GitHub then sees the internet address of your phone, like '
          'any website you visit. Nothing about you or your events is sent.\n\n'
          'You can change this in the settings, and look for updates there '
          'yourself.',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('No, thanks'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Yes'),
        ),
      ],
    ),
  );
  // Null if Back was pressed. Then ask again another time.
  if (agreed != null) await updates.setAutomatic(agreed);
}

/// Checks because the user asked for it, so it always says how that went.
Future<void> checkForUpdate(BuildContext context, UpdateService updates) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  AppUpdate? update;
  try {
    update = await updates.check();
  } catch (e) {
    debugPrint('Looking for an update failed: $e');
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not look for updates. Check your connection and '
            'try again.')));
    return;
  }
  if (update == null) {
    messenger.showSnackBar(
        const SnackBar(content: Text('You have the latest version.')));
    return;
  }
  if (context.mounted) await showUpdateDialog(context, updates, update);
}

/// Asks once whether the app may look for updates. If so, tells the user about a
/// new version when the app is opened, unless they are in the middle of
/// something.
class UpdateNotice extends ConsumerStatefulWidget {
  const UpdateNotice({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends ConsumerState<UpdateNotice> {
  late final AppLifecycleListener _listener;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(updateServiceProvider).cleanUp().ignore();
      _check();
    });
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  bool get _hasItems =>
      ref.read(eventsProvider).isNotEmpty ||
      ref.read(habitsProvider).isNotEmpty;

  static Future<bool> _isUsed(UpdateService updates) async {
    try {
      return await updates.isUsed;
    } catch (_) {
      return false;
    }
  }

  Future<void> _check() async {
    if (_isChecking) return;
    _isChecking = true;
    try {
      final UpdateService updates = ref.read(updateServiceProvider);
      // Not as the first thing somebody sees of the app.
      if (updates.isUndecided && _hasItems && await _isUsed(updates)) {
        if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
        await _askForConsent(context, updates);
      }
      final AppUpdate? update = await updates.checkQuietly();
      if (update == null || !mounted) return;
      await showUpdateDialog(context, updates, update);
    } finally {
      _isChecking = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
