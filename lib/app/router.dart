import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../core/auth_service.dart';
import '../core/hive_boxes.dart';
import '../core/sync_service.dart';
import '../features/auth/screens/lock_step_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/restore_data_screen.dart';
import '../features/looks/look.dart';
import '../features/looks/pages/look_home.dart';

/// Whether the user chose to continue without an account. Remembered, so that
/// guests go straight to the board on the next launch.
final StateProvider<bool> guestModeProvider = StateProvider<bool>((Ref ref) {
  return _settings?.get(_guestModeKey) == true;
});
const String _guestModeKey = 'guest_mode';

Box<dynamic>? get _settings => Hive.isBoxOpen(HiveBoxes.settings)
    ? Hive.box<dynamic>(HiveBoxes.settings)
    : null;

final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
  final AuthService auth = ref.read(authServiceProvider);
  final _GoRouterRefreshStream refresh = _GoRouterRefreshStream(auth.authStateChanges);
  ref.onDispose(refresh.dispose);
  ref.listen<bool>(guestModeProvider,
      (_, bool isGuest) => _settings?.put(_guestModeKey, isGuest));
  // Signing in ends guest mode, so that signing out leads to the login screen.
  final StreamSubscription<Object?> signIns =
      auth.authStateChanges.listen((Object? user) {
    if (user != null) {
      ref.read(guestModeProvider.notifier).state = false;
    } else {
      // Whoever comes next starts with the events, not with the settings.
      ref.read(settingsOpenProvider.notifier).state = false;
    }
  });
  ref.onDispose(signIns.cancel);

  final GoRouter router = GoRouter(
    initialLocation: '/login',
    refreshListenable: refresh,
    redirect: (context, state) {
      final bool isSignedIn = ref.read(authServiceProvider).isSignedIn;
      final bool isGuestMode = ref.read(guestModeProvider);
      final bool isOnLogin = state.matchedLocation == '/login';
      final bool isOnRestore = state.matchedLocation == '/restore';

      if (isSignedIn && isOnLogin) {
        final SyncService sync = ref.read(syncServiceProvider);
        return sync.hasCompletedRestoreScreen && !sync.hasOtherAccountData
            ? '/home'
            : '/restore';
      }
      if (!isSignedIn && isOnRestore) {
        return '/login';
      }
      if (!isSignedIn && isGuestMode && isOnLogin) {
        return '/home';
      }
      if (!isSignedIn && !isGuestMode && !isOnLogin) {
        return '/login';
      }
      // The last step for someone new, also if the app was closed before it.
      if (state.matchedLocation == '/home' && hasLockStep) return '/lock-step';
      return null;
    },
    routes: <GoRoute>[
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const LookHome(),
      ),
      GoRoute(
        path: '/lock-step',
        builder: (context, state) => const LockStepScreen(),
      ),
      GoRoute(
        path: '/restore',
        builder: (context, state) => const RestoreDataScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _GoRouterRefreshStream extends ChangeNotifier {
  _GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((dynamic _) {
      notifyListeners();
    });
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

