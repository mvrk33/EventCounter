import 'dart:typed_data';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:event_counter/features/events/widgets/event_widget_dialog.dart';
import 'package:event_counter/features/looks/pages/event_page.dart';
import 'package:event_counter/features/looks/pages/milestone_page.dart';
import 'package:event_counter/features/looks/look_views.dart' show longDate;
import 'package:event_counter/features/money/money_link.dart';
import 'package:event_counter/features/money/money_provider.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/share/share_card.dart';
import 'package:event_counter/core/hive_boxes.dart';
import 'package:event_counter/features/share/share_page.dart';
import 'package:event_counter/features/share/share_parts.dart';
import 'package:event_counter/features/share/share_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart';
import 'share/share_words_test.dart' show inDays, made;

class _Money extends MoneyNotifier {
  @override
  MoneyState build() => const MoneyState(isThere: true);
}

void main() {
  useClassicApp();

  final EventModel wedding = made('Our wedding', inDays(-997));

  Future<void> open(WidgetTester tester, String label,
      {EventModel? event,
      bool hasMoney = false,
      Size size = const Size(400, 1200),
      double text = 1}) async {
    final EventModel e = event ?? wedding;
    await eventsBox.put(e.id, e);
    await showScreen(
        tester,
        ProviderScope(
          overrides: <Override>[
            if (hasMoney) moneyProvider.overrideWith(_Money.new),
          ],
          child: Builder(
            builder: (BuildContext context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(text)),
              child: MilestonePage(eventId: e.id, label: label),
            ),
          ),
        ),
        size: size);
  }

  ShareCard large(WidgetTester tester) =>
      tester.widget<ShareCard>(find.byType(ShareCard).first);

  testWidgets('shows the card, its day and the other milestones',
      (WidgetTester tester) async {
    await open(tester, '1000 days');
    expect(large(tester).words.words.number, '1000');
    expect(find.text('${longDate(inDays(3))}, in 3 days'), findsOneWidget);
    // Not without Spendlight.
    expect(find.text('Plan money'), findsNothing);
    final List<Milestone> all =
        milestonesIn(wedding, inDays(0), CountIn.days);
    expect(find.byType(ShareCard), findsNWidgets(all.length + 1));
    expect(
        find.byIcon(Icons.check_rounded),
        findsNWidgets(
            all.where((Milestone m) => m.day.isBefore(inDays(0))).length));

    await tapText(tester, '500 days');
    expect(large(tester).words.words.number, '500');
    expect(
        find.textContaining(
            'Reached on '
            '${DateFormat('d MMMM y').format(inDays(-497))}',
            findRichText: true),
        findsOneWidget);
    // Nothing comes for a day that is over.
    expect(find.text('Remind me'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('keeps the style that was chosen, also for the next time',
      (WidgetTester tester) async {
    await open(tester, '1000 days');
    await tapText(tester, 'Collage');
    expect(large(tester).style, ShareStyle.collage);
    expect(find.text('Add photos'), findsOneWidget);
    await tapText(tester, 'Dots');
    await tapText(tester, '1500 days');
    expect(large(tester).style, ShareStyle.days);
    expect(const ShareStore().style, 'days');
    await closeApp(tester);
  });

  testWidgets('a swipe brings the next style, and the row scrolls',
      (WidgetTester tester) async {
    await open(tester, '1000 days');
    await tapText(tester, 'Collage');
    Future<void> swipe(double by) async {
      await tester.drag(find.byType(SwipedCard<ShareStyle?>), Offset(by, 0));
      await tester.pumpAndSettle();
    }

    await swipe(-200);
    expect(large(tester).style, ShareStyle.days);
    expect(const ShareStore().style, 'days');
    await swipe(200);
    expect(large(tester).style, ShareStyle.collage);
    // Not far enough.
    await swipe(-40);
    expect(large(tester).style, ShareStyle.collage);
    // Nothing comes after the last one.
    await tapText(tester, 'Simple');
    final ShareStyle last = large(tester).style;
    await swipe(-250);
    expect(large(tester).style, last);

    final double before = tester.getTopLeft(find.text('1500 days')).dx;
    await tester.drag(find.text('1500 days'), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('1500 days')).dx, lessThan(before - 80));
    await closeApp(tester);
  });

  testWidgets('its title leads to the event', (WidgetTester tester) async {
    await open(tester, '1000 days');
    await tester.tap(find.byTooltip('Open the event'));
    await settleApp(tester);
    expect(find.byType(EventPage), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('counts in days, months or years, close to the same day',
      (WidgetTester tester) async {
    await open(tester, '1000 days');
    expect(find.text('3 years'), findsNothing);
    await tapText(tester, 'Months');
    expect(large(tester).words.words.number, '33');
    expect(large(tester).words.words.line, contains('months'));
    await tapText(tester, 'Remind me');
    expect(find.textContaining('reminded of 33 months'), findsOneWidget);
    await tapText(tester, 'Years');
    expect(large(tester).words.words.number, '3');
    // Above the others, and among them.
    expect(find.text('3 years'), findsNWidgets(2));
    await tapText(tester, 'Days');
    expect(find.text('1000 days'), findsNWidgets(2));
    await closeApp(tester);
  });

  List<String> reminded() => <String>[
        for (final EventModel e
            in milestonesToRemind(eventsBox.values, DateTime.now()))
          milestoneLabel(e)!,
      ];

  testWidgets('turns off the reminder of one milestone, and of no other',
      (WidgetTester tester) async {
    await open(tester, '1000 days',
        event: wedding.copyWith(reminderDays: const <int>[0, 1]));
    expect(reminded(), <String>['1000 days', '3 years']);
    await tapText(tester, 'Reminder is on');
    expect(find.text('Remind me'), findsOneWidget);
    expect(eventsBox.get(wedding.id)!.reminderDays, <int>[0, 1]);
    expect(reminded(), <String>['3 years']);
    await tapText(tester, 'Years');
    expect(find.text('Reminder is on'), findsOneWidget);
    await tapText(tester, 'Undo');
    expect(reminded(), <String>['1000 days', '3 years']);
    await closeApp(tester);
  });

  testWidgets('reminds of one milestone of an event without reminders',
      (WidgetTester tester) async {
    await open(tester, '1000 days',
        event: wedding.copyWith(reminderDays: const <int>[]));
    expect(reminded(), isEmpty);
    await tapText(tester, 'Remind me');
    expect(find.text('Reminder is on'), findsOneWidget);
    expect(eventsBox.get(wedding.id)!.reminderDays, isEmpty);
    expect(reminded(), <String>['1000 days']);
    await closeApp(tester);
  });

  testWidgets('says so if reminders of milestones are switched off',
      (WidgetTester tester) async {
    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
    const String key = NotificationService.milestoneRemindersKey;
    await tester.runAsync(() => settings.put(key, false));
    addTearDown(() => settings.delete(key));
    await open(tester, '1000 days',
        event: wedding.copyWith(reminderDays: const <int>[]));
    await tapText(tester, 'Remind me');
    expect(find.text('Reminders of milestones are off'), findsOneWidget);
    await tapText(tester, 'Leave them off');
    expect(NotificationService.areMilestoneRemindersOn, isFalse);
    expect(reminded(), isEmpty);
    await tapText(tester, 'Remind me');
    await tapText(tester, 'Turn them on');
    expect(NotificationService.areMilestoneRemindersOn, isTrue);
    expect(find.text('Reminder is on'), findsOneWidget);
    expect(reminded(), <String>['1000 days']);
    await closeApp(tester);
  });

  testWidgets('says that the event itself reminds of its own day',
      (WidgetTester tester) async {
    await open(tester, '3 years',
        event: wedding.copyWith(
            recurrence: EventRecurrence.yearly,
            reminderDays: const <int>[0]));
    await tapText(tester, 'Reminder is on');
    expect(find.textContaining('On the day, at 9:00, every year'),
        findsOneWidget);
    await tapText(tester, 'OK');
    expect(eventsBox.get(wedding.id)!.reminderDays, <int>[0]);
    expect(reminded(), isNot(contains('3 years')));
    await closeApp(tester);
  });

  testWidgets('leads to money, the widget, and names and a story',
      (WidgetTester tester) async {
    await open(tester, '1000 days', hasMoney: true);
    expect(find.text('Plan money'), findsOneWidget);
    await tapText(tester, 'Add to widget');
    // It is about this milestone, as everything beside it is.
    expect(find.byType(EventWidgetDialog), findsOneWidget);
    Finder inDialog(String text) => find.descendant(
        of: find.byType(EventWidgetDialog), matching: find.text(text));
    expect(inDialog('1000 days: Our wedding'), findsOneWidget);
    expect(inDialog('3'), findsOneWidget);
    Navigator.of(tester.element(find.byType(EventWidgetDialog))).pop();
    await settleApp(tester);
    await tester.tap(find.byTooltip('More'));
    await settleApp(tester);
    await tapText(tester, 'Names, story and more');
    expect(find.byType(SharePage), findsOneWidget);
    expect(large(tester).words.words.number, '1000');
    await tester.enterText(find.byType(TextField), 'Meera & Arjun');
    await tester.pump();
    Navigator.of(tester.element(find.byType(SharePage))).pop();
    await settleApp(tester);
    expect(large(tester).words.words.name, 'Meera & Arjun');
    await closeApp(tester);
  });

  testWidgets('shares the large card', (WidgetTester tester) async {
    Uint8List? png;
    await eventsBox.put(wedding.id, wedding);
    await showScreen(
        tester,
        MilestonePage(
            eventId: wedding.id,
            label: '1000 days',
            share: (Uint8List bytes, _) async => png = bytes));
    await tester.runAsync(() async {
      await tester.tap(find.text('Share this card'));
      for (int i = 0; i < 100 && png == null; i++) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    // 1080 x 1350.
    expect(ByteData.sublistView(png!).getUint32(16), 1080);
    expect(ByteData.sublistView(png!).getUint32(20), 1350);
    await closeApp(tester);
  });

  testWidgets('a death has no marks and nobody reaches it',
      (WidgetTester tester) async {
    await open(tester, '2 years', event: made('Grandpa died', inDays(-1000)));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(find.textContaining('reached', findRichText: true), findsNothing);
    await closeApp(tester);
  });

  testWidgets('says so if the event or the milestone is gone',
      (WidgetTester tester) async {
    await open(tester, 'nothing');
    expect(find.textContaining('This milestone is no longer here.'),
        findsOneWidget);
    expect(find.text('Open the event'), findsOneWidget);
    await open(tester, '1000 days');
    await eventsBox.delete(wedding.id);
    await settleApp(tester);
    expect(find.text('This event is no longer here.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('fits on small phones and tablets, with large text',
      (WidgetTester tester) async {
    for (final Size size in const <Size>[
      Size(320, 568), Size(568, 320), Size(1200, 800), //
    ]) {
      for (final double text in <double>[1, 2]) {
        for (final String label in <String>['1000 days', '500 days', '-']) {
          await open(tester, label, size: size, text: text, hasMoney: true);
          expect(tester.takeException(), isNull, reason: '$size $text $label');
        }
      }
    }
    await closeApp(tester);
  });

  testWidgets('can be used with a screen reader', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await open(tester, '1000 days', hasMoney: true);
    expect(find.bySemanticsLabel('500 days, reached'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Style: Rings')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await closeApp(tester);
    handle.dispose();
  });

  testWidgets('a birthday that reminds says so, whatever was chosen before',
      (WidgetTester tester) async {
    final DateTime born = inDays(6);
    final EventModel mum = made("Mum's birthday",
            DateTime(born.year - 60, born.month, born.day))
        .copyWith(
      category: 'Birthday',
      recurrence: EventRecurrence.yearly,
      mode: EventMode.countdown,
      reminderDays: <int>[0],
      other: <String, dynamic>{'remind:60 years': false},
    );
    await open(tester, '60 years', event: mum);
    expect(find.text('Remind me'), findsNothing);
    await tapText(tester, 'Reminder is on');
    expect(find.text('Reminded with the event'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('photos that were added on the page of the event are here too',
      (WidgetTester tester) async {
    await open(tester, '1000 days');
    await tester.tap(find.byTooltip('More'));
    await settleApp(tester);
    await tapText(tester, 'Open the event');
    await tapText(tester, 'Share card');
    final CardMaker<StatefulWidget> page =
        tester.state(find.byType(SharePage)) as CardMaker<StatefulWidget>;
    final CardMaker<StatefulWidget> below = tester.state(
            find.byType(MilestonePage, skipOffstage: false))
        as CardMaker<StatefulWidget>;
    expect(identical(page.photos, below.photos), isTrue);
    await closeApp(tester);
  });

  testWidgets('nothing moves up or down from one milestone or style to another',
      (WidgetTester tester) async {
    for (final double text in <double>[1, 1.3]) {
      await open(tester, '1000 days',
          hasMoney: true, size: const Size(400, 2000), text: text);
      final List<Finder> parts = <Finder>[
        find.text('Months'),
        find.text('Simple'),
        find.text('Add photos'),
        find.text('Share this card'),
      ];
      List<double> places() =>
          <double>[for (final Finder part in parts) tester.getTopLeft(part).dy];
      final List<double> before = places();
      // A reached one, one far away, and one in another unit.
      for (final String label in <String>['500 days', '2000 days']) {
        await tapText(tester, label);
        expect(places(), before, reason: '$label at $text');
      }
      for (final String name in <String>['Photo', 'Collage', 'Dots', 'Simple']) {
        await tapText(tester, name);
        expect(places(), before, reason: '$name at $text');
      }
      await tapText(tester, 'Years');
      expect(places(), before, reason: 'years at $text');
      await closeApp(tester);
    }
  });
}
