import '../../../shared/utils/date_helpers.dart';
import '../models/event_model.dart';
import 'calm.dart';

/// A round number of days, or of years, since an event began.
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
EventModel milestoneEvent(EventModel event, Milestone milestone) =>
    event.copyWith(
      id: '${event.id}$_mark${milestone.label}',
      title: '${milestone.label}: ${event.title}',
      date: milestone.day,
      mode: EventMode.countdown,
      recurrence: EventRecurrence.once,
      countUnit: EventCountUnit.days,
      isPinned: false,
      liveNotification: false,
      // On the day itself, for those who want to be reminded of the event.
      reminderDays: event.reminderDays.isEmpty ? const <int>[] : const <int>[0],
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

final RegExp _yearlyDay =
    RegExp(r'\b(anniversary|birthday|b-?day)\b', caseSensitive: false);

/// Whether the date of [event] is surely the first one. A birthday or an
/// anniversary is often written down with its last day, or the next one.
bool knowsFirstDay(EventModel event) =>
    hasMilestones(event) &&
    (DateHelpers.daysBetween(event.date, event.createdAt) > 370 ||
        (!_isBirthday(event) &&
            (event.recurrence == EventRecurrence.once ||
                event.mode == EventMode.countup)));

bool _isBirthday(EventModel event) =>
    event.category == 'Birthday' || _birthday.hasMatch(event.title);

/// "turns 60" for a birthday whose year is known, or else null. A year that is
/// not known is the one it was written down in.
String? ageLabel(EventModel event) {
  if (isMilestone(event) ||
      event.recurrence != EventRecurrence.yearly ||
      !DateHelpers.isCountingDown(event) ||
      !_isBirthday(event) ||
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

/// The milestones to be reminded of: the next ones, and those of the last week,
/// whose notification may still be showing.
List<EventModel> milestonesToRemind(
        Iterable<EventModel> events, DateTime now) =>
    <EventModel>[
      for (final EventModel event in events)
        if (event.reminderDays.isNotEmpty)
          for (final Milestone milestone in milestonesOf(
              event, DateTime(now.year, now.month, now.day - 7),
              count: 2))
            milestoneEvent(event, milestone),
    ];
