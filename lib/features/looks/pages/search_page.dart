import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/providers/care_provider.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'care_page.dart';
import 'care_parts.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'folder_page.dart';
import 'folder_parts.dart';
import 'folder_texts.dart';
import 'look_parts.dart';

/// All events, to search, filter and sort.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// Null for all.
  String? _category;
  EventSort _sort = EventSort.nearest;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DateTime get _today => ref.read(todayProvider);

  /// One that repeats and counts up says both when it comes again and how long
  /// it has been.
  String _when(EventModel event) {
    final EventModel ahead = aheadOf(event, _today) ?? event;
    return <String>[
      '${shortDate(eventDate(ahead))}, ${EventCount.of(ahead).sentence}',
      if (!identical(ahead, event)) EventCount.of(event).sentence,
    ].join(' · ');
  }

  void _clear() => _show(() {
        _text.clear();
        _category = null;
        _sort = EventSort.nearest;
      });

  /// Another list is read from its start.
  void _show(VoidCallback change) {
    setState(change);
    _scroll.jumpTo(0);
  }

  void _sortEvents(List<EventModel> events) {
    switch (_sort) {
      case EventSort.nearest:
        // The order of the main screen, which they have already.
        break;
      case EventSort.farthest:
        final Map<String, DateTime> dates = <String, DateTime>{
          for (final EventModel event in events)
            event.id: eventDate(aheadOf(event, _today) ?? event),
        };
        events.sort((EventModel a, EventModel b) =>
            dates[b.id]!.compareTo(dates[a.id]!));
      case EventSort.recentlyUpdated:
        events.sort(
            (EventModel a, EventModel b) => b.updatedAt.compareTo(a.updatedAt));
      case EventSort.titleAz:
        events.sort((EventModel a, EventModel b) =>
            a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookData data = ref.watch(lookDataProvider);
    // Those that repeat are listed once, as they were saved.
    final Map<String, EventModel> saved = <String, EventModel>{
      for (final (:EventModel event, next: _) in ref.watch(datedEventsProvider))
        event.id: event,
    };
    final List<EventModel> all = <EventModel>[
      for (final String id in <String>{
        for (final EventModel event in <EventModel>[
          if (data.next case final EventModel next) next,
          ...data.pinned,
          ...data.coming,
          ...data.past,
        ])
          event.id,
      })
        saved[id]!,
    ];
    final List<String> categories = ref.watch(usedCategoriesProvider);
    // The last event of the chosen one may be gone by now.
    final String? category =
        categories.length > 1 && categories.contains(_category)
            ? _category
            : null;
    final String query = _text.text.trim().toLowerCase();
    final List<EventModel> found = <EventModel>[
      for (final EventModel event in all)
        if ((category == null || event.category == category) &&
            '${event.title} ${event.notes} ${event.category}'
                .toLowerCase()
                .contains(query))
          event,
    ];
    _sortEvents(found);
    // A folder has no category, and all of them are on the main screen.
    final List<FolderSummary> folders = <FolderSummary>[
      if (query.isNotEmpty && category == null)
        for (final FolderSummary folder in ref.watch(folderSummariesProvider))
          if (folder.folder.name.toLowerCase().contains(query)) folder,
    ];
    // The same goes for reminders.
    final List<DatedCare> care = <DatedCare>[
      if (query.isNotEmpty && category == null)
        for (final DatedCare item in ref.watch(datedCareProvider))
          if ('${item.task.title} ${item.task.notes}'
              .toLowerCase()
              .contains(query))
            item,
    ];
    final LookStyle style = LookStyle.of(context);
    final LookViews views = ref.watch(lookViewsProvider);
    final Color? barColor = views.barColor(context);
    final double side = style.sideSpace ?? 16;
    final Widget? picture = views.emptyPicture(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: barColor,
        shape: barColor == null ? null : Border(bottom: style.edge),
        title: TextField(
          controller: _text,
          autofocus: true,
          onChanged: (_) => _show(() {}),
          decoration: InputDecoration(
            hintText: 'Search events',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            suffixIcon: _text.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _show(_text.clear),
                  ),
          ),
        ),
        actions: <Widget>[
          PopupMenuButton<EventSort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort_rounded),
            onSelected: (EventSort sort) => _show(() => _sort = sort),
            itemBuilder: (_) => <PopupMenuEntry<EventSort>>[
              for (final EventSort sort in EventSort.values)
                CheckedPopupMenuItem<EventSort>(
                  value: sort,
                  checked: sort == _sort,
                  child: Text(sort.label),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          controller: _scroll,
          // The keyboard covers half of the list.
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: <Widget>[
            if (categories.length > 1)
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(
                      side, barColor == null ? 4 : 10, side, 8),
                  child: Row(
                    spacing: 8,
                    children: <Widget>[
                      for (final String? choice in <String?>[
                        null,
                        ...categories
                      ])
                        LookChoice(
                          label: choice ?? 'All',
                          selected: choice == category,
                          onTap: () => _show(() => _category = choice),
                        ),
                    ],
                  ),
                ),
              ),
            if (found.isEmpty && folders.isEmpty && care.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (picture != null) ...<Widget>[
                        ExcludeSemantics(child: picture),
                        const SizedBox(height: 22),
                      ],
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'No events found',
                          textAlign: TextAlign.center,
                          // It is the title of the picture.
                          style: picture == null
                              ? null
                              : style.heading(
                                  textStyle: TextStyle(
                                      fontSize: 21, color: style.ink)),
                        ),
                      ),
                      if (all.isNotEmpty)
                        TextButton(
                            onPressed: _clear,
                            child: const Text('Clear filters')),
                    ],
                  ),
                ),
              )
            else ...<Widget>[
              if (category != null || query.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side, 4, side, 4),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        '${joined(<String>[
                          if (folders.isNotEmpty)
                            DateHelpers.plural(folders.length, 'folder'),
                          if (care.isNotEmpty)
                            DateHelpers.plural(care.length, 'reminder'),
                          if (folders.isEmpty && care.isEmpty ||
                              found.isNotEmpty)
                            DateHelpers.plural(found.length, 'event'),
                        ])} found',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: style.dim),
                      ),
                    ),
                  ),
                ),
              SliverSafeArea(
                top: false,
                bottom: false,
                sliver: SliverList.builder(
                  itemCount: folders.length,
                  itemBuilder: (_, int i) => _FolderRow(
                    folder: folders[i],
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => FolderPage(id: folders[i].folder.id)),
                    ),
                  ),
                ),
              ),
              SliverSafeArea(
                top: false,
                bottom: false,
                sliver: SliverList.builder(
                  itemCount: care.length,
                  itemBuilder: (_, int i) => LookWidth(
                    child: CareRow(
                      care[i],
                      showsFolder: true,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => CarePage(id: care[i].task.id)),
                      ),
                    ),
                  ),
                ),
              ),
              // Builds only what is on the screen, as this runs with every
              // letter.
              SliverSafeArea(
                top: false,
                sliver: SliverList.builder(
                  itemCount: found.length,
                  itemBuilder: (_, int index) {
                    final EventModel event = found[index];
                    final String text = <String>[
                      _when(event),
                      if (event.category != 'Other') event.category,
                    ].join(' · ');
                    void open() => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => EventPage(id: event.id)),
                        );
                    final Widget? row =
                        views.searchRow(context, event, text, open);
                    if (row != null) return row;
                    return ListTile(
                      titleTextStyle: style.body(
                          textStyle: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: style.ink)),
                      subtitleTextStyle: style.body(
                          textStyle: TextStyle(fontSize: 13, color: style.dim)),
                      leading: Text(event.emoji,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(fontSize: 26)),
                      title: Text(event.title),
                      subtitle: Text(text),
                      onTap: open,
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A folder among the results.
class _FolderRow extends StatelessWidget {
  const _FolderRow({required this.folder, required this.onTap});

  final FolderSummary folder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: LookStyle.of(context).sideSpace ?? 16),
          child: FolderButton(
            label: folder.spoken,
            onTap: onTap,
            child: LookRow(
              leading: FolderPicture(folder.folder),
              title: folder.folder.name,
              subtitle: folder.details,
              sign: const Icon(Icons.chevron_right_rounded),
              onTap: onTap,
            ),
          ),
        ),
      );
}
