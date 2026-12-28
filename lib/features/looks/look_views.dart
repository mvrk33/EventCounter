import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart';
import '../events/providers/insights_provider.dart';
import '../habits/models/habit_model.dart';
import '../habits/providers/habits_provider.dart';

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
    this.shadow = const <BoxShadow>[],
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
  final List<BoxShadow> shadow;
  final LookFont heading;
  final LookFont body;

  static LookStyle of(BuildContext context) =>
      Theme.of(context).extension<LookStyle>()!;

  BoxDecoration get cardBox => BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.fromBorderSide(
            outline == BorderSide.none ? BorderSide(color: line) : outline),
        boxShadow: shadow,
      );

  @override
  LookStyle copyWith() => this;

  @override
  LookStyle lerp(covariant LookStyle? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// The count of an event, split so that every look can set the number large.
@immutable
class EventCount {
  const EventCount._(this.number, this.unit, this.isPast, this.isToday);

  factory EventCount.of(EventModel event) {
    final EventCountUnit unit = DateHelpers.eventDisplayUnit(event);
    final int value = DateHelpers.eventCountValue(event, unit: unit).abs();
    return EventCount._(
      value,
      DateHelpers.unitLabel(unit, value),
      !DateHelpers.isCountingDown(event),
      DateHelpers.sameDay(DateHelpers.effectiveDate(event), DateTime.now()),
    );
  }

  final int number;

  /// "day", "days", "months" and so on.
  final String unit;
  final bool isPast;
  final bool isToday;

  /// What to show large. Without separators, as in "1890".
  String get numberText => isToday ? 'Today' : '$number';

  /// "days to go" or "days since"; empty today.
  String get phrase => isToday ? '' : '$unit ${isPast ? 'since' : 'to go'}';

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

/// What the main screens show, in the order they show it.
@immutable
class LookData {
  const LookData({
    required this.today,
    required this.next,
    required this.coming,
    required this.past,
    required this.habits,
    this.insights = const <Insight>[],
    this.eventCount = 0,
    this.thisWeek = 0,
  });

  final DateTime today;

  /// The star of the first screen: the nearest event, if any is still ahead.
  final EventModel? next;

  /// The others that are ahead: pinned ones first, then by date.
  final List<EventModel> coming;

  /// The most recent first; pinned ones before the others. Those that repeat
  /// are also ahead, where they count down to the next time.
  final List<EventModel> past;
  final List<HabitModel> habits;

  /// Without the next event, which is already shown large.
  final List<Insight> insights;

  /// All events, past ones included.
  final int eventCount;

  /// Those from today until this day next week.
  final int thisWeek;

  /// "12 events · 3 this week", or null without events.
  String? get eventSummary => eventCount == 0
      ? null
      : <String>[
          DateHelpers.plural(eventCount, 'event'),
          if (thisWeek > 0) '$thisWeek this week',
        ].join(' · ');

  int get onStreak =>
      habits.where((HabitModel h) => h.currentStreakOn(today) > 0).length;

  /// "1 of 3 done today · 2 on a streak", or null without habits.
  String? get habitSummary => habits.isEmpty
      ? null
      : <String>[
          '$doneToday of ${habits.length} done today',
          if (onStreak > 0) '$onStreak on a streak',
        ].join(' · ');

  bool get hasEvents => next != null || past.isNotEmpty;
  int get doneToday =>
      habits.where((HabitModel h) => h.isCheckedOn(today)).length;
}

final Provider<LookData> lookDataProvider = Provider<LookData>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  final List<DatedEvent> all = ref.watch(datedEventsProvider);
  final List<EventModel> ahead = <EventModel>[];
  final List<EventModel> past = <EventModel>[];
  for (final (:EventModel event, :DateTime next) in all) {
    // An event made for today counts up already, but it is the star of the day.
    if (DateHelpers.isCountingDown(event) ||
        DateHelpers.sameDay(eventDate(event), today)) {
      ahead.add(event);
      continue;
    }
    past.add(event);
    // A repeating event that counts up, such as a wedding, comes again.
    if (!next.isBefore(today)) {
      ahead.add(event.copyWith(mode: EventMode.countdown));
    }
  }
  past.sort(
      (EventModel a, EventModel b) => eventDate(b).compareTo(eventDate(a)));
  List<EventModel> pinnedFirst(Iterable<EventModel> events) => <EventModel>[
        ...events.where((EventModel e) => e.isPinned),
        ...events.where((EventModel e) => !e.isPinned),
      ];
  return LookData(
    today: today,
    next: ahead.firstOrNull,
    coming: pinnedFirst(ahead.skip(1)),
    past: pinnedFirst(past),
    habits: ref.watch(habitsProvider),
    insights: ref
        .watch(insightsProvider)
        .where((Insight i) => i.kind != InsightKind.comingUp)
        .toList(),
    eventCount: all.length,
    thisWeek: countThisWeek(all, today),
  );
});

/// "best 12", if the best streak of [habit] was longer than the one now.
String? bestStreakText(HabitModel habit, DateTime today) =>
    habit.longestStreak >= 2 &&
            habit.longestStreak > habit.currentStreakOn(today)
        ? 'best ${habit.longestStreak}'
        : null;

/// What can be done on the main screens. Handled the same way in every look.
abstract interface class LookActions {
  void openEvent(EventModel event);

  /// Checks a habit in for today, or takes it back.
  void toggleHabit(HabitModel habit);
  void openHabit(HabitModel habit);
  void addEvent();
  void addHabit();
  void search();
}

/// The page a colour or bar is for.
enum LookPage { today, habits, settings, event, form }

/// How a look draws the parts that make it what it is. The views only draw:
/// data comes in as arguments, and every tap goes to [LookActions].
abstract class LookViews {
  const LookViews();

  LookStyle style(Brightness brightness);

  /// Behind the whole page, status bar included. [event] on its own page.
  Color pageColor(BuildContext context, LookPage page, {EventModel? event});

  /// The first tab, as slivers of one scroll view. Starts below the status bar
  /// unless [drawsBehindStatusBar]. [notice] goes near the top if it is set.
  List<Widget> today(BuildContext context, LookData data, LookActions actions,
      {Widget? notice});

  bool drawsBehindStatusBar(LookPage page) => false;

  List<Widget> habits(BuildContext context, LookData data, LookActions actions);

  /// Name, large number and date, on the page of an event. [onBack] and
  /// [actions] are the buttons of the page.
  Widget eventHeader(BuildContext context, EventModel event,
      {required Widget back, required List<Widget> actions});

  /// The event being written, above the form.
  Widget formHeader(BuildContext context, EventModel draft,
      {required Widget close});

  /// The bar with Today (0), Habits (1), Settings (2) and the add button.
  Widget navBar(BuildContext context,
      {required int tab,
      required ValueChanged<int> onTab,
      required VoidCallback onAdd});

  /// A small picture for the settings, about 100 wide and 180 high.
  Widget thumbnail(BuildContext context);
}
