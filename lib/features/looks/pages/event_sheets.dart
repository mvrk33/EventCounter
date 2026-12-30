import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../../events/widgets/custom_day_dialog.dart';
import '../../notifications/notifications_allowed.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'event_form_page.dart' show LookChoice;
import 'event_page.dart' show LookCheckRow, NotificationsOff, reminderText;
import 'event_parts.dart' show CardHeading;
import 'milestone_parts.dart';

/// A part of the page of an event with all there is, to be read and changed. It
/// scrolls, and stays above the keyboard.
Future<void> showEventSheet(BuildContext context,
        {required String title,
        String? text,
        required List<Widget> Function(BuildContext context) children}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: LookStyle.of(context).ground,
      builder: (BuildContext context) => Padding(
        padding: MediaQuery.viewInsetsOf(context),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, 16 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(title,
                    style: quietText(context, 21.5,
                        weight: FontWeight.w700, height: 1.3)),
              ),
              if (text != null)
                Text(text,
                    style: quietText(context, 15,
                        height: 1.4, color: LookStyle.of(context).dim)),
              const SizedBox(height: 12),
              ...children(context),
            ],
          ),
        ),
      ),
    );

/// The event with this [id] as it is now. Null if it was deleted meanwhile.
EventModel? _watch(WidgetRef ref, String id) => ref.watch(eventsProvider.select(
    (List<EventModel> all) =>
        all.where((EventModel e) => e.id == id).firstOrNull));

Future<void> showNotesSheet(BuildContext context, String id) =>
    showEventSheet(context,
        title: 'Notes', children: (_) => <Widget>[_Notes(id: id)]);

/// The whole text, which is saved when the sheet closes, however that happens.
class _Notes extends ConsumerStatefulWidget {
  const _Notes({required this.id});

  final String id;

  @override
  ConsumerState<_Notes> createState() => _NotesState();
}

class _NotesState extends ConsumerState<_Notes> {
  late final EventModel? _before = ref
      .read(eventsProvider)
      .where((EventModel e) => e.id == widget.id)
      .firstOrNull;
  late final TextEditingController _text =
      TextEditingController(text: _before?.notes);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final EventModel? before = _before;
    final String notes = _text.text.trim();
    if (before == null ||
        notes == before.notes.trim() ||
        !ref.read(eventsProvider).any((EventModel e) => e.id == before.id)) {
      return;
    }
    ref
        .read(eventsProvider.notifier)
        .saveEdits(before, before.copyWith(notes: notes));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        onPopInvokedWithResult: (bool didPop, _) {
          if (didPop) _save();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: <Widget>[
            TextField(
              controller: _text,
              autofocus: _text.text.isEmpty,
              minLines: 5,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  hintText: 'What to remember', hintMaxLines: 3),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
}

Future<void> showRemindSheet(BuildContext context, String id) =>
    showEventSheet(context,
        title: 'Remind me', children: (_) => <Widget>[_Remind(id: id)]);

/// The milestones ahead that there are reminders for, the soonest first.
List<Milestone> remindedMilestones(EventModel event, DateTime now) =>
    <Milestone>[
      for (final EventModel one in milestonesToRemind(<EventModel>[event], now))
        if (!one.date.isBefore(DateHelpers.normalizeDay(now)))
          if (milestoneOf(event, milestoneLabel(one)!)
              case final Milestone found)
            found,
    ]..sort((Milestone a, Milestone b) => a.day.compareTo(b.day));

/// When the event reminds. Every tap is saved at once.
class _Remind extends ConsumerStatefulWidget {
  const _Remind({required this.id});

  final String id;

  @override
  ConsumerState<_Remind> createState() => _RemindState();
}

class _RemindState extends ConsumerState<_Remind> {
  static const List<int> _usual = <int>[0, 1, 3, 7, 14, 30];

  /// On offer besides [_usual], whether they are chosen or not.
  final Set<int> _own = <int>{};

  void _save(EventModel event, List<int> days) => ref
      .read(eventsProvider.notifier)
      .saveEdits(event, event.copyWith(reminderDays: days..sort()));

  Future<void> _pick(EventModel event) async {
    final int? day = await showCustomDayDialog(context);
    if (day == null || !mounted) return;
    setState(() => _own.add(day));
    _save(event, <int>{...event.reminderDays, day}.toList());
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(eventsProvider);
    final EventModel? event = _watch(ref, widget.id);
    if (event == null) return const SizedBox.shrink();
    _own.addAll(event.reminderDays);
    final EventCount count = EventCount.of(event);
    final bool isOver = count.isPast &&
        !count.isToday &&
        event.recurrence == EventRecurrence.once;
    final DateTime now = DateTime.now();
    final List<Milestone> reminded = remindedMilestones(event, now);
    final List<Milestone> ahead = <Milestone>[
      ...timelineOf(event, now, before: 0),
    ];
    // Also one that is far away, if it was chosen on its own page.
    for (final Milestone one in reminded) {
      if (!ahead.any((Milestone m) => m.label == one.label)) ahead.add(one);
    }
    final List<int> days = <int>{..._usual, ..._own}.toList()..sort();
    final bool hasDays = event.reminderDays.isNotEmpty && !isOver;
    final bool areOn = ref.watch(notificationsOnProvider);
    final bool milestonesOn = areOn && ref.watch(milestoneRemindersOnProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(<String>[
          if (!hasDays && reminded.isNotEmpty)
            'On the day of a milestone, at 9:00'
          // The days are still set, but nothing comes.
          else if (isOver && event.reminderDays.isNotEmpty)
            'None, as the day is over'
          else
            reminderText(event.reminderDays),
          if (event.recurrence != EventRecurrence.once)
            'Repeats ${event.recurrence.label.toLowerCase()}',
        ].join('\n')),
        if (hasDays)
          const EventRemindersOff()
        else if (event.liveNotification)
          const AllNotificationsOff(),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
          for (final int day in days)
            LookChoice(
              label: day == 0
                  ? 'On the day'
                  : '${DateHelpers.plural(day, 'day')} before',
              selected: event.reminderDays.contains(day),
              onTap: () => _save(event, <int>[
                for (final int other in event.reminderDays)
                  if (other != day) other,
                if (!event.reminderDays.contains(day)) day,
              ]),
            ),
          LookChoice(
              label: 'Other', selected: false, onTap: () => _pick(event)),
        ]),
        if (ahead.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          CardHeading(isLoss(event) ? 'Years' : 'Milestones',
              note: 'On the day, at 9:00'),
          const SizedBox(height: 4),
          // Said above already if everything is off.
          if (!milestonesOn && (areOn || !hasDays))
            _MilestonesOff(areAllOff: !areOn),
          for (final Milestone milestone in ahead)
            _MilestoneReminder(
                event: event, milestone: milestone, isOn: milestonesOn),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Keep in my notifications'),
          subtitle: const Text(
              'Date and progress. On the day itself, what is next'),
          value: event.liveNotification,
          onChanged: (bool on) => ref
              .read(eventsProvider.notifier)
              .saveEdits(event, event.copyWith(liveNotification: on)),
        ),
        if (event.liveNotification || hasDays || reminded.isNotEmpty)
          const NotificationsOff(),
      ],
    );
  }
}

/// Says why no milestone reminds, as the user has switched that off in the
/// settings.
class _MilestonesOff extends ConsumerWidget {
  const _MilestonesOff({required this.areAllOff});

  final bool areAllOff;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: <Widget>[
            Text(areAllOff
                ? 'All notifications of the app are off on this phone.'
                : 'Reminders of milestones are off on this phone.'),
            OutlinedButton(
              onPressed: () async {
                // The sheet may be closed meanwhile.
                final PhoneSwitch all =
                    ref.read(notificationsOnProvider.notifier);
                await ref
                    .read(milestoneRemindersOnProvider.notifier)
                    .set(true);
                await all.set(true);
              },
              child: const Text('Turn them on'),
            ),
          ],
        ),
      );
}

/// Whether to be reminded of [milestone] too. Not a choice for one that is the
/// day of the event itself, whose reminders are for it.
class _MilestoneReminder extends ConsumerWidget {
  const _MilestoneReminder(
      {required this.event, required this.milestone, required this.isOn});

  /// Whether this phone reminds of milestones at all.
  final bool isOn;

  final EventModel event;
  final Milestone milestone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Text title = Text(milestoneText(milestone.label));
    final Text day = Text(nearDate(milestone.day, 'EEEE d MMMM'));
    return isOwnDay(event, milestone) && event.reminderDays.isNotEmpty
        ? MergeSemantics(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: title,
              subtitle: day,
              trailing: Text('with the event',
                  style: quietText(context, 14,
                      color: LookStyle.of(context).dim)),
            ),
          )
        : SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: title,
            subtitle: day,
            value: isOn && remindsOfMilestone(event, milestone),
            onChanged: !isOn
                ? null
                : (bool on) => ref
                    .read(eventsProvider.notifier)
                    .setMilestoneReminder(event.id, milestone, on),
          );
  }
}

/// [adds] if the user wants to write a new item.
Future<void> showChecklistSheet(BuildContext context, String id,
        {List<String> offered = const <String>[], bool adds = false}) =>
    showEventSheet(context,
        title: 'Checklist',
        children: (_) =>
            <Widget>[_Checklist(id: id, offered: offered, adds: adds)]);

class _Checklist extends ConsumerWidget {
  const _Checklist(
      {required this.id, required this.offered, required this.adds});

  final String id;
  final List<String> offered;
  final bool adds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EventModel? event = _watch(ref, id);
    if (event == null) return const SizedBox.shrink();
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    final LookStyle style = LookStyle.of(context);
    final List<String> more = <String>[
      for (final String item in offered)
        if (!event.checklist.contains(item)) item,
    ];
    return DecoratedBox(
      decoration: style.boxOf(20),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final String item in event.checklist)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: LookCheckRow(
                        text: item,
                        done: event.checklistDone.contains(item),
                        onTap: () => events.toggleChecklistItem(event, item),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove $item',
                      icon: Icon(Icons.close_rounded,
                          size: 20, color: style.dim),
                      onPressed: () {
                        final List<String> left = event.checklist.toList()
                          ..remove(item);
                        events.saveEdits(
                            event,
                            event.copyWith(
                              checklist: left,
                              // Or it would be done already if it is added
                              // again.
                              checklistDone: event.checklistDone
                                  .where(left.contains)
                                  .toList(),
                            ));
                      },
                    ),
                  ],
                ),
              if (more.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8)),
                  onPressed: () => events.addChecklistItems(event, more),
                  icon: const Icon(Icons.playlist_add_rounded),
                  label: Text('Add ${more.join(', ')}'),
                ),
              _AddItem(event: event, adds: adds),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddItem extends ConsumerStatefulWidget {
  const _AddItem({required this.event, required this.adds});

  final EventModel event;
  final bool adds;

  @override
  ConsumerState<_AddItem> createState() => _AddItemState();
}

class _AddItemState extends ConsumerState<_AddItem> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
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
  Widget build(BuildContext context) => PopScope(
        // What is still in the field when the sheet closes is added as well.
        onPopInvokedWithResult: (bool didPop, _) {
          if (didPop) _add();
        },
        child: TextField(
          controller: _text,
          focusNode: _focus,
          autofocus: widget.adds,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) {
            _add();
            // For the next one.
            _focus.requestFocus();
          },
          decoration: InputDecoration(
            hintText: 'Add an item',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            suffixIcon: IconButton(
              tooltip: 'Add',
              icon: const Icon(Icons.add_rounded),
              onPressed: _add,
            ),
          ),
        ),
      );
}
