import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/services/event_actions.dart';
import '../../events/widgets/event_widget_dialog.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'look_home.dart';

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

class EventPage extends ConsumerWidget {
  const EventPage({super.key, required this.id});

  final String id;

  Future<void> _choose(BuildContext context, WidgetRef ref, EventModel event,
      String choice) async {
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    switch (choice) {
      case 'pin':
        await events.togglePinned(event);
      case 'share':
        await shareEvent(event);
      case 'delete':
        if (await confirmDelete(context, kind: 'event', title: event.title) &&
            context.mounted) {
          final Future<dynamic>? closed = ModalRoute.of(context)?.completed;
          Navigator.of(context).pop();
          // Not while the page can still be seen: it would say that the event
          // is gone.
          await closed;
          await events.deleteEvent(event.id);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookViews? views = ref.watch(lookProvider).views;
    // The count changes with the day.
    ref.watch(todayProvider);
    final EventModel? event = ref.watch(eventsProvider.select(
        (List<EventModel> all) =>
            all.where((EventModel e) => e.id == id).firstOrNull));
    if (views == null || event == null) {
      // Deleted meanwhile, for example on another device.
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This event is no longer here.')),
      );
    }
    final Color color = views.pageColor(context, LookPage.event, event: event);
    final List<String> items = event.checklist;
    final int done = items.where(event.checklistDone.contains).length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(color),
      child: Scaffold(
        backgroundColor: color,
        body: ListView(
          padding: EdgeInsets.zero,
          children: <Widget>[
            views.eventHeader(
              context,
              event,
              back: const BackButton(),
              actions: <Widget>[
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => EventFormPage(existing: event)),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (String choice) =>
                      _choose(context, ref, event, choice),
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'pin',
                      child: Text(event.isPinned ? 'Unpin' : 'Pin to the top'),
                    ),
                    const PopupMenuItem<String>(
                        value: 'share', child: Text('Share')),
                    const PopupMenuItem<String>(
                        value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            LookSection(
              title: 'Checklist',
              trailing: items.isEmpty ? null : '$done of ${items.length}',
              child: Column(
                children: <Widget>[
                  for (final String item in items)
                    LookCheckRow(
                      text: item,
                      done: event.checklistDone.contains(item),
                      onTap: () => ref
                          .read(eventsProvider.notifier)
                          .toggleChecklistItem(event, item),
                    ),
                  _AddItem(event: event),
                ],
              ),
            ),
            if (event.notes.isNotEmpty)
              LookSection(title: 'Notes', child: Text(event.notes)),
            LookSection(
              title: 'Reminders',
              child: Text(<String>[
                reminderText(event.reminderDays),
                if (event.recurrence != EventRecurrence.once)
                  'Repeats ${event.recurrence.label.toLowerCase()}',
                if (event.liveNotification) 'Shown in your notifications',
              ].join('\n')),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 4, 20, 20 + MediaQuery.paddingOf(context).bottom),
              child: FilledButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => EventWidgetDialog(event: event),
                ),
                icon: const Icon(Icons.add_to_home_screen_rounded),
                label: const Text('Put on home screen'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A titled part of a page, on a card of the look.
class LookSection extends StatelessWidget {
  const LookSection({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final String? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: style.cardBox,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(title,
                    style: style.heading(
                        textStyle: TextStyle(fontSize: 18, color: style.ink))),
              ),
              if (trailing != null)
                Text(trailing!,
                    style: text.bodyMedium?.copyWith(color: style.dim)),
            ],
          ),
          const SizedBox(height: 6),
          DefaultTextStyle.merge(
            style: text.bodyLarge?.copyWith(height: 1.4),
            child: child,
          ),
        ],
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
            icon: const Icon(Icons.add_rounded),
            onPressed: _add,
          ),
        ),
      ),
    );
  }
}
