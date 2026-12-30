import 'package:event_counter/features/care/providers/care_reminders_provider.dart';
import 'package:event_counter/features/looks/pages/care_list_page.dart';
import 'package:event_counter/features/looks/pages/folder_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/pages/discover_view.dart';
import 'package:event_counter/features/special/pages/great_day_page.dart';
import 'package:event_counter/features/special/pages/sky_of_day.dart';
import 'package:event_counter/features/special/pages/sky_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fake_devices.dart' show folder;
import '../classic_app.dart';
import '../special/fake_facts.dart';
import '../special/special_app.dart';

/// What the taps on widgets open.
void main() {
  useClassicApp();

  Finder page<T extends Widget>() => find.byType(T, skipOffstage: false);

  Future<void> open(WidgetTester tester, String name) async {
    ProviderScope.containerOf(tester.element(page<LookHome>()))
        .read(openedPageProvider.notifier)
        .open(name);
    await settleApp(tester);
  }

  Future<ProviderContainer> start(WidgetTester tester, [DayFacts? facts]) =>
      showSpecial(tester, const LookHome(), facts: facts, isStill: true);

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settleApp(tester);
  }

  testWidgets('the Moon, today and a folder', (WidgetTester tester) async {
    await tester.runAsync(() => foldersBox.put('f', folder('f')));
    await start(tester);
    await open(tester, 'sky');
    // The same widget once more.
    await open(tester, 'sky');
    expect(page<SkyPage>(), findsOneWidget);
    await back(tester);
    expect(page<SkyPage>(), findsNothing);

    await open(tester, 'today');
    await open(tester, 'today');
    expect(page<SkyOfDay>(), findsOneWidget);
    await back(tester);
    expect(page<SkyOfDay>(), findsNothing);

    await open(tester, 'folder/f');
    expect(page<FolderPage>(), findsOneWidget);
    await back(tester);
    // Deleted, or from a newer version.
    await open(tester, 'folder/gone');
    await open(tester, 'anything');
    expect(ModalRoute.of(tester.element(page<LookHome>()))!.isCurrent,
        isTrue);
    await closeApp(tester);
  });

  testWidgets('tabs, or a page over what is open', (WidgetTester tester) async {
    await start(tester);
    await open(tester, 'reminders');
    expect(page<NotificationsScreen>(), findsOneWidget);
    await open(tester, 'discover');
    expect(page<DiscoverView>(), findsOneWidget);
    expect(ModalRoute.of(tester.element(page<LookHome>()))!.isCurrent,
        isTrue);

    await open(tester, 'sky');
    await open(tester, 'reminders');
    // Nothing that is open is lost.
    expect(page<SkyPage>(), findsOneWidget);
    expect(page<CareListPage>(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a great day waits for the facts', (WidgetTester tester) async {
    final ProviderContainer container = await start(tester, const NoFacts());
    await open(tester, 'great/pushkaralu-godavari-2027');
    expect(page<GreatDayPage>(), findsNothing);
    container.read(dayFactsProvider.notifier).state = FakeFacts();
    await settleApp(tester);
    expect(page<GreatDayPage>(), findsOneWidget);
    await back(tester);
    // By its series, the next one.
    await open(tester, 'great/ugadi');
    expect(tester.widget<GreatDayPage>(page<GreatDayPage>()).day.id, 'ugadi-2027');
    await back(tester);
    await open(tester, 'great/unknown');
    expect(page<DiscoverView>(), findsOneWidget);
    await closeApp(tester);
  });
}
