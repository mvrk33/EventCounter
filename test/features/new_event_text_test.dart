import 'package:event_counter/features/care/providers/care_reminders_provider.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/fake_devices.dart' show event;
import 'classic_app.dart';

void main() {
  useClassicApp();

  testWidgets('what was typed outside the app is read in the form',
      (WidgetTester tester) async {
    await showScreen(tester, const LookHome());
    ProviderScope.containerOf(tester.element(find.byType(LookHome)))
        .read(newEventTextProvider.notifier)
        .open("mum's birthday 5 jan");
    await settleApp(tester);
    expect(find.byType(EventFormPage), findsOneWidget);
    expect(find.text("mum's birthday 5 jan"), findsWidgets);
    expect(find.textContaining('5 January'), findsWidgets);
    await closeApp(tester);
  });

  testWidgets('a milestone in the widget opens its own page',
      (WidgetTester tester) async {
    await tester.runAsync(() => eventsBox.put('e', event('e', title: 'Party')));
    await showScreen(tester, const LookHome());
    ProviderScope.containerOf(tester.element(find.byType(LookHome)))
        .read(openedEventProvider.notifier)
        .open('e#milestone:1000 days');
    await settleApp(tester);
    final MilestonePage page = tester.widget(find.byType(MilestonePage));
    expect((page.eventId, page.label), ('e', '1000 days'));
    // A second tap on the widget does not open it twice.
    ProviderScope.containerOf(tester.element(find.byType(MilestonePage)))
        .read(openedEventProvider.notifier)
        .open('e#milestone:1000 days');
    await settleApp(tester);
    expect(find.byType(MilestonePage, skipOffstage: false), findsOneWidget);
    await closeApp(tester);
  });
}
