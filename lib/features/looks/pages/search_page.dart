import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/providers/care_provider.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../special/day_facts.dart';
import '../../special/pages/people_page.dart' show PersonCard;
import '../../special/pages/sky_of_day.dart' show openSky;
import '../../special/search_words.dart';
import '../../special/widgets/special_parts.dart'
    show GreatDayRow, SpecialBox, SpecialTitle;
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import '../views/event_row.dart';
import '../views/quiet_parts.dart';
import 'care_page.dart';
import 'care_parts.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'folder_page.dart';
import 'folder_parts.dart';
import 'folder_texts.dart';
import 'habit_page.dart';
import 'look_parts.dart';

/// All events, to search, filter and sort. Words also find folders, reminders
/// and habits.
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

  /// In the order of the main screen, whichever is chosen.
  List<EventModel> _sorted(LookData data, List<DatedEvent> dated) {
    if (_sort != EventSort.nearest) {
      return <EventModel>[
        for (final DatedEvent item in sortEvents(dated, _sort)) item.event,
      ];
    }
    // Those that repeat are listed once, as they were saved.
    final Map<String, EventModel> saved = <String, EventModel>{
      for (final (:EventModel event, next: _) in dated) event.id: event,
    };
    return <EventModel>[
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
  }

  @override
  Widget build(BuildContext context) {
    final List<EventModel> all =
        _sorted(ref.watch(lookDataProvider), ref.watch(datedEventsProvider));
    // The unit can be changed here.
    ref
      ..watch(countInProvider)
      ..watch(countInOfProvider);
    final List<String> categories = ref.watch(usedCategoriesProvider);
    // The last event of the chosen one may be gone by now.
    final String? category =
        categories.length > 1 && categories.contains(_category)
            ? _category
            : null;
    final String query = _text.text.trim().toLowerCase();
    final SearchWords wanted = SearchWords(query);
    bool has(String text) =>
        text.toLowerCase().contains(query) || wanted.isIn(text);
    final List<EventModel> found = <EventModel>[
      for (final EventModel event in all)
        if ((category == null || event.category == category) &&
            has('${event.title} ${event.notes} ${event.category}'))
          event,
    ];
    // A folder has no category, and all of them are on the main screen.
    final List<FolderSummary> folders = <FolderSummary>[
      if (query.isNotEmpty && category == null)
        for (final FolderSummary folder in ref.watch(folderSummariesProvider))
          if (has(folder.folder.name)) folder,
    ];
    // The same goes for reminders.
    final List<DatedCare> care = <DatedCare>[
      if (query.isNotEmpty && category == null)
        for (final DatedCare item in ref.watch(datedCareProvider))
          if (has('${item.task.title} ${item.task.notes}')) item,
    ];
    final List<HabitModel> habits = <HabitModel>[
      if (query.isNotEmpty && category == null)
        for (final HabitModel habit in ref.watch(habitsProvider))
          if (has(habit.title)) habit,
    ];
    // One letter is in nearly every name.
    final ({List<GreatDay> days, List<DayFact> facts}) special =
        query.length > 1 && category == null
            ? _special(query)
            : (days: const <GreatDay>[], facts: const <DayFact>[]);
    final int specials = special.days.length + special.facts.length;
    final bool isFiltered = query.isNotEmpty || category != null;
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
            hintText: 'Search',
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
            if (found.isEmpty &&
                folders.isEmpty &&
                care.isEmpty &&
                habits.isEmpty &&
                specials == 0)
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
                          isFiltered ? 'Nothing found' : 'No events yet',
                          textAlign: TextAlign.center,
                          // It is the title of the picture.
                          style: picture == null
                              ? null
                              : style.heading(
                                  textStyle: TextStyle(
                                      fontSize: 21, color: style.ink)),
                        ),
                      ),
                      if (isFiltered)
                        TextButton(
                            onPressed: _clear,
                            child: const Text('Clear')),
                    ],
                  ),
                ),
              )
            else ...<Widget>[
              if (isFiltered)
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
                          if (habits.isNotEmpty)
                            DateHelpers.plural(habits.length, 'habit'),
                          if (folders.isEmpty &&
                                  care.isEmpty &&
                                  habits.isEmpty &&
                                  specials == 0 ||
                              found.isNotEmpty)
                            DateHelpers.plural(found.length, 'event'),
                          if (specials > 0)
                            DateHelpers.plural(specials, 'special day'),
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
                minimum: EdgeInsets.only(bottom: folders.isEmpty ? 0 : 12),
                sliver: LookCardList(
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
                minimum: EdgeInsets.only(bottom: care.isEmpty ? 0 : 12),
                sliver: LookCardList(
                  itemCount: care.length,
                  itemBuilder: (_, int i) => CareRow(
                    care[i],
                    showsFolder: true,
                    onOpen: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => CarePage(id: care[i].task.id)),
                    ),
                  ),
                ),
              ),
              SliverSafeArea(
                top: false,
                bottom: false,
                minimum: EdgeInsets.only(bottom: habits.isEmpty ? 0 : 12),
                sliver: LookCardList(
                  itemCount: habits.length,
                  itemBuilder: (_, int i) => _ResultRow(
                    emoji: habits[i].emoji,
                    color: habits[i].color,
                    title: habits[i].title,
                    text: habitStreakText(habits[i], _today),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => HabitPage(id: habits[i].id)),
                    ),
                  ),
                ),
              ),
              // Builds only what is on the screen, as this runs with every
              // letter.
              SliverSafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 16),
                sliver: LookCardList(
                  itemCount: found.length,
                  itemBuilder: (_, int index) {
                    final EventModel event = found[index];
                    final String text = <String>[
                      _when(event),
                      if (event.category != 'Other') event.category,
                    ].join(' · ');
                    void open() => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              settings: RouteSettings(
                                  name: EventPage.routeOf(event.id)),
                              builder: (_) => EventPage(id: event.id)),
                        );
                    final Widget? row =
                        views.searchRow(context, event, text, open);
                    if (row != null) return row;
                    // Counting down to the next time, as in the lists.
                    final EventModel ahead = aheadOf(event, _today) ?? event;
                    return LookWidth(
                      child: EventTap(
                        event: ahead,
                        onTap: open,
                        child: EventRow(
                          ahead,
                          details: <String>[
                            quietDetails(ahead),
                            if (!identical(ahead, event))
                              EventCount.of(event).sentence,
                            if (event.category != 'Other') event.category,
                          ].join(' · '),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (specials > 0) ...<Widget>[
                const SliverToBoxAdapter(
                    child: SpecialTitle('Festivals, sky and people')),
                SliverSafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 16),
                  sliver: SliverList.builder(
                    itemCount: specials,
                    itemBuilder: (_, int i) => SpecialBox(
                      child: i < special.days.length
                          ? GreatDayRow(special.days[i])
                          : _FactCard(special.facts[i - special.days.length]),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// The next time of each great day, and of what is known only once.
  ({List<GreatDay> days, List<DayFact> facts}) _special(String query) {
    final ({List<GreatDay> days, List<DayFact> facts}) all =
        ref.watch(dayFactsProvider).search(query);
    final Set<String> seen = <String>{};
    return (
      days: <GreatDay>[
        for (final GreatDay day in all.days)
          if (!(day.end ?? day.start).isBefore(_today) && seen.add(day.series))
            day,
      ],
      facts: all.facts,
    );
  }
}

/// A person, a first or a world day, with when it is or was.
class _FactCard extends ConsumerWidget {
  const _FactCard(this.fact);

  final DayFact fact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime? day = fact.day;
    if (day == null) return PersonCard(fact);
    final DateTime today = ref.watch(todayProvider);
    // What comes every year is looked at on its next day.
    final DateTime opened = fact.year != null
        ? day
        : DateTime(today.year, day.month, day.day).isBefore(today)
            ? DateTime(today.year + 1, day.month, day.day)
            : DateTime(today.year, day.month, day.day);
    return PersonCard(
      fact,
      day: day,
      withYear: fact.kind == FactKind.history,
      onTap: () => openSky(context, day: opened),
    );
  }
}

/// A habit among the results, as wide as a reminder.
class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.emoji,
    required this.color,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final String emoji;
  final int color;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Semantics(
          container: true,
          button: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: <Widget>[
                      PictureTile(emoji, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            RowName(title,
                                maxLines: isTight(context) ? null : 2),
                            Text(text,
                                style: quietText(context, 14,
                                    height: 1.35,
                                    color: LookStyle.of(context).dim)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// A folder among the results.
class _FolderRow extends StatelessWidget {
  const _FolderRow({required this.folder, required this.onTap});

  final FolderSummary folder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FolderButton(
            label: folder.spoken,
            onTap: onTap,
            child: LookRow(
              leading: FolderPicture(folder.folder),
              title: folder.folder.name,
              // As the other results.
              titleStyle: quietText(context, 17,
                  weight: FontWeight.w600, height: 1.25),
              subtitle: folder.details,
              sign: const Icon(Icons.chevron_right_rounded),
              onTap: onTap,
            ),
          ),
        ),
      );
}
