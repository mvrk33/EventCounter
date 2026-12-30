import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../care/care_status.dart';
import '../../care/care_words.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_reminders_provider.dart';
import '../../care/providers/care_provider.dart';
import '../../care/services/care_reminders.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../look_views.dart';
import '../views/event_row.dart';
import '../views/quiet_parts.dart';
import 'care_actions.dart';
import 'look_parts.dart';

/// For what is late, as text on the page.
Color lateColour(BuildContext context) => readableOn(
    LookStyle.of(context).ground, Theme.of(context).colorScheme.error,
    contrast: 4.5);

/// A reminder in a list: its name, when it is due and its rhythm, or the folder
/// it is in, and "Done". The same in every look.
class CareRow extends ConsumerWidget {
  const CareRow(
    this.item, {
    super.key,
    this.showsFolder = false,
    this.inToday,
    required this.onOpen,
  });

  final DatedCare item;

  /// On the page of the reminders, where the heading above says whether it is
  /// for today, and each says its folder or that it has none. Null elsewhere.
  final bool? inToday;

  /// Where not all are in the same one. It is said instead of the rhythm.
  final bool showsFolder;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CareTask task = item.task;
    final CareStatus status = item.status;
    final CareSlot? slot = status.slot;
    final LookStyle style = LookStyle.of(context);
    final DateTime now = DateTime.now();
    final CareClock clock = careClock(context);
    final String due = !task.isUnderstood
        ? 'Update the app to use this'
        : inToday == null
            ? careDue(status, now, clock)
            : careWhen(status, now, clock, inToday: inToday!);
    final String more = !showsFolder
        ? shortRhythm(task)
        : ref.watch(foldersProvider.select((List<Folder> all) =>
            all
                .where((Folder folder) => folder.id == task.folderId)
                .firstOrNull
                ?.name ??
            (inToday == null ? '' : 'No folder')));
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        RowName(task.title, maxLines: isTight(context) ? null : 2),
        Text.rich(
          TextSpan(
            text: due,
            style: status.isOpen
                ? quietText(context, 14,
                    weight: FontWeight.w700,
                    height: 1.35,
                    color: status.state == CareState.overdue
                        ? lateColour(context)
                        : style.ink)
                : null,
            children: <InlineSpan>[
              if (more.isNotEmpty)
                TextSpan(
                  text: due.isEmpty
                      ? more
                      : inToday == null
                          ? ' · $more'
                          : ', $more',
                  style:
                      quietText(context, 14, height: 1.35, color: style.dim),
                ),
            ],
          ),
          style: quietText(context, 14, height: 1.35, color: style.dim),
        ),
      ],
    );
    // One for another day would soon be ticked by mistake, which is bad for
    // medicine. Its own page can still do it early.
    final Widget? button = slot == null ||
            !(status.isOpen || DateHelpers.sameDay(slot.at, DateTime.now()))
        ? null
        : CareDoneButton(
            name: task.title,
            isOpen: status.isOpen,
            onPressed: () => tickCare(context, task, slot),
          );
    final bool tight = isTight(context);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      PictureTile(task.emoji, color: task.color),
                      const SizedBox(width: 12),
                      if (tight) const Spacer() else Expanded(child: words),
                      if (button != null) ...<Widget>[
                        const SizedBox(width: 10),
                        button,
                      ],
                    ],
                  ),
                  if (tight) words,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Strong for what is due, and quiet for what still has time.
class CareDoneButton extends StatelessWidget {
  const CareDoneButton({
    super.key,
    required this.name,
    required this.isOpen,
    this.side = 16,
    required this.onPressed,
  });

  /// Of the reminder, for screen readers.
  final String name;
  final bool isOpen;

  /// Left and right of the word.
  final double side;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // It looks lower than the 48 that can be tapped.
    final Size size = Size(36 + 2 * side, 40);
    final EdgeInsets padding = EdgeInsets.symmetric(horizontal: side);
    final TextStyle text = quietText(context, 15, weight: FontWeight.w700);
    final Widget label = Text('Done', semanticsLabel: 'Done: $name');
    return isOpen
        ? FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: size,
                padding: padding,
                textStyle: text,
                tapTargetSize: MaterialTapTargetSize.padded),
            onPressed: onPressed,
            child: label,
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: LookStyle.of(context).dim,
                minimumSize: size,
                padding: padding,
                textStyle: text,
                tapTargetSize: MaterialTapTargetSize.padded),
            onPressed: onPressed,
            child: label,
          );
  }
}

/// What is due or late, on the main screen: a few rows, and where the others
/// are.
class DueToday extends StatelessWidget {
  const DueToday({super.key, required this.due, required this.actions});

  /// Never empty.
  final List<DatedCare> due;
  final LookActions actions;

  static const int _shown = 3;

  @override
  Widget build(BuildContext context) {
    final int more = due.length - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: QuietGroupTitle('Due today',
              count: due.length, noun: 'reminder'),
        ),
        LookCard(children: <Widget>[
          for (final DatedCare item in due.take(_shown))
            CareRow(
              item,
              key: ValueKey<String>(item.task.id),
              showsFolder: true,
              onOpen: () => actions.openCare(item.task),
            ),
        ]),
        if (more > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton(
                onPressed: actions.showAllCare,
                child: Text('and $more more'),
              ),
            ),
          ),
      ],
    );
  }
}

/// Says that Android may let reminders wait, with a button to change that.
/// Nothing if they come on the minute.
class ExactHint extends ConsumerWidget {
  const ExactHint({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(careExactAlarmsProvider).valueOrNull ?? true) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: <Widget>[
          const Text('Reminders can come an hour late, because Android does '
              'not allow this app exact times yet.'),
          OutlinedButton(
            onPressed: () => ref.read(careRemindersProvider).openExactSettings(),
            child: const Text('Allow exact times', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

/// In the form of something for the health.
const String healthCaution = 'A phone can hold back notifications. Do not rely '
    'on this alone for important medicine.';
