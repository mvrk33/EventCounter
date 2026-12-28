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
      switch (folder == null ? null : _kindOf(folder)) {
        FolderKind.health => const <CareSuggestion>[
            _medicine,
            CareSuggestion('Vitamins', '🍊', 1, CareUnit.days,
                from: CareFrom.plan),
            CareSuggestion('New toothbrush', '🦷', 3, CareUnit.months),
            CareSuggestion('Check-up', '🩺', 1, CareUnit.years),
          ],
        FolderKind.pet => const <CareSuggestion>[
            _nails,
            CareSuggestion('Flea treatment', '🐾', 1, CareUnit.months),
            CareSuggestion('Deworming', '💊', 3, CareUnit.months),
            CareSuggestion('Vaccination', '💉', 1, CareUnit.years),
          ],
        FolderKind.home => const <CareSuggestion>[
            _plants,
            CareSuggestion('Change the filters', '💨', 3, CareUnit.months),
            CareSuggestion('Change the sheets', '🛏️', 2, CareUnit.weeks),
            CareSuggestion('Test the smoke alarm', '🔔', 1, CareUnit.months),
          ],
        FolderKind.car => const <CareSuggestion>[
            CareSuggestion('Tyre pressure', '🚗', 1, CareUnit.months),
            CareSuggestion('Check the oil', '🔧', 1, CareUnit.months),
            CareSuggestion('Service', '🛠️', 1, CareUnit.years),
            CareSuggestion('Wash the car', '🧽', 1, CareUnit.months),
          ],
        _ => const <CareSuggestion>[_medicine, _nails, _plants],
      };
}
