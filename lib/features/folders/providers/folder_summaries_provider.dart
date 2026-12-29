import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/care_status.dart';
import '../../care/providers/care_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/calm.dart';
import '../models/folder.dart';
import 'folders_provider.dart';

/// A folder with what is shown of it from outside.
@immutable
class FolderSummary {
  const FolderSummary(
    this.folder, {
    this.count = 0,
    this.careCount = 0,
    this.due = 0,
    this.daysToNext,
    this.emojis = const <String>[],
  });

  final Folder folder;

  /// How many events are in it.
  final int count;

  /// How many reminders are in it, and how many of them are due or late.
  final int careCount;
  final int due;

  /// Until the next event or reminder, if any is still ahead.
  final int? daysToNext;

  /// Of its events, the next one first: at most [_shownEmojis], each once, and
  /// never the one of the folder.
  final List<String> emojis;

  static const int _shownEmojis = 3;

  static String _when(int days) => switch (days) {
        0 => 'today',
        1 => 'tomorrow',
        _ => 'in ${DateHelpers.daysAhead(days)}',
      };

  /// "3 reminders, 1 event".
  String get _count => <String>[
        if (careCount > 0) DateHelpers.plural(careCount, 'reminder'),
        if (count > 0) DateHelpers.plural(count, 'event'),
      ].join(', ');

  bool get isEmpty => count == 0 && careCount == 0;

  /// The one thing to know: "2 due", "Today", "in 5 days", "4 events" or "Empty".
  String get status => switch (daysToNext) {
        _ when due > 0 => '$due due',
        0 => 'Today',
        1 => 'Tomorrow',
        final int days => _when(days),
        null when isEmpty => 'Empty',
        // Both would not fit on a small folder.
        null => count == 0
            ? _count
            : DateHelpers.plural(count, 'event'),
      };

  /// "4 events, next in 7 days", or "2 due, 3 reminders".
  String get details => isEmpty
      ? 'Empty'
      : <String>[
          if (due > 0) '$due due',
          _count,
          if (daysToNext case final int days when due == 0)
            'next ${_when(days)}',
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
  final Map<String, List<DatedCare>> care = <String, List<DatedCare>>{};
  for (final DatedCare item in ref.watch(datedCareProvider)) {
    (care[item.task.folderId] ??= <DatedCare>[]).add(item);
  }
  return <FolderSummary>[
    for (final Folder folder in folders)
      _summaryOf(folder, contents[folder.id] ?? const <DatedEvent>[],
          care[folder.id] ?? const <DatedCare>[], today),
  ];
});

/// [events] and [care] must be sorted by when they come next.
FolderSummary _summaryOf(Folder folder, List<DatedEvent> events,
    List<DatedCare> care, DateTime today) {
  // Those that are over come first.
  final int next =
      events.indexWhere((DatedEvent item) => !item.next.isBefore(today));
  final Set<String> emojis = <String>{
    if (next >= 0)
      for (final DatedEvent item in events.skip(next)) shownEmoji(item.event),
    for (final DatedEvent item in next < 0 ? events : events.take(next))
      shownEmoji(item.event),
  }..remove(folder.emoji);
  final List<int> days = <int>[
    if (next >= 0) DateHelpers.daysBetween(today, events[next].next),
    if (care.firstOrNull?.status.slot case final CareSlot slot)
      DateHelpers.daysBetween(today, slot.at),
  ]..sort();
  return FolderSummary(
    folder,
    count: events.length,
    careCount: care.length,
    due: care.where((DatedCare c) => c.status.isOpen).length,
    daysToNext: days.firstOrNull,
    emojis: emojis.take(FolderSummary._shownEmojis).toList(),
  );
}
