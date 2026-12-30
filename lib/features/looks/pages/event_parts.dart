import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../../notifications/notification_service.dart' show eventReminders;
import '../../notifications/notifications_allowed.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';
import '../../money/money_sheet.dart';
import '../../share/share_page.dart';
import '../../special/fancy.dart';
import '../../special/widgets/fancy_card.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'event_form_page.dart' show LookChoice;
import 'event_page.dart' show LookCheckRow;
import 'event_sheets.dart';
import 'event_tools.dart';
import 'look_parts.dart';
import 'milestone_parts.dart';

/// A low card on the page of an event.
class EventCard extends StatelessWidget {
  const EventCard({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
    this.margin = side,
    this.onTap,
    required this.child,
  });

  static const EdgeInsets side = EdgeInsets.fromLTRB(16, 0, 16, 10);

  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Semantics(
          container: true,
          child: Container(
            margin: margin,
            decoration: LookStyle.of(context).boxOf(20),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(20),
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        ),
      );
}

/// The title of an [EventCard], with a [note] at its right.
class CardHeading extends StatelessWidget {
  const CardHeading(this.title, {super.key, this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(title,
                style: quietText(context, 17,
                    weight: FontWeight.w700, height: 1.3)),
          ),
          if (note case final String note)
            Text(note,
                style: quietText(context, 13.8,
                    height: 1.3, color: LookStyle.of(context).dim)),
        ],
      );
}

/// Share, and what the money is planned with if Spendlight is there.
class EventActions extends ConsumerWidget {
  const EventActions({super.key, required this.event, this.openedAs});

  final EventModel event;

  /// The ID of the [milestoneEvent] that was tapped, if it was one.
  final String? openedAs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookStyle style = LookStyle.of(context);
    final MoneyState money = ref.watch(moneyProvider);
    final bool hasMoney = money.isThere &&
        moneyOccasions(event, money, openedAs: openedAs).isNotEmpty;
    ButtonStyle low({Color? ground}) => FilledButton.styleFrom(
          backgroundColor: ground,
          foregroundColor: ground == null ? null : style.ink,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        );
    final List<Widget> buttons = <Widget>[
      FilledButton.icon(
        style: low(),
        onPressed: () => openShare(context, event, openedAs: openedAs),
        icon: const Icon(Icons.share_outlined, size: 21),
        label: const Text('Share card'),
      ),
      if (hasMoney)
        FilledButton.icon(
          style: low(
              ground: Color.alphaBlend(
                  style.accent.withValues(alpha: 0.15), style.card)),
          onPressed: () => showMoneySheet(context, event, openedAs: openedAs),
          icon: const FluentPicture('money_bag', 23),
          label: const Text('Plan money'),
        ),
    ];
    return LookWidth(
      child: Padding(
        padding: EventCard.side,
        child: isTight(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: buttons,
              )
            : Row(
                spacing: 10,
                children: <Widget>[
                  for (final Widget button in buttons) Expanded(child: button),
                ],
              ),
      ),
    );
  }
}

/// What is still to do, and a way to all of it. With [offered] items for an
/// event that has none yet.
class ChecklistCard extends ConsumerStatefulWidget {
  const ChecklistCard({
    super.key,
    required this.event,
    required this.offered,
    this.most = 1,
  });

  final EventModel event;
  final List<String> offered;

  /// How many items to show. The others are one tap away.
  final int most;

  @override
  ConsumerState<ChecklistCard> createState() => _ChecklistCardState();
}

class _ChecklistCardState extends ConsumerState<ChecklistCard> {
  /// Ticked just now. They stay for a moment, so that the next one is not under
  /// the finger at once, and so that a wrong tick is seen and can be undone.
  final Set<String> _ticked = <String>{};
  Timer? _untilGone;

  /// A second tap on [_tapped] that comes so soon belongs to the first one. Null
  /// for all, as they have just moved up.
  Timer? _pause;
  String? _tapped;

  void _wait(String? item) {
    _tapped = item;
    _pause?.cancel();
    _pause = Timer(kDoubleTapTimeout, () {});
  }

  @override
  void dispose() {
    _untilGone?.cancel();
    _pause?.cancel();
    super.dispose();
  }

  void _toggle(String item) {
    if ((_pause?.isActive ?? false) && (_tapped == null || _tapped == item)) {
      return;
    }
    _wait(item);
    _untilGone?.cancel();
    if (!_ticked.remove(item)) _ticked.add(item);
    _untilGone = Timer(const Duration(milliseconds: 1500), () {
      setState(_ticked.clear);
      _wait(null);
    });
    ref.read(eventsProvider.notifier).toggleChecklistItem(widget.event, item);
  }

  @override
  Widget build(BuildContext context) {
    final ChecklistCard(:EventModel event, :List<String> offered, :int most) =
        widget;
    final LookStyle style = LookStyle.of(context);
    final List<String> items = event.checklist;
    final int done = items.where(event.checklistDone.contains).length;
    final List<String> open = <String>[
      for (final String item in items)
        if (!event.checklistDone.contains(item) || _ticked.contains(item)) item,
    ];
    void show({bool adds = false}) =>
        showChecklistSheet(context, event.id, offered: offered, adds: adds);
    final Widget line = open.isNotEmpty
        ? Column(
            children: <Widget>[
              for (final String item in open.take(most))
                LookCheckRow(
                  text: item,
                  done: event.checklistDone.contains(item),
                  onTap: () => _toggle(item),
                ),
            ],
          )
        : Semantics(
            button: true,
            child: InkWell(
              onTap: offered.isEmpty
                  ? show
                  : () => ref
                      .read(eventsProvider.notifier)
                      .addChecklistItems(event, offered),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: 1,
                  child: Text(
                    items.isNotEmpty
                        ? 'All done'
                        : offered.isEmpty
                            ? 'What to prepare'
                            : 'Add ${offered.join(', ')}',
                    style: quietText(context, 15,
                        height: 1.3,
                        color: offered.isEmpty ? style.dim : style.link),
                  ),
                ),
              ),
            ),
          );
    return EventCard(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Low, but the button below it opens the same.
          InkWell(
            excludeFromSemantics: true,
            onTap: show,
            child: Padding(
              padding: const EdgeInsets.only(top: 11),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: CardHeading('Checklist',
                        note: items.isEmpty
                            ? null
                            : '$done of ${items.length} done'),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 20, color: style.dim),
                ],
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(child: line),
              IconButton(
                tooltip: 'Add an item',
                onPressed: () => show(adds: true),
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: style.soft, shape: BoxShape.circle),
                  child: Icon(Icons.add_rounded, size: 22, color: style.ink),
                ),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Notes, reminders and money, each with what is set. A tap opens it.
class EventTiles extends ConsumerWidget {
  const EventTiles({
    super.key,
    required this.event,
    required this.isOver,
    this.openedAs,
  });

  final EventModel event;

  /// Then nothing reminds of it any more, but of its milestones.
  final bool isOver;
  final String? openedAs;

  /// The first one that comes, as there is no room for all. A milestone if there
  /// is nothing else. What is switched off on this phone does not come.
  static String remindText(EventModel event, DateTime now,
      {required bool isOver, bool eventsOn = true, bool milestonesOn = true}) {
    int? days;
    DateTime? first;
    if (!isOver) {
      for (final int one in event.reminderDays) {
        final DateTime? at =
            eventReminders(event, one, now, withExtra: false).firstOrNull?.at;
        if (at != null && (first == null || at.isBefore(first))) {
          first = at;
          days = one;
        }
      }
    }
    if (days != null && eventsOn) {
      return days == 0
          ? 'On the day'
          : '${DateHelpers.plural(days, 'day')} before';
    }
    final Milestone? milestone = remindedMilestones(event, now).firstOrNull;
    return milestone != null && milestonesOn
        ? milestoneText(milestone.label)
        : days != null || milestone != null
            ? 'Off on this phone'
            : 'None';
  }

  static String moneyText(MoneyBudget? budget) => budget == null
      ? 'Not planned'
      : budget.spent != null
          ? '${budget.spent} spent'
          : budget.planned != null
              ? '${budget.planned} planned'
              : 'Planned';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoneyState money = ref.watch(moneyProvider);
    final List<EventModel> occasions = money.isThere
        ? moneyOccasions(event, money, openedAs: openedAs)
        : const <EventModel>[];
    final String notes = event.notes.trim();
    final bool isOn = ref.watch(notificationsOnProvider);
    final List<_Tile> tiles = <_Tile>[
      _Tile(
        picture: 'memo',
        title: 'Notes',
        text: notes.isEmpty ? 'Add a note' : notes.split('\n').first,
        spoken: notes.isEmpty ? null : notes,
        onTap: () => showNotesSheet(context, event.id),
      ),
      _Tile(
        picture: 'bell',
        title: 'Remind',
        text: remindText(event, DateTime.now(),
            isOver: isOver,
            eventsOn: isOn && ref.watch(eventRemindersOnProvider),
            milestonesOn: isOn && ref.watch(milestoneRemindersOnProvider)),
        onTap: () => showRemindSheet(context, event.id),
      ),
      if (occasions.isNotEmpty)
        _Tile(
          picture: 'coin',
          title: 'Money',
          text: switch (occasions
              .map((EventModel e) => budgetFor(e, event, money))
              .nonNulls
              .firstOrNull) {
            final MoneyBudget budget => moneyText(budget),
            null => occasions
                    .map((EventModel e) => plannedText(e, event, money))
                    .nonNulls
                    .firstOrNull ??
                moneyText(null),
          },
          onTap: () => showMoneySheet(context, event, openedAs: openedAs),
        ),
    ];
    // Three side by side have no room for larger words.
    final bool isBelow = isTight(context) || textScaleOf(context) > 1.25;
    return LookWidth(
      child: Padding(
        padding: EventCard.side,
        child: isBelow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: tiles,
              )
            : Row(
                spacing: 8,
                children: <Widget>[
                  for (final _Tile tile in tiles) Expanded(child: tile),
                ],
              ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.picture,
    required this.title,
    required this.text,
    this.spoken,
    required this.onTap,
  });

  final String picture;
  final String title;
  final String text;

  /// All of it, if [text] is only the beginning.
  final String? spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        label: '$title, ${spoken ?? text}',
        excludeSemantics: true,
        onTap: onTap,
        child: DecoratedBox(
          decoration: LookStyle.of(context).boxOf(20),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        spacing: 8,
                        children: <Widget>[
                          FluentPicture(picture, 30),
                          Text(title,
                              style: quietText(context, 16,
                                  weight: FontWeight.w600, height: 1.3)),
                        ],
                      ),
                    ),
                    // Notes go on in their sheet. Everything else is said whole.
                    if (spoken != null)
                      Text(text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: quietText(context, 13.4, height: 1.35))
                    else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(text,
                            style: quietText(context, 13.4, height: 1.35)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// What a birthday on 29 February means, and on which day it is in the other
/// years.
class LeapDayCards extends ConsumerWidget {
  const LeapDayCards({super.key, required this.event, required this.today});

  final EventModel event;
  final DateTime today;

  /// "Ira" of "Ira's birthday".
  static String? _nameOf(EventModel event) =>
      RegExp(r"^(\p{L}[\p{L} .-]*)['’]s\b", unicode: true)
          .firstMatch(event.title)?[1];

  static String _times(int number) => switch (number) {
        1 => 'once',
        2 => 'twice',
        _ => '$number times',
      };

  /// Tests ask it about a real 29 February.
  String get text {
    const String every = '29 February exists only every four years.';
    final bool wasThisYear =
        !event.occurrenceOnOrAfter(DateTime(today.year)).isAfter(today);
    final int years = today.year - event.date.year - (wasThisYear ? 0 : 1);
    if (!knowsFirstDay(event) || years < 1) return every;
    // Those before today, and the one that may be today.
    final LeapBirthday next =
        leapBirthdaysOf(event, today, before: 0, after: 1).single;
    final int real = next.number -
        (DateHelpers.sameDay(next.milestone.day, today) ? 0 : 1);
    final String? name = isBirthday(event) ? _nameOf(event) : null;
    if (name != null) {
      return '$every $name is $years, but has had '
          '${real == 0 ? 'no real birthday yet' : 'only ${DateHelpers.plural(real, 'real birthday')}'}.';
    }
    return '$every It has come round ${_times(years)}, but '
        '${real == 0 ? 'never yet' : 'only ${_times(real)}'} on the real day.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!isCalm(event))
            EventCard(
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: <Widget>[
                    const FluentPicture('sparkles', 34),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: <Widget>[
                          Text(
                              leapNoun(event) == 'day'
                                  ? 'A leap day'
                                  : 'A leap day ${leapNoun(event)}',
                              style: quietText(context, 17,
                                  weight: FontWeight.w700, height: 1.3)),
                          Text(text,
                              style: quietText(context, 14.4, height: 1.4)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          EventCard(
            child: LeapDayChoice(
              isInMarch: event.isLeapDayInMarch,
              onChanged: (bool inMarch) => ref
                  .read(eventsProvider.notifier)
                  .saveEdits(event, event.withLeapDay(inMarch: inMarch)),
            ),
          ),
        ],
      );
}

/// On which day it is that falls on 29 February, when there is none.
class LeapDayChoice extends StatelessWidget {
  const LeapDayChoice(
      {super.key, required this.isInMarch, required this.onChanged});

  final bool isInMarch;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('In other years it is on',
              style: quietText(context, 16,
                  weight: FontWeight.w700, height: 1.3)),
          if (isTight(context))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                LookChoice(
                    label: '28 February',
                    selected: !isInMarch,
                    onTap: () => onChanged(false)),
                LookChoice(
                    label: '1 March',
                    selected: isInMarch,
                    onTap: () => onChanged(true)),
              ]),
            )
          else
            PillSwitch(
              isWide: true,
              isSecond: isInMarch,
              onChanged: onChanged,
              first: ('28 February', '28 February'),
              second: ('1 March', '1 March'),
            ),
        ],
      );
}

/// The card of a special date, small. Nothing for a usual one.
class SpecialDateCard extends StatelessWidget {
  const SpecialDateCard({super.key, required this.event});

  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final Fancy? fancy = fancyOf(event).firstOrNull;
    if (fancy == null || isLoss(event)) return const SizedBox.shrink();
    final LookStyle style = LookStyle.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: EventCard(
          padding: const EdgeInsets.all(12),
          onTap: () => openShare(context, event, special: fancy.kind),
          child: Row(
            spacing: 14,
            children: <Widget>[
              // A tap on it would only move it.
              IgnorePointer(
                child: ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                        width: 84,
                        child: MovingFancyCard(fancy: fancy, event: event)),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('A special date',
                        style: quietText(context, 17,
                            weight: FontWeight.w700, height: 1.3)),
                    Text(fancy.title,
                        style: quietText(context, 15,
                            weight: FontWeight.w600, height: 1.35)),
                    Text(fancy.text,
                        style: quietText(context, 14,
                            height: 1.35, color: style.dim)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: style.dim),
            ],
          ),
        ),
      ),
    );
  }
}
