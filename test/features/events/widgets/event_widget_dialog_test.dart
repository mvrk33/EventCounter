import 'dart:async';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/looks/pages/look_parts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/fake_devices.dart' show event;
import '../../classic_app.dart';

void main() {
  useClassicApp();

  EventModel inDays(int days, {int color = 0xFF2196F3}) {
    final DateTime now = DateTime.now();
    return event('e', title: 'Trip').copyWith(
        date: DateTime(now.year, now.month, now.day + days), color: color);
  }

  testWidgets('the preview says so on the day itself', (tester) async {
    await showScreen(tester, EventWidgetDialog(event: inDays(0)));
    expect(find.text('Today!'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the preview shows the unit the widget will use', (tester) async {
    await showScreen(tester, EventWidgetDialog(event: inDays(20)));
    await tapText(tester, 'Months');
    expect(find.text('20'), findsOneWidget);
    expect(find.text('days'), findsOneWidget);
    await closeApp(tester);
  });

  for (final (String, int) colour in <(String, int)>[
    ('white', 0xFFFFFFFF),
    ('yellow', 0xFFFFEB3B),
    ('blue', 0xFF2196F3),
    ('grey', 0xFF767676),
    ('black', 0xFF000000),
  ]) {
    testWidgets('the preview can be read on ${colour.$1}', (tester) async {
      await showScreen(
          tester, EventWidgetDialog(event: inDays(20, color: colour.$2)));
      // The colour that is really behind the text.
      final Color card = tester
          .widgetList<CustomPaint>(find.ancestor(
              of: find.text('20'), matching: find.byType(CustomPaint)))
          .map((CustomPaint c) => c.painter)
          .whereType<WavePainter>()
          .first
          .color;
      expect(card.a, 1);
      for (final String text in <String>['20', 'days', 'Trip']) {
        final Color color = tester
            .widget<RichText>(find.descendant(
                of: find.text(text), matching: find.byType(RichText)))
            .text
            .style!
            .color!;
        expect(contrast(color, card), greaterThanOrEqualTo(4.5), reason: text);
      }
      await closeApp(tester);
    });
  }

  for (final bool fails in <bool>[false, true]) {
    testWidgets(
        'closing the dialog early leaves the page below open, '
        '${fails ? 'without' : 'with'} a launcher that adds widgets',
        (tester) async {
      final Completer<bool> pinning = Completer<bool>();
      final TestDefaultBinaryMessenger messenger =
          tester.binding.defaultBinaryMessenger;
      const MethodChannel app = MethodChannel('event_counter/app');
      const MethodChannel widgets = MethodChannel('home_widget');
      messenger
        ..setMockMethodCallHandler(app, (MethodCall call) => pinning.future)
        ..setMockMethodCallHandler(widgets, (MethodCall call) async => true);
      addTearDown(() => messenger
        ..setMockMethodCallHandler(app, null)
        ..setMockMethodCallHandler(widgets, null));

      await showScreen(
        tester,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: Builder(
                  builder: (BuildContext context) => TextButton(
                    onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => EventWidgetDialog(event: inDays(20))),
                    child: const Text('dialog'),
                  ),
                ),
              ),
            )),
            child: const Text('page'),
          ),
        ),
      );
      await tapText(tester, 'page');
      await tapText(tester, 'dialog');
      await tester.tap(find.text('Add widget'));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      if (fails) {
        pinning.completeError(PlatformException(code: 'unsupported'));
      } else {
        pinning.complete(true);
      }
      await settleApp(tester);
      expect(find.byType(EventWidgetDialog), findsNothing);
      expect(find.text('dialog'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      await closeApp(tester);
    });
  }
}
