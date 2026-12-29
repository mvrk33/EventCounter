import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/first_pictures.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart' show folder;
import 'classic_app.dart';

void main() {
  useClassicApp();

  testWidgets('the first screen comes with its pictures',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    await tester.runAsync(() async {
      for (final (int i, (String title, String emoji)) in <(String, String)>[
        ('Our first date', '💕'), ('Beach trip', '✈️'), //
        ('Dentist', '🦷'), ('Exam', '📚'),
      ].indexed) {
        await eventsBox.put(
            title,
            EventModel.fromMap(<String, dynamic>{
              'id': title,
              'title': title,
              'emoji': emoji,
              'date': DateTime(now.year, now.month, now.day + 3 + i)
                  .toIso8601String(),
            }));
      }
      await foldersBox.put('f', folder('f', name: 'Dog'));
      final ProviderContainer container =
          ProviderContainer(overrides: <Override>[
        authServiceProvider.overrideWithValue(auth),
        syncServiceProvider.overrideWithValue(sync),
        notificationServiceProvider.overrideWithValue(notifications),
      ]);
      await loadFirstPictures(container, 1);
      container.dispose();
    });
    // Nothing is read here: what is not in memory would be missing.
    await showScreen(tester, const LookHome(), size: const Size(412, 892));
    int seen = 0;
    for (final Element picture in find.byType(FluentPicture).evaluate()) {
      // The other events to swipe to are beside the screen.
      final Rect place = tester.getRect(find.byWidget(picture.widget));
      if (!place.overlaps(const Offset(0, 0) & const Size(412, 892))) continue;
      seen++;
      final RawImage image = tester.widget<RawImage>(find.descendant(
          of: find.byWidget(picture.widget), matching: find.byType(RawImage)));
      expect(image.image, isNotNull,
          reason: (picture.widget as FluentPicture).name);
    }
    expect(seen, greaterThan(9));
    await closeApp(tester);
  });
}
