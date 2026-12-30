import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/widgets/widget_kind.dart';
import 'package:event_counter/features/widgets/widget_kinds.dart';
import 'package:event_counter/features/widgets/widgets_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../classic_app.dart';
import '../special/special_app.dart';

void main() {
  useClassicApp();
  const MethodChannel channel = MethodChannel('event_counter/app');
  final List<Object?> added = <Object?>[];
  bool canAdd = true;
  bool adds = true;

  setUp(() {
    added.clear();
    canAdd = adds = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'canPinWidgets') return canAdd;
      if (call.method != 'pinWidget') return null;
      added.add(call.arguments);
      return adds;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  Finder add(String title) => find.bySemanticsLabel('Add: $title');
  final TestVariant<TargetPlatform> android =
      TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('it lists what is built, and Add asks Android',
      (WidgetTester tester) async {
    await showSpecial(tester, const WidgetsPage(), size: const Size(390, 1800));
    for (final WidgetKind kind in <WidgetKind>[...widgetKinds, ...olderWidgets]) {
      expect(find.text(kind.title), kind.isReady ? findsOneWidget : findsNothing);
    }
    await tester.tap(add('The Moon tonight'));
    await tester.pump();
    expect(added, <String>['moon']);
    expect(find.byType(SnackBar), findsNothing);

    adds = false;
    await tester.tap(add('The year in dots'));
    await tester.pump();
    expect(added, <String>['moon', 'year']);
    expect(find.textContaining('Hold a free place'), findsOneWidget);
  }, variant: android);

  testWidgets('where apps cannot add widgets, it says how',
      (WidgetTester tester) async {
    canAdd = false;
    await showSpecial(tester, const WidgetsPage(), size: const Size(390, 1800));
    expect(find.text('Add'), findsNothing);
    expect(find.textContaining('Hold a free place'), findsOneWidget);
    expect(find.text('The Moon tonight'), findsOneWidget);
  }, variant: android);

  for (final AppLook look in AppLook.values) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets('it fits a small phone with large text: $look $brightness',
          (WidgetTester tester) async {
        await showSpecial(tester, const WidgetsPage(),
            size: const Size(320, 640),
            text: 2,
            look: look,
            brightness: brightness);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text('A new event'), 300,
            scrollable: find.byType(Scrollable).first);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }, variant: android);
    }
  }
}
