import '../events/models/event_model.dart';
import 'models/folder.dart';

/// Tells which folder an event is in.
class FolderIndex {
  FolderIndex(Iterable<Folder> folders) {
    // If several want a category, the oldest has it, the same on every phone.
    final List<Folder> oldestFirst = folders.toList()
      ..sort((Folder a, Folder b) {
        final int byAge = a.createdAt.compareTo(b.createdAt);
        return byAge != 0 ? byAge : a.id.compareTo(b.id);
      });
    for (final Folder folder in oldestFirst) {
      _byId[folder.id] = folder;
      for (final String category in folder.categories) {
        _collectors.putIfAbsent(category, () => folder);
      }
    }
  }

  final Map<String, Folder> _byId = <String, Folder>{};
  final Map<String, Folder> _collectors = <String, Folder>{};

  /// The folder of the events of [category] for which the user chose nothing.
  Folder? collectorOf(String category) => _collectors[category];

  /// Null if [event] is in no folder.
  Folder? folderOf(EventModel event) {
    final String? chosen = event.folderId;
    return chosen == null ? collectorOf(event.category) : _byId[chosen];
  }
}
