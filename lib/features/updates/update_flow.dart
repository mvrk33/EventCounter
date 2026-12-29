import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_service.dart';

enum UpdateStep { offer, downloading, ready, downloadFailed, installFailed }

/// The way of one update from being found to being installed. The page about
/// updates and the card on top of the app show the same one, so a download goes
/// on while the user looks at something else.
final ChangeNotifierProvider<UpdateFlow> updateFlowProvider =
    ChangeNotifierProvider<UpdateFlow>(
        (Ref ref) => UpdateFlow(ref.watch(updateServiceProvider)),
        dependencies: <ProviderOrFamily>[updateServiceProvider]);

class UpdateFlow extends ChangeNotifier {
  UpdateFlow(this.updates);

  final UpdateService updates;

  /// The newer version, once one was found.
  AppUpdate? get update => _update;
  AppUpdate? _update;

  bool get isLooking => _isLooking;
  bool _isLooking = false;

  /// Whether the last look failed.
  bool get couldNotLook => _couldNotLook;
  bool _couldNotLook = false;

  UpdateStep get step => _step;
  UpdateStep _step = UpdateStep.offer;

  int get bytes => _bytes;
  int _bytes = 0;

  /// What went wrong, or what to do before the update can be installed.
  String? get message => _message;
  String? _message;

  File? _file;
  bool _isInstalling = false;
  bool _isGone = false;

  /// Counts the downloads: a cancelled one ends when it is no longer the last.
  int _run = 0;

  bool get isBusy => _isLooking || _step == UpdateStep.downloading;

  @override
  void dispose() {
    _isGone = true;
    super.dispose();
  }

  void _tell() {
    if (!_isGone) notifyListeners();
  }

  void _show(UpdateStep step, [String? message]) {
    _step = step;
    _message = message;
    _tell();
  }

  /// Offers [update], unless it is on its way already.
  void found(AppUpdate update) {
    if (_update?.version == update.version && _step != UpdateStep.offer) return;
    if (_step == UpdateStep.downloading) return;
    _update = update;
    _file = null;
    _couldNotLook = false;
    _show(UpdateStep.offer);
  }

  /// Because the user asked for it, so it always says how that went.
  Future<void> look() async {
    if (isBusy) return;
    _isLooking = true;
    _couldNotLook = false;
    _tell();
    try {
      final AppUpdate? update = await updates.check();
      if (update == null) {
        _update = null;
        _step = UpdateStep.offer;
      } else {
        // Its notes are shown once more after it was installed.
        await updates.markOffered(update);
        found(update);
      }
    } catch (e) {
      debugPrint('Looking for an update failed: $e');
      _couldNotLook = true;
    }
    _isLooking = false;
    _tell();
  }

  Future<void> download() async {
    final AppUpdate? update = _update;
    final UpdateFile? apk = update?.apk;
    if (update == null || apk == null || _step == UpdateStep.downloading) {
      return;
    }
    final int run = ++_run;
    bool isOver() => _isGone || run != _run;
    updates.markStarted(update).ignore();
    _bytes = 0;
    _show(UpdateStep.downloading);
    try {
      final File file = await updates.download(
        apk,
        isCancelled: isOver,
        onProgress: (int bytes) {
          // One step for every percent is enough to look at.
          if (!isOver() && (bytes - _bytes) * 100 >= apk.size) {
            _bytes = bytes;
            _tell();
          }
        },
      );
      if (isOver()) return;
      _file = file;
      _show(UpdateStep.ready);
      await install();
    } catch (e) {
      debugPrint('Downloading the update failed: $e');
      if (isOver()) return;
      _show(
          UpdateStep.downloadFailed,
          'Check your connection and that the phone has free storage, then '
          'try again.');
    }
  }

  Future<void> install() async {
    final File? file = _file;
    // A second tap would open Android's screen twice.
    if (_isInstalling || file == null) return;
    _isInstalling = true;
    UpdateStep step = UpdateStep.ready;
    String? message;
    try {
      switch (await updates.install(file)) {
        case InstallStart.started:
          break;
        case InstallStart.needsPermission:
          message = 'Allow Event Counter to install updates, come back and tap '
              'Install.';
        case InstallStart.refused:
          // For example because Android has cleared it away. Then load it again.
          _file = null;
          step = UpdateStep.installFailed;
          message = 'This file cannot be installed as an update. Try again to '
              'download it once more.';
      }
    } catch (e) {
      debugPrint('Installing the update failed: $e');
      step = UpdateStep.installFailed;
      message = 'Android could not open the update.';
    }
    _isInstalling = false;
    _show(step, message);
  }

  /// Goes on where it failed.
  Future<void> tryAgain() => _file == null ? download() : install();

  /// Ends a download, and offers the update again.
  void cancel() {
    if (_step != UpdateStep.downloading) return;
    _run++;
    updates.markStopped().ignore();
    _show(UpdateStep.offer);
  }

  /// This version no longer comes up by itself.
  Future<void> skip() async {
    final AppUpdate? update = _update;
    if (update == null) return;
    await updates.markShown(update);
    _tell();
  }
}
