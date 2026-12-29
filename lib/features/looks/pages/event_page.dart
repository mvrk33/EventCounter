import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../events/models/event_model.dart';
import '../../events/models/suggestion_result.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/services/event_actions.dart';
import '../../events/utils/milestones.dart';
import '../../events/utils/suggestion_engine.dart';
import '../../events/widgets/event_widget_dialog.dart';
import '../../folders/models/folder.dart';
import '../../money/money_section.dart';
import '../../folders/providers/folders_provider.dart';
import '../../notifications/notification_service.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'folder_page.dart';
import 'look_parts.dart';

/// "On the day and 1 day before, at 9:00".
String reminderText(List<int> days) {
  if (days.isEmpty) return 'No reminders';
  final List<int> sorted = days.toSet().toList()..sort();
  final List<String> parts = <String>[
    for (final int day in sorted)
      day == 0 ? 'on the day' : '${DateHelpers.plural(day, 'day')} before',
  ];
  final String text = parts.length == 1
      ? parts.single
      : '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
  return '${text[0].toUpperCase()}${text.substring(1)}, at 9:00';
}

/// "2 h 30 min", or null if there is nothing to say.
String? durationText(Duration? duration) {
  final int minutes = duration?.inMinutes ?? 0;
  if (minutes <= 0) return null;
  return <String>[
    if (minutes >= 60) '${minutes ~/ 60} h',
    if (minutes % 60 > 0) '${minutes % 60} min',
  ].join(' ');
}

/// "High energy", or null for the neutral mood.
String? moodText(String? mood) => switch (mood) {
      null || '' || 'Neutral' => null,
      'High Energy' => 'High energy',
      'Low Energy' => 'Low energy',
      _ => mood,
    };

class EventPage extends ConsumerWidget {
  const EventPage({super.key, required this.id, this.openedAs});

  final String id;

  /// The ID of the [milestoneEvent] that was tapped, if it was one.
  final String? openedAs;

  /// The name of its route, so that a tap on a widget does not open the page
  /// a second time.
  static String routeOf(String id) => 'event/$id';

  Future<void> _delete(
      BuildContext context, WidgetRef ref, EventModel event) async {
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    if (await confirmDelete(context, kind: 'event', title: event.title) &&
        context.mounted) {
      final Future<dynamic>? closed = ModalRoute.of(context)?.completed;
      Navigator.of(context).pop();
      // Not while the page can still be seen: it would say that the event is
      // gone.
      await closed;
      await events.deleteEvent(event.id);
    }
  }

  void _edit(BuildContext context, EventModel event,
          {bool opensNotes = false}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) =>
              EventFormPage(existing: event, opensNotes: opensNotes)));

  /// For buttons in line with the text of a section.
  static final ButtonStyle _inLine =
      TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 8));

  /// What the rest of the page does not say, without what says nothing.
  List<(String, String)> _details(EventModel event) {
    final String? exact = EventCount.exactly(event);
    final String? duration = durationText(event.duration);
    final String? mood = moodText(event.mood);
    return <(String, String)>[
      if (exact != null) ('Exactly', exact),
      if (DateHelpers.shownUnit(event) != EventCountUnit.days)
        (
          'In days',
          DateHelpers.plural(
              DateHelpers.eventCountValue(event, unit: EventCountUnit.days)
                  .abs(),
              'day')
        ),
      // The header shows the first date of these.
      if (event.recurrence != EventRecurrence.once &&
          !DateHelpers.isCountingDown(event) &&
          !DateHelpers.sameDay(event.date, DateTime.now()))
        (
          'Next',
          // The lists count down to it.
          switch (aheadOf(event, DateHelpers.normalizeDay(DateTime.now()))!) {
            final EventModel ahead => event.isToday
                ? 'Today'
                : '${longDate(eventDate(ahead))}, '
                    '${EventCount.of(ahead).sentence}',
          }
        ),
      if (event.category != 'Other') ('Category', event.category),
      if (duration != null) ('Duration', duration),
      if (event.requiresTravel) ('Travel', 'Needed'),
      if (mood != null) ('Mood', mood),
      ('Created', longDate(event.createdAt)),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookViews views = ref.watch(lookViewsProvider);
    // The count changes with the day.
    ref.watch(todayProvider);
    final EventModel? event = ref.watch(eventsProvider.select(
        (List<EventModel> all) =>
            all.where((EventModel e) => e.id == id).firstOrNull));
    if (event == null) {
      // Deleted meanwhile, for example on another device.
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This event is no longer here.')),
      );
    }
    final Color color = views.pageColor(context, LookPage.event, event: event);
    final Color? barColor = views.barColor(context, event: event);
    final List<String> items = event.checklist;
    final int done = items.where(event.checklistDone.contains).length;
    final EventCount count = EventCount.of(event);
    final Folder? folder = ref.watch(folderOfProvider(event.id));
    final List<Milestone> milestones = milestonesOf(
        event, DateHelpers.normalizeDay(DateTime.now()),
        count: 3);
    // Nothing is left to prepare for what is over and does not come back.
    final bool isOver = count.isPast &&
        !count.isToday &&
        event.recurrence == EventRecurrence.once;
    final SuggestionResult? s =
        items.isEmpty && !isOver ? SuggestionEngine.analyze(event.title) : null;
    // The offer stays on the page, so "Strip the paint" must not be a trip.
    final List<String> offered =
        s != null && s.isWholeWord ? s.suggestedChecklist : const <String>[];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(barColor ?? color),
      child: Scaffold(
        backgroundColor: color,
        body: StatusBarStrip(
            color: barColor,
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                views.eventHeader(
                  context,
                  event,
                  back: const BackButton(),
                  actions: <Widget>[
                    IconButton(
                      tooltip: event.isPinned ? 'Unpin' : 'Pin to the top',
                      icon: Icon(event.isPinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined),
                      onPressed: () =>
                          ref.read(eventsProvider.notifier).togglePinned(event),
                    ),
                    IconButton(
                      tooltip: 'Share',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => shareEvent(event),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _edit(context, event),
                    ),
                    PopupMenuButton<void>(
                      tooltip: 'More',
                      itemBuilder: (_) => <PopupMenuEntry<void>>[
                        PopupMenuItem<void>(
                          onTap: () => _delete(context, ref, event),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
                // The colour of the header goes on to the edges, beside the camera.
                SafeArea(
                  top: false,
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      LookSection(
                        title: 'Checklist',
                        trailing:
                            items.isEmpty ? null : '$done of ${items.length}',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            for (final String item in items)
                              LookCheckRow(
                                text: item,
                                done: event.checklistDone.contains(item),
                                onTap: () => ref
                                    .read(eventsProvider.notifier)
                                    .toggleChecklistItem(event, item),
                              ),
                            if (offered.isNotEmpty)
                              TextButton.icon(
                                style: _inLine,
                                onPressed: () => ref
                                    .read(eventsProvider.notifier)
                                    .addChecklistItems(event, offered),
                                icon: const Icon(Icons.playlist_add_rounded),
                                label: Text('Add ${offered.join(', ')}'),
                              ),
                            _AddItem(event: event),
                          ],
                        ),
                      ),
                      LookSection(
                        title: 'Notes',
                        child: event.notes.isNotEmpty
                            ? Text(event.notes)
                            : Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton.icon(
                                  style: _inLine,
                                  onPressed: () =>
                                      _edit(context, event, opensNotes: true),
                                  icon: const Icon(Icons.notes_rounded),
                                  label: const Text('Add notes'),
                                ),
                              ),
                      ),
                      if (milestones.isNotEmpty)
                        LookSection(
                          title: 'Milestones',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              for (final Milestone milestone in milestones)
                                LookDetail(
                                  label: milestone.label,
                                  value: DateHelpers.sameDay(
                                          milestone.day, DateTime.now())
                                      ? 'Today'
                                      : longDate(milestone.day),
                                ),
                            ],
                          ),
                        ),
                      if (lacksFirstDay(event, DateTime.now()))
                        LookSection(
                          title: 'Milestones',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Text(firstDayHint),
                              TextButton.icon(
                                style: _inLine,
                                onPressed: () => _edit(context, event),
                                icon: const Icon(Icons.edit_calendar_outlined),
                                label: const Text('Change the date'),
                              ),
                            ],
                          ),
                        ),
                      MoneySection(event: event, isOver: isOver, openedAs: openedAs),
                      LookSection(
                        title: 'Details',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (final (String label, String value)
                                in _details(event))
                              LookDetail(label: label, value: value),
                            if (folder != null) FolderDetail(folder: folder),
                          ],
                        ),
                      ),
                      LookSection(
                        title: 'Reminders',
                        isLast: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(<String>[
                              // The days are still set, but nothing comes.
                              if (isOver && event.reminderDays.isNotEmpty)
                                milestones.isEmpty
                                    ? 'None, as the day is over'
                                    : 'On the day of a milestone, at 9:00'
                              else
                                reminderText(event.reminderDays),
                              if (event.recurrence != EventRecurrence.once)
                                'Repeats ${event.recurrence.label.toLowerCase()}',
                              if (event.liveNotification)
                                'Shown in your notifications',
                            ].join('\n')),
                            if (event.liveNotification ||
                                (event.reminderDays.isNotEmpty &&
                                    (!isOver || milestones.isNotEmpty)))
                              const NotificationsOff(),
                          ],
                        ),
                      ),
                      LookWidth(
                          child: Padding(
                        padding: EdgeInsets.fromLTRB(24, 4, 24,
                            20 + MediaQuery.paddingOf(context).bottom),
                        child: FilledButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => EventWidgetDialog(event: event),
                          ),
                          icon: const Icon(Icons.add_to_home_screen_rounded),
                          label: const Text('Put on home screen'),
                        ),
                      )),
                    ],
                  ),
                ),
              ],
            )),
      ),
    );
  }
}

/// Says that the phone keeps the reminders back, if that is so.
class NotificationsOff extends ConsumerStatefulWidget {
  const NotificationsOff({super.key});

  @override
  ConsumerState<NotificationsOff> createState() => _NotificationsOffState();
}

class _NotificationsOffState extends ConsumerState<NotificationsOff> {
  bool _isOff = false;

  /// They can be turned on in the settings of the phone meanwhile.
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final bool isAllowed = await ref
          .read(notificationServiceProvider)
          .hasNotificationPermission();
      if (mounted) setState(() => _isOff = !isAllowed);
    } catch (e) {
      // Nothing is said about what is not known.
      debugPrint('Checking the notification permission failed: $e');
    }
  }

  Future<void> _turnOn() async {
    // The page may be closed while the phone asks.
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    try {
      if (await ref.read(notificationServiceProvider).requestPermissions()) {
        await events.refreshReminders();
      }
    } catch (e) {
      debugPrint('Asking for notifications failed: $e');
    }
    if (mounted) await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isOff) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.notifications_off_outlined),
              SizedBox(width: 10),
              Expanded(child: Text('Notifications are off on this phone.')),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _turnOn,
            child: const Text('Turn on notifications'),
          ),
        ],
      ),
    );
  }
}

/// A titled part of a page, on a card of the look or above its line.
class LookSection extends StatelessWidget {
  const LookSection({
    super.key,
    this.title,
    required this.child,
    this.trailing,
    this.isLast = false,
  });

  /// Null for a single row that says it all.
  final String? title;
  final String? trailing;
  final Widget child;

  /// Without a line below it, in a look that has lines instead of cards.
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final bool isCard = style.box == null;
    return LookWidth(
        // Or a screen reader would read loose words of one part with another.
        child: Semantics(
      container: true,
      child: Container(
        margin: EdgeInsets.fromLTRB(24, 0, 24, isCard ? 14 : 0),
        padding: switch ((isCard, title)) {
          (true, null) =>
            const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          (true, _) => const EdgeInsets.fromLTRB(16, 12, 16, 14),
          (false, null) => const EdgeInsets.symmetric(vertical: 9),
          (false, _) => const EdgeInsets.fromLTRB(0, 15, 0, 16),
        },
        decoration: isLast && !isCard ? null : style.cardBox,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (title case final String title) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title,
                          style: style.heading(
                              textStyle: TextStyle(
                                  fontSize: 18,
                                  height: isCard ? null : 1.25,
                                  color: style.ink))),
                    ),
                  ),
                  if (trailing != null)
                    Text(trailing!,
                        style: text.bodyMedium?.copyWith(color: style.dim)),
                ],
              ),
              SizedBox(height: isCard ? 6 : 8),
            ],
            DefaultTextStyle.merge(
              style: text.bodyLarge?.copyWith(height: 1.4),
              child: child,
            ),
          ],
        ),
      ),
    ));
  }
}

/// A row of the details, or two lines where the text is too large for one.
class LookDetail extends StatelessWidget {
  const LookDetail({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          children: <Widget>[
            Text(label, style: TextStyle(color: LookStyle.of(context).dim)),
            Text(value),
          ],
        ),
      ),
    );
  }
}

/// The folder the event is in, which can be opened from here.
class FolderDetail extends StatelessWidget {
  const FolderDetail({super.key, required this.folder});

  final Folder folder;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => FolderPage(id: folder.id))),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                spacing: 4,
                children: <Widget>[
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 16,
                      children: <Widget>[
                        Text('Folder', style: TextStyle(color: style.dim)),
                        Text('${folder.emoji} ${folder.name}',
                            style: TextStyle(color: style.link)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20, color: style.dim),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LookCheckRow extends StatelessWidget {
  const LookCheckRow({
    super.key,
    required this.text,
    required this.done,
    required this.onTap,
  });

  final String text;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Semantics(
      checked: done,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: <Widget>[
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: done ? style.done : null,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: done ? style.done : style.dim, width: 2),
                ),
                child: done
                    ? Icon(Icons.check_rounded, size: 18, color: style.onDone)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: done
                      ? TextStyle(
                          color: style.dim,
                          decoration: TextDecoration.lineThrough)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddItem extends ConsumerStatefulWidget {
  const _AddItem({required this.event});

  final EventModel event;

  @override
  ConsumerState<_AddItem> createState() => _AddItemState();
}

class _AddItemState extends ConsumerState<_AddItem>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _text = TextEditingController();

  /// The text stays when the page is scrolled.
  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    final String item = _text.text.trim();
    // Items are told apart by their text.
    if (item.isEmpty || widget.event.checklist.contains(item)) return;
    ref.read(eventsProvider.notifier).addChecklistItem(widget.event, item);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PopScope(
      // What is still in the field when the page is left is added as well.
      onPopInvokedWithResult: (bool didPop, _) {
        if (didPop) _add();
      },
      child: TextField(
        controller: _text,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (_) => _add(),
        decoration: InputDecoration(
          hintText: 'Add an item',
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          suffixIcon: IconButton(
            tooltip: 'Add',
            // Without a card, the sign ends near the end of the lines.
            padding: LookStyle.of(context).box == null
                ? null
                : const EdgeInsets.only(left: 24, right: 8),
            icon: const Icon(Icons.add_rounded),
            onPressed: _add,
          ),
        ),
      ),
    );
  }
}
