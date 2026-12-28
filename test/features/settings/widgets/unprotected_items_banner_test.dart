import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/settings/widgets/unprotected_items_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSync extends Fake implements SyncService {
  int taken = 0;

  @override
  Future<bool> takeUnprotectedItems() async {
    taken++;
    return true;
  }
}

void main() {
  testWidgets('items without encryption are only added if the user says so',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final _FakeSync sync = _FakeSync();
    int closed = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[syncServiceProvider.overrideWithValue(sync)],
      child: MaterialApp(
        theme: AppLook.values.first.theme(Brightness.light),
        home: Scaffold(
          body: UnprotectedItemsBanner(count: 2, onClose: () => closed++),
        ),
      ),
    ));
    Future<void> settle() async {
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pumpAndSettle();
    }

    await settle();
    expect(find.text('2 items left out'), findsOneWidget);

    await tester.tap(find.text('2 items left out'));
    await settle();
    await tester.tap(find.text('Leave out'));
    await settle();
    expect((sync.taken, closed), (0, 1));

    await tester.tap(find.text('2 items left out'));
    await settle();
    await tester.tap(find.text('Add them'));
    await settle();
    expect((sync.taken, closed), (1, 1));
    expect(find.text('Added and encrypted.'), findsOneWidget);
  });
}
