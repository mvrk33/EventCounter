import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/events_provider.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import 'day_facts.dart';
import 'fancy.dart';
import 'great_day_events.dart';
import 'great_day_words.dart';

/// A day of one of the user's own events: its date, a later year of it, or a
/// round number of days, which has a [label] such as "1000 days".
typedef MyDay = ({DateTime day, EventModel event, String? label});

/// A great day that falls on [mine].
typedef Meeting = ({GreatDay great, MyDay mine});

DateTime _next(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// The milestones in days that fall between [from] and [to], as in
/// [milestonesOf]. None if [event] is still to come.
List<int> _roundDays(EventModel event, DateTime from, DateTime to) {
  final int first = DateHelpers.daysBetween(event.date, from);
  final int last = DateHelpers.daysBetween(event.date, to);
  if (first < 0) return const <int>[];
  return <int>[
    for (final int days in const <int>[100, 500])
      if (days >= first && days <= last) days,
    for (int days = math.max(1, (first / 1000).ceil()) * 1000;
        days <= last;
        days += 1000)
      days,
  ];
}

/// All days of [events] from [from] to [to], by date. Not those of a death or a
/// hard time, and not what comes every week or month.
List<MyDay> myDays(
    Iterable<EventModel> events, DateTime from, DateTime to) {
  final List<MyDay> found = <MyDay>[];
  for (final EventModel event in events) {
    if (isCalm(event) ||
        event.recurrence == EventRecurrence.weekly ||
        event.recurrence == EventRecurrence.monthly) {
      continue;
    }
    final bool begins = hasMilestones(event);
    if (event.recurrence == EventRecurrence.yearly || begins) {
      final EventModel yearly =
          event.copyWith(recurrence: EventRecurrence.yearly);
      for (DateTime day = yearly.occurrenceOnOrAfter(from);
          !day.isAfter(to);
          day = yearly.occurrenceOnOrAfter(_next(day))) {
        found.add((day: day, event: event, label: null));
      }
      if (begins) {
        for (final int days in _roundDays(event, from, to)) {
          found.add((
            day: DateTime(
                event.date.year, event.date.month, event.date.day + days),
            event: event,
            label: '$days days',
          ));
        }
      }
    } else {
      final DateTime day = DateHelpers.normalizeDay(event.date);
      if (!day.isBefore(from) && !day.isAfter(to)) {
        found.add((day: day, event: event, label: null));
      }
    }
  }
  return found..sort((MyDay a, MyDay b) => a.day.compareTo(b.day));
}

/// The events that are days of the user's own, and not great days that were added
/// or written down: Ugadi does not fall on Ugadi.
final Provider<List<EventModel>> ownEventsProvider =
    Provider<List<EventModel>>((Ref ref) {
  final AddedDays added = ref.watch(addedDaysProvider);
  final DayFacts facts = ref.watch(dayFactsProvider);
  return <EventModel>[
    for (final EventModel event in ref.watch(eventsProvider))
      if (!added.isGreatDay(event, facts)) event,
  ];
});

/// The days of the user's own from one day to another. Kept, as working them out
/// takes a moment for many events.
final AutoDisposeProviderFamily<List<MyDay>, (DateTime, DateTime)>
    myDaysProvider = Provider.autoDispose
        .family<List<MyDay>, (DateTime, DateTime)>(
            (Ref ref, (DateTime, DateTime) span) =>
                myDays(ref.watch(ownEventsProvider), span.$1, span.$2));

bool _isNamed(EventModel event, GreatDay day) =>
    event.title.trim().toLowerCase() == day.name.toLowerCase();

/// Whether [fact] only says that Christmas falls on Christmas.
bool isAbout(DayFact fact, String title) =>
    (fact.kind == FactKind.festival || fact.kind == FactKind.worldDay) &&
    fact.title.toLowerCase().contains(title.trim().toLowerCase());

/// Longer ones, such as a Kumbh Mela of three months, only begin on a day.
const int _longest = 15;

List<Meeting> meetingsOf(List<GreatDay> great, List<MyDay> mine) =>
    <Meeting>[
      for (final GreatDay g in great)
        if (g.isExact)
          for (final MyDay m in mine)
            // Christmas of every year.
            if (!_isNamed(m.event, g) &&
                (DateHelpers.sameDay(g.start, m.day) ||
                (!m.day.isBefore(g.start) &&
                    !m.day.isAfter(lastDayOf(g)) &&
                    DateHelpers.daysBetween(g.start, lastDayOf(g)) <=
                        _longest)))
              (great: g, mine: m),
    ];

/// What falls on the user's own days within the next year, by date.
final Provider<List<Meeting>> meetingsProvider =
    Provider<List<Meeting>>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  final DateTime to = DateTime(today.year + 1, today.month, today.day);
  return meetingsOf(
      ref.watch(dayFactsProvider).greatDays(today, to,
          choice: ref.watch(factChoiceProvider)),
      ref.watch(myDaysProvider((today, to))))
    ..sort((Meeting a, Meeting b) => a.mine.day.compareTo(b.mine.day));
});

final RegExp _birthday =
    RegExp(r"^(.+?)['’]s?\s+(?:\w+\s+)?(?:birthday|b-?day)\b", caseSensitive: false);
final RegExp _born = RegExp(r'^(.+?) (?:was |is )?born$', caseSensitive: false);
final RegExp _myBirthday =
    RegExp(r'^my (?:\w+ )?(?:birthday|b-?day)$', caseSensitive: false);
final RegExp _wedding = RegExp(
    r'^(?:(?:our|my) )?(?:wedding(?: day| anniversary)?|'
    r'(?:wedding )?anniversary)$',
    caseSensitive: false);

/// "Mum" of "Mum's birthday".
String? _whoIn(String title) =>
    (_birthday.firstMatch(title) ?? _born.firstMatch(title))?.group(1);

String _ordinal(int n) => '$n${switch (n % 100) {
      11 || 12 || 13 => 'th',
      _ => switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' },
    }}';

/// The name of the event that is saved, also of a milestoneEvent.
String savedTitle(EventModel event) => switch (milestoneLabel(event)) {
      final String label when event.title.startsWith('$label: ') =>
        event.title.substring(label.length + 2),
      _ => event.title,
    };

/// Whether [day] is one of [event], also of a later year of what was once.
bool _comesOn(EventModel event, DateTime day) =>
    DateHelpers.sameDay(event.occurrenceOnOrAfter(day), day) ||
    DateHelpers.sameDay(
        event
            .copyWith(recurrence: EventRecurrence.yearly)
            .occurrenceOnOrAfter(day),
        day);

/// Whose day [day] is: "The day of your wedding", "Your 3rd wedding
/// anniversary", "Mum turns 60".
String whoseDay(EventModel event, DateTime day, {String? label}) {
  final String title = savedTitle(event).trim();
  final String? milestone = label ?? milestoneLabel(event);
  final String? who = _whoIn(title);
  final bool isMine = _myBirthday.hasMatch(title);
  final bool isWedding = _wedding.hasMatch(title);
  if (milestone != null) {
    if (milestone.contains(' day')) {
      if (who != null) return '$who is $milestone old';
      if (isMine) return 'You are $milestone old';
      if (isWedding) return '$milestone since your wedding';
    }
    return '$milestone: $title';
  }
  final bool isFirst = DateHelpers.sameDay(event.date, day);
  if (!isFirst && !_comesOn(event, day)) {
    // Not its day at all: 777 days after it, or 111 before.
    final int passed = DateHelpers.daysBetween(event.date, day);
    if (passed > 0 && knowsFirstDay(event)) {
      return whoseDay(event, day, label: DateHelpers.plural(passed, 'day'));
    }
    final int ahead =
        DateHelpers.daysBetween(day, event.occurrenceOnOrAfter(day));
    if (ahead <= 0) return title;
    return '${DateHelpers.plural(ahead, 'day')} until '
        '${isMine ? 'your birthday' : isWedding ? 'your wedding' : title}';
  }
  final int years =
      isFirst || !knowsFirstDay(event) ? 0 : day.year - event.date.year;
  if (isFirst && knowsFirstDay(event)) {
    if (who != null) return 'The day $who was born';
    if (isMine) return 'The day you were born';
    if (isWedding) return 'The day of your wedding';
  }
  if (years > 0) {
    if (who != null) return '$who turns $years';
    if (isMine) return 'You turn $years';
    if (isWedding) return 'Your ${_ordinal(years)} wedding anniversary';
    return '$title, ${DateHelpers.plural(years, 'year')}';
  }
  if (isMine) return 'Your birthday';
  if (isWedding && !isFirst) return 'Your wedding anniversary';
  return title;
}

/// "On your 3rd wedding anniversary".
String onWhoseDay(MyDay mine) {
  final String title = mine.event.title.trim();
  final String? who = _whoIn(title);
  if (mine.label == null) {
    if (who != null) return "On $who's birthday";
    if (_myBirthday.hasMatch(title)) return 'On your birthday';
    if (_wedding.hasMatch(title)) {
      final String words = whoseDay(mine.event, mine.day);
      return 'On ${words[0].toLowerCase()}${words.substring(1)}';
    }
    return 'Same day as $title';
  }
  return 'On ${mine.label}: $title';
}

/// "Your anniversary", for the end of a line.
String shortWhose(MyDay mine) {
  final String title = mine.event.title.trim();
  if (mine.label != null) return '${mine.label}: $title';
  if (_myBirthday.hasMatch(title)) return 'Your birthday';
  return _wedding.hasMatch(title) ? 'Your anniversary' : title;
}

/// Why the card of an event has a star. [day] is what a tap opens, and [other]
/// a second special day of it: the first one of what comes back.
typedef SpecialDay = ({DateTime day, DateTime? other, List<Fancy> fancy});

/// Finds the special days of events, and keeps what it has found: a card is
/// drawn often, and asking for all facts of a day takes a moment.
class SpecialDays {
  SpecialDays(this._facts, this._choice, this._today);

  final DayFacts _facts;
  final FactChoice _choice;
  final DateTime _today;
  final Map<Object, SpecialDay?> _found = <Object, SpecialDay?>{};

  SpecialDay? of(EventModel event) {
    if (_found.length > 2000) _found.clear();
    return _found.putIfAbsent((
      event.id,
      event.title,
      event.emoji,
      event.date,
      event.recurrence,
    ), () => _find(event));
  }

  bool _isSpecial(DateTime day) => _facts
      .on(day, choice: _choice)
      .any((DayFact fact) => fact.weight >= 3);

  SpecialDay? _find(EventModel event) {
    if (isCalm(event)) return null;
    final DateTime first = DateHelpers.normalizeDay(event.date);
    // Of several days, the first is the one to look at.
    final DateTime next =
        event.lastDay == null ? event.occurrenceOnOrAfter(_today) : first;
    final List<Fancy> fancy = _choice.kinds.contains(FactKind.fancy)
        ? fancyOf(event)
        : const <Fancy>[];
    final List<DateTime> days = <DateTime>[
      if (_isSpecial(next)) next,
      if (event.recurrence == EventRecurrence.yearly &&
          first.isBefore(next) &&
          _isSpecial(first))
        first,
    ];
    for (final Fancy one in fancy) {
      final DateTime day = DateHelpers.normalizeDay(one.day);
      if (!days.contains(day)) days.add(day);
    }
    return days.isEmpty
        ? null
        : (day: days.first, other: days.elementAtOrNull(1), fancy: fancy);
  }
}

final Provider<SpecialDays> specialDaysProvider = Provider<SpecialDays>(
    (Ref ref) => SpecialDays(ref.watch(dayFactsProvider),
        ref.watch(factChoiceProvider), ref.watch(todayProvider)));
