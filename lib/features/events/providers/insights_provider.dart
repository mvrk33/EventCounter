import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../folders/providers/folder_offers_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../models/event_model.dart';
import 'filtered_events_provider.dart';

/// In the order in which they are shown.
enum InsightKind {
  comingUp,
  birthdays,
  folder,
  busyDay,
  momentum,
  milestone,
  balance
}

/// Something worth knowing about the user's events and habits. Every look draws
/// the same ones in its own way.
@immutable
class Insight {
  const Insight(
    this.kind, {
    required this.title,
    required this.subtitle,
    this.emoji,
    this.event,
    this.habit,
    this.offer,
  }) : isAboutBirthdays = false;

  /// Asks whether the user wants a folder.
  Insight.offer(FolderOffer this.offer)
      : kind = InsightKind.folder,
        title = offer.label,
        subtitle = 'Put them in a folder?',
        emoji = offer.kind.emoji,
        event = null,
        habit = null,
        isAboutBirthdays = false;

  /// Asks whether [count] birthdays that are over should come back every year.
  const Insight.birthdays(int count)
      : kind = InsightKind.birthdays,
        title = count == 1
            ? '1 birthday does not repeat'
            : '$count birthdays do not repeat',
        subtitle = 'Show ${count == 1 ? 'it' : 'them'} every year?',
        emoji = '🎂',
        event = null,
        habit = null,
        offer = null,
        isAboutBirthdays = true;

  final InsightKind kind;
  final String title;
  final String subtitle;
  final String? emoji;

  /// What to open with a tap, if anything.
  final EventModel? event;
  final HabitModel? habit;

  /// The folder that can be made with a tap, or refused for good.
  final FolderOffer? offer;

  /// Whether a tap makes the birthdays that are over come back every year.
  final bool isAboutBirthdays;

  /// Whether it wants an answer: a tap, or a refusal for good.
  bool get isQuestion => offer != null || isAboutBirthdays;
}

/// How many events come up from today until this day next week.
int countThisWeek(List<DatedEvent> events, DateTime today) {
  final DateTime weekEnd = DateTime(today.year, today.month, today.day + 7);
  return events
      .where(
          (DatedEvent e) => !e.next.isBefore(today) && !e.next.isAfter(weekEnd))
      .length;
}

final Provider<List<Insight>> insightsProvider =
    Provider<List<Insight>>((Ref ref) => insightsOf(
          ref.watch(datedEventsProvider),
          ref.watch(habitsProvider),
          ref.watch(todayProvider),
        ));

/// At most one of each kind. [events] must be sorted by next occurrence.
List<Insight> insightsOf(
    List<DatedEvent> events, List<HabitModel> habits, DateTime today) {
  final Insight? next = _comingUp(events, today);
  final Insight? busy = _busyDay(events, today);
  final Insight? streak = _momentum(habits, today);
  final Insight? milestone = _milestone(events, today);
  final Insight? balance = _balance(events);
  return <Insight>[
    if (next != null) next,
    if (busy != null) busy,
    if (streak != null) streak,
    if (milestone != null) milestone,
    if (balance != null) balance,
  ];
}

Insight? _comingUp(List<DatedEvent> events, DateTime today) {
  final DatedEvent? next =
      events.where((DatedEvent e) => !e.next.isBefore(today)).firstOrNull;
  if (next == null) return null;
  final int days = DateHelpers.daysBetween(today, next.next);
  return Insight(
    InsightKind.comingUp,
    title: next.event.title,
    subtitle:
        days == 0 ? 'Happening today' : 'In ${DateHelpers.plural(days, 'day')}',
    emoji: next.event.emoji,
    event: next.event,
  );
}

/// The fullest day of the next two weeks, the first one if there are several.
Insight? _busyDay(List<DatedEvent> events, DateTime today) {
  final Map<DateTime, int> counts = <DateTime, int>{};
  for (final DatedEvent e in events) {
    final int ahead = DateHelpers.daysBetween(today, e.next);
    if (ahead < 0 || ahead > 14) continue;
    counts[e.next] = (counts[e.next] ?? 0) + 1;
  }
  DateTime? day;
  for (final DateTime candidate in counts.keys) {
    if (counts[candidate]! > (day == null ? 1 : counts[day]!)) day = candidate;
  }
  if (day == null) return null;
  final int ahead = DateHelpers.daysBetween(today, day);
  // The weekday alone could be this week or the next.
  final String when = ahead == 0
      ? 'today'
      : 'on ${DateFormat(ahead < 7 ? 'EEEE' : 'EEE d MMM').format(day)}';
  return Insight(
    InsightKind.busyDay,
    title: '${counts[day]} events $when',
    subtitle: ahead == 0 ? 'A full day' : 'Mark your calendar',
  );
}

/// The longest streak that is still going.
Insight? _momentum(List<HabitModel> habits, DateTime today) {
  HabitModel? best;
  int longest = 2;
  for (final HabitModel habit in habits) {
    final int streak = habit.currentStreakOn(today);
    if (streak > longest) {
      longest = streak;
      best = habit;
    }
  }
  return best == null
      ? null
      : Insight(
          InsightKind.momentum,
          title: '$longest-day streak',
          subtitle: 'Keep it up with ${best.title}!',
          emoji: best.emoji,
          habit: best,
        );
}

/// A round number of days since something, on that very day.
Insight? _milestone(List<DatedEvent> events, DateTime today) {
  for (final (:EventModel event, next: _) in events) {
    if (DateHelpers.isCountingDown(event)) continue;
    final int days = DateHelpers.daysBetween(event.date, today);
    if (days > 0 && (days % 100 == 0 || days == 365 || days == 30)) {
      return Insight(
        InsightKind.milestone,
        title: '$days days since',
        subtitle: event.title,
        emoji: '🎉',
        event: event,
      );
    }
  }
  return null;
}

/// The category most events are in. "Other" says nothing about them.
Insight? _balance(List<DatedEvent> events) {
  if (events.length <= 5) return null;
  final Map<String, int> counts = <String, int>{};
  for (final (:EventModel event, next: _) in events) {
    counts[event.category] = (counts[event.category] ?? 0) + 1;
  }
  for (final MapEntry<String, int> category in counts.entries) {
    if (category.value > events.length / 2 && category.key != 'Other') {
      return Insight(
        InsightKind.balance,
        title: 'Focusing on ${category.key}',
        subtitle: "That's ${category.value} of your ${events.length} events",
      );
    }
  }
  return null;
}
