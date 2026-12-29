import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../shared/utils/date_helpers.dart';
import '../care/models/care_task.dart';
import '../care/providers/care_provider.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/providers/insights_provider.dart';
import '../events/utils/calm.dart';
import '../events/utils/milestones.dart';
import '../folders/models/folder.dart';
import '../folders/providers/folder_offers_provider.dart';
import '../folders/providers/folder_summaries_provider.dart';
import '../habits/models/habit_model.dart';
import '../habits/providers/habits_provider.dart';
import 'colour_scheme.dart';
import 'pages/folder_parts.dart';

typedef LookFont = TextStyle Function({TextStyle? textStyle});

/// The colours, shapes and fonts of a look. All text colours must reach a
/// contrast of 4.5 to 1 on [ground], [card] and [soft].
@immutable
class LookStyle extends ThemeExtension<LookStyle> {
  const LookStyle({
    required this.ground,
    required this.card,
    required this.soft,
    required this.ink,
    required this.dim,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.link,
    this.button,
    this.onButton,
    required this.done,
    required this.onDone,
    required this.doneSoft,
    required this.cardRadius,
    required this.buttonRadius,
    required this.heading,
    required this.body,
    this.outline = BorderSide.none,
    this.fieldLine,
    this.sideSpace,
    this.error,
    this.chosen,
    this.scheme,
  });

  final Color ground;
  final Color card;

  /// For fields and empty marks.
  final Color soft;
  final Color ink;
  final Color dim;
  final Color line;
  final Color accent;
  final Color onAccent;
  final Color link;

  /// For the main button, where [accent] also has to work as a text colour.
  final Color? button;
  final Color? onButton;
  final Color done;
  final Color onDone;
  final Color doneSoft;
  final double cardRadius;
  final double buttonRadius;
  final BorderSide outline;
  final LookFont heading;
  final LookFont body;

  /// Around fields and switches that are off, if [line] is too weak for that.
  /// It must reach a contrast of 3 to 1.
  final Color? fieldLine;

  /// The one left edge of all pages, if the look has one. Otherwise each part
  /// has its own.
  final double? sideSpace;

  /// For what is late or does not work, if not the usual red.
  final Color? error;

  /// Behind chips and the like that are chosen, if not [doneSoft].
  final Color? chosen;

  /// The colours of events, folders and pictures for the accent of the user.
  /// Null for their own. See [lookColour].
  final ColourScheme? scheme;

  static LookStyle of(BuildContext context) =>
      Theme.of(context).extension<LookStyle>()!;

  /// Around cards, choices and buttons.
  BorderSide get edge => outline == BorderSide.none
      ? BorderSide(color: line, width: 1.5)
      : outline;

  /// Around fields.
  BorderSide get fieldEdge =>
      fieldLine == null ? edge : BorderSide(color: fieldLine!, width: 1.5);

  /// Around a part of a page: a soft shadow by day, and a thin edge at night,
  /// where nobody would see one.
  BoxDecoration get cardBox => boxOf(cardRadius);

  BoxDecoration boxOf(double radius) => BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(radius),
        border: isDark || outline != BorderSide.none
            ? Border.fromBorderSide(
                outline != BorderSide.none ? outline : BorderSide(color: line))
            : null,
        boxShadow: softShadow,
      );

  bool get isDark => ground.computeLuminance() < 0.2;

  List<BoxShadow> get softShadow => isDark
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
              color: ink.withValues(alpha: 0.07),
              blurRadius: 20,
              offset: const Offset(0, 6)),
        ];

  /// Null keeps what there is. Only what the user can change.
  @override
  LookStyle copyWith({
    Color? ground,
    Color? card,
    Color? soft,
    Color? ink,
    Color? dim,
    Color? line,
    Color? accent,
    Color? onAccent,
    Color? link,
    Color? button,
    Color? onButton,
    Color? done,
    LookFont? body,
    BorderSide? outline,
    Color? fieldLine,
    Color? error,
    Color? chosen,
    ColourScheme? scheme,
  }) =>
      LookStyle(
        ground: ground ?? this.ground,
        card: card ?? this.card,
        soft: soft ?? this.soft,
        ink: ink ?? this.ink,
        dim: dim ?? this.dim,
        line: line ?? this.line,
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        link: link ?? this.link,
        button: button ?? this.button,
        onButton: onButton ?? this.onButton,
        done: done ?? this.done,
        onDone: onDone,
        doneSoft: doneSoft,
        cardRadius: cardRadius,
        buttonRadius: buttonRadius,
        heading: heading,
        body: body ?? this.body,
        outline: outline ?? this.outline,
        fieldLine: fieldLine ?? this.fieldLine,
        sideSpace: sideSpace,
        error: error ?? this.error,
        chosen: chosen ?? this.chosen,
        scheme: scheme ?? this.scheme,
      );

  @override
  LookStyle lerp(covariant LookStyle? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// The count of an event, split so that every look can set the number large.
@immutable
class EventCount {
  const EventCount._(this.number, this.unit, this.isPast, this.isToday,
      this.ahead);

  factory EventCount.of(EventModel event) {
    final EventCountUnit unit = DateHelpers.shownUnit(event);
    final int value = DateHelpers.eventCountValue(event, unit: unit).abs();
    return EventCount._(
      value,
      DateHelpers.unitLabel(unit, value),
      !DateHelpers.isCountingDown(event),
      DateHelpers.sameDay(DateHelpers.effectiveDate(event), DateTime.now()),
      isLoss(event) ? 'until' : 'to go',
    );
  }

  final int number;

  /// "day", "days", "months" and so on.
  final String unit;
  final bool isPast;
  final bool isToday;

  /// What follows the unit if it is still ahead: "to go", but "until" for the
  /// day of a death.
  final String ahead;

  /// What to show large. Without separators, as in "1890".
  String get numberText => isToday ? 'Today' : '$number';

  /// "days to go" or "days since"; empty today.
  String get phrase => isToday ? '' : '$unit ${isPast ? 'since' : ahead}';

  /// The same count to the day, such as "1 year 2 months 3 days", or null if it
  /// says no more than the number does.
  static String? exactly(EventModel event) {
    final EventCount count = EventCount.of(event);
    if (count.isToday) return null;
    final String exact = DateHelpers.eventCountPhrase(
        event.copyWith(countUnit: EventCountUnit.years));
    return exact == '${count.number} ${count.unit}' ? null : exact;
  }

  /// For screen readers and messages.
  String get sentence => isToday ? 'today' : '$number $phrase';
}

/// "Fri 8 Jan", with the year if it is another one.
String shortDate(DateTime date) =>
    DateFormat(date.year == DateTime.now().year ? 'EEE d MMM' : 'EEE d MMM y')
        .format(date);

/// "Friday 1 January", with the year if it is another one.
String longDate(DateTime date) => DateFormat(
        date.year == DateTime.now().year ? 'EEEE d MMMM' : 'EEEE d MMMM y')
    .format(date);

/// The date an event is about: the next one for repeating events.
DateTime eventDate(EventModel event) => DateHelpers.effectiveDate(event);

/// [event] as it is ahead: one that repeats and counts up, such as a wedding,
/// then counts down to the next time. Null if it is over.
EventModel? aheadOf(EventModel event, DateTime today) {
  // An event made for today counts up already, but it is still ahead.
  if (DateHelpers.isCountingDown(event) ||
      DateHelpers.sameDay(eventDate(event), today)) {
    return event;
  }
  return event.occurrenceOnOrAfter(today).isBefore(today)
      ? null
      : event.copyWith(mode: EventMode.countdown);
}

/// How the main screen shows the events below the large one.
enum LookLayout {
  list('List', Icons.view_agenda_outlined),
  compact('Compact list', Icons.view_headline_rounded),
  cards('Cards', Icons.grid_view_rounded);

  const LookLayout(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Events below one heading, never empty.
typedef EventGroup = ({String title, List<EventModel> events});

/// What the main screens show, in the order they show it.
@immutable
class LookData {
  LookData({
    required this.today,
    required this.next,
    required this.coming,
    required this.past,
    required this.habits,
    this.insights = const <Insight>[],
    this.eventCount = 0,
    this.pinned = const <EventModel>[],
    this.sorted,
    this.sort = EventSort.nearest,
    this.category,
    this.categories = const <String>[],
    this.layout = LookLayout.list,
    this.fiveWeeks = false,
    this.countsInMonths = false,
    this.others = const <EventModel>[],
    this.folders = const <FolderSummary>[],
    this.due = const <DatedCare>[],
    this.hasCare = false,
  });

  final DateTime today;

  /// The star of the first screen: the nearest event, if any is still ahead.
  final EventModel? next;

  /// The pinned ones without [next]: those ahead, then the past.
  final List<EventModel> pinned;

  /// The others that are ahead, by date, without [next].
  final List<EventModel> coming;

  /// The others, the most recent first. Those that repeat are also ahead, where
  /// they count down to the next time.
  final List<EventModel> past;

  /// All events in the order of [sort], or null if that is the usual one.
  final List<EventModel>? sorted;
  final EventSort sort;

  /// If only the events of one category are shown.
  final String? category;

  /// Those in use, to choose from.
  final List<String> categories;
  final LookLayout layout;

  /// Whether the list of habits shows five weeks of each instead of one.
  final bool fiveWeeks;

  /// The next time of reminders, and dates from Spendlight, by date. They are
  /// only in the lists: a bill should not take the place of an event in the
  /// large card.
  final List<EventModel> others;

  /// Whether everything is counted in months and years instead of days.
  final bool countsInMonths;

  /// In the order of the user. All of them, whatever is chosen above the events.
  final List<FolderSummary> folders;

  /// The reminders that are due or late now, the oldest first, whatever is
  /// chosen above the events.
  final List<DatedCare> due;

  /// Whether there are reminders at all.
  final bool hasCare;

  /// The events below the large one, which is the first of them: without it, the
  /// list would seem to begin with the wrong one. Unless there is no other event.
  late final List<EventGroup> groups = _groups();

  List<EventGroup> _groups() {
    if (sorted case final List<EventModel> sorted) {
      return <EventGroup>[
        if (sorted.isNotEmpty) (title: sort.label, events: sorted),
      ];
    }
    final bool isOnly = <EventModel>[
      ...this.pinned,
      ...coming,
      ...past,
      ...others,
    ]
        .every((EventModel e) => e.id == next?.id);
    final EventModel? first = isOnly ? null : next;
    // One that counts up as well is among the pinned with its days since, and
    // counts down with those ahead, like the others.
    final bool isPinned = first != null &&
        first.isPinned &&
        !this.pinned.any((EventModel e) => e.id == first.id);
    final List<EventModel> pinned = <EventModel>[
      if (isPinned) first,
      ...this.pinned,
    ];
    final List<EventModel> soon = <EventModel>[];
    final List<EventModel> later = <EventModel>[];
    for (final EventModel event in _byDate(<EventModel>[
      if (first != null && !isPinned) first,
      ...coming,
    ])) {
      // Today and the six days after it: the next one has the same name.
      (DateHelpers.daysBetween(today, eventDate(event)) > 6 ? later : soon)
          .add(event);
    }
    return <EventGroup>[
      if (pinned.isNotEmpty) (title: 'Pinned', events: pinned),
      if (soon.isNotEmpty) (title: 'This week', events: soon),
      if (later.isNotEmpty)
        (title: soon.isEmpty ? 'Coming up' : 'Later', events: later),
      if (past.isNotEmpty) (title: 'Days since', events: past),
    ];
  }

  /// [events], which are sorted already, with [others] between them. After the
  /// events of the same day.
  List<EventModel> _byDate(List<EventModel> events) {
    if (others.isEmpty) return events;
    final List<EventModel> all = <EventModel>[];
    int next = 0;
    for (final EventModel event in events) {
      final DateTime day = DateHelpers.normalizeDay(eventDate(event));
      while (next < others.length && others[next].date.isBefore(day)) {
        all.add(others[next++]);
      }
      all.add(event);
    }
    return all..addAll(others.skip(next));
  }

  /// Everything there is to look forward to, for browsing: by date, as there are
  /// no headings that would explain another order.
  late final List<EventModel> ahead = _ahead();

  /// Those to leaf through in the large card: the first of [ahead], and the next
  /// milestone if it comes later than all of them.
  late final List<EventModel> large = <EventModel>[
    ...ahead.take(_largeCount),
    if (!ahead.take(_largeCount).any(isMilestone))
      ...ahead.skip(_largeCount).where(isMilestone).take(1),
  ];

  static const int _largeCount = 8;

  List<EventModel> _ahead() {
    // Each date is worked out once, not for every comparison.
    final List<DatedEvent> others = <DatedEvent>[
      for (final EventModel event in <EventModel>[
        ...pinned.where((EventModel e) => aheadOf(e, today) == e),
        ...coming,
      ])
        (event: event, next: eventDate(event)),
    ]..sort(byNextDate);
    return <EventModel>[
      if (next case final EventModel next) next,
      for (final DatedEvent item in others) item.event,
    ];
  }

  final List<HabitModel> habits;

  /// Without the next event, which is already shown large.
  final List<Insight> insights;

  /// All events, past ones included.
  final int eventCount;

  int get onStreak =>
      habits.where((HabitModel h) => h.currentStreakOn(today) > 0).length;

  /// "1 of 3 done today · 2 on a streak", or null without habits.
  String? get habitSummary => habits.isEmpty
      ? null
      : <String>[
          '$doneToday of ${habits.length} done today',
          if (onStreak > 0) '$onStreak on a streak',
        ].join(' · ');

  bool get hasEvents => next != null || pinned.isNotEmpty || past.isNotEmpty;
  int get doneToday =>
      habits.where((HabitModel h) => h.isCheckedOn(today)).length;
}

/// [used] without doubles, in the order of the form, with unknown ones from a
/// backup at the end.
List<String> usedCategories(Iterable<String> used) {
  final Set<String> all = used.toSet();
  return <String>{...AppConstants.predefinedCategories, ...all}
      .where(all.contains)
      .toList();
}

/// All events and habits, whatever the main screen is set to show. Pinned events
/// are in the order of the others, for lists without headings.
final Provider<LookData> lookDataProvider =
    Provider<LookData>((Ref ref) => lookDataOf(
          ref.watch(datedEventsProvider),
          ref.watch(todayProvider),
          habits: ref.watch(habitsProvider),
          insights: ref.watch(insightsProvider),
          pinsFirst: false,
          withMilestones: false,
        ));

int _latestFirst(EventModel a, EventModel b) {
  final int byDate = eventDate(b).compareTo(eventDate(a));
  return byDate != 0 ? byDate : byTitle(a, b);
}

/// [all] must be sorted by next occurrence. Only events of [category] are
/// listed, if it is given. The next milestones are listed like events.
LookData lookDataOf(
  List<DatedEvent> all,
  DateTime today, {
  required List<HabitModel> habits,
  required List<Insight> insights,
  String? category,
  List<String> categories = const <String>[],
  EventSort sort = EventSort.nearest,
  LookLayout layout = LookLayout.list,
  bool fiveWeeks = false,
  bool countsInMonths = false,
  List<EventModel> others = const <EventModel>[],
  List<FolderSummary> folders = const <FolderSummary>[],
  List<DatedCare> care = const <DatedCare>[],
  FolderOffer? offer,
  int birthdaysOver = 0,
  bool pinsFirst = true,
  bool withMilestones = true,
}) {
  final List<DatedEvent> listed = category == null
      ? all
      : all.where((DatedEvent e) => e.event.category == category).toList();
  final List<EventModel> coming = <EventModel>[];
  final List<EventModel> past = <EventModel>[];
  final List<EventModel> pinned = <EventModel>[];
  final List<EventModel> pinnedPast = <EventModel>[];
  EventModel? next;
  final List<DatedEvent> shown = !withMilestones
      ? listed
      : (<DatedEvent>[
          ...listed,
          for (final EventModel milestone
              in nextMilestones(listed.map((DatedEvent e) => e.event), today))
            (event: milestone, next: milestone.date),
        ]..sort(byNextDate));
  for (final (:EventModel event, next: _) in shown) {
    final EventModel? ahead = aheadOf(event, today);
    final bool isPinned = pinsFirst && event.isPinned;
    // Counts up, whether or not it comes again.
    if (ahead != event) (isPinned ? pinnedPast : past).add(event);
    if (ahead == null) continue;
    if (next == null) {
      next = ahead;
    } else if (isPinned && ahead == event) {
      pinned.add(event);
    } else {
      coming.add(ahead);
    }
  }
  return LookData(
    today: today,
    next: next,
    pinned: pinned..addAll(pinnedPast..sort(_latestFirst)),
    coming: coming,
    past: past..sort(_latestFirst),
    sorted: sort == EventSort.nearest
        ? null
        : <EventModel>[
            for (final DatedEvent e in sortEvents(listed, sort))
              // With the date it is sorted by, not the one it counts from.
              sort == EventSort.farthest
                  ? aheadOf(e.event, today) ?? e.event
                  : e.event,
          ],
    sort: sort,
    category: category,
    categories: categories,
    layout: layout,
    fiveWeeks: fiveWeeks,
    countsInMonths: countsInMonths,
    others: category == null
        ? others
        : <EventModel>[
            // Reminders have no category.
            for (final EventModel e in others)
              if (e.category == category && category != 'Other') e,
          ],
    habits: habits,
    // The large event is the one that comes up. The others are about all
    // events.
    insights: category != null
        ? const <Insight>[]
        : <Insight>[
            // One question at a time.
            if (birthdaysOver > 0)
              Insight.birthdays(birthdaysOver)
            else if (offer != null)
              Insight.offer(offer),
            ...insights.where((Insight i) => i.kind != InsightKind.comingUp),
          ],
    folders: folders,
    due: <DatedCare>[...care.where((DatedCare c) => c.status.isOpen)],
    hasCare: care.isNotEmpty,
    eventCount: all.length,
  );
}

/// The events of a folder, sorted by next occurrence, below the headings of the
/// main screen. There is no large one here, so all that are ahead are together.
List<EventGroup> folderGroups(List<DatedEvent> contents, DateTime today) {
  final List<EventModel> coming = <EventModel>[];
  final List<EventModel> past = <EventModel>[];
  for (final (:EventModel event, next: _) in contents) {
    final EventModel? ahead = aheadOf(event, today);
    if (ahead != null) coming.add(ahead);
    if (ahead != event) past.add(event);
  }
  past.sort(_latestFirst);
  return <EventGroup>[
    if (coming.isNotEmpty) (title: 'Coming up', events: coming),
    if (past.isNotEmpty) (title: 'Days since', events: past),
  ];
}

/// "best 12", or "your best" if that is the streak now.
String? bestStreakText(HabitModel habit, DateTime today) =>
    habit.longestStreak < 2
        ? null
        : habit.longestStreak > habit.currentStreakOn(today)
            ? 'best ${habit.longestStreak}'
            : 'your best';

/// "3 days in a row, best 12".
String habitStreakText(HabitModel habit, DateTime today) {
  final int streak = habit.currentStreakOn(today);
  final String? best = bestStreakText(habit, today);
  return <String>[
    if (streak > 0)
      '${DateHelpers.plural(streak, 'day')} in a row'
    else if (habit.checkIns.isEmpty)
      'Start today'
    else
      'Start again today',
    if (best != null) best,
  ].join(', ');
}

/// The [stored] colour of an event, folder or habit as it is drawn with the
/// accent of the user. Every look has to go through this one.
Color lookColour(BuildContext context, int stored) =>
    LookStyle.of(context).scheme?.colourOf(stored) ??
    Color(stored | 0xFF000000);

/// A version of [color] that can be told from [ground]: 3 to 1 for shapes, 4.5
/// to 1 for text.
Color readableOn(Color ground, Color color, {double contrast = 3}) {
  final bool dark = ground.computeLuminance() < 0.18;
  double ratio(Color c) {
    final double a = c.computeLuminance() + 0.05;
    final double b = ground.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  HSLColor hsl = HSLColor.fromColor(color.withValues(alpha: 1));
  while (ratio(hsl.toColor()) < contrast &&
      (dark ? hsl.lightness < 1 : hsl.lightness > 0)) {
    hsl = hsl
        .withLightness((hsl.lightness + (dark ? 0.02 : -0.02)).clamp(0.0, 1.0));
  }
  return hsl.toColor();
}

/// Black or white, whichever can be read better on [color].
Color inkOn(Color color) =>
    color.computeLuminance() > 0.179 ? Colors.black : Colors.white;

/// What can be done on the main screens. Handled the same way in every look.
abstract interface class LookActions {
  void openEvent(EventModel event);

  /// Checks a habit in for today, or takes it back.
  void toggleHabit(HabitModel habit);
  void openHabit(HabitModel habit);
  void addEvent();
  void addHabit();
  void search();

  /// Lists only the events of [category], or all of them again.
  void showCategory(String? category);
  void openFolder(Folder folder);
  void openCare(CareTask task);

  /// Opens the page with all reminders.
  void showAllCare();

  /// Opens the page for a new folder, prepared for [kind] if it is given.
  void addFolder([FolderKind? kind]);

  /// Never offers such a folder again.
  void refuseFolder(FolderKind kind);

  /// Makes the birthdays that are over come back every year.
  void repeatBirthdays();

  /// Never asks for that again.
  void refuseBirthdays();

  /// Counts everything in months and years, or in days.
  void countInMonths(bool on);

  /// Shows five weeks of each habit in the list instead of one, or back.
  void toggleFiveWeeks();
}

/// What a tap on [insight] does, or null if there is nothing to open.
VoidCallback? insightTap(Insight insight, LookActions actions) =>
    switch (insight) {
      Insight(:final EventModel event) => () => actions.openEvent(event),
      Insight(:final HabitModel habit) => () => actions.openHabit(habit),
      Insight(:final FolderOffer offer) => () => actions.addFolder(offer.kind),
      Insight(isAboutBirthdays: true) => actions.repeatBirthdays,
      _ => null,
    };

/// Closes [insight] for good, if it is a question.
VoidCallback? insightRefusal(Insight insight, LookActions actions) {
  if (insight.isAboutBirthdays) return actions.refuseBirthdays;
  final FolderOffer? offer = insight.offer;
  return offer == null ? null : () => actions.refuseFolder(offer.kind);
}

/// The page a colour or bar is for.
enum LookPage { today, habits, reminders, settings, event, form, folder }

/// The pages of the bar, from left to right.
const List<LookPage> lookTabs = <LookPage>[
  LookPage.today,
  LookPage.habits,
  LookPage.reminders,
  LookPage.settings,
];

/// How a look draws the parts that make it what it is. The views only draw:
/// data comes in as arguments, and every tap goes to [LookActions].
abstract class LookViews {
  const LookViews();

  LookStyle style(Brightness brightness);

  /// Set if the look is the same by day and by night.
  Brightness? get onlyBrightness => null;

  /// Behind the whole page, status bar included. [event] on its own page.
  Color pageColor(BuildContext context, LookPage page, {EventModel? event});

  /// Behind the status bar where a page has scrolled below it, and behind the
  /// search. Null if there is nothing behind them but the page. [event] on its
  /// own page.
  Color? barColor(BuildContext context, {EventModel? event}) => null;

  /// The first tab, as slivers of one scroll view. Starts below the status bar
  /// unless [drawsBehindStatusBar]. [notice] goes near the top if it is set.
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice});

  /// Groups of events with their headings, as slivers. [trailing] is at the end
  /// of the first heading.
  List<Widget> eventGroups(BuildContext context, List<EventGroup> groups,
      LookLayout layout, ValueChanged<EventModel> onOpen,
      {Widget? trailing});

  /// The top of the page of a folder, up to the edges of the screen, status bar
  /// included.
  Widget folderHeader(BuildContext context, FolderSummary folder,
          {required Widget back, required List<Widget> actions}) =>
      FolderHeader(folder: folder, back: back, actions: actions);

  /// The folder being made or changed, above the form.
  Widget folderFormHeader(BuildContext context, Folder draft,
          {required String title, required Widget close}) =>
      FolderFormHeader(draft: draft, title: title, close: close);

  /// Until the user chooses one.
  LookLayout get usualLayout => LookLayout.list;

  bool drawsBehindStatusBar(LookPage page) => false;

  List<Widget> habits(BuildContext context, LookData data, LookActions actions);

  /// The finished colour of [habit] for its weeks. Null for one made from its
  /// own colour so that it can be seen.
  Color? habitColor(BuildContext context, HabitModel habit) => null;

  /// The top of the settings and of the reminders, up to the edges of the
  /// screen, status bar included. [back] is given if the page is no tab, and
  /// [isOff] is set while the phone keeps the reminders back. Null for the
  /// plain header of these pages.
  Widget? pageHeader(BuildContext context, LookPage page,
          {required String title,
          required String subtitle,
          Widget? back,
          bool isOff = false}) =>
      null;

  /// The buttons at the top of the page of a habit, up to the edges of the
  /// screen, status bar included. Null for a plain bar.
  Widget? habitHeader(BuildContext context, HabitModel habit,
          {required Widget back, required List<Widget> actions}) =>
      null;

  /// A result of the search, up to the edges of the screen. [text] says when it
  /// is, and its category. Null for a plain row.
  Widget? searchRow(BuildContext context, EventModel event, String text,
          VoidCallback onTap) =>
      null;

  /// Above "Nothing found".
  Widget? emptyPicture(BuildContext context) => null;

  /// Name, large number and date, on the page of an event. [onBack] and
  /// [actions] are the buttons of the page.
  Widget eventHeader(BuildContext context, EventModel event,
      {required Widget back, required List<Widget> actions});

  /// The event being written, above the form.
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close});

  /// The bar with the [lookTabs] and the add button.
  Widget navBar(BuildContext context,
      {required LookPage page,
      required ValueChanged<LookPage> onPage,
      required VoidCallback onAdd});

  /// A small picture for the settings, about 100 wide and 180 high.
  Widget thumbnail(BuildContext context);
}
