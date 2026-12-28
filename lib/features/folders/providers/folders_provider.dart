import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../care/models/care_task.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../folder_index.dart';
import '../models/folder.dart';

/// All folders in the order of the user.
final StateNotifierProvider<FoldersNotifier, List<Folder>> foldersProvider =
    StateNotifierProvider<FoldersNotifier, List<Folder>>((Ref ref) {
  return FoldersNotifier(
    box: Hive.box<Folder>(HiveBoxes.folders),
    eventsBox: Hive.box<EventModel>(HiveBoxes.events),
    careBox: Hive.box<CareTask>(HiveBoxes.care),
    syncService: ref.read(syncServiceProvider),
    uuid: ref.read(uuidProvider),
  );
});

class FoldersNotifier extends StateNotifier<List<Folder>> {
  FoldersNotifier({
    required Box<Folder> box,
    required Box<EventModel> eventsBox,
    required Box<CareTask> careBox,
    required SyncService syncService,
    required Uuid uuid,
  })  : _box = box,
        _eventsBox = eventsBox,
        _careBox = careBox,
        _syncService = syncService,
        _uuid = uuid,
        super(_sorted(box.values)) {
    _listenBox();
  }

  final Box<Folder> _box;
  final Box<EventModel> _eventsBox;
  final Box<CareTask> _careBox;
  final SyncService _syncService;
  final Uuid _uuid;
  late final ValueListenable<Box<Folder>> _boxListenable = _box.listenable();
  Timer? _refresh;
  VoidCallback? _boxListener;

  void _listenBox() {
    // A bulk write reports every item separately; rebuild the list once.
    _boxListener = () => _refresh ??= Timer(Duration.zero, () {
          _refresh = null;
          state = _sorted(_box.values);
        });
    _boxListenable.addListener(_boxListener!);
  }

  @override
  void dispose() {
    _refresh?.cancel();
    if (_boxListener != null) {
      _boxListenable.removeListener(_boxListener!);
    }
    super.dispose();
  }

  static List<Folder> _sorted(Iterable<Folder> folders) =>
      folders.toList(growable: false)
        ..sort((Folder a, Folder b) {
          // Two phones can each have added one at the same place.
          final int byOrder = a.order.compareTo(b.order);
          if (byOrder != 0) return byOrder;
          final int byAge = a.createdAt.compareTo(b.createdAt);
          return byAge != 0 ? byAge : a.id.compareTo(b.id);
        });

  /// Makes a folder at the end, with what [kind] suggests where nothing else is
  /// given. A category that another folder already collects is left out of the
  /// suggestion, as it would stay there.
  ///
  /// If there was a folder of this kind before and it was deleted without its
  /// contents, these are in it again.
  Future<Folder> createFolder({
    required FolderKind kind,
    String? name,
    String? emoji,
    int? color,
    List<String>? categories,
    bool hideNames = false,
  }) async {
    final DateTime now = DateTime.now();
    final FolderIndex index = FolderIndex(_box.values);
    final Folder folder = Folder(
      id: kind == FolderKind.own || _box.containsKey(kind.firstId)
          ? _uuid.v4()
          : kind.firstId,
      name: (name ?? kind.title).trim(),
      emoji: emoji ?? kind.emoji,
      color: color ?? kind.color,
      kindName: kind.name,
      categories: categories ??
          <String>[
            for (final String category in kind.categories)
              if (index.collectorOf(category) == null) category,
          ],
      order: _box.isEmpty ? 0 : _sorted(_box.values).last.order + 1,
      hideNames: hideNames,
      createdAt: now,
      updatedAt: now,
    );
    await _syncService.syncFolder(folder);
    return folder;
  }

  /// Changes what is given and keeps the rest, which a sync may have changed
  /// since the folder was shown. Returns false, and does nothing, if the folder is
  /// gone or needs a newer version of the app, see [Folder.canEdit].
  Future<bool> editFolder(
    String id, {
    String? name,
    String? emoji,
    int? color,
    List<String>? categories,
    bool? hideNames,
  }) async {
    final Folder? latest = _box.get(id);
    if (latest == null || !latest.canEdit) return false;
    await _syncService.syncFolder(latest.copyWith(
      name: name?.trim(),
      emoji: emoji,
      color: color,
      categories: categories,
      hideNames: hideNames,
      updatedAt: DateTime.now(),
    ));
    return true;
  }

  /// Whether the folder is still there. The list can be a moment behind.
  bool has(String id) => _box.containsKey(id);

  /// Puts the folders in the order of [ids]. Those that are not in it, because a
  /// sync has just brought them, follow at the end.
  Future<void> reorderFolders(List<String> ids) async {
    final List<Folder> ordered = <Folder>[
      for (final String id in ids)
        if (_box.get(id) case final Folder folder) folder,
      for (final Folder folder in _sorted(_box.values))
        if (!ids.contains(folder.id)) folder,
    ];
    final DateTime now = DateTime.now();
    await Future.wait(<Future<void>>[
      for (int i = 0; i < ordered.length; i++)
        if (ordered[i].order != i && ordered[i].canEdit)
          _syncService
              .syncFolder(ordered[i].copyWith(order: i, updatedAt: now)),
    ]);
  }

  /// Deletes only the folder. The events and care tasks stay, and are in no
  /// folder if they were put into this one.
  Future<void> deleteFolder(String id) => _syncService.deleteFolder(id);

  /// Deletes the folder and those of the [events] and care [tasks], given by
  /// their ids, that are still in it. Only what the user has seen: a sync may have
  /// brought more, or moved some to another folder. Returns how many were deleted.
  Future<({int events, int tasks})> deleteFolderWithContents(
    String id, {
    required Iterable<String> events,
    required Iterable<String> tasks,
  }) async {
    final FolderIndex index = FolderIndex(_box.values);
    final List<String> eventsInIt = <String>[
      for (final String eventId in events.toSet())
        if (_eventsBox.get(eventId) case final EventModel event
            when index.folderOf(event)?.id == id)
          eventId,
    ];
    final List<String> tasksInIt = <String>[
      for (final String taskId in tasks.toSet())
        if (_careBox.get(taskId)?.folderId == id) taskId,
    ];
    await Future.wait(<Future<void>>[
      for (final String eventId in eventsInIt) _syncService.deleteEvent(eventId),
      for (final String taskId in tasksInIt) _syncService.deleteCare(taskId),
      _syncService.deleteFolder(id),
    ]);
    return (events: eventsInIt.length, tasks: tasksInIt.length);
  }

  /// Puts events into the folder with the id [folderId], or into none with
  /// [EventModel.noFolder]. With null, they go where their category belongs.
  Future<void> setFolder(Iterable<String> eventIds, String? folderId) async {
    final DateTime now = DateTime.now();
    await Future.wait(<Future<void>>[
      for (final String eventId in eventIds.toSet())
        if (_eventsBox.get(eventId) case final EventModel event
            when event.folderId != folderId)
          _syncService.syncEvent(
              event.copyWith(folderId: () => folderId, updatedAt: now)),
    ]);
  }

  /// Returns how many folders were new or newer than the local copy.
  Future<int> importFolders(List<Folder> folders) =>
      _syncService.importFolders(folders);
}

final Provider<FolderIndex> folderIndexProvider = Provider<FolderIndex>(
    (Ref ref) => FolderIndex(ref.watch(foldersProvider)));

/// The folder of every event that is in one, by the id of the event.
final Provider<Map<String, Folder>> eventFoldersProvider =
    Provider<Map<String, Folder>>((Ref ref) {
  final FolderIndex index = ref.watch(folderIndexProvider);
  return <String, Folder>{
    for (final EventModel event in ref.watch(eventsProvider))
      if (index.folderOf(event) case final Folder folder) event.id: folder,
  };
});

/// The folder that the event with this id is in, or null.
final AutoDisposeProviderFamily<Folder?, String> folderOfProvider =
    Provider.autoDispose.family<Folder?, String>((Ref ref, String eventId) =>
        ref.watch(eventFoldersProvider
            .select((Map<String, Folder> folders) => folders[eventId])));

/// The events in the folder with this id, soonest first: those put into it, and
/// those of its categories for which nothing was chosen. With null, the events
/// that are in no folder.
final AutoDisposeProviderFamily<List<DatedEvent>, String?>
    folderContentsProvider = Provider.autoDispose
        .family<List<DatedEvent>, String?>((Ref ref, String? folderId) {
  final Map<String, Folder> folders = ref.watch(eventFoldersProvider);
  return <DatedEvent>[
    for (final DatedEvent item in ref.watch(datedEventsProvider))
      if (folders[item.event.id]?.id == folderId) item,
  ];
});
