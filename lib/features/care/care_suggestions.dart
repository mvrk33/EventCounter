import '../folders/models/folder.dart';
import 'models/care_task.dart';

/// Something people often want to be reminded of, with a rhythm that fits.
class CareSuggestion {
  const CareSuggestion(this.title, this.emoji, this.every, this.unit,
      {this.from = CareFrom.done, this.times = const <int>[]});

  final String title;
  final String emoji;
  final int every;
  final CareUnit unit;

  /// Most things around the house can wait, and then the next time can too.
  final CareFrom from;
  final List<int> times;

  static const CareSuggestion _medicine = CareSuggestion(
      'Medicine', '💊', 1, CareUnit.days,
      from: CareFrom.plan, times: <int>[8 * 60]);
  static const CareSuggestion _nails =
      CareSuggestion('Cut nails', '✂️', 3, CareUnit.weeks);
  static const CareSuggestion _plants =
      CareSuggestion('Water the plants', '🌱', 1, CareUnit.weeks);
  static const CareSuggestion _vitamins = CareSuggestion(
      'Vitamins', '🍊', 1, CareUnit.days,
      from: CareFrom.plan);
  static const CareSuggestion _toothbrush =
      CareSuggestion('New toothbrush', '🦷', 3, CareUnit.months);
  static const CareSuggestion _checkUp =
      CareSuggestion('Check-up', '🩺', 1, CareUnit.years);
  static const CareSuggestion _fleas =
      CareSuggestion('Flea treatment', '🐾', 1, CareUnit.months);
  static const CareSuggestion _worms =
      CareSuggestion('Deworming', '💊', 3, CareUnit.months);
  static const CareSuggestion _vaccination =
      CareSuggestion('Vaccination', '💉', 1, CareUnit.years);
  static const CareSuggestion _filters =
      CareSuggestion('Change the filters', '💨', 3, CareUnit.months);
  static const CareSuggestion _sheets =
      CareSuggestion('Change the sheets', '🛏️', 2, CareUnit.weeks);
  static const CareSuggestion _alarm =
      CareSuggestion('Test the smoke alarm', '🔔', 1, CareUnit.months);
  static const CareSuggestion _tyres =
      CareSuggestion('Tyre pressure', '🚗', 1, CareUnit.months);
  static const CareSuggestion _oil =
      CareSuggestion('Check the oil', '🔧', 1, CareUnit.months);
  static const CareSuggestion _wash =
      CareSuggestion('Wash the car', '🧽', 1, CareUnit.months);

  // Only for their picture and rhythm.
  static const CareSuggestion _shot = CareSuggestion(
      'Insulin', '💉', 1, CareUnit.days,
      from: CareFrom.plan, times: <int>[8 * 60]);
  static const CareSuggestion _drops = CareSuggestion(
      'Eye drops', '💧', 1, CareUnit.days,
      from: CareFrom.plan);
  static const CareSuggestion _dentist =
      CareSuggestion('Dentist', '🦷', 6, CareUnit.months);
  static const CareSuggestion _litter =
      CareSuggestion('Clean the litter box', '🐱', 1, CareUnit.days,
          from: CareFrom.plan);
  static const CareSuggestion _bath =
      CareSuggestion('Bath', '🛁', 1, CareUnit.months);
  static const CareSuggestion _dog = CareSuggestion(
      'Dog', '🐶', 1, CareUnit.days,
      from: CareFrom.plan);
  static const CareSuggestion _cat = CareSuggestion(
      'Cat', '🐱', 1, CareUnit.days,
      from: CareFrom.plan);
  static const CareSuggestion _bins =
      CareSuggestion('Take out the bins', '🗑️', 1, CareUnit.weeks,
          from: CareFrom.plan);
  static const CareSuggestion _clean =
      CareSuggestion('Clean', '🧹', 1, CareUnit.weeks);
  static const CareSuggestion _laundry =
      CareSuggestion('Laundry', '🧺', 1, CareUnit.weeks);
  static const CareSuggestion _car =
      CareSuggestion('Car', '🚗', 1, CareUnit.months);

  /// What [folder] is for. One that the user made for something else may still
  /// collect the events of a kind.
  static FolderKind _kindOf(Folder folder) => folder.kind != FolderKind.own
      ? folder.kind
      : FolderKind.values.firstWhere(
          (FolderKind kind) => kind.categories.any(folder.categories.contains),
          orElse: () => FolderKind.own);

  /// Whether [folder] is more for what comes again and again than for events.
  static bool fits(Folder folder) => switch (_kindOf(folder)) {
        FolderKind.birthdays || FolderKind.own => false,
        _ => true,
      };

  static bool isForHealth(Folder folder) =>
      _kindOf(folder) == FolderKind.health;

  /// Those that fit [folder], or a few of each.
  static List<CareSuggestion> of(Folder? folder) =>
      _ofKind(folder == null ? null : _kindOf(folder));

  static List<CareSuggestion> _ofKind(FolderKind? kind) => switch (kind) {
        FolderKind.health => const <CareSuggestion>[
            _medicine,
            _vitamins,
            _toothbrush,
            _checkUp,
          ],
        FolderKind.pet => const <CareSuggestion>[
            _nails,
            _fleas,
            _worms,
            _vaccination,
          ],
        FolderKind.home => const <CareSuggestion>[
            _plants,
            _filters,
            _sheets,
            _alarm,
          ],
        FolderKind.car => const <CareSuggestion>[
            _tyres,
            _oil,
            CareSuggestion('Service', '🛠️', 1, CareUnit.years),
            _wash,
          ],
        _ => const <CareSuggestion>[_medicine, _nails, _plants],
      };

  /// All of them, for a name that is one of these.
  static final Map<String, CareSuggestion> _byTitle = <String, CareSuggestion>{
    for (final FolderKind kind in FolderKind.values)
      for (final CareSuggestion s in _ofKind(kind)) s.title.toLowerCase(): s,
  };

  /// What the words of a name are about, the clearest first: the picture and
  /// rhythm that fit, and the folder. The rhythm is only used if none was typed.
  static const List<(String, CareSuggestion, FolderKind?)> _words =
      <(String, CareSuggestion, FolderKind?)>[
    (
      r'medicines?|medication|meds|tabs?|tablets?|pills?|capsules?|syrup|'
          r'antibiotics?|inhaler|dawa|dawai|dava|davai|goli|mandu|mandulu',
      _medicine,
      FolderKind.health
    ),
    (r'insulin|injections?', _shot, FolderKind.health),
    (r'(?:eye |ear |nose )?drops', _drops, FolderKind.health),
    (r'vitamins?|supplements?', _vitamins, FolderKind.health),
    (r'blood pressure|check-?ups?', _checkUp, FolderKind.health),
    (r'toothbrush(?:es)?', _toothbrush, FolderKind.health),
    (r'dentist', _dentist, FolderKind.health),
    (r'fleas?|ticks', _fleas, FolderKind.pet),
    (r'de-?worm(?:ing)?|worms?', _worms, FolderKind.pet),
    (r'vaccinations?|vaccines?|vaccinate', _vaccination, null),
    (r'nails?|claws?', _nails, FolderKind.pet),
    (r'litter(?: ?box)?', _litter, FolderKind.pet),
    (r'baths?|bathe', _bath, FolderKind.pet),
    (r'dogs?|puppy', _dog, FolderKind.pet),
    (r'cats?|kitten', _cat, FolderKind.pet),
    (r'plants?|flowers|garden', _plants, FolderKind.home),
    (r'filters?', _filters, FolderKind.home),
    (r'sheets|bed ?linen|bedding', _sheets, FolderKind.home),
    (r'smoke (?:alarms?|detectors?)', _alarm, FolderKind.home),
    (r'bins?|rubbish|garbage|trash', _bins, FolderKind.home),
    (r'clean|vacuum|hoover|mop|dust', _clean, FolderKind.home),
    (r'laundry|washing', _laundry, FolderKind.home),
    (r'tyres?|tires?', _tyres, FolderKind.car),
    (r'oil', _oil, FolderKind.car),
    (r'cars?', _car, FolderKind.car),
  ];

  /// What [title] is about, or null. [kind] is what its folder would be for.
  static ({CareSuggestion suggestion, FolderKind? kind})? forTitle(
      String title) {
    final CareSuggestion? same = _byTitle[title.trim().toLowerCase()];
    for (final (String words, CareSuggestion fitting, FolderKind? kind)
        in _words) {
      if (RegExp('\\b(?:$words)\\b', caseSensitive: false).hasMatch(title)) {
        return (suggestion: same ?? fitting, kind: kind);
      }
    }
    return same == null ? null : (suggestion: same, kind: null);
  }

  /// The one of [folders] that [text] names, or else the one for [kind]. Null if
  /// there is none, or if several would do.
  static Folder? folderFor(
      String text, FolderKind? kind, Iterable<Folder> folders) {
    final String line = text.toLowerCase();
    for (final Folder folder in folders) {
      final String name = RegExp.escape(folder.name.trim().toLowerCase());
      if (name.isNotEmpty &&
          RegExp('(?<![\\p{L}\\p{N}])$name(?![\\p{L}\\p{N}])', unicode: true)
              .hasMatch(line)) {
        return folder;
      }
    }
    if (kind == null) return null;
    final List<Folder> fitting = <Folder>[
      for (final Folder folder in folders)
        if (_kindOf(folder) == kind ||
            _kindOf(folder) == FolderKind.own &&
                (_emojisOf[kind] ?? const <String>[]).contains(folder.emoji))
          folder,
    ];
    return fitting.length == 1 ? fitting.single : null;
  }

  /// Of folders that the user made without saying what they are for.
  static const Map<FolderKind, List<String>> _emojisOf =
      <FolderKind, List<String>>{
    FolderKind.pet: <String>['🐶', '🐕', '🐱', '🐈', '🐾', '🐹', '🐰'],
    FolderKind.health: <String>['🩺', '💊', '🏥'],
    FolderKind.home: <String>['🏠', '🏡'],
    FolderKind.car: <String>['🚗', '🚙'],
  };
}
