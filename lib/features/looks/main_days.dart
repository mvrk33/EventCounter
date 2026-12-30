import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../special/day_facts.dart';
import 'look_views.dart';

/// One of the seven days from today on, with what is on it.
typedef WeekDay = ({
  DateTime day,

  /// Events, milestones, reminders and dates from Spendlight.
  List<EventModel> events,

  /// Festivals and the like that are no events of the user.
  List<GreatDay> great,
});

/// What the row of an event says besides its own number and date, so that nothing
/// of it is missing where it is listed only once.
typedef RowNote = ({
  /// As it is saved.
  EventModel event,

  /// Its own next day, for one that counts up, and a milestone that comes before
  /// that. Without those that are above the list already.
  List<Milestone> days,

  /// Whether a row that counts down says how long it has been: "40 days so far".
  bool saysSoFar,
});

/// What the main screen shows below its large picture. The notes are by the id of
/// the event that is saved.
typedef MainDays = ({
  List<WeekDay> week,
  List<EventGroup> later,
  Map<String, RowNote> notes,
});

/// How many days "This week" has, today included.
const int weekLength = 7;

/// Every event once: what is on one of the next seven days is in the week, and
/// what comes after them, or is over, is below. The own next day of an event is
/// always one of them. A round number of days that comes sooner stands in the row
/// of the event, and only if its own day is above, the milestone after it is
/// below. [front] is in the large picture, which counts as above.
///
/// Pinned events are always below, too: whoever pins one wants to find it there.
MainDays mainDaysOf({
  required List<DatedEvent> events,
  required List<EventModel> others,
  required List<GreatDay> great,
  required DateTime today,
  required EventModel? front,
  required Map<String, MilestonesAhead> milestones,
  required bool pinsFirst,
}) {
  final DateTime end =
      DateTime(today.year, today.month, today.day + weekLength);
  final List<DatedEvent> soon = <DatedEvent>[];
  final List<DatedEvent> later = <DatedEvent>[];
  final List<DatedEvent> pinned = <DatedEvent>[];
  final List<DatedEvent> pinnedOver = <DatedEvent>[];
  final List<DatedEvent> over = <DatedEvent>[];
  final Map<String, RowNote> notes = <String, RowNote>{};
  for (final (:EventModel event, :DateTime next) in events) {
    final EventModel? ahead = aheadOf(event, today);
    final MilestonesAhead? round = milestones[event.id];
    // The first that is not above.
    Milestone? rest;
    for (final Milestone milestone in round?.days ?? const <Milestone>[]) {
      if (ahead != null && DateHelpers.sameDay(milestone.day, next)) continue;
      final EventModel made = round!.eventOf(milestone);
      if (milestone.day.isBefore(end)) {
        soon.add((event: made, next: milestone.day));
      } else if (made.id != front?.id) {
        rest = milestone;
        break;
      }
    }
    final bool isInWeek = ahead != null && next.isBefore(end);
    if (isInWeek) soon.add((event: ahead, next: next));
    final bool isFront = event.id == front?.id;
    final bool isAbove = isInWeek || isFront;
    final bool isOver = ahead != event;
    final bool isPinned = pinsFirst && event.isPinned;
    final DatedEvent? milestone =
        rest == null ? null : (event: round!.eventOf(rest), next: rest.day);
    if (isOver && !_isAwaited(event)) {
      (isPinned ? pinnedOver : over)
          .add((event: event, next: eventDate(event)));
    } else if (isPinned) {
      if (ahead == null) {
        pinnedOver.add((event: event, next: eventDate(event)));
      } else {
        if (!isFront) pinned.add((event: ahead, next: next));
        if (isAbove && milestone != null) later.add(milestone);
      }
    } else if (ahead != null && !isAbove) {
      later.add((event: ahead, next: next));
    } else if (milestone != null) {
      later.add(milestone);
    } else if (isOver && ahead == null) {
      over.add((event: event, next: eventDate(event)));
    }
    final bool saysOwn = isOver && ahead != null && !isAbove;
    final RowNote note = (
      event: event,
      days: <Milestone>[
        if (rest != null && (ahead == null || isAbove || rest.day.isBefore(next)))
          rest,
        if (saysOwn) (label: _nextTime(event, next), day: next),
      ],
      saysSoFar: isOver &&
          // The large number says it already.
          !(front != null &&
              isMilestone(front) &&
              savedEventId(front.id) == event.id &&
              DateHelpers.sameDay(front.date, today)),
    );
    if (note.days.isNotEmpty || note.saysSoFar) notes[event.id] = note;
  }
  for (final EventModel other in others) {
    final DatedEvent day =
        (event: other, next: DateHelpers.normalizeDay(other.date));
    (day.next.isBefore(end) ? soon : later).add(day);
  }
  int latestFirst(DatedEvent a, DatedEvent b) {
    final int byDate = b.next.compareTo(a.next);
    return byDate != 0 ? byDate : byTitle(a.event, b.event);
  }

  bool isFirst(DatedEvent day) => pinsFirst && day.event.isPinned;
  soon.sort((DatedEvent a, DatedEvent b) {
    // Only the first of a day has its picture in the week.
    final int byDate = a.next.compareTo(b.next);
    return byDate != 0 || isFirst(a) == isFirst(b)
        ? byNextDate(a, b)
        : isFirst(a)
            ? -1
            : 1;
  });
  final List<EventModel> above = <EventModel>[
    for (final DatedEvent day in pinned..sort(byNextDate)) day.event,
    for (final DatedEvent day in pinnedOver..sort(latestFirst)) day.event,
  ];
  return (
    week: <WeekDay>[
      for (int i = 0; i < weekLength; i++)
        _dayOf(DateTime(today.year, today.month, today.day + i), soon, great),
    ],
    later: <EventGroup>[
      if (above.isNotEmpty) (title: 'Pinned', events: above),
      if (later.isNotEmpty)
        (
          title: 'Later',
          events: <EventModel>[
            for (final DatedEvent day in later..sort(byNextDate)) day.event,
          ]
        ),
      if (over.isNotEmpty)
        (
          title: 'Days since',
          events: <EventModel>[
            for (final DatedEvent day in over..sort(latestFirst)) day.event,
          ]
        ),
    ],
    notes: notes,
  );
}

/// "3 years", or "next" for what has no number.
String _nextTime(EventModel event, DateTime next) =>
    yearsOf(event, next) ?? 'next';

/// "3 years" if [event] comes back every year and began as long before [day]. Not
/// if its first day is not known.
String? yearsOf(EventModel event, DateTime day) {
  final int years = day.year - event.date.year;
  return event.recurrence == EventRecurrence.yearly &&
          years > 0 &&
          knowsFirstDay(event)
      ? DateHelpers.plural(years, 'year')
      : null;
}

/// The words of [note] for a row of [shown], which can be the event itself or its
/// next day: "1 year on 1 March", "40 days so far". Null if there is nothing.
String? noteWords(EventModel shown, RowNote note) {
  final EventCount count = EventCount.of(shown);
  final bool isUp = count.isPast && !count.isToday;
  final DateTime today = DateHelpers.normalizeDay(DateTime.now());
  final EventCount past = EventCount.of(note.event);
  final List<String> words = <String>[
    if (!isUp && note.saysSoFar && !past.isToday)
      '${past.number} ${past.unit} so far',
    if (!isMilestone(shown))
      for (final Milestone one in note.days)
        // What comes after the day of the row waits until that is over.
        if (isUp || one.day.isBefore(eventDate(shown)))
          '${one.label} on ${DateFormat(DateHelpers.daysBetween(today, one.day) < 330 ? 'd MMMM' : 'd MMMM y').format(one.day)}',
  ];
  return words.isEmpty ? null : words.join(', ');
}

WeekDay _dayOf(DateTime day, List<DatedEvent> soon, List<GreatDay> great) {
  final List<EventModel> events = <EventModel>[
    for (final DatedEvent item in soon)
      if (DateHelpers.sameDay(item.next, day)) item.event,
  ];
  return (
    day: day,
    events: events,
    great: <GreatDay>[
      for (final GreatDay one in great)
        if (DateHelpers.sameDay(one.start, day) &&
            // The user has it already, perhaps with another ending.
            !events.any((EventModel e) => _isSame(e.title, one.name)))
          one,
    ],
  );
}

/// Whether all words of the shorter name are in the other: "Holi party" is Holi,
/// but "Holiday in Goa" is not.
bool _isSame(String a, String b) {
  Set<String> words(String name) => name
      .toLowerCase()
      .replaceAll(RegExp(r"['’]s\b|\b(?:day|eve|the|party)\b"), '')
      .split(RegExp(r'[^\p{L}\p{M}\u200C\u200D]+', unicode: true))
      .where((String word) => word.isNotEmpty)
      .toSet();
  final Set<String> one = words(a);
  final Set<String> two = words(b);
  return one.isNotEmpty &&
      two.isNotEmpty &&
      (one.containsAll(two) || two.containsAll(one));
}

final RegExp _feast = RegExp(
    r'\b(?:wedding|married|marriage|anniversary|birthday|b-?day|born)\b',
    caseSensitive: false);

/// Whether people wait for the next time of [event], as for that of a wedding.
/// Of others that count up, such as the last cigarette, the days since count.
bool _isAwaited(EventModel event) =>
    !isLoss(event) &&
    (event.category == 'Anniversary' ||
        isBirthday(event) ||
        _feast.hasMatch(event.title));

/// How much of the way to its day is behind [event], from 0 to 1: from the day
/// it was made, or for what comes again from the last time, but at most a year.
/// What is over has reached it.
double nearnessOf(EventModel event, DateTime today) {
  final DateTime day = DateHelpers.normalizeDay(eventDate(event));
  if (!day.isAfter(today)) return 1;
  final DateTime last = switch (event.recurrence) {
    EventRecurrence.yearly => DateTime(day.year - 1, day.month, day.day),
    EventRecurrence.monthly => DateTime(day.year, day.month - 1, day.day),
    EventRecurrence.weekly => DateTime(day.year, day.month, day.day - 7),
    EventRecurrence.once => DateHelpers.normalizeDay(event.createdAt),
  };
  final int all = math.min(365, DateHelpers.daysBetween(last, day));
  final int left = DateHelpers.daysBetween(today, day);
  return all <= 0 ? 0 : (1 - left / all).clamp(0.0, 1.0);
}

/// What has been reached on the day itself, to be shown large: "1000" with
/// "days", "3" with "years", or "Turns 60". Null if there is no number, or it is
/// another day.
({String number, String unit})? reachedToday(EventModel event) {
  final DateTime today = DateHelpers.normalizeDay(DateTime.now());
  if (milestoneLabel(event) case final String label) {
    if (!DateHelpers.sameDay(event.date, today)) return null;
    final int space = label.indexOf(' ');
    return (
      number: label.substring(0, space),
      unit: label.substring(space + 1),
    );
  }
  final int years = today.year - event.date.year;
  if (event.recurrence != EventRecurrence.yearly ||
      years <= 0 ||
      !knowsFirstDay(event) ||
      !DateHelpers.sameDay(event.occurrenceOnOrAfter(today), today)) {
    return null;
  }
  return isBirthday(event) && !isLoss(event)
      ? (number: 'Turns $years', unit: '')
      : (number: '$years', unit: years == 1 ? 'year' : 'years');
}

/// The rest of [reachedToday] on a line below: "days, today!".
String reachedWords(EventModel event, String unit) => <String>[
      if (unit.isNotEmpty) unit,
      isCalm(event) ? 'today' : 'today!',
    ].join(', ');

/// What a large card says of an event: [number] is "1000", "Turns 60" or
/// "Today", and [below] "to go" or "days, today!", or null for nothing. With
/// [hasUnit], the unit stands before [below], and can be changed.
typedef CardCount = ({
  String number,
  String? below,
  bool hasUnit,
  bool isReached,
});

/// On its day and on that of a milestone it says what is reached.
CardCount cardCountOf(EventModel event) {
  final ({String number, String unit})? reached =
      reachedToday(event) ?? _milestoneToday(event);
  if (reached != null) {
    return (
      number: reached.number,
      below: reachedWords(event, reached.unit),
      hasUnit: false,
      isReached: true,
    );
  }
  final EventCount count = EventCount.of(event);
  return (
    number: count.numberText,
    below: count.isToday ? null : count.afterUnit,
    hasUnit: !count.isToday,
    isReached: false,
  );
}

/// The round number of an event that counts up. One that counts down says how
/// long it still is, and its milestone is on a card of its own.
({String number, String unit})? _milestoneToday(EventModel event) {
  if (isMilestone(event) || DateHelpers.isCountingDown(event)) return null;
  final DateTime today = DateHelpers.normalizeDay(DateTime.now());
  final Milestone? next = milestonesOf(event, today).firstOrNull;
  return next == null || !DateHelpers.sameDay(next.day, today)
      ? null
      : reachedToday(milestoneEvent(event, next));
}

/// "born 5 January 1967", the first day of what is reached today.
String sinceLine(EventModel event, DateTime since) =>
    '${isBirthday(event) && !isLoss(event) ? 'born' : 'since'} '
    '${DateFormat('d MMMM y').format(since)}';
