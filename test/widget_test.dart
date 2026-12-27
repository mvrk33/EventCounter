import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:event_counter/app/app.dart';
import 'package:event_counter/app/router.dart';
import 'package:event_counter/core/sync_service.dart';

void main() {
  GoRouter buildTestRouter() {
    return GoRouter(
      initialLocation: '/home',
      routes: <GoRoute>[
        GoRoute(
          path: '/home',
          builder: (_, __) => const _TestHomeScreen(),
        ),
      ],
    );
  }

  testWidgets('app shows the routed screen without a loading step',
      (WidgetTester tester) async {
    final GoRouter router = buildTestRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          routerProvider.overrideWithValue(router),
          // Force init path to throw early so this test stays fully deterministic.
          syncServiceProvider.overrideWith((Ref ref) => throw StateError('test init error')),
        ],
        child: const EventCounterApp(),
      ),
    );

    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Test Home Ready'), findsOneWidget);

    // Fonts load in the background and must not finish after the test.
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
  });

  testWidgets('startup health: app does not get stuck on loading screen',
      (WidgetTester tester) async {
    final GoRouter router = buildTestRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          routerProvider.overrideWithValue(router),
          syncServiceProvider.overrideWith((Ref ref) => throw StateError('test init error')),
        ],
        child: const EventCounterApp(),
      ),
    );

    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Test Home Ready'), findsOneWidget);

    // Fonts load in the background and must not finish after the test.
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
  });
}

class _TestHomeScreen extends StatelessWidget {
  const _TestHomeScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Text('Test Home Ready'),
      ),
    );
  }
}
