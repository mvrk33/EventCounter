import '../models/event_model.dart';
import '../models/suggestion_result.dart';
import 'event_emoji_bank.dart';
import 'event_rules_data.dart';
/// Lightweight, fully offline suggestion engine.
/// Call [SuggestionEngine.analyze] on every debounce tick (300 ms).
/// Runs in < 1 ms on the main isolate — pure in-memory const list scan.
class SuggestionEngine {
  const SuggestionEngine._();
  /// Analyses [title] and returns a [SuggestionResult], or null when the
  /// title is too short, abstract, or scores below the minimum threshold.
  static SuggestionResult? analyze(String title) {
    final String t = title.trim();
    if (t.length < 3) return null;
    final String words = _resolveAliases(_words(t));
    final List<_Hit> hits = <_Hit>[];
    for (final CategoryRule rule in kEventRules) {
      final bool isWhole = _hasWord(words, rule.keyword);
      if (isWhole || _endsWithBeginningOf(words, rule.keyword)) {
        hits.add(_Hit(rule, (isWhole ? 1.0 : 0.85) * rule.baseScore, isWhole));
      }
    }
    if (hits.isEmpty) return null;
    // Whole words first, then by score DESC; on ties, prefer the more specific
    // (longer) keyword.
    hits.sort((_Hit a, _Hit b) {
      if (a.isWhole != b.isWhole) return a.isWhole ? -1 : 1;
      final int scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      return b.rule.keyword.length.compareTo(a.rule.keyword.length);
    });
    final double topScore = hits.first.score.clamp(0.0, 1.0);
    if (topScore < 0.30) return null;
    final CategoryRule top = hits.first.rule;
    // Ambiguity: top-two within 0.15 of each other. A part of a word does not
    // compete with a whole one, nor "anniversary" with "wedding anniversary".
    final bool isAmbiguous = hits.length > 1 &&
        hits[1].isWhole == hits.first.isWhole &&
        hits[1].rule.categoryId != top.categoryId &&
        !top.keyword.contains(hits[1].rule.keyword) &&
        (topScore - hits[1].score) < 0.15;
    final List<String> disambig = isAmbiguous
        ? <String>[hits[1].rule.categoryId]
        : <String>[];
    // Secondary labels (deduplicated, primary removed)
    final Set<String> secondary = <String>{...top.secondaryCategories};
    if (isAmbiguous) secondary.add(hits[1].rule.categoryId);
    secondary.remove(top.categoryId);

    // Sorted, deduplicated reminder days from the matched rule
    final List<int> reminders =
        top.reminderDays.toSet().toList(growable: false)..sort();

    // These come back every year. A wedding is in the Anniversary category too,
    // but happens once, so its own rule decides.
    final bool isLongTerm =
        _hasWord(words, 'anniversary') || _hasWord(words, 'birthday');

    final EventRecurrence finalRecurrence =
        isLongTerm ? EventRecurrence.yearly : top.recurrence;

    final List<int> finalReminders = isLongTerm
        ? (<int>{0, 1, 7, ...reminders}.toList()..sort())
        : reminders;

    if (isLongTerm) {
      secondary.add('Milestone');
      if (top.categoryId != 'Anniversary' && _hasWord(words, 'anniversary')) {
        secondary.add('Anniversary');
      }
    }
    secondary.remove(top.categoryId);

    // Emoji alternatives...
    final List<String> emojiAlts = EventEmojiBank.alternatives(top.categoryId)
        .where((String e) => e != top.emoji)
        .take(4)
        .toList(growable: false);

    final DateTime? suggestedDate = _extractDate(t.toLowerCase());
    final String? cleanedTitle = _cleanTitle(t, suggestedDate != null);

    bool hasAny(List<String> keywords) =>
        keywords.any((String k) => _hasWord(words, k));

    // Predict mood/energy level
    String? mood;
    if (hasAny(const <String>['concert', 'party', 'gym', 'workout', 'run',
        'running', 'dance', 'dancing', 'festival', 'sport'])) {
      mood = 'High Energy';
    } else if (hasAny(const <String>['reading', 'meditation', 'sleep', 'nap',
        'chill', 'relax', 'library', 'study'])) {
      mood = 'Low Energy';
    }

    // Smart Preparation Checklists
    final List<String> checklist = <String>[];
    // Papers are not a journey yet.
    final bool isJourney = top.categoryId == 'Travel' &&
        top.keyword != 'passport' && top.keyword != 'visa';
    if (isJourney || hasAny(const <String>['trip', 'flight'])) {
      checklist.addAll(['Passport', 'Charger', 'Toiletries', 'Tickets']);
    } else if (top.categoryId == 'Birthday' || _hasWord(words, 'birthday')) {
      checklist.addAll(['Buy gift', 'Order cake', 'Send invites']);
    } else if (hasAny(const <String>['meeting', 'interview', 'presentation',
        'conference', 'workshop', 'project', 'launch'])) {
      checklist.addAll(['Prepare agenda', 'Take notes', 'Follow up']);
    }

    // Smart Time-to-Leave & Travel
    final bool requiresTravel = isJourney ||
        hasAny(const <String>['coffee', 'dinner', 'meeting', 'gym', 'concert',
            'party', 'airport', 'office']);

    // AI-Generated Visual Theme keyword
    String? visualTheme;
    if (_hasWord(words, 'beach')) visualTheme = 'ocean_waves';
    // "Hike" is a trek after the synonyms.
    if (hasAny(const <String>['forest', 'trek'])) visualTheme = 'pine_trees';
    if (_hasWord(words, 'coffee')) visualTheme = 'coffee_steam';

    // Time-Block Prediction
    Duration? suggestedDuration;
    if (hasAny(const <String>['meeting', 'call', 'coffee'])) {
      suggestedDuration = const Duration(minutes: 30);
    } else if (hasAny(const <String>['movie', 'concert', 'dinner', 'party'])) {
      suggestedDuration = const Duration(hours: 2, minutes: 30);
    } else if (hasAny(const <String>['gym', 'workout', 'run', 'running'])) {
      suggestedDuration = const Duration(hours: 1);
    }

    return SuggestionResult(
      primaryCategory: top.categoryId,
      secondaryLabels: secondary.toList(growable: false),
      emoji: top.emoji,
      emojiAlternatives: emojiAlts,
      primaryColor: top.primaryColor,
      bgColor: top.bgColor,
      suggestedRecurrence: finalRecurrence,
      suggestedReminderDays: finalReminders,
      suggestedDate: suggestedDate,
      suggestedMood: mood,
      cleanedTitle: cleanedTitle,
      suggestedChecklist: checklist,
      requiresTravel: requiresTravel,
      suggestedVisualTheme: visualTheme,
      suggestedDuration: suggestedDuration,
      confidence: topScore,
      isWholeWord: hits.first.isWhole,
      isAmbiguous: isAmbiguous,
      disambiguationOptions: disambig,
    );
  }

  /// Strips temporal metadata from the title if a date was extracted.
  static String? _cleanTitle(String title, bool dateExtracted) {
    if (!dateExtracted) return null;

    String cleaned = title;
    final List<String> patterns = [
      r'today',
      r'tomorrow',
      r'\bat \d{1,2}(:\d{2})?\s*(am|pm)\b',
      r'\bat \d{1,2}:\d{2}\b',
      r'\bin \d+ days?\b',
      r'\bin \d+ weeks?\b',
      r'\bin \d+ months?\b',
      r'next (monday|tuesday|wednesday|thursday|friday|saturday|sunday)',
      r'this (monday|tuesday|wednesday|thursday|friday|saturday|sunday)',
      r'\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
    ];

    for (final pattern in patterns) {
      cleaned = cleaned.replaceAll(RegExp(pattern, caseSensitive: false), '');
    }

    // Clean up extra spaces
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    return cleaned.isEmpty ? null : cleaned;
  }

  static DateTime? _extractDate(String text) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);

    // "today"
    if (text.contains('today')) return today;

    // "tomorrow"
    if (text.contains('tomorrow')) return DateTime(today.year, today.month, today.day + 1);

    // Up to four digits: more would lead beyond the years that DateTime knows.
    // "in X days"
    final RegExp inDaysRegex = RegExp(r'\bin (\d{1,4}) days?\b');
    final Match? daysMatch = inDaysRegex.firstMatch(text);
    if (daysMatch != null) {
      final int days = int.tryParse(daysMatch.group(1)!) ?? 0;
      return DateTime(today.year, today.month, today.day + days);
    }

    // "in X weeks"
    final RegExp inWeeksRegex = RegExp(r'\bin (\d{1,4}) weeks?\b');
    final Match? weeksMatch = inWeeksRegex.firstMatch(text);
    if (weeksMatch != null) {
      final int weeks = int.tryParse(weeksMatch.group(1)!) ?? 0;
      return DateTime(today.year, today.month, today.day + weeks * 7);
    }

    // "in X months"
    final RegExp inMonthsRegex = RegExp(r'\bin (\d{1,4}) months?\b');
    final Match? monthsMatch = inMonthsRegex.firstMatch(text);
    if (monthsMatch != null) {
      final int months = int.tryParse(monthsMatch.group(1)!) ?? 0;
      // January 31 plus a month is the end of February.
      final int lastDay = DateTime(today.year, today.month + months + 1, 0).day;
      return DateTime(today.year, today.month + months,
          today.day > lastDay ? lastDay : today.day);
    }

    // Days of week: "next monday", "this friday", etc.
    final Map<String, int> weekDays = {
      'monday': DateTime.monday,
      'tuesday': DateTime.tuesday,
      'wednesday': DateTime.wednesday,
      'thursday': DateTime.thursday,
      'friday': DateTime.friday,
      'saturday': DateTime.saturday,
      'sunday': DateTime.sunday,
    };

    for (final dayEntry in weekDays.entries) {
      if (text.contains('next ${dayEntry.key}')) {
        int daysUntil = dayEntry.value - today.weekday;
        if (daysUntil <= 0) daysUntil += 7;
        return DateTime(today.year, today.month, today.day + daysUntil);
      }
      if (text.contains('this ${dayEntry.key}') ||
          (text.contains(dayEntry.key) &&
              !text.contains('last') &&
              !text.contains('next'))) {
        int daysUntil = dayEntry.value - today.weekday;
        if (daysUntil < 0) daysUntil += 7;
        return DateTime(today.year, today.month, today.day + daysUntil);
      }
    }

    return null;
  }

  // ── Private helpers ────────────────────────────────────────────────────
  /// The words of [text] with one space around each, as in " pay rent ".
  static String _words(String text) {
    final Iterable<String> words = text
        .toLowerCase()
        .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
        .where((String w) => w.isNotEmpty);
    return ' ${words.join(' ')} ';
  }
  static String _resolveAliases(String words) {
    String out = words;
    for (final MapEntry<String, String> entry in kAliasMap.entries) {
      final String alias = _words(entry.key).trim();
      final String word = ' ${_words(entry.value).trim()} ';
      out = out
          .replaceAll(' $alias ', word)
          .replaceAll(' ${_plural(alias)} ', word);
    }
    return out;
  }
  /// Whether [keyword] stands in [words] as a whole, also in the plural.
  static bool _hasWord(String words, String keyword) {
    final String word = _words(keyword).trim();
    return words.contains(' $word ') || words.contains(' ${_plural(word)} ');
  }
  static String _plural(String word) {
    if (RegExp(r'[^aeiou]y$').hasMatch(word)) {
      return '${word.substring(0, word.length - 1)}ies';
    }
    return RegExp(r'(s|x|z|ch|sh)$').hasMatch(word) ? '${word}es' : '${word}s';
  }
  /// Whether the last word is most of [keyword] and still being typed, as in
  /// "Mum's birthd". Shorter beginnings say little: "Train" is not training.
  static bool _endsWithBeginningOf(String words, String keyword) {
    final String last = words.trim().split(' ').last;
    return last.length >= 5 &&
        last.length >= keyword.length * 0.75 &&
        keyword.startsWith(last);
  }
}
class _Hit {
  const _Hit(this.rule, this.score, this.isWhole);
  final CategoryRule rule;
  final double score;
  final bool isWhole;
}