import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../../shared/widgets/fluent_picture.dart';
import '../looks/look_views.dart';
import 'day_facts.dart';

bool isPushkaralu(GreatDay day) => day.series.startsWith('pushkaralu');
bool isKumbh(GreatDay day) => day.series.startsWith('kumbh');
bool isEclipse(GreatDay day) => day.series.startsWith('eclipse');

/// What people travel to, so that a visit can be planned.
bool isVisit(GreatDay day) =>
    isPushkaralu(day) ||
    isKumbh(day) ||
    (day.kind == FactKind.festival &&
        day.place != null &&
        (day.everyYears ?? 1) > 1);

/// What does not come every year, or is a great sight.
bool isRare(GreatDay day) =>
    isPushkaralu(day) ||
    isKumbh(day) ||
    day.series == 'eclipse-sun' ||
    (day.everyYears ?? 1) > 1;

/// The same for somebody in India: only an eclipse that can be seen there.
bool isRareInIndia(GreatDay day) => isEclipse(day)
    ? !day.text.contains('Not seen from India')
    : isRare(day);

DateTime lastDayOf(GreatDay day) => day.end ?? day.start;

bool isNow(GreatDay day, DateTime today) =>
    day.isExact &&
    !today.isBefore(day.start) &&
    !today.isAfter(lastDayOf(day));

/// Whether only the year is known: it is then given from its first to its last
/// day.
bool _isYearOnly(GreatDay day) =>
    !day.isExact && DateHelpers.daysBetween(day.start, lastDayOf(day)) > 300;

/// "26 June to 7 July 2027", "Wed 7 April 2027", "August 2029" or "2033": never
/// more than is known.
String whenOf(GreatDay day) {
  final DateTime start = day.start;
  final DateTime end = lastDayOf(day);
  String on(String pattern, DateTime date) => DateFormat(pattern).format(date);
  if (_isYearOnly(day)) return '${start.year}';
  final bool sameYear = start.year == end.year;
  final bool sameMonth = sameYear && start.month == end.month;
  if (!day.isExact) {
    if (sameMonth) return on('MMMM y', start);
    final int months =
        (end.year - start.year) * 12 + end.month - start.month;
    return '${on(sameYear ? 'MMMM' : 'MMMM y', start)} '
        '${months == 1 ? 'or' : 'to'} ${on('MMMM y', end)}';
  }
  if (!end.isAfter(start)) return on('EEE d MMMM y', start);
  return '${on(sameMonth ? 'd' : sameYear ? 'd MMMM' : 'd MMMM y', start)} to '
      '${on('d MMMM y', end)}';
}

/// The same below a year that is written above: "from Sat 26 June".
String whenInYear(GreatDay day) {
  if (!day.isExact) return whenOf(day);
  final String start = DateFormat('EEE d MMMM').format(day.start);
  return lastDayOf(day).isAfter(day.start) ? 'from $start' : start;
}

/// "Official" or "Expected".
String statusOf(GreatDay day) => day.isOfficial ? 'Official' : 'Expected';

/// The number of a great day with its unit: 178 and "days". What is not known to
/// the day has no days to count, only its year.
({String number, String unit}) countTo(GreatDay day, DateTime today) {
  if (!day.isExact) return (number: '${day.start.year}', unit: '');
  if (DateHelpers.sameDay(day.start, today)) {
    return (number: 'Today', unit: '');
  }
  if (isNow(day, today)) return (number: 'Now', unit: '');
  final int days = DateHelpers.daysBetween(today, day.start);
  return days < 0
      ? (number: '${day.start.year}', unit: '')
      : (number: '$days', unit: days == 1 ? 'day' : 'days');
}

/// "in 178 days", "now" or "in 2033".
String inWords(GreatDay day, DateTime today) {
  final (:String number, :String unit) = countTo(day, today);
  return unit.isEmpty
      ? int.tryParse(number) == null
          ? number.toLowerCase()
          : 'in $number'
      : 'in $number $unit';
}

/// "Once in 12 years, last in 2015", or what is good to know.
String whyOf(GreatDay day) {
  final int every = day.everyYears ?? 1;
  return every > 1
      ? 'Once in $every years${day.last == null ? '' : ', last in ${day.last!.year}'}'
      : day.text;
}

/// "Godavari" of "Godavari Pushkaralu".
String riverOf(GreatDay day) => day.name
    .replaceAll(RegExp(r'\s*Pushkar\w*$', caseSensitive: false), '')
    .trim();

/// "Haridwar" of "Haridwar, Uttarakhand".
String placeOf(GreatDay day) => (day.place ?? day.name).split(',').first.trim();

/// [color] with white words on it.
Color cardColour(Color color) =>
    readableOn(Colors.white, color, contrast: 4.8);

const Color riverBlue = Color(0xFF1486A8);
const Color nightBlue = Color(0xFF141A3C);

/// The colour of its card, before [cardColour].
Color colourOf(GreatDay day) {
  if (isPushkaralu(day)) return riverBlue;
  if (isEclipse(day)) return nightBlue;
  if (isKumbh(day)) {
    final String place = '${day.series} ${day.place ?? ''}'.toLowerCase();
    if (place.contains('nashik') || place.contains('trimbak')) {
      return const Color(0xFF0B7A86);
    }
    if (place.contains('ujjain')) return const Color(0xFF7A3F9C);
    if (place.contains('prayag')) return const Color(0xFF8A5A12);
    return '${day.series} ${day.name}'.toLowerCase().contains('ardh')
        ? const Color(0xFFA8481F)
        : const Color(0xFF1F5F8B);
  }
  return switch (day.kind) {
    FactKind.sky => const Color(0xFF27306E),
    FactKind.person => const Color(0xFF8A5A12),
    FactKind.history => const Color(0xFFA92440),
    FactKind.worldDay => const Color(0xFF0B7A86),
    FactKind.fancy => const Color(0xFF6A3FB5),
    FactKind.festival => switch (day.group) {
        FestivalGroup.telugu => const Color(0xFFD9772B),
        FestivalGroup.tamil => const Color(0xFFA92440),
        FestivalGroup.kannada => const Color(0xFFB8860B),
        FestivalGroup.malayalam => const Color(0xFF3D6B35),
        FestivalGroup.marathi => const Color(0xFFC2542B),
        FestivalGroup.bengali => const Color(0xFFB53A80),
        FestivalGroup.sikh => const Color(0xFF2F68CE),
        FestivalGroup.islam => const Color(0xFF0F7A55),
        FestivalGroup.christian => const Color(0xFFA92440),
        FestivalGroup.buddhist => const Color(0xFF8A5A12),
        FestivalGroup.jain => const Color(0xFF7A3F9C),
        FestivalGroup.india => const Color(0xFF1F5F8B),
        FestivalGroup.world => const Color(0xFF27306E),
        FestivalGroup.hindi || null => const Color(0xFFB8541F),
      },
  };
}

/// The emoji an event of [day] gets, whose picture is that of the day.
String emojiOf(GreatDay day) => fluentNames.entries
    .firstWhere((MapEntry<String, String> e) => e.value == day.picture,
        orElse: () => const MapEntry<String, String>('✨', 'sparkles'))
    .key;

/// The name of a great person, whose fact may say "You share it with" first.
String nameIn(DayFact fact) => fact.title.replaceFirst(
    RegExp(r'^You share (?:it|this day|your day) with ', caseSensitive: false),
    '');

/// The great day that [fact] tells of on [day], also one that has only a fact.
GreatDay greatDayOf(DayFacts facts, DayFact fact, DateTime day) =>
    facts.greatDay(fact.id) ??
    GreatDay(
      id: fact.id,
      series: fact.id,
      name: fact.title.replaceFirst(RegExp('^It falls on '), ''),
      start: day,
      text: fact.text,
      picture: fact.picture,
      kind: fact.kind,
      group: fact.group,
      // The same day every year.
      isOfficial: fact.kind == FactKind.worldDay,
    );
