import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/colour_scheme.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/row_words.dart';
import 'package:event_counter/features/looks/views/event_row.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/widgets/coming_rows.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);

  EventModel event(String title, DateTime date,
          {String recurrence = 'once', DateTime? createdAt, String? id}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': id ?? title,
        'title': title,
        'date': date,
        'emoji': '🎂',
        'recurrence': recurrence,
        'createdAt': createdAt ?? date,
      });

  List<Map<String, Object>> rows(List<EventModel> events,
          {List<EventModel> reminders = const <EventModel>[],
          bool hideNames = false}) =>
      comingRows(
          events: events,
          reminders: reminders,
          today: today,
          scheme: null,
          hideNames: hideNames);

  test('a milestone has the plain name, and says how many days', () {
    final EventModel wedding =
        event('Wedding: ours', inDays(-990), createdAt: inDays(-100));
    final List<Map<String, Object>> all = rows(<EventModel>[wedding]);
    // Over itself, but with the milestones that follow each other.
    expect(all, hasLength(3));
    final Map<String, Object> next = all.reduce(
        (Map<String, Object> a, Map<String, Object> b) =>
            '${a['d']}'.compareTo('${b['d']}') < 0 ? a : b);
    expect(next['t'], 'Wedding: ours');
    expect(next['a'], '1000 days');
    expect(next['d'], inDays(10).toIso8601String().substring(0, 10));
    expect(next['m'], isTrue);
    expect(savedEventId(next['i']! as String), wedding.id);
  });

  test('the same is listed in the same order as in the app', () {
    final EventModel reminder =
        event('A bath', inDays(4), id: '#care:bath');
    final List<EventModel> events = <EventModel>[
      event('trip', inDays(4)),
      event('Bins', inDays(-3), recurrence: 'weekly'),
      event('over', inDays(-2)),
      event('Wedding', inDays(-990), createdAt: inDays(-100)),
      event('party', today),
    ];
    final LookData app = lookDataOf(
      <({EventModel event, DateTime next})>[
        for (final EventModel e in events)
          (event: e, next: e.occurrenceOnOrAfter(today)),
      ]..sort((({EventModel event, DateTime next}) a,
              ({EventModel event, DateTime next}) b) =>
          a.next.compareTo(b.next)),
      today,
      habits: const [],
      insights: const [],
      others: <EventModel>[reminder],
      pinsFirst: false,
    );
    // Reminders come after the events of the same day.
    final List<String> shown = <String>[
      for (int i = 0; i < 1500; i++)
        for (final EventModel e in <EventModel>[...app.ahead, ...app.others])
          if (DateHelpers.sameDay(eventDate(e), inDays(i))) rowWords(e).title,
    ];
    // What ComingUp.kt makes of it.
    final Set<String> milestones = <String>{};
    final List<({DateTime day, Map<String, Object> row})> phone =
        <({DateTime day, Map<String, Object> row})>[
      for (final Map<String, Object> row
          in rows(events, reminders: <EventModel>[reminder]))
        (
          day: event('', DateTime.parse(row['d']! as String),
                  recurrence: row['r']! as String)
              .occurrenceOnOrAfter(today),
          row: row,
        ),
    ]..sort((({DateTime day, Map<String, Object> row}) a,
                ({DateTime day, Map<String, Object> row}) b) {
            final int byDay = a.day.compareTo(b.day);
            return byDay != 0
                ? byDay
                : (a.row['n']! as int).compareTo(b.row['n']! as int);
          });
    expect(<Object>[
      for (final (day: _, :Map<String, Object> row) in phone)
        if (row['m'] != true ||
            milestones.add(savedEventId(row['i']! as String)))
          row['t']!,
    ], shown);
    expect(shown, <String>['party', 'Bins', 'trip', 'A bath', 'Wedding']);
  });

  testWidgets('a row has the picture and colour of the list in the app',
      (WidgetTester tester) async {
    // On its card, a trip to Goa is an island.
    final EventModel goa = event('Goa trip', inDays(72))
        .copyWith(emoji: '✈️', category: 'Travel', color: 0xFF1C5FB8);
    for (final ColourScheme? scheme in <ColourScheme?>[
      null,
      ColourScheme.of(150, 80),
    ]) {
      final LookStyle style = AppLook.classic.views
          .style(Brightness.light)
          .copyWith(scheme: scheme);
      await tester.pumpWidget(MaterialApp(
        theme: buildLookTheme(style, Brightness.light),
        themeAnimationStyle: AnimationStyle.noAnimation,
        home: Scaffold(body: EventRow(goa)),
      ));
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump();
      final Map<String, Object> row = comingRows(
        events: <EventModel>[goa],
        reminders: const <EventModel>[],
        today: today,
        scheme: scheme,
        hideNames: false,
      ).single;
      expect(tester.widget<FluentPicture>(find.byType(FluentPicture)).name,
          row['p']);
      expect(row['p'], 'airplane');
      expect(
          tester.widget<RowCount>(find.byType(RowCount)).color.toARGB32() &
              0xFFFFFF,
          row['c']);
    }
  });

  test('without names only the days are left', () {
    final List<Map<String, Object>> hidden =
        rows(<EventModel>[event('Secret', inDays(3))], hideNames: true);
    expect(hidden.single.keys,
        unorderedEquals(<String>['i', 'd', 'r', 'n']));
  });

  test('of very many, the soonest are kept', () {
    final List<Map<String, Object>> all = rows(<EventModel>[
      for (int i = 300; i > 0; i--) event('$i', inDays(i)),
    ]);
    expect(all, hasLength(200));
    expect(all.map((Map<String, Object> row) => row['t']), contains('1'));
    expect(all.map((Map<String, Object> row) => row['t']),
        isNot(contains('201')));
  });
}
