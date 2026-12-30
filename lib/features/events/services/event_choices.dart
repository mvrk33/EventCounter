import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/hive_boxes.dart';
import '../utils/milestones.dart';

/// What is kept in the settings of this phone for single events, by their id. It
/// goes with them.
class EventChoices {
  const EventChoices._();

  /// How one is counted, see countInOfProvider. Also of a milestone and of a
  /// reminder.
  static const String countInKey = 'count_in_of';

  /// From which great day one was made, see greatDayLinksProvider.
  static const String greatDaysKey = 'great_day_events';

  static const String _careMark = '#care:';
  static const String _moneyMark = '#money:';

  /// Forgets those of events and reminders that are not among [ids] any more,
  /// wherever they were deleted.
  static Future<void> keepOnly(Set<String> ids) async {
    if (!Hive.isBoxOpen(HiveBoxes.settings)) return;
    final Box<dynamic> settings = Hive.box<dynamic>(HiveBoxes.settings);
    bool isThere(dynamic key) {
      final String id = '$key';
      return id.startsWith(_careMark)
          ? ids.contains(id.substring(_careMark.length))
          // Only Spendlight knows which of its dates there are. Without anything
          // to keep, they go as well.
          : id.startsWith(_moneyMark)
              ? ids.isNotEmpty
              : ids.contains(savedEventId(id));
    }

    for (final String key in <String>[countInKey, greatDaysKey]) {
      final dynamic saved = settings.get(key);
      if (saved is! Map) continue;
      final Map<dynamic, dynamic> kept = <dynamic, dynamic>{
        for (final MapEntry<dynamic, dynamic> e in saved.entries)
          if (isThere(e.key)) e.key: e.value,
      };
      if (kept.isEmpty) {
        await settings.delete(key);
      } else if (kept.length < saved.length) {
        await settings.put(key, kept);
      }
    }
  }
}
