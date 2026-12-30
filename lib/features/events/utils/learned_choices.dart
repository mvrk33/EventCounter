import '../models/event_model.dart';
import '../models/suggestion_result.dart';
import 'calm.dart';
import 'milestones.dart';
import 'suggestion_engine.dart';

/// What the user chose for an event like the one that is being named. Null for
/// what was only guessed then, so that the usual guess goes on counting.
class Lesson {
  const Lesson({
    required this.from,
    this.category,
    this.emoji,
    this.color,
    this.recurrence,
    this.reminderDays,
  });

  /// The name of that event, to say where this comes from.
  final String from;
  final String? category;
  final String? emoji;
  final int? color;
  final EventRecurrence? recurrence;
  final List<int>? reminderDays;

  bool get isEmpty =>
      category == null &&
      emoji == null &&
      color == null &&
      recurrence == null &&
      reminderDays == null;
}

/// Learns from the events there are: what has the same name is made the same way
/// again, and what the user changed about a kind of event counts for the next one
/// of that kind. Nothing is stored for it, and it stays on the phone.
Lesson? lessonFor(String title, SuggestionResult? guess,
    Iterable<EventModel> events) {
  final Set<String> words = _wordsOf(title);
  if (words.isEmpty) return null;
  final List<EventModel> known = <EventModel>[
    for (final EventModel event in events)
      // Nobody wants to be told how it was at the last death.
      if (!isCalm(event) && !isMilestone(event)) event,
  ]..sort((EventModel a, EventModel b) => b.updatedAt.compareTo(a.updatedAt));

  // The latest with the same name, whatever the order of its words.
  for (final EventModel event in known) {
    if (!_isSame(words, _wordsOf(event.title))) continue;
    return Lesson(
      from: event.title,
      category: event.category,
      emoji: event.emoji,
      color: event.color,
      recurrence: event.recurrence,
      reminderDays: event.reminderDays,
    );
  }

  final String? keyword = guess?.keyword;
  if (guess != null && keyword != null) {
    // The latest of the same kind says whether the guess was right.
    for (final EventModel event in known) {
      final SuggestionResult? then = SuggestionEngine.analyze(event.title);
      if (then == null || !then.isWholeWord || then.keyword != keyword) {
        continue;
      }
      final List<int> usual = <int>{0, 1, ...then.suggestedReminderDays}.toList()
        ..sort();
      final bool isOther = event.category != then.primaryCategory;
      final Lesson lesson = Lesson(
        from: event.title,
        category: isOther ? event.category : null,
        emoji: isOther ? event.emoji : null,
        // What comes back by its date, as a wedding that has been, says nothing.
        recurrence: event.recurrence == then.suggestedRecurrence ||
                SuggestionEngine.isEveryYear(event.category, event.date)
            ? null
            : event.recurrence,
        reminderDays:
            _sameDays(event.reminderDays, usual) ? null : event.reminderDays,
      );
      return lesson.isEmpty ? null : lesson;
    }
    return null;
  }

  // A word that the app does not know, but that two events have agreed about.
  for (final String word in words.toList()
    ..sort((String a, String b) => b.length - a.length)) {
    if (word.length < 4) continue;
    final List<EventModel> alike = known
        .where((EventModel e) => _wordsOf(e.title).contains(word))
        .toList();
    if (alike.length < 2) continue;
    final EventModel last = alike.first;
    bool agree(bool Function(EventModel e) same) => alike.every(same);
    final Lesson lesson = Lesson(
      from: last.title,
      category: agree((EventModel e) => e.category == last.category)
          ? last.category
          : null,
      emoji: agree((EventModel e) => e.emoji == last.emoji) ? last.emoji : null,
      recurrence: agree((EventModel e) => e.recurrence == last.recurrence)
          ? last.recurrence
          : null,
      reminderDays: agree(
              (EventModel e) => _sameDays(e.reminderDays, last.reminderDays))
          ? last.reminderDays
          : null,
    );
    if (!lesson.isEmpty) return lesson;
  }
  return null;
}

bool _isSame(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

bool _sameDays(List<int> a, List<int> b) =>
    a.toSet().length == b.toSet().length && a.toSet().containsAll(b);

/// The words that say what it is about: without dates, numbers and small words.
Set<String> _wordsOf(String title) {
  final (DateTime? date, String? rest) = SuggestionEngine.dateIn(title);
  return (date == null ? title : rest ?? title)
      .toLowerCase()
      .replaceAll(RegExp(r"['’]s\b"), '')
      .split(RegExp(r'[^\p{L}\p{M}]+', unicode: true))
      .where((String word) => word.length > 1 && !_small.contains(word))
      .toSet();
}

const Set<String> _small = <String>{
  'the', 'an', 'my', 'our', 'your', 'his', 'her', 'their', 'and', 'or', 'of', //
  'for', 'to', 'at', 'in', 'on', 'with', 'from', 'by', 'next', 'last', 'new',
  'st', 'nd', 'rd', 'th', 'day', 'date',
};
