import 'dart:async';
import 'dart:io';

import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/updates/update_dialog.dart';
import 'package:event_counter/features/updates/update_service.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart';

const String _notes = '''
Folders, reminders and a calmer screen for updates.

### Added
- **Folders** keep events together, such as everything about the dog.
- Type `every 8 hours` and the app fills in the rest.

### Fixed
- In landscape, nothing is hidden behind the camera.
''';

class _FakeUpdates extends UpdateService {
  final Completer<File> file = Completer<File>();
  late void Function(int bytes) onProgress;

  @override
  Future<File> download(UpdateFile apk,
      {required void Function(int bytes) onProgress,
      required bool Function() isCancelled}) {
    this.onProgress = onProgress;
    return file.future;
  }

  @override
  Future<InstallStart> install(File file) async => InstallStart.needsPermission;
}

void main() {
  useClassicApp();

  late _FakeUpdates updates;

  /// Offers an update over an empty page.
  Future<void> open(
    WidgetTester tester, {
    AppLook look = AppLook.classic,
    Brightness brightness = Brightness.light,
    Size size = const Size(390, 800),
    double scale = 1,
    String notes = _notes,
    bool hasFile = true,
    bool isStill = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => tester.runAsync(GoogleFonts.pendingFonts));
    updates = _FakeUpdates();
    unawaited(updates.setAutomatic(true));
    await tester.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: look.theme(brightness),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale), disableAnimations: isStill),
        child: child!,
      ),
      home: const Scaffold(body: Text('home')),
    ));
    unawaited(showUpdateDialog(
      tester.element(find.text('home')),
      updates,
      AppUpdate(
        version: '1.5.0',
        installed: '1.4.3',
        notes: notes,
        page: '',
        apk: hasFile ? const UpdateFile(url: '', size: 27000000) : null,
      ),
    ));
    await settleApp(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await settleApp(tester);
  }

  /// Every text of the card against what is behind it. Worked out from the
  /// colours: the guideline of Flutter looks at pixels, where thin letters and
  /// lines cut off by scrolling are paler than they are.
  void expectReadable(WidgetTester tester, ThemeData theme, String reason) {
    final Color card = theme.extension<LookStyle>()?.card ??
        theme.dialogTheme.backgroundColor!;
    int texts = 0;
    for (final Element element in find
        .descendant(of: find.byType(Dialog), matching: find.byType(RichText))
        .evaluate()) {
      Color ground = card;
      element.visitAncestorElements((Element parent) {
        final Widget widget = parent.widget;
        if (widget is Material && widget.type == MaterialType.button) {
          ground = Color.alphaBlend(widget.color ?? Colors.transparent, card);
          return false;
        }
        return widget is! Dialog;
      });
      void check(InlineSpan span, TextStyle above) {
        final TextStyle style = above.merge(span.style);
        if (span is! TextSpan) return;
        if (span.text?.isNotEmpty ?? false) {
          texts++;
          expect(contrast(style.color!, style.backgroundColor ?? ground),
              greaterThanOrEqualTo(4.5),
              reason: '$reason: ${span.text}');
        }
        for (final InlineSpan child in span.children ?? <InlineSpan>[]) {
          check(child, style);
        }
      }

      check((element.widget as RichText).text, const TextStyle());
    }
    expect(texts, greaterThan(3), reason: reason);
  }

  const List<(Size, double)> screens = <(Size, double)>[
    (Size(390, 800), 1),
    (Size(320, 600), 1),
    (Size(320, 600), 2),
    (Size(640, 320), 1),
    (Size(640, 320), 2),
    (Size(1024, 1366), 1),
  ];

  for (final AppLook look in AppLook.values) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets(
          'fits and can be read and tapped in ${look.name}, ${brightness.name}',
          (tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        Future<void> check(String what) async {
          expect(tester.takeException(), isNull, reason: what);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline),
              reason: what);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline),
              reason: what);
          expectReadable(tester, look.theme(brightness), what);
        }

        for (final (Size size, double scale) in screens) {
          final String screen = '$size x$scale';
          for (final String notes in <String>['', _notes, _notes * 30]) {
            await open(tester,
                look: look,
                brightness: brightness,
                size: size,
                scale: scale,
                notes: notes);
            await check('$screen offer, ${notes.length}');
            final Rect card = tester.getRect(find.byType(Dialog));
            expect(card.width, lessThanOrEqualTo(size.width));
          }
          await tap(tester, 'Update now');
          updates.onProgress(12000000);
          await tester.pump();
          await check('$screen downloading');
          updates.file.complete(File('update.apk'));
          await settleApp(tester);
          expect(
              find.textContaining('come back and tap Install'), findsOneWidget);
          await check('$screen ready');

          await open(tester,
              look: look, brightness: brightness, size: size, scale: scale);
          await tap(tester, 'Update now');
          updates.file.completeError(const HttpException('no'));
          await settleApp(tester);
          await check('$screen failed');
          // Reachable, however little fits.
          await tap(tester, 'Close');
          expect(find.byType(UpdateDialog), findsNothing);

          await open(tester,
              look: look,
              brightness: brightness,
              size: size,
              scale: scale,
              hasFile: false);
          await check('$screen browser');
        }
        semantics.dispose();
        await closeApp(tester);
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
  }

  testWidgets('is one card in the middle that keeps its place', (tester) async {
    await open(tester);
    final Rect card = tester.getRect(find.byType(UpdateDialog));
    final Rect title = tester.getRect(find.text('Event Counter 1.5.0'));
    expect(card, const Rect.fromLTWH(0, 0, 390, 800));
    expect(title.center.dx, 195);
    expect(find.text('You have 1.4.3 · 27\u00A0MB'), findsOneWidget);
    expect(find.text('Your events, habits and settings are kept.'),
        findsOneWidget);

    await tester.drag(
        find.textContaining('keep events together', findRichText: true),
        const Offset(0, -60));
    await settleApp(tester);
    final Rect heading = tester.getRect(find.text('Added'));

    await tap(tester, 'Update now');
    updates.onProgress(12000000);
    await tester.pump();
    expect(find.text('12 of 27\u00A0MB'), findsOneWidget);
    expect(find.text('44\u00A0%'), findsOneWidget);
    expect(tester.getRect(find.text('Event Counter 1.5.0')), title);
    expect(tester.getRect(find.text('Added')), heading);

    updates.file.complete(File('update.apk'));
    await settleApp(tester);
    expect(tester.getRect(find.text('Event Counter 1.5.0')), title);
    expect(tester.getRect(find.text('Added')), heading);
    await closeApp(tester);
  });

  testWidgets('the size of a small card does not change either',
      (tester) async {
    await open(tester, notes: '');
    final Rect title = tester.getRect(find.text('Event Counter 1.5.0'));
    await tap(tester, 'Update now');
    expect(tester.getRect(find.text('Event Counter 1.5.0')), title);
    updates.file.completeError(const HttpException('no'));
    await settleApp(tester);
    expect(tester.getRect(find.text('Event Counter 1.5.0')).top,
        closeTo(title.top, 1));
    await closeApp(tester);
  });

  testWidgets('shows that something new has happened if everything scrolls',
      (tester) async {
    await open(tester, size: const Size(640, 320), scale: 2);
    await tester.drag(
        find.byType(SingleChildScrollView).first, const Offset(0, -80));
    await settleApp(tester);
    await tap(tester, 'Update now');
    expect(find.text('Downloading').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('tells screen readers what happens, but not every percent',
      (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await open(tester);
    expect(tester.getSemantics(find.text('New version')),
        isSemantics(label: 'New version', isLiveRegion: true));
    expect(
        tester.getSemantics(find.text('Event Counter 1.5.0')),
        isSemantics(
            label: 'Event Counter 1.5.0', isHeader: true, namesRoute: true));
    expect(tester.getSemantics(find.text('Added')),
        isSemantics(label: 'Added', isHeader: true));

    await tap(tester, 'Update now');
    expect(tester.getSemantics(find.text('Downloading')),
        isSemantics(isLiveRegion: true));
    final Finder bar = find.byType(LinearProgressIndicator);
    final Set<String> spoken = <String>{};
    for (int percent = 0; percent <= 100; percent++) {
      updates.onProgress(270000 * percent);
      await tester.pump();
      final SemanticsNode node = tester.getSemantics(bar);
      expect(node, isSemantics(isLiveRegion: true));
      spoken.add(node.label);
    }
    expect(spoken, <String>{
      '',
      '25 percent downloaded',
      '50 percent downloaded',
      '75 percent downloaded',
      '100 percent downloaded',
    });
    expect(tester.getSemantics(find.text('100\u00A0%')),
        isSemantics(isLiveRegion: false));

    updates.file.complete(File('update.apk'));
    await settleApp(tester);
    expect(tester.getSemantics(find.textContaining('come back and tap')),
        isSemantics(isLiveRegion: true));
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('does without animations if the phone has them off',
      (tester) async {
    await open(tester, isStill: true);
    await tester.tap(find.text('Update now'));
    await tester.pump();
    expect(
        find.descendant(
            of: find.byType(UpdateDialog),
            matching: find.byType(TweenAnimationBuilder<double>)),
        findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(UpdateDialog), findsNothing);
    await closeApp(tester);
  });

  for (final AppLook look in AppLook.values) {
    testWidgets('the page does not show through the card: ${look.name}',
        (WidgetTester tester) async {
      for (final Brightness brightness in Brightness.values) {
        await open(tester, look: look, brightness: brightness);
        final Iterable<BoxDecoration> grounds = tester
            .widgetList<DecoratedBox>(find.ancestor(
                of: find.text('Update now'),
                matching: find.byType(DecoratedBox)))
            .map((DecoratedBox box) => box.decoration)
            .whereType<BoxDecoration>();
        expect(grounds.any((BoxDecoration box) => box.color?.a == 1), isTrue);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
