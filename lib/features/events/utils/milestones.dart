import '../../../shared/utils/date_helpers.dart';
import '../models/event_model.dart';
import 'calm.dart';

/// A round number of days, or of months or years, since an event began.
typedef Milestone = ({String label, DateTime day});

/// 100, 500, 1000, 2000 and so on.
bool isRoundDays(int days) =>
    days == 100 || days == 500 || (days > 0 && days % 1000 == 0);

/// Names of what begins on its day, also if it was written down before.
final RegExp _begins = RegExp(
    r'\b(born|birth of|since|started?|quit|stopped|met(?! gala)|married|moved in|'
    r'engaged|(?<!\w\Ws )wedding(?! of))\b',
    caseSensitive: false);

/// Whether the date of [event] is the day something began, so that days since
/// then mean something. "Anniversary 28 Feb" without its year is not, nor is an
/// appointment that is over.
bool hasMilestones(EventModel event) {
  if (event.recurrence != EventRecurrence.once &&
      event.recurrence != EventRecurrence.yearly) {
    return false;
  }
  // A festival of several days, which may have been added while it goes on.
  if (event.lastDay != null) return false;
  // Written down afterwards: somebody wants to know how long ago it was.
  return DateHelpers.daysBetween(event.date, event.createdAt) > 0 ||
      (_begins.hasMatch(event.title) &&
          !event.title.toLowerCase().contains('anniversary'));
}

/// The first [count] milestones of [event] that are not before [from], soonest
/// first. None if it is still to come.
List<Milestone> milestonesOf(EventModel event, DateTime from, {int count = 1}) {
  final DateTime start = DateHelpers.normalizeDay(event.date);
  final int passed = DateHelpers.daysBetween(start, from);
  if (!hasMilestones(event) || passed < 0) return const <Milestone>[];
  Milestone inDays(int days) => (
        label: '$days days',
        day: DateTime(start.year, start.month, start.day + days),
      );
  final int thousands = (passed / 1000).ceil();
  final List<Milestone> found = <Milestone>[
    // Nobody counts the days since a death to a round number.
    if (!isLoss(event)) ...<Milestone>[
      if (passed <= 100) inDays(100),
      if (passed <= 500) inDays(500),
      for (int i = 0; i < count; i++)
        inDays((thousands == 0 ? 1 : thousands) * 1000 + i * 1000),
    ],
  ];
  // One that repeats is listed every year by itself.
  if (event.recurrence == EventRecurrence.once) {
    final EventModel yearly =
        event.copyWith(date: start, recurrence: EventRecurrence.yearly);
    DateTime day = from.isAfter(start)
        ? from
        : DateTime(start.year, start.month, start.day + 1);
    for (int i = 0; i < count; i++) {
      day = yearly.occurrenceOnOrAfter(day);
      found.add((
        label: DateHelpers.plural(day.year - start.year, 'year'),
        day: day,
      ));
      day = DateTime(day.year, day.month, day.day + 1);
    }
  }
  found.sort((Milestone a, Milestone b) => a.day.compareTo(b.day));
  return found.take(count).toList();
}

/// All of [event] on one line of time, by date: the last [before] that were
/// reached, and [after] from [today] on. Unlike [milestonesOf] also the years of
/// what comes back every year, and 1500 days, which are listed nowhere else.
List<Milestone> timelineOf(EventModel event, DateTime today,
    {int before = 2, int after = 3}) {
  final DateTime day = DateHelpers.normalizeDay(today);
  final int passed = DateHelpers.daysBetween(event.date, day);
  if (!hasMilestones(event) || passed < 0) return const <Milestone>[];
  final int years = passed ~/ 365;
  final List<Milestone> all = <Milestone>[
    for (final int days in <int>[
      100, 500, 1000, 1500, //
      for (int i = 2; i <= passed ~/ 1000 + after + 1; i++) i * 1000,
    ])
      if (milestoneOf(event, '$days days') case final Milestone found) found,
    // Not for a birthday that was written down with its last day.
    if (event.recurrence == EventRecurrence.once || knowsFirstDay(event))
      for (int i = 1; i <= years + after + 1; i++)
        if (milestoneOf(event, '$i years') case final Milestone found) found,
  ]..sort((Milestone a, Milestone b) => a.day.compareTo(b.day));
  // Of a long time only what is round is still worth a look, and what was
  // reached just now.
  final (int step, int thousands) =
      years < 10 ? (1, 0) : years < 30 ? (5, 5) : (10, 10);
  bool isRound(Milestone milestone) {
    final (int number, CountIn unit) = _partsOf(milestone.label)!;
    final bool isDays = unit == CountIn.days;
    return isDays
        ? thousands == 0 || number % (thousands * 1000) == 0
        : number % step == 0;
  }

  final List<Milestone> reached = <Milestone>[
    for (final Milestone m in all)
      if (m.day.isBefore(day) &&
          (isRound(m) || DateHelpers.daysBetween(m.day, day) <= 30))
        m,
  ];
  return <Milestone>[
    ...reached.skip(reached.length > before ? reached.length - before : 0),
    ...all.where((Milestone m) => !m.day.isBefore(day)).take(after),
  ];
}

(int, CountIn)? _partsOf(String label) {
  final RegExpMatch? parts =
      RegExp(r'^(\d{1,6}) (day|month|year)s?$').firstMatch(label);
  return parts == null
      ? null
      : (
          int.parse(parts[1]!),
          switch (parts[2]) {
            'day' => CountIn.days,
            'month' => CountIn.months,
            _ => CountIn.years,
          }
        );
}

/// What the milestone with this [label] is counted in.
CountIn unitOf(String label) => _partsOf(label)?.$2 ?? CountIn.days;

/// The milestones of [event] in one [unit] only, by date: the last [before] that
/// were reached, and [after] from [today] on. Here also those that are listed
/// nowhere else: every 500 days, and every month. Empty if the event has none in
/// that unit.
List<Milestone> milestonesIn(EventModel event, DateTime today, CountIn unit,
    {int before = 8, int after = 10}) {
  final DateTime day = DateHelpers.normalizeDay(today);
  final int passed = DateHelpers.daysBetween(event.date, day);
  if (!hasMilestones(event) || passed < 0) return const <Milestone>[];
  // A birthday can be written down with its last day.
  if (unit != CountIn.days &&
      event.recurrence != EventRecurrence.once &&
      !knowsFirstDay(event)) {
    return const <Milestone>[];
  }
  Iterable<Milestone> of(Iterable<int> numbers, String name) =>
      numbers.map((int n) => milestoneOf(event, '$n $name')).nonNulls;
  final List<Milestone> all = switch (unit) {
    CountIn.days => of(<int>[
        100,
        for (int i = 1; i <= passed ~/ 500 + after + 1; i++) i * 500,
      ], 'days'),
    // Nobody counts the months since a death.
    CountIn.months => isLoss(event)
        ? const <Milestone>[]
        : of(<int>[for (int i = 1; i <= passed ~/ 30 + after + 1; i++) i],
            'months'),
    _ => of(<int>[for (int i = 1; i <= passed ~/ 365 + after + 1; i++) i],
        'years'),
  }
      .toList();
  final List<Milestone> reached =
      all.where((Milestone m) => m.day.isBefore(day)).toList();
  return <Milestone>[
    ...reached.skip(reached.length > before ? reached.length - before : 0),
    ...all.where((Milestone m) => !m.day.isBefore(day)).take(after),
  ];
}

/// The milestone of [event] with this [label], such as "1500 days" or "60
/// years", reached or not. Null if there is none.
Milestone? milestoneOf(EventModel event, String label) {
  final (int, CountIn)? parts = _partsOf(label);
  if (parts == null || !hasMilestones(event)) return null;
  final (int number, CountIn unit) = parts;
  // Nobody counts the days since a death to a round number.
  if (number == 0 || unit != CountIn.years && isLoss(event)) return null;
  final DateTime start = DateHelpers.normalizeDay(event.date);
  return (
    label: DateHelpers.plural(
        number,
        switch (unit) {
          CountIn.days => 'day',
          CountIn.months => 'month',
          _ => 'year',
        }),
    day: switch (unit) {
      CountIn.days => DateTime(start.year, start.month, start.day + number),
      CountIn.months => DateHelpers.monthsAfter(start, number),
      _ => event
          .copyWith(date: start, recurrence: EventRecurrence.yearly)
          .occurrenceOnOrAfter(DateTime(start.year + number)),
    },
  );
}

/// A 29 February that there really was, or will be, since [event] began on one:
/// the sixth birthday of somebody born in 2004 is in 2028.
typedef LeapBirthday = ({int number, Milestone milestone});

/// The last [before] of them that are over, and [after] from [today] on.
List<LeapBirthday> leapBirthdaysOf(EventModel event, DateTime today,
    {int before = 2, int after = 3}) {
  if (!event.isYearlyLeapDay) return const <LeapBirthday>[];
  final DateTime day = DateHelpers.normalizeDay(today);
  final List<LeapBirthday> past = <LeapBirthday>[];
  final List<LeapBirthday> ahead = <LeapBirthday>[];
  int number = 0;
  for (int year = event.date.year + 4; ahead.length < after; year += 4) {
    final DateTime real = DateTime(year, DateTime.february, 29);
    // There was none in 1900.
    if (real.day != 29) continue;
    number++;
    (real.isBefore(day) ? past : ahead).add((
      number: number,
      milestone: (
        label: DateHelpers.plural(year - event.date.year, 'year'),
        day: real,
      ),
    ));
  }
  return <LeapBirthday>[
    ...past.skip(past.length > before ? past.length - before : 0),
    ...ahead,
  ];
}

/// The last [count] milestones of [event] before [today], the latest first.
List<Milestone> reachedMilestones(EventModel event, DateTime today,
    {int count = 2}) {
  final DateTime start = DateHelpers.normalizeDay(event.date);
  final int passed = DateHelpers.daysBetween(start, today);
  if (!hasMilestones(event) || passed <= 0) return const <Milestone>[];
  // The thousands and years before the last ones are not needed.
  final DateTime from = DateTime(
      today.year - count - 1, today.month, today.day - 1000 * count);
  return milestonesOf(event, from.isAfter(start) ? from : start,
          // Every one between the two days.
          count: count * 8 + 12)
      .where((Milestone m) => m.day.isBefore(today))
      .toList()
      .reversed
      .take(count)
      .toList();
}

const String _mark = '#milestone:';

/// [milestone] as an event that counts down to it, for the lists, the widgets
/// and the reminders. It is never saved; [savedEventId] leads back to [event].
/// Whether it [reminds] is worked out if it is not known yet.
EventModel milestoneEvent(EventModel event, Milestone milestone,
        {bool? reminds}) =>
    event.copyWith(
      id: '${event.id}$_mark${milestone.label}',
      title: '${milestone.label}: ${event.title}',
      date: milestone.day,
      mode: EventMode.countdown,
      recurrence: EventRecurrence.once,
      countUnit: EventCountUnit.days,
      isPinned: false,
      liveNotification: false,
      reminderDays: reminds ?? remindsOfMilestone(event, milestone)
          ? const <int>[0]
          : const <int>[],
    );

/// The id of the event that is saved, also for a [milestoneEvent].
String savedEventId(String id) {
  final int mark = id.lastIndexOf(_mark);
  return mark < 0 ? id : id.substring(0, mark);
}

/// "1000 days" if [event] is a [milestoneEvent], or else null.
String? milestoneLabel(EventModel event) {
  final int mark = event.id.lastIndexOf(_mark);
  return mark < 0 ? null : event.id.substring(mark + _mark.length);
}

/// Whether [event] is a [milestoneEvent].
bool isMilestone(EventModel event) => event.id.contains(_mark);

/// The next milestone of each of [events], however far away: who waits for the
/// 1000 days of a wedding should find them among the events.
List<EventModel> nextMilestones(Iterable<EventModel> events, DateTime today) =>
    <EventModel>[
      for (final EventModel event in events)
        for (final Milestone milestone in milestonesOf(event, today))
          milestoneEvent(event, milestone),
    ];

/// The next three milestones of [event]. Working them out is slow for hundreds of
/// events, so they are kept until an event or the day changes.
class MilestonesAhead {
  MilestonesAhead(this.event, DateTime today)
      : days = milestonesOf(event, today, count: 3);

  final EventModel event;

  /// The soonest first.
  final List<Milestone> days;
  final Map<String, EventModel> _made = <String, EventModel>{};

  /// See [milestoneEvent].
  EventModel eventOf(Milestone milestone) =>
      _made[milestone.label] ??= milestoneEvent(event, milestone);
}

/// By the id of the event, only those that have any.
Map<String, MilestonesAhead> milestonesAhead(
        Iterable<EventModel> events, DateTime today) =>
    <String, MilestonesAhead>{
      for (final EventModel event in events)
        if (MilestonesAhead(event, today) case final MilestonesAhead found
            when found.days.isNotEmpty)
          event.id: found,
    };

final RegExp _yearlyDay =
    RegExp(r'\b(anniversary|birthday|b-?day)\b', caseSensitive: false);

/// Whether the date of [event] is surely the first one. A birthday or an
/// anniversary is often written down with its last day, or the next one.
bool knowsFirstDay(EventModel event) =>
    hasMilestones(event) &&
    (DateHelpers.daysBetween(event.date, event.createdAt) > 370 ||
        (!isBirthday(event) &&
            (event.recurrence == EventRecurrence.once ||
                event.mode == EventMode.countup)));

bool isBirthday(EventModel event) =>
    event.category == 'Birthday' || _birthday.hasMatch(event.title);

/// "turns 60" for a birthday whose year is known, or else null. A year that is
/// not known is the one it was written down in.
String? ageLabel(EventModel event) {
  if (isMilestone(event) ||
      event.recurrence != EventRecurrence.yearly ||
      !DateHelpers.isCountingDown(event) ||
      !isBirthday(event) ||
      isLoss(event) ||
      !knowsFirstDay(event)) {
    return null;
  }
  final int age = DateHelpers.effectiveDate(event).year - event.date.year;
  return age > 0 && age < 130 ? 'turns $age' : null;
}

final RegExp _birthday =
    RegExp(r'\b(birthday|b-?day)\b', caseSensitive: false);

/// What to say about a birthday or an anniversary that has no milestones, as
/// only its next day is known and not when it began.
const String firstDayHint =
    'Choose the date with the year it began, and 100, 500, 1000 days and so on '
    'are listed too.';

/// Whether [firstDayHint] helps with [event].
bool lacksFirstDay(EventModel event, DateTime today) =>
    event.recurrence == EventRecurrence.yearly &&
    !isLoss(event) &&
    (event.category == 'Birthday' ||
        event.category == 'Anniversary' ||
        _yearlyDay.hasMatch(event.title)) &&
    milestonesOf(event, today).isEmpty;

/// Kept in [EventModel.other], one for each milestone: there the versions since
/// 1.6.3 leave it as it is.
const String _remindKey = EventModel.milestoneReminderKey;

/// Whether [milestone] is the day of [event] itself, as the 3 years of what comes
/// back every year are. The reminders of the event are for it.
bool isOwnDay(EventModel event, Milestone milestone) =>
    event.recurrence == EventRecurrence.yearly &&
    milestone.label.contains('year');

/// Whether there is a reminder on the day of [milestone]. The user can choose it
/// for each. The others go with the reminders of [event], but not 1500 days and
/// the like, which are only listed on its page.
bool remindsOfMilestone(EventModel event, Milestone milestone) =>
    switch (event.other['$_remindKey${milestone.label}']) {
      final bool chosen => chosen,
      _ => event.reminderDays.isNotEmpty &&
          (isOwnDay(event, milestone) ||
              _isListed(event, milestone.label)),
    };

/// Whether [milestonesOf] has the milestone with this [label], once it is the
/// next one. Asked for every milestone of every event, so it does not look.
bool _isListed(EventModel event, String label) {
  final (int, CountIn)? parts = _partsOf(label);
  if (parts == null || !hasMilestones(event)) return false;
  final (int number, CountIn unit) = parts;
  return switch (unit) {
    CountIn.days => isRoundDays(number) && !isLoss(event),
    CountIn.months => false,
    _ => event.recurrence == EventRecurrence.once,
  };
}

/// [event] with a reminder for [milestone], or without. Everything else that it
/// reminds of stays.
EventModel withMilestoneReminder(
        EventModel event, Milestone milestone, bool on) =>
    event.copyWith(other: <String, dynamic>{
      ...event.other,
      '$_remindKey${milestone.label}': on,
    });

/// The milestones to be reminded of: the next ones, and those of the last week,
/// whose notification may still be showing.
List<EventModel> milestonesToRemind(
    Iterable<EventModel> events, DateTime now) {
  final DateTime from = DateTime(now.year, now.month, now.day - 7);
  return <EventModel>[
    for (final EventModel event in events)
      for (final Milestone milestone in <String, Milestone>{
        if (event.reminderDays.isNotEmpty)
          for (final Milestone m in milestonesOf(event, from, count: 2))
            m.label: m,
        // Those that were chosen, however far away.
        for (final String key in event.other.keys)
          if (key.startsWith(_remindKey) && event.other[key] == true)
            if (milestoneOf(event, key.substring(_remindKey.length))
                case final Milestone m when !m.day.isBefore(from))
              m.label: m,
      }.values)
        if (remindsOfMilestone(event, milestone) &&
            // Not twice on the same day.
            !(isOwnDay(event, milestone) && event.reminderDays.contains(0)))
          milestoneEvent(event, milestone, reminds: true),
  ];
}
