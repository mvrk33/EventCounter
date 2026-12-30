// Writes pictures of the pages about special days:
//   flutter test test/special_shots.dart --dart-define=OUT=C:/some/folder
// Others: --dart-define=WIDTH=320 --dart-define=TEXT=200 --dart-define=DARK=true
import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/special/day_facts.dart';
import 'package:event_counter/features/special/pages/discover_view.dart';
import 'package:event_counter/features/special/pages/festivals_page.dart';
import 'package:event_counter/features/special/pages/firsts_page.dart';
import 'package:event_counter/features/special/pages/great_day_page.dart';
import 'package:event_counter/features/special/pages/great_days_page.dart';
import 'package:event_counter/features/special/pages/kumbh_page.dart';
import 'package:event_counter/features/special/pages/people_page.dart';
import 'package:event_counter/features/special/pages/plan_visit_page.dart';
import 'package:event_counter/features/special/pages/pushkaralu_page.dart';
import 'package:event_counter/features/special/pages/share_day_page.dart';
import 'package:event_counter/features/special/pages/sky_of_day.dart';
import 'package:event_counter/features/special/pages/sky_page.dart';
import 'package:event_counter/features/special/pages/special_settings_page.dart';
import 'package:event_counter/features/special/widgets/day_star.dart';
import 'package:event_counter/features/widgets/widgets_page.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'features/classic_app.dart';
import 'features/special/fake_facts.dart';
import 'features/special/special_app.dart';

const String out = String.fromEnvironment('OUT');
const int width = int.fromEnvironment('WIDTH', defaultValue: 390);
const int height = int.fromEnvironment('HEIGHT', defaultValue: 844);
const int text = int.fromEnvironment('TEXT', defaultValue: 100);
const bool dark = bool.fromEnvironment('DARK');
const String only = String.fromEnvironment('ONLY');

void main() {
  useClassicApp();

  testWidgets('shots of special days', (WidgetTester tester) async {
    await tester.runAsync(() async {
      for (final File f in Directory(
              '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter'}'
              '/bin/cache/artifacts/material_fonts')
          .listSync()
          .whereType<File>()) {
        final String name = f.path.toLowerCase();
        if (!name.endsWith('materialicons-regular.otf')) continue;
        await (FontLoader('MaterialIcons')
              ..addFont(Future<ByteData>.value(
                  f.readAsBytesSync().buffer.asByteData())))
            .load();
      }
    });
    tester.view
      ..physicalSize = const Size(width * 2, height * 2)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final EventModel wedding = ourWedding();
    await tester.runAsync(() => eventsBox.put(wedding.id, wedding));

    Future<void> shoot(String name, Widget page,
        [Future<void> Function()? then]) async {
      if (!name.contains(only)) return;
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: specialOverrides(FakeFacts()),
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppLook.classic
                .theme(dark ? Brightness.dark : Brightness.light),
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(text / 100),
                  padding: const EdgeInsets.only(top: 34, bottom: 14)),
              child: child!,
            ),
            home: page,
          ),
        ),
      ));
      await tester.runAsync(() => loadFluent(<(String, double)>[
            for (final String name in fluentNames.values)
              for (final double size in <double>[32, 48, 64, 128]) (name, size),
          ], 2));
      Future<void> settle() async {
        for (int i = 0; i < 4; i++) {
          await tester.runAsync(GoogleFonts.pendingFonts);
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await settle();
      if (then != null) {
        await then();
        await settle();
      }
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final ui.Image image = await (key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
        final ByteData? png =
            await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    // Android can add widgets.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('event_counter/app'),
        (MethodCall call) async => call.method == 'canPinWidgets' ? true : null);
    await shoot('widgets', const WidgetsPage());

    final DayFacts facts = FakeFacts();
    final GreatDay river = facts.greatDay('pushkaralu-godavari-2027')!;
    await shoot(
        'discover',
        Builder(
          builder: (BuildContext context) => Scaffold(
            backgroundColor: LookStyle.of(context).ground,
            body: const SafeArea(
                child: CustomScrollView(slivers: <Widget>[DiscoverView()])),
          ),
        ));
    Future<void> sky(String name, DateTime day, EventModel event,
            [DateTime? other]) =>
        shoot(name, Consumer(builder: (BuildContext context, WidgetRef ref, _) {
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    openSky(context, day: day, event: event, other: other),
                child: const Text('Open'),
              ),
            ),
          );
        }), () => tester.tap(find.text('Open')));
    await sky('sky-wedding', DateTime(2024, 4, 7), wedding);
    await sky('sky-ugadi', DateTime(2027, 4, 7), wedding, DateTime(2024, 4, 7));
    await sky(
        'sky-birthday',
        DateTime(2021, 10, 15),
        wedding.copyWith(
            title: "Aarav's birthday",
            date: DateTime(2021, 10, 15),
            recurrence: EventRecurrence.yearly));
    await shoot('great-days', const GreatDaysPage());
    await shoot('great-day', GreatDayPage(river));
    await shoot('great-day-unknown',
        GreatDayPage(facts.greatDay('pushkaralu-krishna-2028')!));
    await shoot('pushkaralu', const PushkaraluPage());
    await shoot('kumbh', const KumbhPage());
    await shoot('festivals', const FestivalsPage());
    await shoot('sky-page', const SkyPage());
    await shoot('people', const PeoplePage(),
        () => tester.enterText(find.byType(TextField), 'kalam'));
    await shoot('firsts', const FirstsPage());
    await shoot('plan', PlanVisitPage(river));
    await shoot('settings', const SpecialSettingsPage());
    await shoot(
        'share',
        ShareDayPage(
            day: DateTime(2024, 4, 7),
            about: 'Our wedding',
            moon: facts.moonOn(DateTime(2024, 4, 7)),
            facts: facts.on(DateTime(2024, 4, 7))));
    await shoot(
        'star',
        Scaffold(
          backgroundColor: const Color(0xFFA92440),
          body: Center(child: DayStar(event: wedding)),
        ));
    await closeApp(tester);
  });
}
