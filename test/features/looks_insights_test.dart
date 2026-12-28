import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/providers/insights_provider.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// What the insight cards of the newer looks have in common.
void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  EventModel event(String title) => EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'date': DateTime(now.year, now.month, now.day + 40).toIso8601String(),
        'mode': 'countdown',
        'category': 'Travel',
        'emoji': '✈️',
      });
  final Insight first = Insight(InsightKind.comingUp,
      title: 'First card', subtitle: 'In 3 days', event: event('First'));
  final Insight second = Insight(InsightKind.milestone,
      title: 'Second card', subtitle: 'Paris', event: event('Second'));
  final Insight third = Insight(InsightKind.momentum,
      title: 'A third card with a title that needs a lot of room',
      subtitle: 'Rome and all the other places',
      event: event('Third'));

  for (final AppLook look in AppLook.values.where((l) => l.views != null)) {
    late _Actions actions;
    setUp(() => actions = _Actions());

    Future<void> show(WidgetTester tester, List<Insight> insights,
        {TextScaler scaler = TextScaler.noScaling,
        Size size = const Size(1200, 1600)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final LookData data = LookData(
          today: today,
          next: event('Star'),
          coming: const <EventModel>[],
          past: const <EventModel>[],
          habits: const [],
          insights: insights,
          eventCount: 4);
      await tester.pumpWidget(MaterialApp(
        theme: look.theme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext c) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: scaler),
              child: Builder(
                  builder: (BuildContext c) => CustomScrollView(
                      slivers: look.views!.today(c, data, actions))),
            ),
          ),
        ),
      ));
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('${look.name}: a held card stays the same if others change',
        (WidgetTester tester) async {
      for (final (List<Insight> then, List<String> opened)
          in <(List<Insight>, List<String>)>[
        (<Insight>[second, third], <String>['Second']),
        (<Insight>[first, third], <String>[]),
      ]) {
        await show(tester, <Insight>[first, second, third]);
        final TestGesture finger = await tester
            .startGesture(tester.getCenter(find.text('Second card')));
        await tester.pump(const Duration(milliseconds: 200));
        await show(tester, then);
        await finger.up();
        await tester.pumpAndSettle();
        expect(actions.opened, opened);
        actions.opened.clear();
      }
    });

    testWidgets('${look.name}: cards grow with text that Android bends',
        (WidgetTester tester) async {
      double width() => tester
          .getSize(find
              .ancestor(
                  of: find.text(third.title), matching: find.byType(InkWell))
              .first)
          .width;
      const Size narrow = Size(700, 1600);
      final List<Insight> many = <Insight>[third, first, second];
      await show(tester, many, size: narrow);
      final double before = width();
      await show(tester, many, size: narrow, scaler: const _BentTextScaler());
      expect(width(), greaterThan(before * 1.4));
    });

    testWidgets('${look.name}: menus have the font of the look',
        (WidgetTester tester) async {
      final ThemeData theme = look.theme(Brightness.light);
      expect(
          theme.popupMenuTheme.labelTextStyle!
              .resolve(<WidgetState>{})!.fontFamily,
          theme
              .extension<LookStyle>()!
              .body(textStyle: const TextStyle(fontWeight: FontWeight.w500))
              .fontFamily);
      await tester.runAsync(GoogleFonts.pendingFonts);
    });
  }
}

/// Doubles small text and leaves large text as it is, as Android 14 does.
class _BentTextScaler extends TextScaler {
  const _BentTextScaler();

  @override
  double scale(double fontSize) => fontSize < 20 ? fontSize * 2 : fontSize;

  @override
  double get textScaleFactor => 2;
}

class _Actions implements LookActions {
  final List<String> opened = <String>[];

  @override
  void openEvent(EventModel event) => opened.add(event.id);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
