import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../care/care_status.dart';
import '../../care/care_words.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';
import '../look.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'care_actions.dart';
import 'care_form_page.dart';
import 'care_parts.dart';
import 'event_page.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// One reminder: when it is due next, its rhythm, and when it was done.
class CarePage extends ConsumerStatefulWidget {
  const CarePage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<CarePage> createState() => _CarePageState();
}

class _CarePageState extends ConsumerState<CarePage> {
  /// How much of the history is shown.
  int _shown = 5;

  Future<void> _delete(CareTask task) async {
    final CareNotifier care = ref.read(careProvider.notifier);
    if (!await confirmDelete(context, kind: 'reminder', title: task.title) ||
        !mounted) {
      return;
    }
    final Future<dynamic>? closed = ModalRoute.of(context)?.completed;
    // Its "Undo" is not for the reminder.
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.of(context).pop();
    // Not while the page can still be seen: it would say that it is gone.
    await closed;
    await care.deleteTask(task.id);
  }

  @override
  Widget build(BuildContext context) {
    final DatedCare? item = ref.watch(datedCareProvider.select(
        (List<DatedCare> all) => all
            .where((DatedCare c) => c.task.id == widget.id)
            .firstOrNull));
    if (item == null) {
      // Deleted meanwhile, for example on another device.
      return Scaffold(
        appBar: const LookBar(),
        body: const Center(child: Text('This reminder is no longer here.')),
      );
    }
    final CareTask task = item.task;
    final CareStatus status = item.status;
    final CareSlot? slot = status.slot;
    final LookViews views = ref.watch(lookViewsProvider);
    final Color color = views.pageColor(context, LookPage.folder);
    final CareClock clock = careClock(context);
    final Folder? folder = ref.watch(foldersProvider.select(
        (List<Folder> all) =>
            all.where((Folder f) => f.id == task.folderId).firstOrNull));
    final List<CareEntry> history = task.handled.values.toList()
      ..sort((CareEntry a, CareEntry b) => CareEntry.compareIds(b.id, a.id));
    final Map<String, List<DateTime>> ticks = task.ticks;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(color),
      child: Scaffold(
        backgroundColor: color,
        body: StatusBarStrip(
          color: views.barColor(context),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: <Widget>[
              for (final Widget part in <Widget>[
                _Top(
                  item: item,
                  actions: <Widget>[
                    if (task.canEdit)
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => CareFormPage(existing: task))),
                      ),
                    PopupMenuButton<void>(
                      tooltip: 'More',
                      itemBuilder: (_) => <PopupMenuEntry<void>>[
                        if (ref.read(moneyProvider).isThere)
                          PopupMenuItem<void>(
                            onTap: () => askSpendlight(context,
                                (MoneyLink link) => link.addExpense(task.title)),
                            child: const Text('Add an expense'),
                          ),
                        PopupMenuItem<void>(
                          onTap: () => _delete(task),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
                LookSection(title: 'Details', child: _details(task, folder)),
                if (task.notes.isNotEmpty)
                  LookSection(title: 'Notes', child: Text(task.notes)),
                LookSection(
                  title: 'History',
                  isLast: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (history.isEmpty) const Text('Not done yet'),
                      for (final CareEntry entry in history.take(_shown))
                        _Past(
                          key: ValueKey<String>(entry.slot),
                          task: task,
                          entry: entry,
                          ticks: ticks[entry.slot] ?? const <DateTime>[],
                          clock: clock,
                        ),
                      if (history.length > _shown)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            style: TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8)),
                            onPressed: () => setState(() => _shown += 20),
                            child: const Text('Show more'),
                          ),
                        ),
                    ],
                  ),
                ),
              ])
                SafeArea(bottom: false, top: part is _Top, child: part),
            ],
          ),
        ),
        bottomNavigationBar: task.paused && task.canEdit
            ? LookBottomBar(
                child: FilledButton(
                  onPressed: () => ref
                      .read(careProvider.notifier)
                      .setPaused(task.id, false),
                  child: const Text('Resume'),
                ),
              )
            : slot == null
                ? null
                : LookBottomBar(
                    child: Row(
                      spacing: 10,
                      children: <Widget>[
                        OutlinedButton(
                          onPressed: () =>
                              tickCare(context, task, slot, isSkipped: true),
                          child: const Text('Skip'),
                        ),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => tickCare(context, task, slot),
                            child: const Text('Done'),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _details(CareTask task, Folder? folder) {
    final CareClock clock = careClock(context);
    final DateTime? until = task.until;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!task.canEdit)
          Text('A newer version of the app has changed this reminder. Update '
              'the app to ${task.isUnderstood ? 'edit' : 'use'} it.'),
        if (task.isUnderstood) ...<Widget>[
          Text(<String>[
            fullRhythm(task, clock),
            if (until != null) 'Until ${longDate(until)}',
            task.remind
                ? 'Notification ${asPart(careNotifies(task, clock))}'
                : 'No notification',
          ].join('\n')),
          if (task.remind && !task.paused) const NotificationsOff(),
        ],
        if (folder != null) FolderDetail(folder: folder),
        if (task.canEdit && !task.paused)
          LookRow(
            title: 'Pause',
            subtitle: 'Nothing is due until you resume it',
            sign: const Icon(Icons.pause_rounded),
            onTap: () =>
                ref.read(careProvider.notifier).setPaused(task.id, true),
          ),
      ],
    );
  }
}

/// What it is, and in large when it is due.
class _Top extends StatelessWidget {
  const _Top({required this.item, required this.actions});

  final DatedCare item;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final CareTask task = item.task;
    final CareStatus status = item.status;
    final CareSlot? slot = status.slot;
    final CareClock clock = careClock(context);
    final DateTime now = DateTime.now();
    final (:String large, :String small) = careDueLarge(status, now, clock);
    final bool isNumber = large.startsWith(RegExp(r'\d'));
    final bool isLow = MediaQuery.sizeOf(context).height < 480;
    // The day, unless the words already say it.
    final int days =
        slot == null ? 0 : DateHelpers.daysBetween(now, slot.at).abs();
    final String? twice = _twiceToday(task, now, clock);
    TextStyle white(double size, FontWeight weight, {double height = 1.3}) =>
        quietText(context, size,
            weight: weight, height: height, color: Colors.white);
    return LookWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 6, 13, 8),
            child: Row(children: <Widget>[
              const RoundGround(child: BackButton()),
              const Spacer(),
              for (final Widget action in actions) RoundGround(child: action),
            ]),
          ),
          WaveCard(
            // What is late is red, whatever its colour.
            color: status.state == CareState.overdue
                ? const Color(0xFFA92440)
                : shapeColor(context, task.color),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, isLow ? 12 : 18, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  large,
                                  softWrap: false,
                                  textScaler: quietScaler(context, 78, 90),
                                  style: white(isLow || !isNumber ? 46 : 78,
                                      FontWeight.w700,
                                      height: 1.1),
                                ),
                              ),
                              if (small.isNotEmpty)
                                Text(small, style: white(17, FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                      if (!isTight(context)) ...<Widget>[
                        const SizedBox(width: 10),
                        QuietEmoji(task.emoji, size: isLow ? 56 : 96),
                      ],
                    ],
                  ),
                  SizedBox(height: isLow ? 8 : 16),
                  Semantics(
                    header: true,
                    child: Text(task.title,
                        style: white(23, FontWeight.w700, height: 1.25)),
                  ),
                  if (slot != null && days > 0)
                    Text(
                        <String>[
                          longDate(slot.at),
                          // Not said by the number of days.
                          if (slot.hasTime && days > 1)
                            clock(slot.at.hour * 60 + slot.at.minute),
                        ].join(', '),
                        style: white(15, FontWeight.w400)),
                  if (twice != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(twice, style: white(15, FontWeight.w700)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Something that was ticked twice today, most likely on two phones. With a
  /// medicine, one has to know that before the next time.
  static String? _twiceToday(CareTask task, DateTime now, CareClock clock) {
    for (final List<DateTime> ticks in task.ticks.values) {
      if (ticks.length > 1 && DateHelpers.sameDay(ticks.last, now)) {
        return ticksText(ticks, now, clock);
      }
    }
    return null;
  }
}

/// "Ticked twice: 8:02 and 8:20", with the days if they are not the same.
String ticksText(List<DateTime> ticks, DateTime now, CareClock clock) {
  final bool isOneDay =
      ticks.every((DateTime t) => DateHelpers.sameDay(t, ticks.first));
  final List<String> times = <String>[
    for (final DateTime tick in ticks)
      isOneDay
          ? clock(tick.hour * 60 + tick.minute)
          : careMoment(tick, now, clock),
  ];
  final String count =
      ticks.length == 2 ? 'twice' : '${ticks.length} times';
  return 'Ticked $count: '
      '${times.take(times.length - 1).join(', ')} and ${times.last}';
}

/// A time that was done or skipped, and can be taken back.
class _Past extends StatelessWidget {
  const _Past({
    super.key,
    required this.task,
    required this.entry,
    required this.ticks,
    required this.clock,
  });

  final CareTask task;
  final CareEntry entry;

  /// When it was done, more than once if two phones ticked it.
  final List<DateTime> ticks;
  final CareClock clock;

  /// "for 8:00", if it was to be done at another time than it was.
  String? _planned() {
    final CareSlot? slot = CareSlot.tryParse(entry.slot);
    if (slot == null || task.from == CareFrom.done) return null;
    final bool isSameDay = DateHelpers.sameDay(slot.at, entry.doneAt);
    if (isSameDay && !slot.hasTime) return null;
    return 'for ${<String>[
      if (!isSameDay) DateFormat('EEE d MMM').format(slot.at),
      if (slot.hasTime) clock(slot.at.hour * 60 + slot.at.minute),
    ].join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final DateTime now = DateTime.now();
    final String when = asSentence(careMoment(entry.doneAt, now, clock));
    return Row(
      children: <Widget>[
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(when),
                Text(
                  <String>[
                    entry.action == CareAction.skipped ? 'Skipped' : 'Done',
                    if (_planned() case final String planned) planned,
                  ].join(' '),
                  style: quietText(context, 14, height: 1.35, color: style.dim),
                ),
                if (ticks.length > 1)
                  Text(
                    ticksText(ticks, now, clock),
                    style: quietText(context, 14,
                        weight: FontWeight.w700,
                        height: 1.35,
                        color: lateColour(context)),
                  ),
              ],
            ),
          ),
        ),
        if (task.isUnderstood)
          IconButton(
            tooltip: 'Take back: $when',
            icon: Icon(Icons.undo_rounded, size: 21, color: style.dim),
            onPressed: () => untickCare(context, task, entry.slot),
          ),
      ],
    );
  }
}
