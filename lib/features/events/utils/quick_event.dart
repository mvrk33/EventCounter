import '../../looks/colour_scheme.dart' show nearestLookColor;
import '../models/event_model.dart';
import '../models/suggestion_result.dart';
import 'date_words.dart';
import 'event_emoji_bank.dart';
import 'suggestion_engine.dart';

/// "wed" and "next fri". At the end of the line only, or it may be another word
/// as in "Sun cream".
final RegExp _shortWeekday = RegExp(
    r'\b(mon|tues?|wed|thu(?:rs?)?|fri|sat|sun)\.?$',
    caseSensitive: false);

const Map<String, String> _weekdays = <String, String>{
  'mon': 'Monday', 'tue': 'Tuesday', 'wed': 'Wednesday', //
  'thu': 'Thursday', 'fri': 'Friday', 'sat': 'Saturday', 'sun': 'Sunday',
};

/// The event that one line such as "mum's birthday 5 jan" describes. [date] is
/// what the user chose, and [dayFirst] whether the phone writes the day before
/// the month. Null without a name. The event is only as good as a guess, so it
/// must be shown before it is saved, and if [hasDate] is false, the user has to
/// be asked for the day first.
({EventModel event, bool hasDate})? readQuickEvent(
  String line, {
  required String id,
  required bool dayFirst,
  DateTime? date,
}) {
  final String title = line.replaceAll(RegExp(r'\s+'), ' ').trim();
  final String text = withoutWordBeforeDay(title.replaceFirstMapped(
      _shortWeekday,
      // The exam.
      (Match m) => m[1] == 'SAT'
          ? m[0]!
          : _weekdays[m[1]!.toLowerCase().substring(0, 3)]!));

  SuggestionResult? guessOf(String name) {
    final SuggestionResult? guess = SuggestionEngine.analyze(name);
    // Half a word says too little.
    return guess != null && guess.isWholeWord ? guess : null;
  }

  bool isYearly(SuggestionResult? guess) =>
      guess?.primaryCategory == 'Birthday' ||
      guess?.suggestedRecurrence == EventRecurrence.yearly;
  final (DateTime? named, String? rest) = SuggestionEngine.dateIn(text,
      comesBack: isYearly(guessOf(text)), dayFirst: dayFirst);
  // Only a date is no name.
  if (title.isEmpty || named != null && (rest ?? '').isEmpty) return null;
  final String name =
      (named == null || rest == null ? null : nameWithoutDate(text, rest)) ??
          title;
  final String capital = name.substring(0, 1).toUpperCase() + name.substring(1);

  final SuggestionResult? guess = guessOf(name);
  final DateTime now = DateTime.now();
  final DateTime day =
      date ?? named ?? DateTime(now.year, now.month, now.day);
  final EventRecurrence recurrence = isYearly(guess) ||
          SuggestionEngine.isEveryYear(guess?.primaryCategory, day)
      ? EventRecurrence.yearly
      : guess?.suggestedRecurrence ?? EventRecurrence.once;
  final String category = guess?.primaryCategory ?? 'Other';
  return (
    hasDate: date != null || named != null,
    event: EventModel(
      id: id,
      title: capital,
      date: day,
      category: category,
      color: nearestLookColor(guess?.primaryColor ?? 0xFFB24A00),
      emoji: guess?.emoji ??
          (category == 'Other' ? '⭐' : EventEmojiBank.primary(category)),
      notes: '',
      mode: EventModel.modeFor(day, recurrence),
      // As in the form.
      reminderDays: (<int>{0, 1, ...?guess?.suggestedReminderDays}.toList()
        ..sort()),
      countUnit: EventCountUnit.days,
      recurrence: recurrence,
      createdAt: now,
      updatedAt: now,
    ),
  );
}
