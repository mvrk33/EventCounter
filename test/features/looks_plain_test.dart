import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/pages/event_form_page.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/event_tools.dart';
import 'package:event_counter/features/looks/pages/habit_page.dart';
import 'package:event_counter/features/looks/pages/habit_parts.dart';
import 'package:event_counter/features/looks/pages/look_home.dart';
import 'package:event_counter/features/looks/pages/look_parts.dart';
import 'package:event_counter/features/looks/pages/search_page.dart';
import 'package:event_counter/features/looks/views/calendar_views.dart';
import 'package:event_counter/features/notifications/screens/notifications_screen.dart';
import 'package:event_counter/features/settings/screens/settings_screen.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/fake_devices.dart' show habit;
import 'classic_app.dart';

/// A look without cards that uses everything a look may leave out.
class PlainLook extends CalendarViews {
  const PlainLook();

  static TextStyle _heading({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.rubik, textStyle,
          weight: FontWeight.w700, letterSpacing: 0);
  static TextStyle _body({TextStyle? textStyle}) =>
      lookFont(LookFontFamily.rubik, textStyle, letterSpacing: 0);

  static LookStyle _style({required bool dark}) {
    final Color line = Color(dark ? 0xFF384446 : 0xFFC6D0CD);
    return LookStyle(
      ground: Color(dark ? 0xFF151A1B : 0xFFF6F8F6),
      card: Color(dark ? 0xFF1E2527 : 0xFFFFFFFF),
      soft: Color(dark ? 0xFF2A3335 : 0xFFE4EBE8),
      ink: Color(dark ? 0xFFEEF0ED : 0xFF1F2528),
      dim: Color(dark ? 0xFFAAB6B6 : 0xFF4B585B),
      line: line,
      accent: Color(dark ? 0xFFBFDAD8 : 0xFF23434A),
      onAccent: Color(dark ? 0xFF13282B : 0xFFFFFFFF),
      link: Color(dark ? 0xFF7FC4D1 : 0xFF17606E),
      done: Color(dark ? 0xFF5CC08A : 0xFF1F7A4D),
      onDone: Color(dark ? 0xFF0E1A14 : 0xFFFFFFFF),
      doneSoft: Color(dark ? 0xFF1D3B2C : 0xFFD3EADD),
      cardRadius: 10,
      buttonRadius: 10,
      heading: _heading,
      body: _body,
      box: BoxDecoration(
          border: Border(bottom: BorderSide(color: line, width: 1.5))),
      fieldLine: Color(dark ? 0xFF7E8D8F : 0xFF6F7E80),
      sideSpace: 20,
      error: Color(dark ? 0xFFFFB0A0 : 0xFFA9341F),
    );
  }

  static final LookStyle _light = _style(dark: false);
  static final LookStyle _dark = _style(dark: true);

  @override
  LookStyle style(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  @override
  List<LookPage> get pages => const <LookPage>[
        LookPage.today,
        LookPage.habits,
        LookPage.reminders,
        LookPage.settings,
      ];

  @override
  Color barColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1F2829)
          : const Color(0xFFD8E5E1);

  @override
  Color habitColor(BuildContext context, HabitModel habit) =>
      const Color(0xFFB24A00);

  @override
  Widget pageHeader(BuildContext context, LookPage page,
          {required String title,
          required String subtitle,
          Widget? back,
          bool isOff = false}) =>
      _Top(
        buttons: back == null ? const <Widget>[] : <Widget>[back],
        title: title,
        subtitle: isOff ? '$subtitle (off)' : subtitle,
      );

  @override
  Widget habitHeader(BuildContext context, HabitModel habit,
          {required Widget back, required List<Widget> actions}) =>
      _Top(
        buttons: <Widget>[back, const Spacer(), ...actions],
        title: 'Habit ${habit.title}',
        subtitle: 'in a row',
      );

  @override
  Widget searchRow(BuildContext context, EventModel event, String text,
          VoidCallback onTap) =>
      TextButton(onPressed: onTap, child: Text('${event.title}: $text'));

  @override
  Widget emptyPicture(BuildContext context) =>
      const SizedBox(width: 160, height: 124, child: Placeholder());

  @override
  Widget navBar(BuildContext context,
          {required int tab,
          required ValueChanged<int> onTab,
          required VoidCallback onAdd}) =>
      SafeArea(
        child: Row(children: <Widget>[
          for (final (int i, LookPage page) in pages.indexed)
            Expanded(
              child: TextButton(
                onPressed: () => onTab(i),
                child: Text(tab == i ? '[$i]' : 'Tab $i',
                    semanticsLabel: page.name),
              ),
            ),
        ]),
      );
}

class _Top extends StatelessWidget {
  const _Top(
      {required this.buttons, required this.title, required this.subtitle});

  final List<Widget> buttons;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
        color: const PlainLook().barColor(context),
        padding: EdgeInsets.fromLTRB(
            20, 10 + MediaQuery.paddingOf(context).top, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(children: buttons),
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            Text(subtitle),
          ],
        ),
      );
}

class _Phone extends TestNotifications {
  bool isAllowed = true;
  int requests = 0;

  @override
  int? habitReminderMinute = 20 * 60;

  @override
  bool isMorningReminderOn = false;

  @override
  Future<bool> hasNotificationPermission() async => isAllowed;

  @override
  Future<bool> requestPermissions({bool openSettings = true}) async {
    requests++;
    return isAllowed;
  }
}

void main() {
  useClassicApp();

  late _Phone phone;
  final DateTime now = DateTime.now();

  setUp(() {
    notifications = phone = _Phone();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            (MethodCall call) async => call.method == 'checkPermissionStatus'
                ? (phone.isAllowed ? 1 : 0)
                : null);
  });

  Future<void> addEvent(WidgetTester tester, String id, int days,
          {String category = 'Other'}) =>
      tester.runAsync(() => eventsBox.put(
          id,
          EventModel.fromMap(<String, dynamic>{
            'id': id,
            'title': id,
            'date':
                DateTime(now.year, now.month, now.day + days).toIso8601String(),
            'category': category,
          })));

  Future<void> show(WidgetTester tester, Widget home,
      {Size size = const Size(412, 915),
      double textScale = 1,
      LookViews views = const PlainLook()}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ThemeData theme =
        buildLookTheme(views.style(Brightness.light), Brightness.light);
    // The wide letters used until the fonts are there would not fit.
    await tester.runAsync(GoogleFonts.pendingFonts);
    await showApp(
      tester,
      ProviderScope(
        overrides: <Override>[
          lookViewsProvider.overrideWithValue(views),
        ],
        child: MaterialApp(
          theme: theme,
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: const EdgeInsets.only(top: 40),
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settleApp(tester);
    expect(tester.takeException(), isNull);
  }

  bool isSettingsOpen(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(LookHome)))
          .read(settingsOpenProvider);

  test('Rubik has a file for every weight that is asked for', () async {
    for (final FontWeight weight in FontWeight.values) {
      lookFont(LookFontFamily.rubik, TextStyle(fontWeight: weight));
    }
    lookFont(LookFontFamily.rubik, null);
    // Throws if one is missing.
    await GoogleFonts.pendingFonts();
    expect(
        lookFont(LookFontFamily.rubik,
                const TextStyle(fontWeight: FontWeight.w600))
            .fontWeight,
        FontWeight.w500);
    expect(
        lookFont(LookFontFamily.rubik, null, weight: FontWeight.w800)
            .fontWeight,
        FontWeight.w700);
  });

  testWidgets('fields and switches follow the look, if it says so',
      (WidgetTester tester) async {
    Color? outline(ThemeData theme, Set<WidgetState> states) =>
        theme.switchTheme.trackOutlineColor!.resolve(states);
    const Set<WidgetState> on = <WidgetState>{WidgetState.selected};
    for (final Brightness brightness in Brightness.values) {
      final LookStyle style = const PlainLook().style(brightness);
      final ThemeData theme = buildLookTheme(style, brightness);
      expect(outline(theme, <WidgetState>{}), style.fieldLine);
      expect(outline(theme, on), Colors.transparent);
      final InputDecorationThemeData fields = theme.inputDecorationTheme;
      expect(fields.fillColor, style.card);
      expect(fields.enabledBorder!.borderSide,
          BorderSide(color: style.fieldLine!, width: 1.5));
      expect(fields.focusedBorder!.borderSide,
          BorderSide(color: style.ink, width: 2));
      expect(theme.colorScheme.error, style.error);
      // The others are as they were.
      for (final AppLook look in <AppLook>[
        AppLook.calendar, AppLook.scenes, AppLook.stickers, //
      ]) {
        final ThemeData other = look.theme(brightness);
        expect(outline(other, <WidgetState>{}), Colors.transparent);
        expect(other.inputDecorationTheme.focusedBorder!.borderSide.color,
            other.colorScheme.primary);
        final LookStyle card = look.views!.style(brightness);
        expect(card.cardBox.color, card.card);
        expect(card.fieldEdge, card.edge);
      }
    }
    await tester.runAsync(GoogleFonts.pendingFonts);
  });

  testWidgets('a look can have a tab for the reminders',
      (WidgetTester tester) async {
    await show(tester, const LookHome());
    await tapOn(tester, find.text('Tab 2'));
    expect(find.byType(NotificationsScreen), findsOneWidget);
    // The header of the look, without a way back.
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(isSettingsOpen(tester), isFalse);

    await tester.fling(
        find.text('Live event alerts'), const Offset(-300, 0), 1200);
    await settleApp(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(isSettingsOpen(tester), isTrue);
    expect(find.text('[3]'), findsOneWidget);
    // They have a tab already.
    expect(find.text('Daily reminders', skipOffstage: false), findsNothing);
    await tester.fling(find.text('Cloud sync'), const Offset(300, 0), 1200);
    await settleApp(tester);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(isSettingsOpen(tester), isFalse);

    // Back leads to the first tab.
    await tester.binding.handlePopRoute();
    await settleApp(tester);
    expect(find.text('[0]'), findsOneWidget);
    // The bell of the main screen leads to the tab, not to a second page.
    (tester.state(find.byType(LookShell)) as LookActions).openReminders();
    await settleApp(tester);
    expect(find.text('[2]'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('without such a tab, the settings lead to the reminders',
      (WidgetTester tester) async {
    await show(tester, const LookHome(), views: const CalendarViews());
    await tapOn(tester, find.text('Settings').last);
    expect(isSettingsOpen(tester), isTrue);
    await tapText(tester, 'Daily reminders');
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the reminders say that they are off, and ask for them',
      (WidgetTester tester) async {
    phone.isAllowed = false;
    await show(tester, const LookHome());
    await tapOn(tester, find.text('Tab 2'));
    expect(find.textContaining('permissions. (off)'), findsOneWidget);
    expect(
        tester
            .widgetList<Switch>(find.byType(Switch))
            .map((Switch s) => s.onChanged),
        everyElement(isNull));
    expect(find.text('Change'), findsNothing);
    phone.isAllowed = true;
    await tapOn(tester, find.text('Allow'));
    expect(phone.requests, 1);
    expect(find.text('Notifications are enabled'), findsOneWidget);
    expect(find.textContaining('(off)'), findsNothing);
    expect(find.text('Change'), findsOneWidget);
    expect(
        tester
            .widgetList<Switch>(find.byType(Switch))
            .map((Switch s) => s.onChanged),
        everyElement(isNotNull));
    await closeApp(tester);
  });

  testWidgets('a habit has the header and the colour of the look',
      (WidgetTester tester) async {
    await tester.runAsync(() => habitsBox.put(
        'h',
        habit('h', checkIns: <DateTime>[now])
            .copyWith(title: 'Walk', color: 0xFFFFEB3B)));
    await show(tester, const HabitPage(id: 'h'));
    expect(find.text('Habit Walk'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    final Container today = tester.widget(find
        .ancestor(
            // The same day of last month may be there too.
            of: find
                .descendant(
                    of: find.byType(HabitWeeks),
                    matching: find.text('${now.day}'))
                .last,
            matching: find.byType(Container))
        .first);
    expect((today.decoration! as BoxDecoration).color, const Color(0xFFB24A00));
    // Two letters tell all days apart.
    for (final String day in <String>[
      'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su', //
    ]) {
      expect(find.text(day), findsOneWidget);
    }

    await tapOn(tester, find.byTooltip('Reminders'));
    // Here it is a page of its own, so the header has a way back.
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    await tapOn(tester, find.byType(BackButton));
    expect(find.text('Habit Walk'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the search has the rows and the picture of the look',
      (WidgetTester tester) async {
    await addEvent(tester, 'Rome', 3, category: 'Travel');
    await addEvent(tester, 'Exam', 5);
    await show(tester, const SearchPage());
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(Placeholder), findsNothing);
    expect(find.textContaining(RegExp(r'^Rome: .* 3 days to go · Travel$')),
        findsOneWidget);
    expect(tester.getTopLeft(find.byType(LookChoice).first).dx, 20);
    await tester.enterText(find.byType(TextField), 'Lisbon');
    await settleApp(tester);
    expect(find.byType(Placeholder), findsOneWidget);
    expect(find.text('No events found'), findsOneWidget);
    await tapOn(tester, find.text('Clear filters'));
    await tapOn(tester, find.textContaining('Rome: '));
    expect(find.byType(EventPage), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('everything begins at the same left edge',
      (WidgetTester tester) async {
    await addEvent(tester, 'Rome', 3, category: 'Travel');
    await addEvent(tester, 'Exam', 5);
    double left(Finder finder) => tester.getTopLeft(finder.first).dx;

    await show(tester, const LookHome());
    expect(
        left(find.descendant(
            of: find.byType(CategoryFilter),
            matching: find.byType(LookChoice))),
        20);
    await closeApp(tester);
    await show(tester, const EventPage(id: 'Rome'),
        size: const Size(412, 1600));
    for (final String title in <String>['Notes', 'Details', 'Reminders']) {
      expect(left(find.text(title)), 20, reason: title);
    }
    await closeApp(tester);
    await show(tester, const EventFormPage(), size: const Size(412, 1600));
    for (final String title in <String>['When', 'Reminders']) {
      expect(left(find.text(title)), 20, reason: title);
    }
    expect(left(find.byType(TextField)), 20);
    await closeApp(tester);

    // The lines do not go across a whole tablet.
    await show(tester, const EventFormPage(), size: const Size(1280, 800));
    expect(
        tester.getRect(find.byType(FilledButton)),
        within<Rect>(
            distance: 40, from: const Rect.fromLTWH(320, 730, 640, 54)));
    expect(left(find.text('When')), 320);
    await closeApp(tester);
  });

  testWidgets('a page scrolls below the strip of the status bar',
      (WidgetTester tester) async {
    await show(tester, const LookHome());
    await tapOn(tester, find.text('Tab 3'));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pump();
    final Finder strip = find.descendant(
        of: find.byType(StatusBarStrip),
        matching: find.byWidgetPredicate((Widget w) =>
            w is ColoredBox && w.color == const Color(0xFFD8E5E1)));
    expect(tester.getRect(strip.last), const Rect.fromLTWH(0, 0, 412, 40));
    await closeApp(tester);
  });

  for (final (String where, LookViews views) in const <(String, LookViews)>[
    ('under Reminders.', PlainLook()),
    ('under Settings > Reminders.', CalendarViews()),
  ]) {
    testWidgets('the form says where to turn the reminders on: $where',
        (WidgetTester tester) async {
      phone.isAllowed = false;
      await show(
          tester,
          Builder(
            builder: (BuildContext context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const EventFormPage())),
                child: const Text('Open'),
              ),
            ),
          ),
          views: views);
      await tapOn(tester, find.text('Open'));
      await tester.enterText(find.byType(TextField).first, 'Rome');
      await tester.runAsync(() async {
        await tester.tap(find.text('Save event'));
        await pumpEventQueue();
      });
      await settleApp(tester);
      expect(find.textContaining('Turn them on $where'), findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('a setting has its switch beside it, or below large words',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    bool isBeside() =>
        tester.getTopLeft(find.byType(Switch)).dx >
        tester.getTopRight(find.text('Biometric Lock')).dx;
    for (final (double scale, bool beside) in <(double, bool)>[
      (1, true),
      (2, false),
    ]) {
      await show(tester, const SettingsScreen(),
          size: const Size(320, 4000), textScale: scale);
      expect(isBeside(), beside);
      // The words name the switch.
      expect(
          tester.getSemantics(find.byType(Switch)),
          isSemantics(
              label: 'Biometric Lock\nLocks the app. Widgets and notifications '
                  'can still show event names',
              hasToggledState: true,
              hasTapAction: true));
      await closeApp(tester);
    }
    semantics.dispose();
  });

  for (final (Size size, double scale) in const <(Size, double)>[
    (Size(320, 600), 1),
    (Size(320, 600), 2),
    (Size(640, 320), 1),
    (Size(640, 320), 2),
    (Size(1280, 800), 1),
  ]) {
    testWidgets('all pages fit: $size x $scale', (WidgetTester tester) async {
      await addEvent(tester, 'Rome', 3, category: 'Travel');
      await addEvent(tester, 'Exam', 5);
      await tester.runAsync(() => habitsBox.put('h', habit('h')));
      for (final Widget page in <Widget>[
        const SettingsScreen(),
        const NotificationsScreen(),
        const HabitPage(id: 'h'),
        const EventPage(id: 'Rome'),
        const EventFormPage(),
        const SearchPage(),
      ]) {
        await show(tester, page, size: size, textScale: scale);
        for (int i = 0; i < 6; i++) {
          await tester.dragFrom(
              Offset(size.width / 2, size.height * 0.6), const Offset(0, -300));
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(tester.takeException(), isNull, reason: '$page');
        await closeApp(tester);
      }
    });
  }

  testWidgets('a change of the look keeps the settings open',
      (WidgetTester tester) async {
    await tester.runAsync(() => Hive.box<dynamic>(HiveBoxes.settings)
        .put(lookSettingKey, AppLook.calendar.name));
    final StateProvider<LookViews> views =
        StateProvider<LookViews>((Ref ref) => const CalendarViews());
    await showApp(
      tester,
      ProviderScope(
        overrides: <Override>[
          lookViewsProvider.overrideWith((Ref ref) => ref.watch(views)),
        ],
        child: MaterialApp(
          theme: buildLookTheme(
              const PlainLook().style(Brightness.light), Brightness.light),
          home: const LookHome(),
        ),
      ),
    );
    await tapOn(tester, find.text('Settings').last);
    // It is the third tab here, and the fourth there.
    ProviderScope.containerOf(tester.element(find.byType(LookHome)))
        .read(views.notifier)
        .state = const PlainLook();
    await settleApp(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('[3]'), findsOneWidget);
    await closeApp(tester);
  });
}
