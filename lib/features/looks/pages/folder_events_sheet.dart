import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/calm.dart';
import '../../folders/folder_index.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../look_views.dart';
import '../views/event_row.dart';
import 'look_parts.dart';

/// All events with a tick for those in the folder. Every tap is saved at once.
Future<void> showFolderEvents(BuildContext context, String folderId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FolderEvents(folderId: folderId),
    );

class _FolderEvents extends ConsumerStatefulWidget {
  const _FolderEvents({required this.folderId});

  final String folderId;

  @override
  ConsumerState<_FolderEvents> createState() => _FolderEventsState();
}

class _FolderEventsState extends ConsumerState<_FolderEvents> {
  String _query = '';

  /// Those in the folder come first. Only when the sheet opens: a row must not
  /// go away under the finger.
  late final Set<String> _atFirst = <String>{
    for (final DatedEvent item
        in ref.read(folderContentsProvider(widget.folderId)))
      item.event.id,
  };

  void _toggle(EventModel event, {required bool isIn}) {
    final FolderIndex index = ref.read(folderIndexProvider);
    ref.read(foldersProvider.notifier).setFolder(
      <String>[event.id],
      !isIn
          ? widget.folderId
          // Its category would bring it back in.
          : index.collectorOf(event.category)?.id == widget.folderId
              ? EventModel.noFolder
              : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Map<String, Folder> folders = ref.watch(eventFoldersProvider);
    final String name = ref.watch(foldersProvider.select((List<Folder> all) =>
        all.where((Folder f) => f.id == widget.folderId).firstOrNull?.name ??
        ''));
    final String query = _query.trim().toLowerCase();
    final DateTime today = ref.watch(todayProvider);
    final List<DatedEvent> dated = ref.watch(datedEventsProvider);
    final List<EventModel> found = <EventModel>[
      // What is over comes last.
      for (final DatedEvent item in <DatedEvent>[
        ...dated.where((DatedEvent e) => !e.next.isBefore(today)),
        ...dated.reversed.where((DatedEvent e) => e.next.isBefore(today)),
      ])
        if (item.event.title.toLowerCase().contains(query)) item.event,
    ];
    final List<EventModel> events = <EventModel>[
      ...found.where((EventModel e) => _atFirst.contains(e.id)),
      ...found.where((EventModel e) => !_atFirst.contains(e.id)),
    ];
    final double side = style.sideSpace ?? 20;
    return LookTiles(
        child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.94,
        child: Column(
          children: <Widget>[
            Expanded(
              child: CustomScrollView(
                slivers: <Widget>[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text('What is in $name?',
                                style:
                                    Theme.of(context).textTheme.headlineSmall),
                          ),
                          TextField(
                            onChanged: (String text) =>
                                setState(() => _query = text),
                            decoration: const InputDecoration(
                              hintText: 'Find an event',
                              prefixIcon: Icon(Icons.search_rounded),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (events.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          query.isEmpty ? 'No events yet' : 'No events found',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  SliverList.builder(
                    itemCount: events.length,
                    itemBuilder: (_, int i) {
                      final EventModel event = events[i];
                      final Folder? folder = folders[event.id];
                      final bool isIn = folder?.id == widget.folderId;
                      return CheckboxListTile(
                        key: ValueKey<String>(event.id),
                        contentPadding: EdgeInsets.only(left: side, right: 12),
                        value: isIn,
                        onChanged: (_) => _toggle(event, isIn: isIn),
                        secondary: PictureTile(shownEmoji(event),
                            color: shownColour(event), size: 44),
                        title: Text(event.title),
                        subtitle: Text(<String>[
                          // The date it is sorted by.
                          shortDate(eventDate(aheadOf(event, today) ?? event)),
                          if (event.category != 'Other') event.category,
                          if (folder != null && !isIn) 'now in ${folder.name}',
                        ].join(' · ')),
                      );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  side, 8, side, 12 + MediaQuery.paddingOf(context).bottom),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ),
            ),
          ],
        ),
      ),
    ));
  }
}
