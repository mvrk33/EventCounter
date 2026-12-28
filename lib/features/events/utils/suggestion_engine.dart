import '../models/event_model.dart';
import '../models/suggestion_result.dart';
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

    final DateTime? suggestedDate = _extractDate(t);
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
      primaryColor: top.primaryColor,
      suggestedRecurrence: finalRecurrence,
      suggestedReminderDays: finalReminders,
      suggestedDate: suggestedDate,
      suggestedMood: mood,
      cleanedTitle: cleanedTitle,
      suggestedChecklist: checklist,
      requiresTravel: requiresTravel,
      suggestedVisualTheme: visualTheme,
      suggestedDuration: suggestedDuration,
      isWholeWord: hits.first.isWhole,
      disambiguationOptions: disambig,
    );
  }

  /// Strips temporal metadata from the title if a date was extracted.
  static String? _cleanTitle(String title, bool dateExtracted) {
    if (!dateExtracted) return null;

    String cleaned = title;
    final List<String> patterns = [
      r'\b(the )?day after tomorrow\b',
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

  static const String _weekday =
      '(?:mon|tues|wednes|thurs|fri|satur|sun)day';

  /// Up to four digits: more would lead beyond the years that DateTime knows.
  static final RegExp _dateWords = RegExp(
      '\\b(?:(?<after>(?:the )?day after tomorrow)|(?<tomorrow>tomorrow)|'
      '(?<today>today)|in (?<count>\\d{1,4}) (?<unit>day|week|month)s?|'
      '(?:(?:next|this) )?(?<weekday>$_weekday)s?)\\b');

  /// "Before Friday" is another day, and "last Friday" is over.
  static final RegExp _otherDay = RegExp(
      r'\b(after|before|until|till|til|to|through|since|last|not|except|week) '
      r'(the )?$');

  /// "Good Friday" and "First Monday of the month" are not the next one.
  static final RegExp _namedDay = RegExp(
      r'\b(good|black|easter|ash|palm|cyber|shrove|fat|maundy|holy|whit|giving|'
      r'first|second|third|fourth|other) $');

  static const String _month = '(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|'
      'apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|'
      'nov(?:ember)?|dec(?:ember)?)';

  /// "Friday 15 January", "15.1.", "Friday the 13th" and "Friday next week":
  /// dates that are not worked out here.
  static final RegExp _fullDate = RegExp(
      '\\b\\d{1,2}(st|nd|rd|th)?( of)? $_month\\b|\\b$_month \\d|'
      r'\b\d{1,2}/\d{1,2}\b|\b\d{1,2}\.\d{1,2}\.|\b\d{4}-\d{1,2}-\d|'
      '$_weekday,? (the )?\\d{1,2}(st|nd|rd|th)\\b(?! (birthday|anniversary))|'
      '$_weekday (week|after next)\\b|'
      r'\b(next|last) (week|month|year|weekend)\b');

  /// Whether [title] speaks of a day, although it may not be clear which one.
  static bool mentionsDate(String title) {
    final String text = _oneLine(title);
    return _dateWords.hasMatch(text) || _fullDate.hasMatch(text);
  }

  static String _oneLine(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The first day that [title] names, from today on. Null if it is not clear:
  /// a wrong date is worse than none.
  static DateTime? _extractDate(String title) {
    final String text = _oneLine(title);
    final List<RegExpMatch> found = _dateWords.allMatches(text).toList();
    if (found.isEmpty || _fullDate.hasMatch(text)) return null;
    final RegExpMatch first = found.first;
    final String before = text.substring(0, first.start);
    if (_otherDay.hasMatch(before) || _namedDay.hasMatch(before)) return null;
    // "Friday or Saturday", and "Friday in 3 weeks".
    if (found.length > 1 &&
        (RegExp(r'\bor\b')
                .hasMatch(text.substring(first.end, found.last.start)) ||
            found.any((RegExpMatch m) => m.namedGroup('count') != null))) {
      return null;
    }

    final DateTime now = DateTime.now();
    DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
    if (first.namedGroup('after') != null) return inDays(2);
    if (first.namedGroup('tomorrow') != null) return inDays(1);
    if (first.namedGroup('today') != null) return inDays(0);
    if (first.namedGroup('count') case final String digits) {
      final int count = int.parse(digits);
      switch (first.namedGroup('unit')) {
        case 'day':
          return inDays(count);
        case 'week':
          return inDays(7 * count);
      }
      // January 31 plus a month is the end of February.
      final int lastDay = DateTime(now.year, now.month + count + 1, 0).day;
      return DateTime(now.year, now.month + count,
          now.day > lastDay ? lastDay : now.day);
    }
    const List<String> weekdays = <String>[
      'monday', 'tuesday', 'wednesday', 'thursday', 'friday', //
      'saturday', 'sunday',
    ];
    final int days = (weekdays.indexOf(first.namedGroup('weekday')!) +
            1 -
            now.weekday) %
        7;
    // On a Friday, the next one is a week away.
    return inDays(days == 0 && first[0]!.startsWith('next') ? 7 : days);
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