import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/event_actions.dart';
import 'package:event_counter/features/events/services/event_share_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/fake_devices.dart' show event;

void main() {
  test('the shared picture says today on the day itself', () {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final EventModel trip =
        event('e').copyWith(category: 'Travel', date: today);
    for (final EventMode mode in EventMode.values) {
      expect(shareSubtitle(trip.copyWith(mode: mode)), 'Travel • Today');
    }
    expect(
        shareSubtitle(trip.copyWith(
            date: DateTime(now.year, now.month, now.day - 3),
            mode: EventMode.countup)),
        'Travel • 3 days since');
  });

  testWidgets('a very long title fits on the shared picture',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: const EventShareService().buildShareCard(
          emoji: '🎂',
          title: 'Summer trip ' * 40,
          subtitle: 'Travel • 1 year 2 months 3 days left ' * 5,
          color: Colors.blue,
        ),
      ),
    ));
    // Anything that does not fit is reported as an error.
    expect(find.text('Event Counter').hitTestable(), findsOneWidget);
  });
}
