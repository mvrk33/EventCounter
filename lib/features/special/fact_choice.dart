import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import 'day_facts.dart';

const String _key = 'fact_choice';

/// What the user has chosen, or everything. What is off is saved, so that kinds
/// of a later version are on.
FactChoice loadFactChoice() {
  final dynamic saved = Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings).get(_key)
      : null;
  if (saved is! Map) return const FactChoice();
  bool isOn(String list, Enum value) {
    final dynamic off = saved[list];
    return off is! List || !off.contains(value.name);
  }

  return FactChoice(
    kinds: <FactKind>{
      for (final FactKind kind in FactKind.values)
        if (isOn('kindsOff', kind)) kind,
    },
    groups: <FestivalGroup>{
      for (final FestivalGroup group in FestivalGroup.values)
        if (isOn('groupsOff', group)) group,
    },
  );
}

Future<void> setFactChoice(WidgetRef ref, FactChoice choice) {
  ref.read(factChoiceProvider.notifier).state = choice;
  return Hive.box<dynamic>(HiveBoxes.settings).put(_key, <String, dynamic>{
    'kindsOff': <String>[
      for (final FactKind kind in FactKind.values)
        if (!choice.kinds.contains(kind)) kind.name,
    ],
    'groupsOff': <String>[
      for (final FestivalGroup group in FestivalGroup.values)
        if (!choice.groups.contains(group)) group.name,
    ],
  });
}
