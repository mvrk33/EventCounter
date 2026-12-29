import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/share/share_photo.dart';
import 'package:event_counter/features/share/share_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'share_words_test.dart' show inDays, made;

Future<ui.Image> _picture(int width, int height) {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFF00FF00), BlendMode.src);
  return recorder.endRecording().toImage(width, height);
}

void main() {
  late Box<dynamic> settings;
  final EventModel wedding = made('Our wedding', inDays(-1000));

  setUp(() async {
    settings =
        await Hive.openBox<dynamic>(HiveBoxes.settings, bytes: Uint8List(0));
    await Hive.openBox<dynamic>(HiveBoxes.syncMeta, bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  Future<void> open(WidgetTester tester,
      {EventModel? event,
      Size size = const Size(412, 900),
      double text = 1,
      Brightness brightness = Brightness.light,
      Future<ui.Image?> Function()? pick,
      Future<void> Function(Uint8List, Rect?)? share}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: AppLook.classic.theme(brightness),
      builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!),
      home: SharePage(
          event: event ?? wedding,
          pick: pick ?? () async => null,
          share: share ?? (_, __) async {}),
    ));
    await tester.pump();
  }

  ShareCard shown(WidgetTester tester) =>
      tester.widget<ShareCard>(find.byType(ShareCard).first);

  testWidgets('shares a sharp picture of the card',
      (WidgetTester tester) async {
    for (final bool story in <bool>[false, true]) {
      Uint8List? png;
      await open(tester, share: (Uint8List bytes, _) async => png = bytes);
      if (story) {
        await tester.ensureVisible(find.text('Story'));
        await tester.tap(find.text('Story'));
        await tester.pump();
      }
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Share'));
        for (int i = 0; i < 100 && png == null; i++) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        final ui.Codec codec = await ui.instantiateImageCodec(png!);
        final ui.Image image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (1080, story ? 1920 : 1350));
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('says so if sharing fails, and can try again',
      (WidgetTester tester) async {
    await open(tester, share: (_, __) async => throw StateError('no'));
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Share'));
      for (int i = 0;
          i < 100 && find.byType(SnackBar).evaluate().isEmpty;
          i++) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(find.text('The card could not be shared.'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Share'))
            .onPressed,
        isNotNull);
  });

  testWidgets('remembers the style, the size, the line below and the names',
      (WidgetTester tester) async {
    await open(tester);
    expect(shown(tester).style, ShareStyle.own);
    expect(shown(tester).hasMark, isTrue);
    await tester.enterText(find.byType(TextField), 'Meera & Arjun');
    await tester.tap(find.text('Simple'));
    await tester.pump();
    await tester.ensureVisible(find.text('Story'));
    await tester.tap(find.text('Story'));
    await tester.pump();
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(shown(tester).words.words.name, 'Meera & Arjun');

    await open(tester);
    expect(shown(tester).style, ShareStyle.simple);
    expect(shown(tester).isStory, isTrue);
    expect(shown(tester).hasMark, isFalse);
    expect(shown(tester).words.words.name, 'Meera & Arjun');
    // They are other people's, and so not in the file that a phone backs up.
    expect('${settings.toMap()}', isNot(contains('Meera')));
    // The names belong to one event.
    await open(tester, event: wedding.copyWith(id: 'other'));
    expect(shown(tester).words.words.name, isEmpty);

    await open(tester);
    await tester.ensureVisible(find.byTooltip('As it was'));
    await tester.tap(find.byTooltip('As it was'));
    await tester.pump();
    expect(shown(tester).words.words.name, isEmpty);
    expect(const ShareStore().wordsOf(wedding.id), isNull);
  });

  testWidgets('the place on a ticket can be changed',
      (WidgetTester tester) async {
    final EventModel trip = made('Family trip', inDays(7));
    await open(tester, event: trip);
    await tester.enterText(find.widgetWithText(TextField, 'Place'), 'Kerala');
    await tester.pump();
    expect(shown(tester).words.place, 'Kerala');
    await open(tester, event: trip);
    expect(shown(tester).words.place, 'Kerala');
    expect(find.widgetWithText(TextField, 'Kerala'), findsOneWidget);
    // Nothing else has a place.
    await open(tester);
    expect(find.widgetWithText(TextField, 'Place'), findsNothing);
  });

  testWidgets('forgets what was written for a deleted event',
      (WidgetTester tester) async {
    const ShareStore store = ShareStore();
    await tester.runAsync(() async {
      for (final String id in <String>['a', 'b', 'c']) {
        await store.setWords(id, 'Meera');
        await store.setPlace(id, 'Goa');
      }
      await store.forget('a');
      expect((store.wordsOf('a'), store.placeOf('a')), (null, null));
      expect((store.wordsOf('b'), store.placeOf('b')), ('Meera', 'Goa'));
      await store.keepOnly(<String>{'c'});
      expect((store.wordsOf('b'), store.placeOf('b')), (null, null));
      expect((store.wordsOf('c'), store.placeOf('c')), ('Meera', 'Goa'));
    });
  });

  testWidgets('the shared picture goes once the other app has read it',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      final Directory folder = await Directory.systemTemp.createTemp('share');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'),
              (_) async => folder.path);
      final File own = File('${folder.path}/$sharedPictureName');
      final File copy = File('${folder.path}/share_plus/$sharedPictureName');
      final File other = File('${folder.path}/export.json');
      for (final File file in <File>[own, copy, other]) {
        await file.create(recursive: true);
      }
      await deleteSharedPicture();
      expect(await own.exists() && await copy.exists(), isTrue);
      final DateTime before = DateTime.now().subtract(const Duration(hours: 2));
      for (final File file in <File>[own, copy, other]) {
        await file.setLastModified(before);
      }
      await deleteSharedPicture();
      expect(await own.exists() || await copy.exists(), isFalse);
      expect(await other.exists(), isTrue);
      // Nothing is there any more.
      await deleteSharedPicture();
      await folder.delete(recursive: true);
    });
  });

  testWidgets('forgets the names with the other data',
      (WidgetTester tester) async {
    const ShareStore store = ShareStore();
    await tester.runAsync(() async {
      for (int i = 0; i < 230; i++) {
        await store.setWords('$i', 'Meera');
      }
      expect(store.wordsOf('0'), isNull);
      expect(store.wordsOf('229'), 'Meera');
      expect(store.wordsOf('229#milestone:100 days'), 'Meera');
      await store.clear();
      expect(store.wordsOf('229'), isNull);
    });
  });

  testWidgets('a photo is asked for at once and never kept',
      (WidgetTester tester) async {
    ui.Image? next;
    int asked = 0;
    Future<ui.Image?> pick() async {
      asked++;
      return next;
    }

    await open(tester, pick: pick);
    await tester.tap(find.text('Photo'));
    await tester.pump();
    // Nothing chosen: everything stays as it was.
    expect(asked, 1);
    expect(shown(tester).style, ShareStyle.own);

    next = await tester.runAsync(() => _picture(20, 30));
    await tester.tap(find.text('Photo'));
    await tester.pump();
    await tester.pump();
    expect(shown(tester).style, ShareStyle.photo);
    expect(shown(tester).photo, same(next));
    expect(find.text('Another photo'), findsOneWidget);
    expect(settings.toMap().values.whereType<Uint8List>(), isEmpty);

    await open(tester, pick: pick);
    expect(shown(tester).style, ShareStyle.own);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a photo is made as small as the card needs it',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      Future<(int, int)> sizeOf(int w, int h) async {
        final ByteData data = (await (await _picture(w, h))
            .toByteData(format: ui.ImageByteFormat.png))!;
        final ui.Image image = await photoFrom(data.buffer.asUint8List());
        return (image.width, image.height);
      }

      expect(await sizeOf(4000, 3000), (1893, 1420));
      expect(await sizeOf(3000, 4000), (1080, 1440));
      expect(await sizeOf(600, 800), (600, 800));
      expect(photoFrom(Uint8List.fromList(<int>[1, 2, 3])), throwsA(anything));
    });
  });

  testWidgets('fits on small phones, with large text and at night',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[
      Size(320, 568), Size(412, 900), Size(900, 412), Size(1200, 800), //
    ]) {
      for (final double text in <double>[1, 2]) {
        for (final Brightness brightness in Brightness.values) {
          for (final EventModel e in <EventModel>[
            wedding,
            made("Mum's birthday", inDays(7)),
            made('Trip to Goa', inDays(7)),
          ]) {
            await open(tester,
                event: e, size: size, text: text, brightness: brightness);
            expect(tester.takeException(), isNull, reason: '$size $text');
            await tester.drag(
                find.byType(SingleChildScrollView), const Offset(0, -2000));
            await tester.pump();
            expect(tester.takeException(), isNull, reason: '$size $text');
          }
        }
      }
    }
  });

  testWidgets('can be used with a screen reader', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await open(tester);
    expect(find.bySemanticsLabel(RegExp('^Card: 1000 days married')),
        findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Style: Rings')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
