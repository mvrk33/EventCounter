import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../looks/look_views.dart';
import '../looks/pages/event_sheets.dart';
import '../looks/pages/look_parts.dart';
import '../looks/pages/milestone_parts.dart';
import '../looks/views/quiet_parts.dart';
import '../looks/views/scene_art.dart';
import 'money_link.dart';
import 'money_provider.dart';

/// For so many days what is over is still offered if it has a budget: the last
/// things are paid after a party. Later its own page leads to it.
const int _daysAfter = 60;

/// What money can be planned for, the soonest first: the event itself, its next
/// milestone and its next year. The one that was [openedAs] comes before all
/// others, and what is just over after them. Empty for what is over and has none
/// of them.
List<EventModel> moneyOccasions(EventModel event, MoneyState money,
    {String? openedAs}) {
  final DateTime today = DateHelpers.normalizeDay(DateTime.now());
  final EventModel? opened = openedAs == null || savedEventId(openedAs) != event.id
      ? null
      : _occasionOf(event, openedAs, today, money);
  final List<Milestone> ahead = milestonesOf(event, today, count: 3);
  final EventCount count = EventCount.of(event);
  final bool isOver = count.isPast &&
      !count.isToday &&
      event.recurrence == EventRecurrence.once;
  // Those that have a budget already, however far away.
  final List<EventModel> planned = <EventModel>[
    for (final MoneyBudget budget in money.budgets)
      if (budget.eventId != event.id && savedEventId(budget.eventId) == event.id)
        if (_occasionOf(event, budget.eventId, today, money)
            case final EventModel occasion)
          occasion,
  ];
  bool isPast(EventModel occasion) => moneyDayOf(occasion).isBefore(today);
  final List<EventModel> all = <EventModel>[
    // A trip goes on after its first day, and so does the spending.
    if (!isOver || budgetFor(event, event, money) != null) event,
    // The first in days and the first in years.
    for (final String unit in <String>['day', 'year'])
      for (final Milestone milestone in ahead
          .where((Milestone m) => m.label.contains(unit))
          .take(1))
        milestoneEvent(event, milestone),
    ...planned.where((EventModel e) => !isPast(e)),
  ]..sort((EventModel a, EventModel b) =>
      moneyDayOf(a).compareTo(moneyDayOf(b)));
  final List<EventModel> over = <EventModel>[
    if (_lastTime(event, today, money) case final EventModel last) last,
    ...planned.where((EventModel e) =>
        isPast(e) &&
        DateHelpers.daysBetween(moneyDayOf(e), today) <= _daysAfter),
  ]..sort((EventModel a, EventModel b) =>
      moneyDayOf(b).compareTo(moneyDayOf(a)));
  final Set<String> ids = <String>{};
  return <EventModel>[
    for (final EventModel one in <EventModel>[
      if (opened != null) opened,
      ...all,
      // The page of a year that is over can have found the same budget.
      ...over.where((EventModel e) =>
          opened == null ||
          budgetFor(e, event, money) != budgetFor(opened, event, money)),
    ])
      if (ids.add(one.id)) one,
  ];
}

/// The budget of [occasion], which is [event] itself or one of its
/// [moneyOccasions]. A year of what comes back every year can have been planned
/// as a milestone, while it was far away, or as the next time of the event.
MoneyBudget? budgetFor(
        EventModel occasion, EventModel event, MoneyState money) =>
    _idsOf(occasion, event).map(money.budgetOf).nonNulls.firstOrNull;

/// The gift that is saved for, in the same way.
MoneyGoal? goalFor(EventModel occasion, EventModel event, MoneyState money) =>
    _idsOf(occasion, event).map(money.goalOf).nonNulls.firstOrNull;

List<String> _idsOf(EventModel occasion, EventModel event) {
  final String own = moneyIdOf(occasion);
  if (event.recurrence != EventRecurrence.yearly) return <String>[own];
  final int year = moneyDayOf(occasion).year;
  final Milestone? milestone = milestoneOf(event,
      milestoneLabel(occasion) ?? '${year - event.date.year} years');
  return <String>[
    own,
    if (milestone != null && isOwnDay(event, milestone)) ...<String>[
      milestoneEvent(event, milestone).id,
      moneyIdOf(event, on: milestone.day),
    ],
  ];
}

/// What is planned for [occasion], in a few words, or null when nothing is.
String? plannedText(EventModel occasion, EventModel event, MoneyState money) {
  final MoneyBudget? budget = budgetFor(occasion, event, money);
  if (budget != null) {
    return budget.text ??
        (budget.planned == null ? 'Money planned' : '${budget.planned} planned');
  }
  final MoneyGoal? goal = goalFor(occasion, event, money);
  if (goal == null) return null;
  return goal.isDone ? 'Gift done' : goal.text ?? 'Gift planned';
}

/// The last time of an [event] that repeats, if it had a budget and is not
/// longer ago than the next one is away.
EventModel? _lastTime(EventModel event, DateTime today, MoneyState money) {
  final DateTime next = moneyDayOf(event);
  final int period = switch (event.recurrence) {
    EventRecurrence.once => 0,
    EventRecurrence.yearly => 366,
    EventRecurrence.monthly => 31,
    EventRecurrence.weekly => 7,
  };
  final DateTime last = event.occurrenceOnOrAfter(
      DateTime(next.year, next.month, next.day - period));
  final int ago = DateHelpers.daysBetween(last, today);
  final String id = moneyIdOf(event, on: last);
  if (period == 0 ||
      ago <= 0 ||
      ago > _daysAfter ||
      ago > DateHelpers.daysBetween(today, next) ||
      // Moved within its year or month, it is still the budget of the next one.
      id == moneyIdOf(event) ||
      money.budgetOf(id) == null) {
    return null;
  }
  return event.copyWith(id: id, date: last, recurrence: EventRecurrence.once);
}

/// What is over is only one if it has a budget.
EventModel? _occasionOf(
    EventModel event, String openedAs, DateTime today, MoneyState money) {
  final Milestone? milestone =
      milestoneOf(event, openedAs.split('#milestone:').last);
  if (milestone == null) return null;
  // The next birthday is the event itself.
  if (event.recurrence == EventRecurrence.yearly &&
      DateHelpers.sameDay(milestone.day, moneyDayOf(event))) {
    return event;
  }
  final EventModel occasion = milestoneEvent(event, milestone);
  return milestone.day.isBefore(today) &&
          budgetFor(occasion, event, money) == null
      ? null
      : occasion;
}

/// "1000 days", "3rd anniversary", "Turns 60", or the name of the event.
String occasionName(EventModel occasion, EventModel event) {
  if (milestoneLabel(occasion) case final String label) {
    return milestoneText(label);
  }
  final int years = moneyDayOf(occasion).year - event.date.year;
  if (event.recurrence != EventRecurrence.yearly ||
      isLoss(event) ||
      !knowsFirstDay(event) ||
      years < 1) {
    return event.title;
  }
  return isBirthday(event)
      ? 'Turns $years'
      : event.category == 'Anniversary' ||
              Scene.of(event) == Scene.love
          ? '${ordinal(years)} anniversary'
          : event.title;
}

/// Asks what the money is for, the event or one of its milestones, and then for
/// a budget, spending or a gift in Spendlight. [openedAs] is the id of the
/// milestoneEvent to begin with.
Future<void> showMoneySheet(BuildContext context, EventModel event,
        {String? openedAs}) =>
    showEventSheet(
      context,
      title: 'Plan the money',
      children: (_) => <Widget>[
        // Messages belong to the page below, as the sheet closes.
        _Plan(event: event, openedAs: openedAs, page: context),
      ],
    );

class _Plan extends ConsumerStatefulWidget {
  const _Plan({required this.event, required this.openedAs, required this.page});

  final EventModel event;
  final String? openedAs;
  final BuildContext page;

  @override
  ConsumerState<_Plan> createState() => _PlanState();
}

class _PlanState extends ConsumerState<_Plan> {
  /// The ID of what the money is for, once the user has chosen.
  String? _chosen;

  void _ask(Future<bool> Function(MoneyLink link) ask) {
    Navigator.of(context).pop();
    if (widget.page.mounted) askSpendlight(widget.page, ask);
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final MoneyState money = ref.watch(moneyProvider);
    final EventModel event = widget.event;
    final List<EventModel> occasions =
        moneyOccasions(event, money, openedAs: widget.openedAs);
    if (occasions.isEmpty) return const SizedBox.shrink();
    final EventModel chosen = occasions.firstWhere(
        (EventModel e) => e.id == _chosen,
        // The one whose budget the page of the event shows.
        orElse: () => occasions.firstWhere(
            (EventModel e) =>
                widget.openedAs != null ||
                plannedText(e, event, money) != null,
            orElse: () => occasions.first));
    final MoneyBudget? budget = budgetFor(chosen, event, money);
    final MoneyGoal? goal = goalFor(chosen, event, money);
    final bool isSmall = isTight(context) || textScaleOf(context) > 1.3;

    Widget sideBySide(List<Widget> parts, {required bool isBelow}) => isBelow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: parts,
          )
        : EvenHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: <Widget>[
                for (final Widget part in parts) Expanded(child: part),
              ],
            ),
          );

    final List<Widget> ways = <Widget>[
      if (budget == null)
        _Way(
          picture: 'money_bag',
          title: 'Budget',
          text: 'Plan it before',
          onTap: () => _ask((MoneyLink link) => link.plan(chosen)),
        ),
      _Way(
        picture: 'receipt',
        title: 'Spending',
        text: 'Add what you paid',
        onTap: () => _ask(
            (MoneyLink link) => link.addExpense(chosen.title, event: chosen)),
      ),
      if (!isCalm(event) && goal == null)
        _Way(
          picture: 'wrapped_gift',
          title: 'Gift',
          text: 'Save a little',
          onTap: () => _ask((MoneyLink link) => link.saveForGift(chosen)),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: <Widget>[
        Text('What is it for?',
            style: quietText(context, 15, height: 1.3, color: style.dim)),
        sideBySide(
          isBelow: isSmall || occasions.length > 2,
          <Widget>[
            for (final EventModel occasion in occasions)
              _Occasion(
                occasion: occasion,
                name: occasionName(occasion, event),
                isChosen: occasion == chosen,
                isLow: isSmall || occasions.length > 2,
                onTap: () => setState(() => _chosen = occasion.id),
              ),
          ],
        ),
        if (budget != null)
          _Planned(
            picture: 'money_bag',
            title: 'Open the budget',
            text: budget.text,
            part: budget.part,
            onTap: () => _ask((MoneyLink link) => link.open(budget.id)),
          ),
        if (goal != null)
          _Planned(
            picture: 'wrapped_gift',
            title: goal.isDone ? 'The gift is done' : 'Open the gift',
            text: <String>[
              if (goal.text != null) goal.text!,
              if (goal.now != null) '${goal.now} more this month',
            ].join(', '),
            part: goal.part,
            onTap: () => _ask((MoneyLink link) => link.open(goal.id)),
          ),
        sideBySide(ways, isBelow: isSmall),
        if (money.shares)
          Text('Opens Spendlight with this name filled in.',
              textAlign: TextAlign.center,
              style: quietText(context, 14, height: 1.4, color: style.dim))
        else
          // Or whatever is planned there would never be seen here.
          _Planned(
            picture: 'handshake',
            title: 'See it here as well',
            text: 'Allow it in Spendlight, and what you plan shows on this '
                'event.',
            part: null,
            onTap: () => _ask((MoneyLink link) => link.openSharing()),
          ),
      ],
    );
  }
}

/// One thing the money can be for, with its day.
class _Occasion extends StatelessWidget {
  const _Occasion({
    required this.occasion,
    required this.name,
    required this.isChosen,
    required this.isLow,
    required this.onTap,
  });

  final EventModel occasion;
  final String name;
  final bool isChosen;

  /// The picture beside the words and not above them.
  final bool isLow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final DateTime day = moneyDayOf(occasion);
    final int left = DateHelpers.daysBetween(DateTime.now(), day);
    final Widget picture = isMilestone(occasion) && !isCalm(occasion)
        ? const FluentPicture(SceneArt.medal, 38)
        : QuietEmoji(shownEmoji(occasion), size: 32);
    final Widget ring = Icon(
        isChosen
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        size: 26,
        color: isChosen ? style.accent : style.dim);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(name,
            // "anniversary" has to fit into one line.
            textScaler: quietScaler(context, 16, 26),
            style:
                quietText(context, 16, weight: FontWeight.w700, height: 1.35)),
        Text(
            <String>[
              if (left < 0) shortDate(day) else nearDate(day, 'EEE d MMM'),
              if (left == 0)
                'today'
              else if (left > 0)
                'in ${DateHelpers.plural(left, 'day')}',
            ].join(', '),
            style: quietText(context, 13.3, height: 1.35, color: style.dim)),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: isChosen,
        child: _Box(
          edge: isChosen ? style.accent : null,
          onTap: onTap,
          child: isLow
              ? Row(
                  spacing: 12,
                  children: <Widget>[picture, Expanded(child: words), ring],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[picture, ring],
                    ),
                    words,
                  ],
                ),
        ),
      ),
    );
  }
}

/// What there is in Spendlight already.
class _Planned extends StatelessWidget {
  const _Planned({
    required this.picture,
    required this.title,
    required this.text,
    required this.part,
    required this.onTap,
  });

  final String picture;
  final String title;
  final String? text;

  /// How much of it is spent or saved.
  final double? part;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: _Box(
          onTap: onTap,
          child: Row(
            spacing: 12,
            children: <Widget>[
              FluentPicture(picture, 34),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 5,
                  children: <Widget>[
                    Text(title,
                        style: quietText(context, 16,
                            weight: FontWeight.w700, height: 1.3)),
                    // The text below says the same.
                    if (part case final double part)
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: part.clamp(0, 1).toDouble(),
                          minHeight: 7,
                          borderRadius: BorderRadius.circular(4),
                          color: style.accent,
                          backgroundColor: style.ink.withValues(alpha: 0.1),
                        ),
                      ),
                    if (text case final String text when text.isNotEmpty)
                      Text(text,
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

/// One thing Spendlight can do.
class _Way extends StatelessWidget {
  const _Way({
    required this.picture,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final String picture;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          button: true,
          child: _Box(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
            onTap: onTap,
            child: Column(
              children: <Widget>[
                FluentPicture(picture, 38),
                const SizedBox(height: 7),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(title,
                      softWrap: false,
                      style: quietText(context, 16,
                          weight: FontWeight.w700, height: 1.35)),
                ),
                Text(text,
                    textAlign: TextAlign.center,
                    style: quietText(context, 13,
                        height: 1.35, color: LookStyle.of(context).dim)),
              ],
            ),
          ),
        ),
      );
}

class _Box extends StatelessWidget {
  const _Box({
    this.edge,
    this.padding = const EdgeInsets.all(14),
    required this.onTap,
    required this.child,
  });

  final Color? edge;
  final EdgeInsets padding;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final BoxDecoration box = LookStyle.of(context).boxOf(20);
    return DecoratedBox(
      decoration: box,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: edge == null ? null : Border.all(color: edge!, width: 2.5),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}
