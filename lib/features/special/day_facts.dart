import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fact_choice.dart';

/// What makes a day special. The names must never change, as they are saved.
enum FactKind {
  festival('Festivals', 'sparkles'),
  sky('Sky', 'crescent_moon'),
  person('Great people', 'crown'),
  history('History and firsts', 'rocket'),
  worldDay('World days', 'globe_showing_asia_australia'),
  fancy('Fancy dates', 'abacus');

  const FactKind(this.label, this.picture);
  final String label;

  /// The name of its Fluent picture.
  final String picture;
}

/// Whose festivals. The names must never change, as they are saved.
enum FestivalGroup {
  telugu('Telugu'),
  tamil('Tamil'),
  kannada('Kannada'),
  malayalam('Malayalam'),
  marathi('Marathi'),
  bengali('Bengali'),
  hindi('Hindi'),
  sikh('Sikh'),
  islam('Islam'),
  christian('Christian'),
  buddhist('Buddhist'),
  jain('Jain'),
  india('All India'),
  world('World');

  const FestivalGroup(this.label);
  final String label;
}

/// What the user wants to be told.
@immutable
class FactChoice {
  const FactChoice({
    this.kinds = const <FactKind>{...FactKind.values},
    this.groups = const <FestivalGroup>{...FestivalGroup.values},
  });

  final Set<FactKind> kinds;
  final Set<FestivalGroup> groups;
}

/// One thing worth knowing about a day.
@immutable
class DayFact {
  const DayFact({
    required this.id,
    required this.kind,
    required this.title,
    required this.text,
    required this.picture,
    this.weight = 1,
    this.group,
    this.year,
    this.day,
    this.source,
  });

  final String id;
  final FactKind kind;

  /// "You share it with A. P. J. Abdul Kalam".
  final String title;
  final String text;

  /// The name of its Fluent picture.
  final String picture;

  /// 3 for what brings the star to a card by itself, such as an eclipse, a great
  /// festival or a famous first; 2 for what is good to know; 1 for what is
  /// always there, such as the Moon.
  final int weight;
  final FestivalGroup? group;

  /// In which it happened, if it did only once.
  final int? year;

  /// The month and the day of a person, of history and of a world day, in the
  /// year [year] or, for what comes every year, in 2024.
  final DateTime? day;

  /// Where it was checked.
  final String? source;
}

/// A great day that comes, such as a festival, a river's Pushkaralu, a Kumbh
/// Mela or an eclipse. It can be added as an event.
@immutable
class GreatDay {
  const GreatDay({
    required this.id,
    required this.series,
    required this.name,
    required this.start,
    this.end,
    this.isExact = true,
    this.isOfficial = false,
    this.place,
    required this.text,
    required this.picture,
    required this.kind,
    this.group,
    Set<FestivalGroup>? groups,
    this.everyYears,
    this.last,
    this.source,
  }) : _groups = groups;

  /// The same after every update of the facts: "pushkaralu-godavari-2027".
  final String id;

  /// What comes again: "ugadi", "pushkaralu-godavari", "kumbh-haridwar",
  /// "eclipse-sun".
  final String series;
  final String name;
  final DateTime start;

  /// The last day, if it is more than one.
  final DateTime? end;

  /// False if only the month or the year is known: it is not shown to the day.
  final bool isExact;

  /// Whether it was announced. Otherwise it is worked out, and "expected".
  final bool isOfficial;
  final String? place;
  final String text;
  final String picture;
  final FactKind kind;

  /// The first of [groups], which gives it its colour.
  final FestivalGroup? group;
  final Set<FestivalGroup>? _groups;

  /// All whose it is: Ugadi is that of the Telugu and Kannada people.
  Set<FestivalGroup> get groups =>
      _groups ??
      <FestivalGroup>{if (group case final FestivalGroup group) group};

  /// 12 for a Pushkaralu.
  final int? everyYears;

  /// The last time before.
  final DateTime? last;
  final String? source;
}

/// The Moon of a night, seen from India.
typedef MoonNight = ({
  /// 0 to 1, how much of it is lit.
  double lit,
  bool isWaxing,

  /// "A thin crescent", "Full Moon".
  String name,
});

/// All that the app knows of days, without the internet.
abstract class DayFacts {
  /// What is special about [day], the most special first. With [begin], [day] is
  /// a later one of something that began then: how often Earth went around the
  /// Sun since is told as well.
  List<DayFact> on(DateTime day,
      {DateTime? begin, FactChoice choice = const FactChoice()});

  /// By date, those that are not over before [from], up to [to].
  List<GreatDay> greatDays(DateTime from, DateTime to,
      {FactChoice choice = const FactChoice()});

  /// All known times of one, by date, past ones as well.
  List<GreatDay> series(String series);

  /// The great day with this [GreatDay.id], or null.
  GreatDay? greatDay(String id);

  MoonNight moonOn(DateTime day);

  /// Great people born on this day of the year, and what happened on it.
  List<DayFact> people(int month, int day);
  List<DayFact> history(int month, int day);

  /// Everything of one kind in the order of time, for leafing through.
  List<DayFact> all(FactKind kind);

  /// Festivals, rivers, people and facts whose name has [words] in it.
  ({List<GreatDay> days, List<DayFact> facts}) search(String words);
}

/// Before the facts are read.
class NoFacts implements DayFacts {
  const NoFacts();

  @override
  List<DayFact> on(DateTime day,
          {DateTime? begin, FactChoice choice = const FactChoice()}) =>
      const <DayFact>[];
  @override
  List<GreatDay> greatDays(DateTime from, DateTime to,
          {FactChoice choice = const FactChoice()}) =>
      const <GreatDay>[];
  @override
  List<GreatDay> series(String series) => const <GreatDay>[];
  @override
  GreatDay? greatDay(String id) => null;
  @override
  MoonNight moonOn(DateTime day) =>
      (lit: 0, isWaxing: true, name: 'New Moon');
  @override
  List<DayFact> people(int month, int day) => const <DayFact>[];
  @override
  List<DayFact> history(int month, int day) => const <DayFact>[];
  @override
  List<DayFact> all(FactKind kind) => const <DayFact>[];
  @override
  ({List<GreatDay> days, List<DayFact> facts}) search(String words) =>
      (days: const <GreatDay>[], facts: const <DayFact>[]);
}

/// The facts, [NoFacts] until they are read.
final StateProvider<DayFacts> dayFactsProvider =
    StateProvider<DayFacts>((Ref ref) => const NoFacts());

/// What the user has chosen on the page for it.
final StateProvider<FactChoice> factChoiceProvider =
    StateProvider<FactChoice>((Ref ref) => loadFactChoice());
