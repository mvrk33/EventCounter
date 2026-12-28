import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/hive_boxes.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../folder_index.dart';
import '../models/folder.dart';
import 'folders_provider.dart';

/// A folder that would have something in it right away. Nothing is made without
/// asking, or two phones would each make one.
class FolderOffer {
  const FolderOffer(this.kind, this.events);

  final FolderKind kind;

  /// How many events would be in it.
  final int events;

  /// For example "3 birthdays".
  String get label => kind.count(events);
}

/// Below that, a folder is not worth asking for.
const int _minimumEvents = 3;

/// The kinds of folders that are worth offering now.
final Provider<List<FolderOffer>> folderOffersProvider =
    Provider<List<FolderOffer>>((Ref ref) {
  final List<Folder> folders = ref.watch(foldersProvider);
  final FolderIndex index = ref.watch(folderIndexProvider);
  final Set<String> refused = ref.watch(refusedFolderOffersProvider);
  final List<EventModel> events = ref.watch(eventsProvider);
  return <FolderOffer>[
    for (final FolderKind kind in FolderKind.values)
      if (!refused.contains(kind.name) &&
          folders.every((Folder folder) => folder.kind != kind) &&
          kind.categories
              .every((String category) => index.collectorOf(category) == null))
        if (events
                .where((EventModel event) =>
                    event.folderId == null &&
                    kind.categories.contains(event.category))
                .length
            case final int count when count >= _minimumEvents)
          FolderOffer(kind, count),
  ];
});

/// The names of the kinds that the user does not want to be offered again, on
/// this phone.
final StateNotifierProvider<RefusedFolderOffers, Set<String>>
    refusedFolderOffersProvider =
    StateNotifierProvider<RefusedFolderOffers, Set<String>>(
        (Ref ref) => RefusedFolderOffers(Hive.isBoxOpen(HiveBoxes.settings)
            ? Hive.box<dynamic>(HiveBoxes.settings)
            : null));

class RefusedFolderOffers extends StateNotifier<Set<String>> {
  RefusedFolderOffers(this._settings)
      : super(<String>{
          for (final dynamic kind
              in (_settings?.get(_key) as List<dynamic>?) ?? <dynamic>[])
            kind.toString(),
        });

  final Box<dynamic>? _settings;

  static const String _key = 'folder_offers_refused';

  /// For good. The user can still make such a folder.
  Future<void> refuse(FolderKind kind) async {
    state = <String>{...state, kind.name};
    await _settings?.put(_key, state.toList());
  }
}
