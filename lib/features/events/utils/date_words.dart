/// The words around a date in a name: "Dentist on Friday" is only "Dentist".
library;

import 'suggestion_engine.dart';

/// The small word before a day, which goes with it: "Dentist on Friday".
final RegExp _beforeDay = RegExp(
    r'\b(on|by) +(?=((next|this) +)?'
    r'(today|tomorrow|(mon|tues|wednes|thurs|fri|satur|sun)day)\b)',
    caseSensitive: false);

/// What is left around a day that was taken out: "Party !", "Dentist," and
/// "'s dinner".
final RegExp _leftovers =
    RegExp(r"(^|\s)['’]s\b|\s+(?=[,.!?])|^[\s,:–-]+|[\s,:–-]+$");

final RegExp _weekday = RegExp(r'\b(mon|tues|wednes|thurs|fri|satur|sun)day\b',
    caseSensitive: false);

/// What is left of "Trip until Sunday", "Dentist (Friday)" and the like.
final RegExp _isBroken = RegExp(
    r'(^|\s)(from|to|until|till|before|after|since|every|each|the|and|or|on|by|'
    r'of|for|with|at|in|[-–&+])$|\bfrom to\b|\(\s*\)|,\s*,',
    caseSensitive: false);

String withoutWordBeforeDay(String title) => title.replaceAll(_beforeDay, '');

/// [rest], what [SuggestionEngine.dateIn] has left of [title], as a name. Null
/// if it is none, or the same.
String? nameWithoutDate(String title, String rest) {
  final String name = rest.replaceAll(_leftovers, '').trim();
  return name.isEmpty ||
          name == title.trim() ||
          _isBroken.hasMatch(name) ||
          SuggestionEngine.mentionsDate(name) ||
          _weekday.allMatches(title).length > 1
      ? null
      : name;
}
