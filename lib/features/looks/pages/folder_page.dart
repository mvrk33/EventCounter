import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/care_suggestions.dart';
import '../../care/providers/care_provider.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/folder_index.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folder_offers_provider.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../../folders/providers/folders_provider.dart';
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'care_form_page.dart';
import 'care_page.dart';
import 'care_parts.dart';
import 'care_views.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'folder_events_sheet.dart';
import 'folder_form_page.dart';
import 'folder_order_page.dart';
import 'folder_texts.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// What is in a folder, and all that can be done with it.
class FolderPage extends ConsumerStatefulWidget {
  const FolderPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<FolderPage> createState() => _FolderPageState();
}

class _FolderPageState extends ConsumerState<FolderPage> {
  /// The categories that were just turned off, to turn the same ones on again.
  List<String> _turnedOff = const <String>[];

  void _open(Widget page, {String? name}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          settings: RouteSettings(name: name), builder: (_) => page));

  /// The categories that the switch is about, without those that another folder
  /// has. Empty if there is nothing to switch.
  List<String> _categories(Folder folder, FolderIndex index) {
    final List<String> wanted = folder.categories.isNotEmpty
        ? folder.categories
        : _turnedOff.isNotEmpty
            ? _turnedOff
            : folder.kind.categories;
    return <String>[
      for (final String category in wanted)
        if (<String?>[null, folder.id]
            .contains(index.collectorOf(category)?.id))
          category,
    ];
  }

  void _collect(Folder folder, List<String> categories, {required bool on}) {
    if (!on) _turnedOff = folder.categories;
    ref
        .read(foldersProvider.notifier)
        .editFolder(folder.id, categories: on ? categories : const <String>[]);
  }

  Future<void> _delete(Folder folder) async {
    final FoldersNotifier folders = ref.read(foldersProvider.notifier);
    final RefusedFolderOffers refused =
        ref.read(refusedFolderOffersProvider.notifier);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // Those the question is about, whatever a sync brings meanwhile.
    final List<String> events = <String>[
      for (final DatedEvent item in ref.read(folderContentsProvider(folder.id)))
        item.event.id,
    ];
    final List<String> tasks = <String>[
      for (final DatedCare item in ref.read(careOfFolderProvider(folder.id)))
        item.task.id,
    ];
    final bool? withContents = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteDialog(
          folder: folder, events: events.length, tasks: tasks.length),
    );
    if (withContents == null || !mounted) return;
    final Future<dynamic>? closed = ModalRoute.of(context)?.completed;
    Navigator.of(context).pop();
    // Not while the page can still be seen: it would say that the folder is
    // gone.
    await closed;
    final String kept;
    if (withContents) {
      final (events: int deleted, tasks: int deletedTasks) =
          await folders.deleteFolderWithContents(folder.id,
              events: events, tasks: tasks);
      kept = deleted + deletedTasks == 0
          ? 'was deleted.'
          : 'and ${_contents(deleted, deletedTasks)} were deleted.';
    } else {
      await folders.deleteFolder(folder.id);
      kept = switch (events.length + tasks.length) {
        0 => 'was deleted.',
        1 => 'was deleted. Its ${_noun(events.length)} is still there.',
        _ => 'was deleted. Its ${_contents(events.length, tasks.length)} are '
            'still there.',
      };
    }
    // Whoever has just deleted it does not want to be asked for it again.
    if (folder.kind != FolderKind.own) await refused.refuse(folder.kind);
    messenger.showSnackBar(
        SnackBar(content: Text('The folder ${folder.name} $kept')));
  }

  @override
  Widget build(BuildContext context) {
    final LookViews views = ref.watch(lookViewsProvider);
    final FolderSummary? summary = ref
        .watch(folderSummariesProvider)
        .where((FolderSummary f) => f.folder.id == widget.id)
        .firstOrNull;
    if (summary == null) {
      // Deleted meanwhile, for example on another device.
      return Scaffold(
        appBar: const LookBar(),
        body: const Center(child: Text('This folder is no longer here.')),
      );
    }
    final Folder folder = summary.folder;
    final LookStyle style = LookStyle.of(context);
    final Color color = views.pageColor(context, LookPage.folder);
    final Color? barColor = views.barColor(context);
    final List<EventGroup> groups = ref.watch(folderGroupsProvider(widget.id));
    final List<DatedCare> care = ref.watch(careOfFolderProvider(widget.id));
    final bool isOne = ref.watch(
        foldersProvider.select((List<Folder> folders) => folders.length < 2));
    final List<String> categories = folder.canEdit
        ? _categories(folder, ref.watch(folderIndexProvider))
        : const <String>[];
    void chooseEvents() => showFolderEvents(context, folder.id);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(barColor ?? color),
      child: Scaffold(
        backgroundColor: color,
        body: StatusBarStrip(
          color: barColor,
          child: CustomScrollView(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: views.folderHeader(
                  context,
                  summary,
                  back: const BackButton(),
                  actions: <Widget>[
                    if (folder.canEdit)
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () =>
                            _open(FolderFormPage(existing: folder)),
                      ),
                    PopupMenuButton<void>(
                      tooltip: 'More',
                      itemBuilder: (_) => <PopupMenuEntry<void>>[
                        PopupMenuItem<void>(
                          onTap: chooseEvents,
                          child: const Text('Add or remove events'),
                        ),
                        if (!isOne)
                          PopupMenuItem<void>(
                            onTap: () => _open(const FolderOrderPage()),
                            child: const Text('Change the order'),
                          ),
                        PopupMenuItem<void>(
                          onTap: () => _delete(folder),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (summary.isEmpty) const SliverToBoxAdapter(child: _Nothing()),
              if (care.isNotEmpty)
                SliverSafeArea(
                  top: false,
                  bottom: false,
                  sliver: SliverMainAxisGroup(slivers: <Widget>[
                    SliverToBoxAdapter(
                      child: CareHeading('Reminders',
                          count: care.length, place: CarePlace.folder),
                    ),
                    if (ref.watch(careCardsProvider(CarePlace.folder)))
                      CareCards(items: care)
                    else
                      LookCardList(
                        itemCount: care.length,
                        itemBuilder: (_, int i) => CareRow(
                          care[i],
                          // One that is held stays the same if another is done.
                          key: ValueKey<String>(care[i].task.id),
                          onOpen: () => _open(CarePage(id: care[i].task.id)),
                        ),
                      ),
                  ]),
                ),
              // Beside the camera when the phone is turned. The header draws up
              // to the edge.
              SliverSafeArea(
                top: false,
                bottom: false,
                sliver: SliverMainAxisGroup(
                  slivers: views.eventGroups(
                    context,
                    <EventGroup>[
                      for (final EventGroup group in groups)
                        // Nothing else to tell them from.
                        groups.length == 1 && group.title == 'Coming up'
                            ? (title: 'Events', events: group.events)
                            : group,
                    ],
                    // Rows with their number, below the cards of the reminders.
                    switch (ref.watch(lookLayoutProvider)) {
                      LookLayout.cards when care.isNotEmpty => LookLayout.list,
                      final LookLayout layout => layout,
                    },
                    (EventModel event) => _open(EventPage(id: event.id),
                        name: EventPage.routeOf(event.id)),
                  ),
                ),
              ),
              SliverSafeArea(
                top: false,
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 10),
                    child: LookSection(
                      isLast: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (!folder.canEdit)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text('A newer version of the app has '
                                  'changed this folder. Update the app to '
                                  'edit it.'),
                            ),
                          if (categories.isNotEmpty)
                            _CollectRow(
                              categories: categories,
                              isOn: folder.categories.isNotEmpty,
                              onChanged: (bool on) =>
                                  _collect(folder, categories, on: on),
                            ),
                          LookRow(
                            title: 'Add or remove events',
                            subtitle: 'Choose from all your events',
                            sign: const Icon(Icons.chevron_right_rounded),
                            onTap: chooseEvents,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: ColoredBox(
          color: style.ground,
          child: LookBottomBar(
            child: _AddButtons(
              isForCare: care.isNotEmpty || CareSuggestion.fits(folder),
              onReminder: () => _open(CareFormPage(folder: folder)),
              onEvent: () => _open(EventFormPage(folder: folder)),
            ),
          ),
        ),
      ),
    );
  }
}

/// "event" or "reminder", for the only thing in a folder.
String _noun(int events) => events > 0 ? 'event' : 'reminder';

/// "3 reminders and 1 event".
String _contents(int events, int tasks) => joined(<String>[
      if (tasks > 0) DateHelpers.plural(tasks, 'reminder'),
      if (events > 0) DateHelpers.plural(events, 'event'),
    ]);

/// Adds a reminder or an event. What such a folder is mostly for is stronger.
class _AddButtons extends StatelessWidget {
  const _AddButtons({
    required this.isForCare,
    required this.onReminder,
    required this.onEvent,
  });

  final bool isForCare;
  final VoidCallback onReminder;
  final VoidCallback onEvent;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, String spoken, VoidCallback onPressed,
        {required bool isStrong}) {
      const Icon icon = Icon(Icons.add_rounded);
      final Widget text = Text(label, semanticsLabel: spoken);
      const EdgeInsets padding = EdgeInsets.symmetric(horizontal: 10);
      const Size size = Size(48, 54);
      return isStrong
          ? FilledButton.icon(
              style:
                  FilledButton.styleFrom(padding: padding, minimumSize: size),
              onPressed: onPressed,
              icon: icon,
              label: text)
          : OutlinedButton.icon(
              style:
                  OutlinedButton.styleFrom(padding: padding, minimumSize: size),
              onPressed: onPressed,
              icon: icon,
              label: text);
    }

    final List<Widget> buttons = <Widget>[
      button('Reminder', 'Add a reminder', onReminder, isStrong: isForCare),
      button('Event', 'Add an event', onEvent, isStrong: !isForCare),
    ];
    return isTight(context)
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: buttons,
          )
        : Row(
            spacing: 10,
            children: <Widget>[
              for (final Widget button in buttons) Expanded(child: button),
            ],
          );
  }
}

/// Whether the events of [categories] are in the folder without being put there.
class _CollectRow extends StatelessWidget {
  const _CollectRow({
    required this.categories,
    required this.isOn,
    required this.onChanged,
  });

  final List<String> categories;
  final bool isOn;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => LookRow(
        title: '${categoryEvents(categories)} go in here by themselves',
        subtitle: isOn
            ? '${categories.length == 1 ? 'Category' : 'Categories'} '
                '${joined(categories)}'
            : 'Only what you put in here',
        trailing: <Widget>[Switch(value: isOn, onChanged: onChanged)],
        onTap: () => onChanged(!isOn),
      );
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 8),
        child: Column(
          spacing: 8,
          children: <Widget>[
            Text('Nothing in here yet',
                textAlign: TextAlign.center,
                style: style.heading(
                    textStyle: TextStyle(
                        fontSize: 21, height: 1.25, color: style.ink))),
            Text('Add something to do again and again, or an event.',
                textAlign: TextAlign.center,
                style: style.body(
                    textStyle: TextStyle(
                        fontSize: 16, height: 1.35, color: style.dim))),
          ],
        ),
      ),
    );
  }
}

/// Asks what to delete. Gives back whether what is in it goes too, or null.
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog(
      {required this.folder, required this.events, required this.tasks});

  final Folder folder;
  final int events;
  final int tasks;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  bool _withContents = false;

  @override
  Widget build(BuildContext context) {
    final int events = widget.events;
    final int tasks = widget.tasks;
    final int count = events + tasks;
    return AlertDialog(
      title: Text('Delete the folder ${widget.folder.name}?'),
      scrollable: true,
      content: count == 0
          ? const Text('It is empty.')
          : RadioGroup<bool>(
              groupValue: _withContents,
              onChanged: (bool? value) => setState(() => _withContents = value!),
              child: LookTiles(
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    value: false,
                    title: Text('Only the folder. '
                        '${count == 1 ? 'Its ${_noun(events)} stays.' : tasks == 0 ? 'Its events stay.' : events == 0 ? 'Its reminders stay.' : 'What is in it stays.'}'),
                  ),
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    value: true,
                    title: Text('The folder and its '
                        '${count == 1 ? _noun(events) : _contents(events, tasks)}'),
                    // On a low screen, both answers should be seen at once.
                    subtitle: MediaQuery.sizeOf(context).height < 480
                        ? null
                        : const Text('This cannot be undone.'),
                  ),
                ],
              )),
            ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_withContents),
          style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}
