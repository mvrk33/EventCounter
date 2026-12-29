import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';

/// What was saved from an inbox already. If confirming it failed, it comes again,
/// and the user may have taken it back in the app since.
class SavedIds {
  SavedIds(this._key);

  /// In the settings of this phone.
  final String _key;

  Box<dynamic> get _settings => Hive.box<dynamic>(HiveBoxes.settings);
  List<dynamic> get _ids =>
      _settings.get(_key) as List<dynamic>? ?? const <dynamic>[];

  bool contains(String id) => _ids.contains(id);

  Future<void> add(String id) {
    final List<dynamic> before = _ids;
    return _settings.put(_key, <dynamic>[
      ...before.skip(before.length < 100 ? 0 : before.length - 99),
      id,
    ]);
  }
}

/// Takes what was ticked in notifications and widgets without the app, the inbox, into the
/// app and then hands a new plan to Android. The order matters: a plan made
/// before the inbox was read would bring back what was done. Only one round runs
/// at a time.
///
/// The app may end at any point. What was not confirmed comes again and must
/// count once, and until a new plan arrives the old one goes on.
abstract class InboxSync<T> {
  /// Null if reading failed.
  @protected
  Future<List<T>?> readInbox();

  /// Returns once the tick is stored. False leaves it in the inbox, as this
  /// version cannot save it, and does not hold up the plan.
  @protected
  Future<bool> save(T tick);

  /// Removes these from the inbox. Returns whether that worked.
  @protected
  Future<bool> confirm(List<T> ticks);

  /// Must read what is stored at that moment. Returns whether it arrived.
  @protected
  Future<bool> sendPlan();

  static const Duration _debounceTime = Duration(milliseconds: 250);

  Timer? _debounce;
  Timer? _retry;
  Future<void>? _running;
  bool _isAsked = false;
  bool _isDisposed = false;
  int _failures = 0;

  @protected
  bool get isDisposed => _isDisposed;

  /// Never fails. If a round is running, another one follows it, as that one may
  /// have read the inbox or what is stored already.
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
        debugPrint('Updating the notifications failed: $e');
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
    final List<T>? ticks = await readInbox();
    // Without knowing what was done, no plan: Android goes on with the old one.
    if (ticks == null || _isDisposed) return false;
    final List<T> saved = <T>[];
    bool isSaved = true;
    for (final T tick in ticks) {
      try {
        if (await save(tick)) saved.add(tick);
      } catch (e) {
        debugPrint('Saving a tick failed: $e');
        isSaved = false;
      }
    }
    final bool isConfirmed = await confirm(saved);
    // What is stored lacks some of the inbox, so a plan would be too old.
    if (!isSaved || _isDisposed) return false;
    // If they are not confirmed, they are stored all the same.
    return await sendPlan() && isConfirmed;
  }
}
