import '../models/event_model.dart';

/// Rich result returned by [SuggestionEngine.analyze].
class SuggestionResult {
  const SuggestionResult({
    required this.primaryCategory,
    required this.emoji,
    required this.primaryColor,
    this.isWholeWord = false,
    this.keyword,
    this.secondaryLabels = const <String>[],
    this.suggestedRecurrence = EventRecurrence.once,
    this.suggestedReminderDays = const <int>[],
    this.suggestedDate,
    this.disambiguationOptions = const <String>[],
    this.suggestedMood,
    this.cleanedTitle,
    this.suggestedChecklist = const <String>[],
    this.requiresTravel = false,
    this.suggestedVisualTheme,
    this.suggestedDuration,
  });

  /// The best-matching category name (e.g. "Birthday").
  final String primaryCategory;

  /// Additional categories this event might belong to (multi-label).
  final List<String> secondaryLabels;

  /// Primary emoji for this event.
  final String emoji;

  /// ARGB color int for the event accent.
  final int primaryColor;

  /// Suggested recurrence pattern.
  final EventRecurrence suggestedRecurrence;

  /// Suggested reminder days (0 = on event day, 1 = 1 day before, etc.)
  final List<int> suggestedReminderDays;

  /// Suggested date extracted from the title.
  final DateTime? suggestedDate;

  /// Predicted mood or energy level (e.g. "High Energy", "Low Energy").
  final String? suggestedMood;

  /// Title with date/time metadata stripped out.
  final String? cleanedTitle;

  /// Whether a whole word or phrase of the title led to this, and not only a
  /// part of a word, such as "rent" in "parents".
  final bool isWholeWord;

  /// The word that decided, which is the same for all of a kind: "dentist".
  final String? keyword;

  /// The category that came close to [primaryCategory], if there is one.
  final List<String> disambiguationOptions;

  /// A list of tasks recommended for this type of event.
  final List<String> suggestedChecklist;

  /// Whether this event likely requires travel time.
  final bool requiresTravel;

  /// A keyword or key for an AI-generated or curated background theme.
  final String? suggestedVisualTheme;

  /// Predicted length of the event.
  final Duration? suggestedDuration;
}
