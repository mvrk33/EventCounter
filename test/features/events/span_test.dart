import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/home_widget_service.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look_views.dart';
import 'package:event_counter/features/looks/views/quiet_parts.dart';
import 'package:event_counter/features/live/live_cards.dart';
import 'package:event_counter/features/notifications/notification_service.dart';
import 'package:event_counter/features/share/share_words.dart';
import 'package:event_counter/features/widgets/coming_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  DateTime day(int n) => DateTime(now.year, now.month, now.day + n);

  /// A festival from [first] to [last], counted from today.
  EventModel festival(int first, int last, {EventMode? mode}) => EventModel(
        id: 'river',
        title: 'Godavari Pushkaralu',
        date: day(first),
        category: 'Travel',
        color: 0xFF1486A8,
        emoji: '🌊',
        notes: '',
        mode: mode ?? EventModel.modeFor(day(first), EventRecurrence.once),
        reminderDays: const <int>[0, 1],
        countUnit: EventCountUnit.days,
        createdAt: now,
        updatedAt: now,
      ).withLastDay(day(last));

  test('it is still ahead until its last day is over', () {
    // The stored mode is that of the day on which it was saved.
    for (final EventMode mode in EventMode.values) {
      final EventModel event = festival(-1, 10, mode: mode);
      expect(aheadOf(event, today), event);
      expect(EventCount.of(event).sentence, '10 days left');
      expect(eventLine(event), 'Until ${quietDay(day(10))}');
      expect(quietDetails(event), startsWith('until '));
      expect(EventCount.of(festival(-11, 0, mode: mode)).sentence, 'today');
      final EventModel over = festival(-12, -1, mode: mode);
      expect(aheadOf(over, today), isNull);
      expect(EventCount.of(over).sentence, '12 days since');
    }
    expect(EventCount.of(festival(3, 14)).sentence, '3 days to go');
    expect(eventLine(festival(3, 14)),
        '${quietDay(day(3))} to ${DateFormat('d MMMM').format(day(14))}');
    expect(EventCount.of(festival(0, 11)).sentence, 'today');
  });

  test('its span is kept, and is only that of a one-time event', () {
    final EventModel event = festival(-1, 10);
    expect(EventModel.fromJson(event.toJson()).lastDay, day(10));
    expect(event.copyWith(recurrence: EventRecurrence.yearly).lastDay, isNull);
    expect(event.copyWith(date: day(20)).lastDay, isNull);
    expect(event.withLastDay(null).other, isEmpty);
    // Nobody waits for 100 days since a festival.
    expect(milestonesOf(festival(-5, 10), today), isEmpty);
  });

  test('reminders are for its beginning, and then for its end', () {
    List<String> said(EventModel event) => <String>[
          for (final int before in event.reminderDays)
            for (final EventReminder r in eventReminders(event, before, now))
              '${r.body}, $before',
        ];
    String date(int n) => DateFormat('EEEE d MMMM').format(day(n));
    // Those of the end are there from the start: the app may not be opened again.
    expect(said(festival(5, 16)), <String>[
      'On ${date(5)}, 0',
      'Its last day is ${date(16)}, 0',
      'On ${date(5)}, 1',
      'Its last day is ${date(16)}, 1',
    ]);
    final DateTime noon = today.add(const Duration(hours: 12));
    expect(eventReminders(festival(0, 11), 0, noon).single.day, day(11));
    // The day before the last one is the first.
    expect(eventReminders(festival(5, 6), 1, now).single.day, day(5));
    expect(said(festival(-1, 10)), <String>[
      'Its last day is ${date(10)}, 0',
      'Its last day is ${date(10)}, 1',
    ]);
    // A week before the end only if it has begun by then.
    expect(eventReminders(festival(3, 14), 7, now).single.day, day(14));
    expect(eventReminders(festival(3, 9), 7, now), isEmpty);
    expect(progressText(festival(-5, 5), today),
        'Until ${DateFormat('EEEE d MMMM y').format(day(5))}');
    // Its bar shows the way through it, and not since it was written down.
    final LiveKeep keep = liveKeeps(
            events: <EventModel>[
          festival(-5, 5).copyWith(liveNotification: true)
        ],
            today: today,
            isAppLocked: false,
            notification: (_) => 1)
        .single;
    expect(keep.from, day(-5));
    expect(keep.dates, <DateTime>[day(5)]);
  });

  test('the widgets get its last day, as they know of no span', () {
    final List<Map<String, Object>> rows = comingRows(
        events: <EventModel>[festival(-1, 10)],
        reminders: const <EventModel>[],
        today: today,
        scheme: null,
        hideNames: false);
    expect(rows.single['t'], 'Last day of Godavari Pushkaralu');
    expect(rows.single['d'], DateFormat('yyyy-MM-dd').format(day(10)));
    // Before it begins, both: the list shows the first that has not passed.
    for (final int first in <int>[0, 3]) {
      final List<Map<String, Object>> ahead = comingRows(
          events: <EventModel>[festival(first, 14)],
          reminders: const <EventModel>[],
          today: today,
          scheme: null,
          hideNames: false);
      expect(<Object?>[
        for (final Map<String, Object> row in ahead) (row['i'], row['t'], row['d']),
      ], unorderedEquals(<Object>[
        for (final (String title, int on) in <(String, int)>[
          ('Godavari Pushkaralu', first),
          ('Last day of Godavari Pushkaralu', 14),
        ])
          ('river', title, DateFormat('yyyy-MM-dd').format(day(on))),
      ]));
    }
    final String plan = EventHomeWidgetService.buildSchedule(
        <EventModel>[festival(3, 14)], today);
    expect(plan.indexOf('"Godavari Pushkaralu"'),
        lessThan(plan.indexOf('Last day of Godavari Pushkaralu')));
    expect(plan, contains('Last day of'));
    expect(
        EventHomeWidgetService.buildSchedule(<EventModel>[festival(-14, -3)], today),
        isNot(contains('Last day of')));
  });

  test('a picture to share says how long it still goes on', () {
    final ShareWords words = ShareWords.of(festival(-1, 10), today: today);
    expect(words.words.line, 'days left');
    expect(words.words.date, startsWith('Until '));
  });
}

String quietDay(DateTime day) => DateFormat('EEEE d MMMM').format(day);
