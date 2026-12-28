import '../models/event_model.dart';

/// Rich result returned by [SuggestionEngine.analyze].
class SuggestionResult {
  const SuggestionResult({
    required this.primaryCategory,
    required this.emoji,
    required this.primaryColor,
    required this.bgColor,
    required this.confidence,
    this.isWholeWord = false,
    this.secondaryLabels = const <String>[],
    this.emojiAlternatives = const <String>[],
    this.suggestedRecurrence = EventRecurrence.once,
    this.suggestedReminderDays = const <int>[],
    this.suggestedDate,
    this.isAmbiguous = false,
    this.disambiguationOptions = const <String>[],
    this.suggestedMood,
    this.cleanedTitle,
    this.suggestedChecklist = const <String>[],
    this.requiresTravel = false,
    this.suggestedVisualTheme,
    this.suggestedDuration,
  });

  /// With another choice of the user; everything else stays suggested.
  SuggestionResult copyWith({
    String? primaryCategory,
    String? emoji,
    double? confidence,
    List<String>? secondaryLabels,
    List<String>? emojiAlternatives,
    bool? isAmbiguous,
    List<String>? disambiguationOptions,
  }) {
    return SuggestionResult(
      primaryCategory: primaryCategory ?? this.primaryCategory,
      emoji: emoji ?? this.emoji,
      primaryColor: primaryColor,
      bgColor: bgColor,
      confidence: confidence ?? this.confidence,
      isWholeWord: isWholeWord,
      secondaryLabels: secondaryLabels ?? this.secondaryLabels,
      emojiAlternatives: emojiAlternatives ?? this.emojiAlternatives,
      suggestedRecurrence: suggestedRecurrence,
      suggestedReminderDays: suggestedReminderDays,
      suggestedDate: suggestedDate,
      isAmbiguous: isAmbiguous ?? this.isAmbiguous,
      disambiguationOptions:
          disambiguationOptions ?? this.disambiguationOptions,
      suggestedMood: suggestedMood,
      cleanedTitle: cleanedTitle,
      suggestedChecklist: suggestedChecklist,
      requiresTravel: requiresTravel,
      suggestedVisualTheme: suggestedVisualTheme,
      suggestedDuration: suggestedDuration,
    );
  }

  /// The best-matching category name (e.g. "Birthday").
  final String primaryCategory;

  /// Additional categories this event might belong to (multi-label).
  final List<String> secondaryLabels;

  /// Primary emoji for this event.
  final String emoji;

  /// Up to 4 alternative emoji choices shown in the expanded banner.
  final List<String> emojiAlternatives;

  /// ARGB color int for the event accent.
  final int primaryColor;

  /// ARGB color int for the banner/card background tint.
  final int bgColor;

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

  /// Confidence score in [0.0, 1.0].
  final double confidence;

  /// Whether a whole word or phrase of the title led to this, and not only a
  /// part of a word, such as "rent" in "parents".
  final bool isWholeWord;

  /// True when the top-2 category scores are within 0.15 of each other.
  final bool isAmbiguous;

  /// Other candidate categories when [isAmbiguous] is true.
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
