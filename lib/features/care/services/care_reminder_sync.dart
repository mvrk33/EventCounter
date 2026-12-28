import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'care_reminders.dart';

/// Takes what was ticked in notifications into the app and then hands a new plan
/// to Android, in the order that [CareReminders] asks for. Only one round runs at
/// a time.
///
/// The app may end at any point. What was not confirmed comes again and counts
/// once, and until a new plan arrives the old one goes on.
class CareReminderSync {
  CareReminderSync({
    required CareReminders reminders,
    required Future<bool> Function(CareTick tick) save,
    required CareReminderPlan Function() plan,
  })  : _reminders = reminders,
        _save = save,
        _plan = plan;

  final CareReminders _reminders;

  /// Returns once the tick is stored. False leaves it in the inbox, as this
  /// version cannot save it, and does not hold up the plan.
  final Future<bool> Function(CareTick tick) _save;

  /// Must read what is stored at that moment.
  final CareReminderPlan Function() _plan;

  static const Duration _debounceTime = Duration(milliseconds: 250);

  Timer? _debounce;
  Timer? _retry;
  Future<void>? _running;
  bool _isAsked = false;
  bool _isDisposed = false;
  int _failures = 0;

  /// Never fails. If a round is running, another one follows it, as that one may
  /// have read the inbox or the tasks already.
  Future<void> run() {
    if (_isDisposed) return Future<void>.value();
    _debounce?.cancel();
    _retry?.cancel();
    _isAsked = true;
    return _running ??= _runAll();
  }

  /// Like [run], once the changes have stopped for a moment.
  void runSoon() {
    if (_isDisposed) return;
    _debounce?.cancel();
    _debounce = Timer(_debounceTime, run);
  }

  /// Does now what [runSoon] is waiting to do, as the app may be closed.
  void hurry() {
    if (_debounce?.isActive ?? false) run();
  }

  void dispose() {
    _isDisposed = true;
    _debounce?.cancel();
    _retry?.cancel();
  }

  Future<void> _runAll() async {
    bool isDone = true;
    while (_isAsked && !_isDisposed) {
      _isAsked = false;
      try {
        isDone = await _runOnce();
      } catch (e) {
        debugPrint('Updating the care reminders failed: $e');
        isDone = false;
      }
    }
    // Not in whenComplete, which is a moment too late for a call in between.
    _running = null;
    _failures = isDone ? 0 : _failures + 1;
    if (!isDone && !_isDisposed) {
      // After 30 seconds, and up to half an hour when that does not help.
      _retry = Timer(
          Duration(seconds: 30 << math.min(_failures - 1, 6)), run);
    }
  }

  /// Returns whether everything worked.
  Future<bool> _runOnce() async {
    final List<CareTick>? ticks = await _reminders.readInbox();
    // Without knowing what was done, no plan: Android goes on with the old one.
    if (ticks == null || _isDisposed) return false;
    final List<CareTick> saved = <CareTick>[];
    bool isSaved = true;
    for (final CareTick tick in ticks) {
      try {
        if (await _save(tick)) saved.add(tick);
      } catch (e) {
        debugPrint('Saving a tick failed: $e');
        isSaved = false;
      }
    }
    final bool isConfirmed = await _reminders.confirm(saved);
    // The tasks do not have all of the inbox, so a plan would be too old.
    if (!isSaved || _isDisposed) return false;
    // If they are not confirmed, the tasks have them all the same.
    return await _reminders.sendPlan(_plan()) && isConfirmed;
  }
}
