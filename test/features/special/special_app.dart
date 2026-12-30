import 'package:event_counter/core/auth_service.dart';
import 'package:event_counter/core/sync_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart';
import 'fake_facts.dart';

EventModel eventOn(String title, DateTime date,
        {EventRecurrence recurrence = EventRecurrence.once,
        String category = 'Other'}) =>
    EventModel(
      id: title,
      title: title,
      date: date,
      category: category,
      color: 0xFFA92440,
      emoji: '🗓️',
      notes: '',
      mode: EventMode.countdown,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      createdAt: DateTime(2026, 12),
      updatedAt: DateTime(2026, 12),
      recurrence: recurrence,
    );

EventModel ourWedding() =>
    eventOn('Our wedding', DateTime(2024, 4, 7), category: 'Anniversary');

List<Override> specialOverrides(DayFacts facts) => <Override>[
      authServiceProvider.overrideWithValue(auth),
      syncServiceProvider.overrideWithValue(sync),
      notificationServiceProvider.overrideWithValue(notifications),
      todayProvider.overrideWithValue(drawnDay),
      dayFactsProvider.overrideWith((Ref ref) => facts),
    ];

/// Shows [page] with the facts of the drawings on the day of the drawings.
Future<ProviderContainer> showSpecial(
  WidgetTester tester,
  Widget page, {
  DayFacts? facts,
  List<EventModel> events = const <EventModel>[],
  Size size = const Size(390, 844),
  double text = 1,
  AppLook look = AppLook.classic,
  Brightness brightness = Brightness.light,
  bool isStill = false,
}) async {
  await tester.runAsync(() => eventsBox
      .putAll(<String, EventModel>{for (final EventModel e in events) e.id: e}));
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: specialOverrides(facts ?? FakeFacts()),
    child: MaterialApp(
      theme: look.theme(brightness),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(text), disableAnimations: isStill),
        child: child!,
      ),
      home: page,
    ),
  ));
  addTearDown(() => tester.runAsync(GoogleFonts.pendingFonts));
  await settleApp(tester);
  return ProviderScope.containerOf(tester.element(find.byWidget(page)));
}
