import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../core/hive_boxes.dart';
import '../core/pin_security_service.dart';
import '../core/sync_service.dart';
import '../features/auth/screens/app_lock_screen.dart';
import '../features/looks/look.dart';
import '../features/looks/look_colours.dart';
import '../shared/theme/app_theme.dart';
import 'router.dart';

class EventCounterApp extends ConsumerStatefulWidget {
  const EventCounterApp({
    super.key,
    this.startupError,
    this.recovered = const <DamagedBox>[],
    this.onRetry,
  });

  final StorageException? startupError;

  /// Copies of damaged files, of which the app could only read a part.
  final List<DamagedBox> recovered;

  /// Starts the app again after a [startupError].
  final Future<void> Function()? onRetry;

  @override
  ConsumerState<EventCounterApp> createState() => _EventCounterAppState();
}

class _EventCounterAppState extends ConsumerState<EventCounterApp>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _connection;
  late bool _showsDamage =
      widget.startupError != null || widget.recovered.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(pinSecurityServiceProvider).applyPreviewProtection();
    // Nothing may be synced while a part of the data is not open.
    if (widget.startupError != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeApp();
    });
  }

  @override
  void dispose() {
    _connection?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// While locked, Back leaves the app instead of reaching hidden screens. The
  /// app stays open in the background, so unsaved input is not lost.
  @override
  Future<bool> didPopRoute() async {
    if (!ref.read(appLockedProvider)) return false;
    await const MethodChannel('event_counter/app')
        .invokeMethod<bool>('moveToBackground');
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.startupError == null) {
      // Returns right away if that was done a moment ago.
      ref.read(syncServiceProvider).refreshIfStale().ignore();
    }
    // Lock the app when it goes to background if app lock is enabled.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final PinSecurityService pinSecurity =
          ref.read(pinSecurityServiceProvider);
      if (pinSecurity.isAppLockEnabled &&
          !ref.read(confirmingIdentityProvider)) {
        ref.read(appLockedProvider.notifier).state = true;
      }
    }
  }

  Future<void> _initializeApp() async {
    try {
      final SyncService sync = ref.read(syncServiceProvider);
      _connection = sync.onConnected
          .listen((_) => sync.refreshIfStale().ignore(), onError: (_) {});
      await sync.replayPendingSync();
    } catch (e) {
      // Tried again when the app comes back to the front.
      debugPrint('The first sync failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final bool isLocked = ref.watch(appLockedProvider);
    final AppLook look = ref.watch(lookProvider);
    final LookColours colours = ref.watch(lookColoursProvider);

    if (_showsDamage) {
      return MaterialApp(
        title: 'Event Counter',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        debugShowCheckedModeBanner: false,
        // Behind the lock, as the files can be saved from here.
        builder: (_, Widget? child) => _behindLock(child, isLocked: isLocked),
        home: _DamageScreen(
          error: widget.startupError,
          recovered: widget.recovered,
          onContinue: () async {
            if (widget.startupError == null) {
              setState(() => _showsDamage = false);
            } else {
              await widget.onRetry?.call();
            }
          },
        ),
      );
    }

    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Event Counter',
      theme: look.theme(Brightness.light, colours),
      darkTheme: look.theme(Brightness.dark, colours),
      themeMode: themeMode,
      // The screens change with the look, so its colours must not lag behind.
      themeAnimationStyle: AnimationStyle.noAnimation,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (_, Widget? child) => _behindLock(child, isLocked: isLocked),
    );
  }

  /// The app stays loaded behind the lock, unpainted, so that unlocking is
  /// instant and does not lose the current screen or unsaved input.
  Widget _behindLock(Widget? child, {required bool isLocked}) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Offstage(
          offstage: isLocked,
          child: TickerMode(
            enabled: !isLocked,
            child: ExcludeFocus(
              excluding: isLocked,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
        if (isLocked)
          // Messages of the app, which can name an event, must not appear on
          // the lock screen.
          ScaffoldMessenger(
            child: AppLockScreen(
              onUnlocked: () {
                ref.read(appLockedProvider.notifier).state = false;
              },
            ),
          ),
      ],
    );
  }
}

/// Says that the app could not start, or that it could only read a part of its
/// data if there is no [error].
class _DamageScreen extends StatefulWidget {
  const _DamageScreen({
    required this.error,
    required this.recovered,
    required this.onContinue,
  });

  final StorageException? error;

  /// Copies of the files of which the rest is in use.
  final List<DamagedBox> recovered;
  final Future<void> Function() onContinue;

  @override
  State<_DamageScreen> createState() => _DamageScreenState();
}

class _DamageScreenState extends State<_DamageScreen> {
  static const String _checkSettings =
      'Check the settings, and turn the app lock on again if you used it.';

  /// While the app starts again or a file is moved.
  bool _isBusy = false;

  StorageException? get error => widget.error;

  /// The files that could not be opened. Only these may be set aside.
  List<DamagedBox> get damaged => error?.damaged ?? const <DamagedBox>[];

  /// What the files hold, for example "events and habits".
  static String _contentsOf(Iterable<DamagedBox> boxes) {
    final List<String> names = <String>{
      for (final DamagedBox box in boxes)
        switch (box.name) {
          HiveBoxes.events => 'events',
          HiveBoxes.habits => 'habits',
          HiveBoxes.folders => 'folders',
          HiveBoxes.care => 'reminders',
          _ => 'settings',
        },
    }.toList();
    return names.length < 3
        ? names.join(' and ')
        : '${names.take(names.length - 1).join(', ')} and ${names.last}';
  }

  /// Only this file holds the app lock.
  static bool _haveSettings(List<DamagedBox> boxes) =>
      boxes.any((DamagedBox box) => box.name == HiveBoxes.settings);

  String get _contents => _contentsOf(damaged);

  String get _message {
    final List<DamagedBox> recovered = widget.recovered;
    final bool isStorageFull = error?.isStorageFull ?? false;
    return <String>[
      if (damaged.isNotEmpty)
        'The file with your $_contents is damaged and could not be opened. '
            'Nothing was deleted.'
      else if (error != null)
        'Your data could not be opened. Nothing was deleted.',
      if (isStorageFull)
        'Your phone has no free storage. Free some space and try again.'
      else if (error != null && damaged.isEmpty)
        'Please try again, or restart your phone if that does not help.',
      if (recovered.isNotEmpty)
        'The file with your ${_contentsOf(recovered)} was '
            '${error == null ? '' : 'also '}damaged, so some of them may be '
            'missing. A copy of the damaged file was kept.',
      if (_haveSettings(recovered)) _checkSettings,
    ].join(' ');
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Iterable<DamagedBox> get _shareable => <DamagedBox>[
        ...damaged,
        ...widget.recovered,
      ].where((DamagedBox box) => box.canBeShared);

  Future<void> _saveCopies(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      for (final DamagedBox box in _shareable) {
        await FilePicker.saveFile(
          dialogTitle: 'Save damaged file',
          fileName: '${box.name}.hive',
          bytes: await box.file.readAsBytes(),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
          SnackBar(content: Text('The file could not be saved: $error')));
    }
  }

  Future<void> _startWithout(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool hasSettings = _haveSettings(damaged);
    final String synced =
        _contentsOf(damaged.where((DamagedBox box) => box.canBeShared));
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('Start without your $_contents?'),
        content: Text(<String>[
          'The app will start as if you had no $_contents.',
          if (synced.isNotEmpty)
            'If you sync with an account, the $synced in your cloud backup come '
                'back.',
          'The damaged file stays on this phone, but the app cannot open it '
              'again.',
          if (hasSettings) _checkSettings,
        ].join(' ')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Start without'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      // The app lock may have been on, and is off afterwards.
      if (hasSettings && !await _confirmIdentity()) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Could not confirm your identity. Nothing was '
                'changed.')));
        return;
      }
      for (final DamagedBox box in damaged) {
        await box.setAside();
      }
      await widget.onContinue();
    } catch (error) {
      messenger.showSnackBar(SnackBar(
          content: Text('The damaged file could not be moved: $error')));
    }
  }

  static Future<bool> _confirmIdentity() async {
    final LocalAuthentication auth = LocalAuthentication();
    // Without a screen lock there is nothing to confirm with.
    if (!await auth.isDeviceSupported()) return true;
    try {
      return await auth.authenticate(
        localizedReason: 'Confirm your identity to start without your settings',
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                Text(
                  error == null ? 'Some data was damaged' : 'Startup failed',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(_message, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _isBusy ? null : () => _run(widget.onContinue),
                  child: Text(error == null ? 'Continue' : 'Try again'),
                ),
                if (_shareable.isNotEmpty)
                  TextButton(
                    onPressed: _isBusy ? null : () => _saveCopies(context),
                    child: const Text('Save the damaged file'),
                  ),
                if (error != null && damaged.isNotEmpty)
                  TextButton(
                    onPressed: _isBusy
                        ? null
                        : () => _run(() => _startWithout(context)),
                    child: Text('Start without your $_contents'),
                  ),
                if (error != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    '$error',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
