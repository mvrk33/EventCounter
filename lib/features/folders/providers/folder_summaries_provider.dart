import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../models/folder.dart';
import 'folders_provider.dart';

/// A folder with what is shown of it from outside.
@immutable
class FolderSummary {
  const FolderSummary(
    this.folder, {
    this.count = 0,
    this.daysToNext,
    this.emojis = const <String>[],
  });

  final Folder folder;

  /// How many events are in it.
  final int count;

  /// Until the next one, if any is still ahead.
  final int? daysToNext;

  /// Of its events, the next one first: at most [_shownEmojis], each once, and
  /// never the one of the folder.
  final List<String> emojis;

  static const int _shownEmojis = 3;

  static String _when(int days) => switch (days) {
        0 => 'today',
        1 => 'tomorrow',
        _ => 'in $days days',
      };

  String get _count => DateHelpers.plural(count, 'event');

  /// The one thing to know: "Today", "in 5 days", "4 events" or "Empty".
  String get status => switch (daysToNext) {
        0 => 'Today',
        1 => 'Tomorrow',
        final int days => _when(days),
        null => count == 0 ? 'Empty' : _count,
      };

  /// "4 events, next in 7 days".
  String get details => count == 0
      ? 'Empty'
      : <String>[
          _count,
          if (daysToNext case final int days) 'next ${_when(days)}',
        ].join(', ');

  /// For screen readers.
  String get spoken => 'Folder ${folder.name}, $status';
}

/// All folders in the order of the user.
final Provider<List<FolderSummary>> folderSummariesProvider =
    Provider<List<FolderSummary>>((Ref ref) {
  final List<Folder> folders = ref.watch(foldersProvider);
  if (folders.isEmpty) return const <FolderSummary>[];
  final DateTime today = ref.watch(todayProvider);
  final Map<String, Folder> folderOf = ref.watch(eventFoldersProvider);
  final Map<String, List<DatedEvent>> contents = <String, List<DatedEvent>>{};
  for (final DatedEvent item in ref.watch(datedEventsProvider)) {
    final String? id = folderOf[item.event.id]?.id;
    if (id != null) (contents[id] ??= <DatedEvent>[]).add(item);
  }
  return <FolderSummary>[
    for (final Folder folder in folders)
      _summaryOf(folder, contents[folder.id] ?? const <DatedEvent>[], today),
  ];
});

/// [events] must be sorted by next occurrence.
FolderSummary _summaryOf(
    Folder folder, List<DatedEvent> events, DateTime today) {
  // Those that are over come first.
  final int next =
      events.indexWhere((DatedEvent item) => !item.next.isBefore(today));
  final Set<String> emojis = <String>{
    if (next >= 0)
      for (final DatedEvent item in events.skip(next)) item.event.emoji,
    for (final DatedEvent item in next < 0 ? events : events.take(next))
      item.event.emoji,
  }..remove(folder.emoji);
  return FolderSummary(
    folder,
    count: events.length,
    daysToNext:
        next < 0 ? null : DateHelpers.daysBetween(today, events[next].next),
    emojis: emojis.take(FolderSummary._shownEmojis).toList(),
  );
}
