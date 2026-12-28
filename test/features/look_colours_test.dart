import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/looks/colour_math.dart';
import 'package:event_counter/features/looks/colour_scheme.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/look_colours_page.dart';
import 'package:event_counter/features/looks/pages/own_colour_page.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart' hide contrast;

void main() {
  useClassicApp();

  group('stored choices', () {
    const LookColours all = LookColours(
      accent: Tint(120, 40),
      background: Tint(0, 0),
      trueBlack: true,
      strongText: true,
    );

    test('come back as they were', () {
      expect(LookColours.fromStored(all.toStored()), all);
      expect(LookColours.fromStored(const LookColours().toStored()),
          const LookColours());
    });

    test('that are damaged become the default on their own', () {
      expect(LookColours.fromStored(null), const LookColours());
      expect(LookColours.fromStored('blue'), const LookColours());
      for (final Object? bad in <Object?>[
        3,
        <String, Object?>{},
        <String, Object?>{'hue': 360, 'strength': 5},
        <String, Object?>{'hue': 1.5, 'strength': 5},
        <String, Object?>{'hue': 5, 'strength': 101},
      ]) {
        expect(
            LookColours.fromStored(
                <String, Object?>{...all.toStored(), 'accent': bad, 'new': 1}),
            all.withAccent(null));
      }
      expect(
          LookColours.fromStored(
              <String, Object?>{...all.toStored(), 'black': 'yes'}),
          all.change(trueBlack: false));
    });

    test('are written and read again', () async {
      final ProviderContainer container = ProviderContainer();
      container.read(lookColoursProvider.notifier).change((_) => all);
      container.dispose();
      final ProviderContainer restarted = ProviderContainer();
      expect(restarted.read(lookColoursProvider), all);
      restarted.dispose();
      expect(Hive.box<dynamic>(HiveBoxes.settings).get(lookColoursKey), isMap);
    });
  });

  test('a colour code becomes a hue and a strength', () {
    expect(colourFromCode('2F6B5'), isNull);
    expect(colourFromCode('2F6B5G'), isNull);
    expect(colourFromCode(' #2f6b5e '), const Color(0xFF2F6B5E));
    expect(accentTintOf(const Color(0xFF808080)).strength, lessThan(3));
    expect(accentTintOf(const Color(0xFF1C5FB8)).hue, closeTo(257, 6));
    expect(backgroundTintOf(const Color(0xFFFFFFFF)).strength, 0);
  });

  group('the colours for an accent', () {
    final List<ColourScheme> schemes = <ColourScheme>[
      for (final Tint? tint in readyAccents.values)
        if (tint != null) ColourScheme.of(tint.hue, tint.strength),
      for (int hue = 0; hue < 360; hue += 15)
        for (final int strength in <int>[0, 50, 100])
          ColourScheme.of(hue, strength),
    ];
    double closest(List<Color> colours) => <double>[
          for (final (int i, Color a) in colours.indexed)
            for (final Color b in colours.skip(i + 1)) colourDistance(a, b),
        ].reduce((double a, double b) => a < b ? a : b);

    test('are twelve that can be read with white and told apart', () {
      for (final ColourScheme scheme in schemes) {
        final String why = '${scheme.hue} ${scheme.colours.map(hexOf)}';
        expect(scheme.colours, hasLength(lookColors.length));
        for (final Color colour in scheme.colours) {
          expect(contrast(colour, Colors.white), greaterThanOrEqualTo(4.5),
              reason: why);
        }
        expect(closest(scheme.colours), greaterThan(0.03), reason: why);
      }
      // Those on offer are about as different as those of the form.
      final double usual = closest(lookColors.map(Color.new).toList());
      for (final Tint tint in readyAccents.values.whereType<Tint>()) {
        final ColourScheme scheme = ColourScheme.of(tint.hue, tint.strength);
        expect(closest(scheme.colours),
            greaterThan(tint.strength < 50 ? 0.03 : usual * 0.85),
            reason: '${tint.hue} $usual');
      }
    });

    test('keep different colours different', () {
      final List<int> stored = <int>[
        ...lookColors,
        for (final MaterialColor c in Colors.primaries) c.toARGB32(),
        0xFFD8433B, 0xFF1769C2, 0xFFB8327E, 0xFF7A4FC0, 0xFF0F766E, //
      ];
      for (final ColourScheme scheme in schemes) {
        final List<Color> drawn = stored.map(scheme.colourOf).toList();
        expect(drawn.toSet(), hasLength(stored.toSet().length),
            reason: '${scheme.hue}');
        for (final Color colour in drawn) {
          expect(contrast(colour, Colors.white), greaterThanOrEqualTo(4.5));
        }
      }
      // White and black are colours too.
      expect(schemes.first.colourOf(0x00FFFFFF), isNotNull);
      expect(schemes.first.colourOf(0xFF000000), isNotNull);
    });

    test('are other ones for the two balloons', () {
      for (final ColourScheme scheme in schemes) {
        final SceneArt art = SceneArt.empty(Brightness.light,
            scene: Scene.birthday, scheme: scheme);
        expect(
            colourDistance(art.accent, scheme.decor(const Color(0xFFFFCC44))),
            greaterThan(0.15));
      }
      expect(ColourScheme.of(235, 90).decor(Colors.white), Colors.white);
    });

    test('leave the number and the name on a picture readable', () {
      for (final ColourScheme scheme in schemes) {
        for (final Scene scene in Scene.values) {
          for (int seed = 0; seed < 6; seed++) {
            for (final bool night in <bool>[false, true]) {
              final SceneColors c =
                  SceneColors.of(scene, seed, night: night, scheme: scheme);
              final String why = '${scheme.hue} ${scene.name} $night';
              expect(contrast(c.ink, c.sky), greaterThanOrEqualTo(4.5),
                  reason: why);
              expect(contrast(c.onGround, c.ground), greaterThanOrEqualTo(4.5),
                  reason: why);
              expect(contrast(c.onDeep, c.deep), greaterThanOrEqualTo(4.5),
                  reason: why);
            }
          }
        }
      }
    });
  });

  testWidgets('events are drawn in the colours of the accent',
      (WidgetTester tester) async {
    Future<List<Color>> drawn(Tint? accent, Brightness brightness) async {
      late List<Color> shapes;
      await tester.pumpWidget(MaterialApp(
        theme: AppLook.tiles.theme(brightness, LookColours(accent: accent)),
        themeAnimationStyle: AnimationStyle.noAnimation,
        home: Builder(builder: (BuildContext context) {
          shapes = <Color>[
            for (final int color in lookColors) shapeColor(context, color),
          ];
          return const SizedBox();
        }),
      ));
      return shapes;
    }

    expect((await drawn(null, Brightness.light)).map(hexOf),
        lookColors.map((int c) => hexOf(Color(c))));
    for (final Brightness brightness in Brightness.values) {
      final List<Color> ocean = await drawn(readyAccents['Ocean'], brightness);
      final List<Color> berry = await drawn(readyAccents['Berry'], brightness);
      expect(ocean.toSet(), hasLength(12));
      for (int i = 0; i < 12; i++) {
        expect(ocean[i], isNot(berry[i]));
        expect(contrast(ocean[i], Colors.white), greaterThanOrEqualTo(4.5));
      }
    }
    await tester.runAsync(GoogleFonts.pendingFonts);
  });

  for (final AppLook look in AppLook.values) {
    for (final Brightness brightness in Brightness.values) {
      final LookStyle base = look.views.style(brightness);

      test('${look.name} ${brightness.name} stays as it is without a choice',
          () {
        expect(styleWith(base, const LookColours()), same(base));
        expect(styleWith(base, const LookColours(trueBlack: true)),
            isDarkStyle(base) ? isNot(same(base)) : same(base));
      });

      test('${look.name} ${brightness.name} can be read in every colour', () {
        final List<Tint?> tints = <Tint?>[
          null,
          const Tint(0, 0),
          for (int hue = 0; hue < 360; hue += 30)
            for (final int strength in <int>[40, 100]) Tint(hue, strength),
        ];
        void check(LookColours colours) {
          final LookStyle style = styleWith(base, colours);
          final String why = '${colours.toStored()}';
          void atLeast(Color a, Color b, double least, String what) =>
              expect(contrast(a, b), greaterThanOrEqualTo(least),
                  reason: '$what $why');
          final List<Color> papers = <Color>[
            style.ground, style.card, style.soft, //
          ];
          for (final Color paper in papers) {
            atLeast(style.ink, paper, 4.5, 'ink');
            atLeast(style.dim, paper, 4.5, 'dim');
            atLeast(style.link, paper, 4.5, 'link');
            atLeast(style.accent, paper, 4.5, 'accent');
          }
          atLeast(style.onAccent, style.accent, 4.5, 'on accent');
          atLeast(style.onButton ?? style.onAccent,
              style.button ?? style.accent, 4.5, 'button');
          atLeast(style.ink, style.doneSoft, 4.5, 'ink on done');
          if (style.chosen case final Color chosen) {
            atLeast(style.ink, chosen, 4.5, 'chosen');
            atLeast(style.accent, chosen, 3, 'check on chosen');
          }
          if (style.fieldLine case final Color line) {
            atLeast(line, style.ground, 3, 'field');
            atLeast(line, style.card, 3, 'field');
          }
          if (style.error case final Color error) {
            for (final Color paper in papers) {
              atLeast(error, paper, 4.5, 'error');
            }
          }
          // Not worse than the look itself, which may be below 3 with it.
          for (final (Color paper, Color before) in <(Color, Color)>[
            (style.ground, base.ground),
            (style.card, base.card),
          ]) {
            final double was = contrast(base.done, before);
            atLeast(style.done, paper, was < 3 ? was - 0.35 : 3, 'done');
          }
          if (colours.accent case final Tint accent) {
            // Grey has no other hue to turn to.
            expect(colourDistance(style.accent, style.done),
                greaterThanOrEqualTo(accent.strength == 0 ? 0.08 : 0.1),
                reason: 'like done $why');
          }
        }

        for (final Tint? background in tints) {
          for (final bool on in <bool>[false, true]) {
            check(LookColours(
                background: background, trueBlack: on, strongText: on));
          }
        }
        for (final Tint? accent in tints) {
          for (final Tint? background in <Tint?>[
            null, const Tint(90, 100), const Tint(270, 100), //
          ]) {
            for (final bool black in <bool>[false, true]) {
              check(LookColours(
                  accent: accent, background: background, trueBlack: black));
            }
          }
        }
      });

      if (isDarkStyle(base)) {
        test('${look.name} ${brightness.name}: cards stand out from true black',
            () {
          for (final Tint? tint in readyBackgrounds.values) {
            final LookStyle style =
                styleWith(base, LookColours(background: tint, trueBlack: true));
            expect(style.ground, const Color(0xFF000000));
            expect(contrast(style.card, style.ground), greaterThan(1.08));
            expect(contrast(style.line, style.card), greaterThan(1.2));
          }
        });
      }

      testWidgets('${look.name} ${brightness.name}: stronger text',
          (WidgetTester tester) async {
        final LookStyle style =
            styleWith(base, const LookColours(strongText: true));
        expect(contrast(style.dim, style.card),
            greaterThan(contrast(base.dim, base.card)));
        FontWeight of(LookStyle style, FontWeight weight) =>
            style.body(textStyle: TextStyle(fontWeight: weight)).fontWeight!;
        expect(of(style, FontWeight.w400).value,
            greaterThan(of(base, FontWeight.w400).value));
        expect(of(style, FontWeight.w700), of(base, FontWeight.w700));
        await tester.runAsync(GoogleFonts.pendingFonts);
      });
    }
  }

  testWidgets('the page changes the whole app at once, and back',
      (WidgetTester tester) async {
    await showApp(
      tester,
      Consumer(
        builder: (_, WidgetRef ref, __) => MaterialApp(
          theme: ref
              .watch(lookProvider)
              .theme(Brightness.light, ref.watch(lookColoursProvider)),
          darkTheme: ref
              .watch(lookProvider)
              .theme(Brightness.dark, ref.watch(lookColoursProvider)),
          themeMode: ref.watch(themeModeProvider),
          themeAnimationStyle: AnimationStyle.noAnimation,
          home: const SettingsScreen(),
        ),
      ),
    );
    tester.view
      ..physicalSize = const Size(400, 2800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pump();
    ProviderContainer container() =>
        ProviderScope.containerOf(tester.element(find.byType(Scaffold).last),
            listen: false);
    LookColours colours() => container().read(lookColoursProvider);
    LookStyle style() =>
        LookStyle.of(tester.element(find.byType(Scaffold).last));

    expect(find.byType(LookColoursPage), findsNothing);
    await tapText(tester, 'Look and colours');
    expect(find.byType(LookColoursPage), findsOneWidget);
    expect(find.text('Original colours'), findsNothing);

    await tapText(tester, 'Lavender');
    await tapText(tester, 'Sage');
    expect(colours().accent, readyAccents['Lavender']);
    expect(colours().background, readyBackgrounds['Sage']);
    expect(style().accent,
        isNot(AppLook.classic.views.style(Brightness.light).accent));

    await tapText(tester, 'Dark');
    expect(isDarkStyle(style()), isTrue);
    await tapText(tester, 'True black');
    expect(style().ground, const Color(0xFF000000));
    await tapText(tester, 'Stronger text');
    expect(colours().strongText, isTrue);

    final LookColours before = colours();
    await tapText(tester, 'Original colours');
    expect(colours().hasOwnColours, isFalse);
    expect(colours().trueBlack, isTrue);
    // Also after the page is closed.
    Navigator.of(tester.element(find.byType(LookColoursPage))).pop();
    await settleApp(tester);
    expect(find.byType(LookColoursPage), findsNothing);
    await tapText(tester, 'Undo');
    expect(colours(), before);
    await closeApp(tester);
  });

  testWidgets('an own colour is mixed or typed', (WidgetTester tester) async {
    await showScreen(tester, const LookColoursPage());
    LookColours colours() =>
        ProviderScope.containerOf(tester.element(find.byType(LookColoursPage)),
                listen: false)
            .read(lookColoursProvider);
    await tapText(tester, 'Your own');
    expect(find.byType(OwnColourPage), findsOneWidget);
    expect(find.text('Your background'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zz-12');
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ZZZZZZ');
    await tester.pump();
    expect(find.textContaining('Use 6 letters'), findsOneWidget);
    Navigator.of(tester.element(find.byType(OwnColourPage))).pop();
    await settleApp(tester);
    expect(colours().hasOwnColours, isFalse);

    await tester.tap(find.text('Your own').first);
    await settleApp(tester);
    await tester.enterText(find.byType(TextField), '1F7A4D');
    await tester.pump();
    expect(find.text('Colour: Green'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '#1C5FB8');
    await tester.pump();
    expect(find.textContaining('Shown as'), findsOneWidget);
    expect(find.text('Colour: Blue'), findsOneWidget);
    await tapText(tester, 'Use this colour');
    expect(find.byType(OwnColourPage), findsNothing);
    expect(colours().accent, accentTintOf(const Color(0xFF1C5FB8)));
    await tapText(tester, 'Undo');
    expect(colours().accent, isNull);
    await closeApp(tester);
  });

  testWidgets('screen readers hear which colour is chosen',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await showScreen(tester, const LookColoursPage());
    await tapText(tester, 'Coral');
    expect(
        tester.getSemantics(find.bySemanticsLabel('Coral')),
        isSemantics(
            label: 'Coral',
            isButton: true,
            hasTapAction: true,
            hasCheckedState: true,
            isChecked: true,
            isInMutuallyExclusiveGroup: true));
    await tester.tap(find.text('Your own').first);
    await settleApp(tester);
    expect(find.bySemanticsLabel('Example of how the app will look'),
        findsOneWidget);
    semantics.dispose();
    await closeApp(tester);
  });
}
