import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/pin_security_service.dart';
import '../core/sync_service.dart';
import '../features/auth/screens/app_lock_screen.dart';
import '../features/looks/look.dart';
import '../features/settings/screens/settings_screen.dart';
import '../shared/theme/app_theme.dart';
import 'router.dart';

/// True when the app lock screen should be shown.
final StateProvider<bool> appLockedProvider = StateProvider<bool>(
    (Ref ref) => ref.read(pinSecurityServiceProvider).isAppLockEnabled);

class EventCounterApp extends ConsumerStatefulWidget {
  const EventCounterApp({super.key, this.startupError});

  final String? startupError;

  @override
  ConsumerState<EventCounterApp> createState() => _EventCounterAppState();
}

class _EventCounterAppState extends ConsumerState<EventCounterApp>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _connection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    if (state == AppLifecycleState.resumed) {
      // Returns right away if that was done a moment ago.
      ref.read(syncServiceProvider).refreshIfStale().ignore();
    }
    // Lock the app when it goes to background if app lock is enabled.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final PinSecurityService pinSecurity =
          ref.read(pinSecurityServiceProvider);
      if (pinSecurity.isAppLockEnabled) {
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
      // Silently handle initialization errors
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final bool isLocked = ref.watch(appLockedProvider);
    final AppLook look = ref.watch(lookProvider);

    if (widget.startupError != null) {
      return MaterialApp(
        title: 'Event Counter',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        debugShowCheckedModeBanner: false,
        home: _StartupFailureScreen(errorText: widget.startupError!),
      );
    }

    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Event Counter',
      theme: look.theme(Brightness.light),
      darkTheme: look.theme(Brightness.dark),
      themeMode: themeMode,
      // The screens change with the look, so its colours must not lag behind.
      themeAnimationStyle: AnimationStyle.noAnimation,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (BuildContext context, Widget? child) {
        // The app stays loaded behind the lock, unpainted, so that unlocking is
        // instant and does not lose the current screen or unsaved input.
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
              AppLockScreen(
                onUnlocked: () {
                  ref.read(appLockedProvider.notifier).state = false;
                },
              ),
          ],
        );
      },
    );
  }
}

class _StartupFailureScreen extends StatelessWidget {
  const _StartupFailureScreen({required this.errorText});

  final String errorText;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 12),
              const Text(
                'Startup failed',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Event Counter could not finish initialization. Please restart the app.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                errorText,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

