import 'dart:io';
import 'dart:ui' as ui;

import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/filtered_events_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/features/share/collage.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/share/share_parts.dart';
import 'package:event_counter/features/share/share_photo.dart';
import 'package:event_counter/features/share/share_store.dart';
import 'package:event_counter/features/special/fancy.dart';
import 'package:event_counter/features/special/widgets/fancy_card.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  bool hasFonts = false;

  /// The first page asks for the fonts. They come outside of the time of the
  /// test, and another frame with them.
  Future<void> waitForFonts(WidgetTester tester) async {
    if (hasFonts) return;
    hasFonts = true;
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  Future<void> open(WidgetTester tester,
      {EventModel? event,
      Size size = const Size(412, 900),
      double text = 1,
      Brightness brightness = Brightness.light,
      PicksPhotos? pick,
      Future<void> Function(Uint8List, Rect?)? share}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
      key: UniqueKey(),
      theme: AppLook.classic.theme(brightness),
      builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!),
      home: SharePage(
          event: event ?? wedding,
          pick: pick ?? (_) async => const PickedPhotos(<ui.Image>[]),
          share: share ?? (_, __) async {}),
    )));
    await tester.pump();
    await waitForFonts(tester);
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

  Future<PickedPhotos> some(WidgetTester tester, int count) async =>
      PickedPhotos((await tester.runAsync(() => Future.wait(<Future<ui.Image>>[
            for (int i = 0; i < count; i++) _picture(20 + i, 30),
          ])))!);

  testWidgets('photos are picked, swapped and removed',
      (WidgetTester tester) async {
    PickedPhotos next = const PickedPhotos(<ui.Image>[]);
    final List<int> asked = <int>[];
    Future<PickedPhotos> pick(int most) async {
      asked.add(most);
      return next;
    }

    List<int> widths() => <int>[
          for (final ui.Image image in shown(tester).photos) image.width,
        ];
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pump();
      await tester.pump();
    }

    await open(tester, pick: pick);
    // The scenery is there at once, and nothing is asked.
    await tap(find.text('Photo'));
    expect(shown(tester).style, ShareStyle.photo);
    expect(asked, isEmpty);
    await tap(find.text('Simple'));
    await tap(find.text('Add photos'));
    expect(asked, <int>[6]);
    expect(shown(tester).style, ShareStyle.simple);

    next = await some(tester, 1);
    await tap(find.text('Add photos'));
    expect(shown(tester).style, ShareStyle.photo);
    next = await some(tester, 3);
    await tap(find.byIcon(Icons.add_rounded));
    expect(asked.last, 5);
    expect(shown(tester).style, ShareStyle.collage);
    expect(widths(), <int>[20, 20, 21, 22]);

    final Finder strip = find.descendant(
        of: find.byType(PhotoStrip), matching: find.byType(CardPhoto));
    expect(strip, findsNWidgets(4));
    await tap(strip.at(0));
    await tap(strip.at(3));
    expect(widths(), <int>[22, 20, 21, 20]);
    expect(find.text('Remove photo'), findsNothing);
    await tap(strip.at(2));
    await tap(find.text('Remove photo'));
    expect(widths(), <int>[22, 20, 20]);

    // For a card with one photo, a tap shows another one.
    await tap(find.text('Photo'));
    await tap(strip.at(1));
    expect(widths(), <int>[20, 22, 20]);

    // More than there is room for.
    next = PickedPhotos((await some(tester, 3)).images, tooMany: 4);
    await tap(find.byIcon(Icons.add_rounded));
    expect(widths(), hasLength(6));
    expect(find.text('A card has room for 6 photos.'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    expect(settings.toMap().values.whereType<Uint8List>(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('photos are kept for the event in a folder of the app',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      final Directory folder = await Directory.systemTemp.createTemp('photos');
      final PhotoStore photos = PhotoStore(folder: () async => folder);
      final ShareStore store = ShareStore(photos: photos);
      Future<void> until(bool Function() isDone) async {
        for (int i = 0; i < 200 && !isDone(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(isDone(), isTrue);
      }

      final EventPhotos first = EventPhotos.open('a', store: photos)
        ..add(<ui.Image>[await _picture(4000, 3000), await _picture(30, 40)]);
      await until(() => photos.of('a').length == 2);
      expect(folder.listSync(), hasLength(2));
      first.swap(0, 1);
      first.close();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final EventPhotos again = EventPhotos.open('a', store: photos);
      expect(again.isLoading, isTrue);
      await until(() => !again.isLoading);
      expect(again.images.map((ui.Image i) => i.width), <int>[30, 1033]);
      again.removeAt(0);
      await until(() => folder.listSync().length == 1);
      again.close();

      final EventPhotos other = EventPhotos.open('b', store: photos)
        ..add(<ui.Image>[await _picture(30, 40)]);
      await until(() => photos.of('b').isNotEmpty);
      other.close();
      // Nothing of a backup or the cloud reads this box.
      expect(settings.toMap(), isEmpty);

      await store.forget('a');
      expect(photos.of('a'), isEmpty);
      expect(photos.of('b'), hasLength(1));
      expect(folder.listSync(), hasLength(1));
      await File('${folder.path}/left.png').writeAsBytes(<int>[1]);
      await store.keepOnly(<String>{'b'});
      expect(folder.listSync(), hasLength(1));
      await store.clear();
      expect(folder.listSync(), isEmpty);
      await folder.delete(recursive: true);
    });
  });

  testWidgets('counts in days, months, years or to the day',
      (WidgetTester tester) async {
    addTearDown(() => DateHelpers.countIn = CountIn.days);
    final EventModel e = made('Our wedding',
        DateTime(DateTime.now().year - 3, DateTime.now().month, 1)
            .subtract(const Duration(days: 40)));
    await open(tester, event: e);
    final String days = shown(tester).words.words.line;
    expect(days, 'days married');
    await tester.tap(find.text('Years'));
    await tester.pump();
    expect(shown(tester).words.words.number, '3');
    expect(shown(tester).words.words.line, matches(r'^years \d months? married$'));
    await tester.tap(find.text('Exact'));
    await tester.pump();
    expect(shown(tester).words.words.line,
        matches(r'^years \d months?( \d+ days?)? married$'));
    await tester.tap(find.text('Months'));
    await tester.pump();
    expect(shown(tester).words.words.line, 'months married');

    // It begins as the app counts, and a milestone with its own unit.
    DateHelpers.countIn = CountIn.years;
    await open(tester, event: e);
    expect(shown(tester).words.words.number, '3');
    // There is nothing to choose on the day itself.
    await open(tester, event: made('Our wedding', inDays(0)));
    expect(find.text('Count in'), findsNothing);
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

      expect(await sizeOf(4000, 3000), (1461, 1095));
      expect(await sizeOf(3000, 4000), (1080, 1440));
      expect(await sizeOf(9000, 900), (4000, 400));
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

  testWidgets('two pages of an event have the same photos',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      final Directory folder = await Directory.systemTemp.createTemp('photos');
      final PhotoStore photos = PhotoStore(folder: () async => folder);
      Future<void> until(bool Function() isDone) async {
        for (int i = 0; i < 200 && !isDone(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(isDone(), isTrue);
      }

      int told = 0;
      final EventPhotos below = EventPhotos.open('a', store: photos)
        ..addListener(() => told++);
      final EventPhotos above = EventPhotos.open('a', store: photos)
        ..add(<ui.Image>[await _picture(30, 40), await _picture(50, 40)]);
      expect(told, 1);
      expect(below.length, 2);
      above.close();
      // Still open below, so its pictures can still be painted.
      below.add(<ui.Image>[await _picture(70, 40)]);
      expect(below.images.map((ui.Image i) => i.width), <int>[30, 50, 70]);
      await until(() => photos.of('a').length == 3);
      await const ShareStore().photos.keepOnly(<String>{'a'});
      await photos.keepOnly(<String>{'a'});
      expect(folder.listSync(), hasLength(3));

      // Closed and opened again before what was added is saved.
      below
        ..add(<ui.Image>[await _picture(90, 40)])
        ..close();
      final EventPhotos again = EventPhotos.open('a', store: photos);
      await until(() => !again.isLoading);
      expect(again.length, 4);
      again.close();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final EventPhotos first = EventPhotos.open('b', store: photos)
        ..add(<ui.Image>[await _picture(30, 40)])
        ..close();
      final EventPhotos second = EventPhotos.open('b', store: photos);
      expect(identical(first, second), isFalse);
      await until(() => !second.isLoading);
      expect(second.length, 1);
      second.close();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await folder.delete(recursive: true);
    });
  });

  testWidgets('begins with the special card that was tapped',
      (WidgetTester tester) async {
    final EventModel house = made('Our house', DateTime(2012, 12, 12));
    Future<void> openSpecial(FancyKind? special) async {
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          theme: AppLook.classic.theme(Brightness.light),
          home: SharePage(event: house, special: special),
        ),
      ));
      await tester.pump();
      await waitForFonts(tester);
    }

    await openSpecial(FancyKind.sameNumbers);
    expect(
        tester.widget<FancyCard>(find.byType(FancyCard).first).fancy.kind,
        FancyKind.sameNumbers);
    // It is not the usual style from now on.
    expect(const ShareStore().style, isNull);
    // One that this event does not have.
    await openSpecial(FancyKind.piDay);
    expect(find.byType(FancyCard), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a special card is said once', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppLook.classic.theme(Brightness.light),
        home: SharePage(
            event: made('Our house', DateTime(2012, 12, 12)),
            special: FancyKind.sameNumbers),
      ),
    ));
    await tester.pump();
    expect(find.byType(FancyCard), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('^Card: ')), findsOneWidget);
    // On a story there is only the still one.
    await tester.ensureVisible(find.text('Story'));
    await tester.tap(find.text('Story'));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('^Card: ')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  testWidgets('follows the day while it is open', (WidgetTester tester) async {
    final StateProvider<DateTime> day =
        StateProvider<DateTime>((Ref ref) => inDays(0));
    // Its 1000 days are today.
    final ProviderContainer app = ProviderContainer(overrides: <Override>[
      todayProvider.overrideWith((Ref ref) => ref.watch(day)),
    ]);
    addTearDown(app.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: app,
      child: MaterialApp(
        theme: AppLook.classic.theme(Brightness.light),
        home: SharePage(event: made('Our wedding', inDays(-1000))),
      ),
    ));
    await tester.pump();
    expect(shown(tester).words.words.date, startsWith('Since'));
    expect(shown(tester).words.words.number, '1000');
    await tester.enterText(find.byType(TextField), 'Meera');
    expect(shown(tester).words.dots!.count, 1000);
    app.read(day.notifier).state = inDays(1);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    // No milestone any more, but the days since.
    expect(shown(tester).words.dots!.count, 143);
    expect(shown(tester).words.typed, 'Meera');
    await tester.pumpWidget(const SizedBox());
  });
}
