import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/looks/app_icon.dart';
import 'package:event_counter/features/looks/app_icon_art.dart';
import 'package:event_counter/features/looks/app_icon_picture.dart';
import 'package:event_counter/features/looks/colour_math.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/pages/look_colours_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../tool/app_icons.dart';
import 'classic_app.dart' hide contrast;

/// Git may write other line ends on Windows.
String read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  useClassicApp();

  group('the icon', () {
    test('is that of the look without an accent', () {
      expect(<AppIcon>[
        for (final AppLook look in AppLook.values) iconFor(look, null),
      ], <AppIcon>[
        AppIcon.classic,
        AppIcon.tiles,
        AppIcon.colour,
        AppIcon.night,
        AppIcon.blocks,
      ]);
    });

    test('is that of a ready accent in every look', () {
      expect(accentIcons.keys,
          readyAccents.keys.where((String name) => name != 'Original'));
      for (final AppLook look in AppLook.values) {
        for (final String name in accentIcons.keys) {
          expect(iconFor(look, readyAccents[name]), accentIcons[name],
              reason: name);
        }
      }
    });

    test('is that of the nearest ready accent for an own colour', () {
      AppIcon of(int hue, [int strength = 80]) =>
          iconFor(AppLook.classic, Tint(hue, strength));
      expect(of(240), AppIcon.ocean);
      expect(of(260), AppIcon.ocean);
      expect(of(160), AppIcon.forest);
      expect(of(100), AppIcon.forest);
      expect(of(60), AppIcon.sunset);
      // Around the end of the circle.
      expect(of(0), AppIcon.berry);
      expect(of(359), AppIcon.berry);
      expect(of(10), AppIcon.coral);
      expect(of(300, 25), AppIcon.lavender);
      expect(of(300, 24), AppIcon.graphite);
      expect(of(20, 0), AppIcon.graphite);
      for (int hue = 0; hue < 360; hue++) {
        expect(of(hue), isNot(AppIcon.graphite));
      }
    });

    test('has the hue of its accent as its ground', () {
      for (final MapEntry<String, AppIcon>(:String key, :AppIcon value)
          in accentIcons.entries) {
        final double turn =
            (toOklch(Color(value.ground)).h - readyAccents[key]!.hue).abs();
        expect(turn > 180 ? 360 - turn : turn, lessThan(5), reason: key);
      }
    });
  });

  group('can be made out:', () {
    const Color paper = Color(iconPaper);
    for (final AppIcon icon in AppIcon.values) {
      test(icon.name, () {
        final Color ground = Color(icon.ground);
        final Color head = Color(icon.head);
        expect(contrast(const Color(iconInk), paper), greaterThan(4.5));
        // On a light ground, the page is only seen by its top.
        expect(contrast(ground, head), greaterThan(2.5));
        // The owner chose this one to glow.
        if (icon != AppIcon.night) {
          expect(contrast(Color(icon.circle), paper), greaterThanOrEqualTo(3));
        }
      });
    }

    test('those of the accents, each part', () {
      for (final AppIcon icon in accentIcons.values) {
        final Color ground = Color(icon.ground);
        expect(contrast(ground, paper), greaterThanOrEqualTo(3),
            reason: icon.name);
        expect(contrast(ground, Color(icon.rings)), greaterThan(2.5),
            reason: icon.name);
        expect(contrast(Color(icon.head), Color(icon.rings)), greaterThan(1.4),
            reason: icon.name);
      }
    });
  });

  group('Android', () {
    final String manifest = read('android/app/src/main/AndroidManifest.xml');
    final List<String> aliases = <String>[
      for (final RegExpMatch m
          in RegExp(r'<activity-alias.*?</activity-alias>', dotAll: true)
              .allMatches(manifest))
        m[0]!,
    ];
    String? value(String element, String name) =>
        RegExp('android:$name="([^"]*)"').firstMatch(element)?[1];

    test('has the files that tool/app_icons.dart writes', () {
      final Map<String, String> files = androidIconFiles();
      for (final MapEntry<String, String>(:String key, value: String text)
          in files.entries) {
        expect(read('$androidResources/$key'), text,
            reason: '$key: dart run tool/app_icons.dart');
      }
      // None is left over, or was made by flutter_launcher_icons.
      final List<String> found = <String>[
        for (final File file in Directory(androidResources)
            .listSync(recursive: true)
            .whereType())
          if (file.path.contains(RegExp('ic_launcher|splash')))
            file.path
                .replaceAll(r'\', '/')
                .substring(androidResources.length + 1),
      ];
      expect(files.keys, containsAll(found));
    });

    test('has one entry for each icon, and one of them is on', () {
      expect(<String?>[
        for (final String a in aliases) value(a, 'name')
      ], <String>[
        for (final AppIcon icon in AppIcon.values) '.${icon.alias}'
      ]);
      for (final (int i, String alias) in aliases.indexed) {
        final AppIcon icon = AppIcon.values[i];
        expect(value(alias, 'targetActivity'), '.AppActivity');
        expect(value(alias, 'exported'), 'true');
        expect(value(alias, 'icon'), '@mipmap/${icon.resource}');
        expect(value(alias, 'roundIcon'), '@mipmap/${icon.resource}');
        expect(alias, contains('android.intent.category.LAUNCHER'));
        // Flutter's tools do not take "true" for granted, so it is left out.
        expect(value(alias, 'enabled'),
            icon == AppIcon.classic ? isNull : 'false');
      }
    });

    test('still has every icon of a released version', () {
      // Only add to these: a phone may show any of them.
      expect(
          <String>[for (final AppIcon icon in AppIcon.values) icon.alias],
          containsAll(<String>[
            'MainActivity', 'IconTiles', 'IconColour', 'IconNight', //
            'IconBlocks', 'IconOcean', 'IconLagoon', 'IconForest',
            'IconSunset', 'IconCoral', 'IconBerry', 'IconLavender',
            'IconGraphite',
          ]));
    });

    test('opens the app without an entry that can be off', () {
      final String activity = RegExp(r'<activity\s.*?</activity>', dotAll: true)
          .firstMatch(manifest)![0]!;
      expect(value(activity, 'name'), '.AppActivity');
      expect(activity, contains('android.intent.category.INFO'));
      expect(activity, isNot(contains('android.intent.category.LAUNCHER')));
      const String code = 'android/app/src/main/kotlin/com/mvrk/event_counter';
      for (final File file in Directory(code).listSync().whereType()) {
        expect(file.readAsStringSync(), isNot(contains('MainActivity::')));
      }
      expect(read('$code/AppIcons.kt'),
          contains('DEFAULT = "\$PLACE.${AppIcon.classic.alias}"'));
      expect(read('$code/AppActivity.kt'), contains('"setAppIcon" ->'));
    });
  });

  test('the picture in the app is the same drawing', () async {
    const int size = 216;
    for (final AppIcon icon in AppIcon.values) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      AppIconPainter(icon, false)
          .paint(ui.Canvas(recorder), Size.square(size.toDouble()));
      final ui.Image image = await recorder.endRecording().toImage(size, size);
      final ByteData bytes = (await image.toByteData())!;
      // Of a place in Android's square of 108.
      int at(double x, double y) {
        final int i = 4 *
            (((y - iconMargin) * 3).round() * size +
                ((x - iconMargin) * 3).round());
        return bytes.getUint8(i + 3) << 24 |
            bytes.getUint8(i) << 16 |
            bytes.getUint8(i + 1) << 8 |
            bytes.getUint8(i + 2);
      }

      expect(at(18.4, 18.4), 0, reason: 'the corner is cut off');
      expect(at(22, 54), icon.ground);
      expect(at(54, 35), icon.head);
      expect(at(42, 28), icon.rings);
      expect(at(39.7, 28), icon.ground);
      expect(at(29, 78), isNot(icon.ground));
      expect(at(54, 79), iconPaper);
      expect(at(47, 62), iconInk);
      expect(at(34, 61), icon.circle);
    }
  });

  group('the choice', () {
    const MethodChannel channel = MethodChannel('event_counter/app');
    final TestDefaultBinaryMessenger messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    late List<Object?> sent;
    String? onPhone;

    setUp(() {
      onPhone = 'IconTiles';
      sent = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'setAppIcon') sent.add(call.arguments);
        return call.method == 'keepAppIcon' ? onPhone : null;
      });
    });
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('changes nothing on the phone unless the user wants it', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(appIconSyncProvider);
      await pumpEventQueue();
      // An older version has changed it to this one.
      expect(container.read(appIconProvider), AppIcon.tiles);
      container.read(lookProvider.notifier).state = AppLook.night;
      await container.pump();
      expect(container.read(appIconProvider), AppIcon.tiles);
      // The one that is on, at most.
      expect(sent, <String>['IconTiles']);

      // Only asked once.
      onPhone = 'IconOcean';
      final ProviderContainer next = ProviderContainer();
      addTearDown(next.dispose);
      await next.read(keptIconProvider.notifier).keepCurrent();
      expect(next.read(keptIconProvider), AppIcon.tiles);
    });

    test('changes nothing if the phone does not say which one is on', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      onPhone = null;
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(appIconSyncProvider);
      await pumpEventQueue();
      container.read(lookProvider.notifier).state = AppLook.night;
      await container.pump();
      expect(sent, isEmpty);
      expect(Hive.box<dynamic>(HiveBoxes.settings).get(keptIconKey), isNull);
    });

    test('goes to Android at the start and after every change', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(keptIconProvider.notifier).keep(null);
      await container.read(keptIconProvider.notifier).keepCurrent();
      container.read(appIconSyncProvider);
      expect(sent, <String>['MainActivity']);
      container.read(lookProvider.notifier).state = AppLook.night;
      await container.pump();
      final LookColoursNotifier colours =
          container.read(lookColoursProvider.notifier);
      colours.change((LookColours c) => c.withAccent(readyAccents['Forest']));
      await container.pump();
      // Says nothing about the accent.
      colours.change((LookColours c) => c.change(trueBlack: true));
      await container.pump();
      expect(sent, <String>['MainActivity', 'IconNight', 'IconForest']);
    });

    test('stays when it no longer follows, also after a restart', () async {
      final ProviderContainer first = ProviderContainer();
      first.read(keptIconProvider.notifier).keep(AppIcon.berry);
      first.dispose();
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(appIconProvider), AppIcon.berry);
      container.read(lookProvider.notifier).state = AppLook.tiles;
      expect(container.read(appIconProvider), AppIcon.berry);
      container.read(keptIconProvider.notifier).keep(null);
      expect(container.read(appIconProvider), AppIcon.tiles);
    });

    test('stays if what was stored is not known', () async {
      await Hive.box<dynamic>(HiveBoxes.settings).put(keptIconKey, 'gone');
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(keptIconProvider), AppIcon.classic);
    });

    test('is not sent anywhere but on Android, and may fail', () async {
      const AppIconService service = AppIconService();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await service.choose(AppIcon.ocean);
      expect(sent, isEmpty);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(channel,
          (MethodCall call) async => throw PlatformException(code: 'no'));
      await service.choose(AppIcon.ocean);
      messenger.setMockMethodCallHandler(channel, null);
      await service.choose(AppIcon.ocean);
    });
  });

  testWidgets('the page shows the icon and can keep it',
      (WidgetTester tester) async {
    await showScreen(tester, const LookColoursPage());
    AppIcon shown() =>
        tester.widget<AppIconPicture>(find.byType(AppIconPicture)).icon;
    final Finder row = find.ancestor(
        of: find.text('App icon'), matching: find.byType(MergeSemantics));
    Switch control() => tester.widget<Switch>(
        find.descendant(of: row, matching: find.byType(Switch)));

    expect(shown(), AppIcon.classic);
    expect(control().value, isFalse);
    expect(find.textContaining('Stays as it is'), findsOneWidget);
    await tapText(tester, 'Berry');
    expect(shown(), AppIcon.classic);
    await tapText(tester, 'App icon');
    expect(control().value, isTrue);
    expect(
        find.textContaining('Many home screens then remove'), findsOneWidget);
    expect(shown(), AppIcon.berry);
    await tapText(tester, 'App icon');
    expect(control().value, isFalse);
    await tapText(tester, 'Ocean');
    expect(shown(), AppIcon.berry);
    await tapText(tester, 'App icon');
    expect(control().value, isTrue);
    expect(shown(), AppIcon.ocean);
    await closeApp(tester);
  });

  testWidgets('the page has no icon to choose on other systems',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await showScreen(tester, const LookColoursPage());
    expect(find.text('App icon'), findsNothing);
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  });
}
