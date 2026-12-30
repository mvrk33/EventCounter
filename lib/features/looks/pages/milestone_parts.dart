import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../look_views.dart';
import '../views/leap_card.dart' show leapColour;
import '../views/quiet_parts.dart';
import '../views/scene_art.dart';
import 'event_parts.dart';
import 'look_parts.dart';
import 'milestone_page.dart';

/// A point on a [TimeLine]: a milestone with the words for it, short on the line
/// and longer on the card for the next one.
typedef TimePoint = ({Milestone milestone, String title, String long});

/// "22,000 days", but "1000 days".
String milestoneText(String label) {
  final int space = label.indexOf(' ');
  final int? number = int.tryParse(label.substring(0, space < 0 ? 0 : space));
  return number == null || number < 10000
      ? label
      : '${NumberFormat.decimalPattern('en').format(number)}'
          '${label.substring(space)}';
}

/// [day], which is ahead, in this [pattern]: with its year only if there is one
/// more such day before it.
String nearDate(DateTime day, String pattern) => DateFormat(
        DateHelpers.daysBetween(DateTime.now(), day) < 330
            ? pattern
            : '$pattern y')
    .format(day);

/// "4th".
String ordinal(int number) {
  final String end = switch (number % 100) {
    11 || 12 || 13 => 'th',
    _ => switch (number % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' },
  };
  return '$number$end';
}

/// The milestones of [event] for its [TimeLine], birthdays too.
List<TimePoint> timePoints(EventModel event, DateTime today) => <TimePoint>[
      for (final Milestone milestone in timelineOf(event, today, after: 4))
        (
          milestone: milestone,
          title: milestoneText(milestone.label),
          long: isBirthday(event) &&
                  !isLoss(event) &&
                  milestone.label.contains('year')
              ? 'Turns ${milestone.label.split(' ').first}'
              : milestoneText(milestone.label),
        ),
    ];

/// The birthdays that really are on 29 February.
List<TimePoint> leapPoints(EventModel event, DateTime today) => <TimePoint>[
      for (final LeapBirthday birthday in leapBirthdaysOf(event, today))
        (
          milestone: birthday.milestone,
          title: ordinal(birthday.number),
          long: 'Real ${leapNoun(event)} number ${birthday.number}',
        ),
    ];

/// What an event is that comes back every year.
String leapNoun(EventModel event) => isBirthday(event)
    ? 'birthday'
    : event.category == 'Anniversary' ||
            event.title.toLowerCase().contains('anniversary')
        ? 'anniversary'
        : 'day';

/// Milestones side by side on a line of time that scrolls: those that were
/// reached, the next one, larger, and those after it. Below them the next one
/// on a card in the colour of the event. Each opens its page.
class TimeLine extends StatelessWidget {
  const TimeLine({
    super.key,
    required this.event,
    required this.points,
    required this.today,
    this.title = 'Milestones',
    this.note,
  });

  final EventModel event;

  /// By date, with at least one from [today] on.
  final List<TimePoint> points;
  final DateTime today;
  final String title;

  /// At the right of the title.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final int next =
        points.indexWhere((TimePoint p) => !p.milestone.day.isBefore(today));
    final Color color = leapColour(context, event) ??
        SceneArt.of(event, Theme.of(context).brightness,
                LookStyle.of(context).scheme)
            .cardColour;
    return EventCard(
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: CardHeading(title, note: note),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final (int i, TimePoint point) in points.indexed)
                  _Point(
                    event: event,
                    point: point,
                    today: today,
                    // From the next one on, it is still to come.
                    step: i.compareTo(next),
                    isFirst: i == 0,
                    isLast: i == points.length - 1,
                    color: readableOn(LookStyle.of(context).card, color),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _NextCard(
              event: event, point: points[next], today: today, color: color),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({
    required this.event,
    required this.point,
    required this.today,
    required this.step,
    required this.isFirst,
    required this.isLast,
    required this.color,
  });

  final EventModel event;
  final TimePoint point;
  final DateTime today;

  /// Less than 0 if it was reached, 0 for the next one.
  final int step;
  final bool isFirst;
  final bool isLast;
  final Color color;

  static const double _height = 44;

  String get _date {
    final DateTime day = point.milestone.day;
    return step < 0
        ? DateFormat(day.year == today.year ? 'd MMM y' : 'y').format(day)
        // The weekday only where it is near.
        : nearDate(
            day,
            step == 0 && DateHelpers.daysBetween(today, day) < 330
                ? 'EEE d MMM'
                : 'd MMM');
  }

  /// A quiet mark where there is nothing to celebrate.
  Widget _mark(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final double size = step == 0 ? _height : 24;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: step < 0 ? color : style.card,
        shape: BoxShape.circle,
        border: Border.all(
            color: step > 0 ? style.fieldLine ?? style.dim : color, width: 3),
      ),
      child: step == 0
          ? FluentPicture(
              isCalm(event) ? 'spiral_calendar' : SceneArt.medal, 27)
          : step < 0 && !isLoss(event)
              ? Icon(Icons.check_rounded, size: 15, color: inkOn(color))
              : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color faint = Color.lerp(style.card, style.ink, 0.12)!;
    Widget half(Color color, {required bool isEnd}) => Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: color,
              borderRadius: isEnd ? BorderRadius.circular(3) : null,
            ),
          ),
        );
    final DateTime day = point.milestone.day;
    final int ahead = DateHelpers.daysBetween(today, day);
    void open() => openMilestone(context, event.id, point.milestone.label);
    return Semantics(
      container: true,
      button: true,
      label: <String>[
        point.title,
        longDate(day),
        if (step < 0)
          isLoss(event) ? 'over' : 'reached'
        else
          ahead == 0 ? 'today' : 'in ${DateHelpers.plural(ahead, 'day')}',
      ].join(', '),
      excludeSemantics: true,
      onTap: open,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: open,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 88 * textScaleOf(context).clamp(1, 2),
            child: Column(
              children: <Widget>[
                Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    SizedBox(
                      height: _height,
                      child: Row(
                        children: <Widget>[
                          half(step <= 0 ? color : faint, isEnd: isFirst),
                          half(step < 0 ? color : faint, isEnd: isLast),
                        ],
                      ),
                    ),
                    _mark(context),
                  ],
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(point.title,
                      textAlign: TextAlign.center,
                      style: quietText(context, 13,
                          weight: FontWeight.w700, height: 1.3)),
                ),
                Text(_date,
                    textAlign: TextAlign.center,
                    style: quietText(context, 12.5,
                        height: 1.3, color: style.dim)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The next milestone with the days that are left.
class _NextCard extends StatelessWidget {
  const _NextCard({
    required this.event,
    required this.point,
    required this.today,
    required this.color,
  });

  final EventModel event;
  final TimePoint point;
  final DateTime today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final String left = timeTo(event, point.milestone);
    TextStyle white(double size, FontWeight weight) => quietText(context, size,
        weight: weight, height: 1.3, color: Colors.white);
    final bool tight = isTight(context);
    final Widget count = Text(left,
        textAlign: tight ? null : TextAlign.end,
        // An exact count is long.
        style: white(left.length > 10 ? 15.4 : 20, FontWeight.w700));
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: WaveCard(
          color: color,
          radius: 16,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          hasShadow: false,
          onTap: () => openMilestone(context, event.id, point.milestone.label),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(14, 5, 14, 6),
            child: Row(
              spacing: 10,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(point.long, style: white(15.4, FontWeight.w700)),
                      Text(nearDate(point.milestone.day, 'EEEE d MMMM'),
                          style: white(13.3, FontWeight.w400)),
                      if (tight) count,
                    ],
                  ),
                ),
                if (!tight)
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 124),
                      child: count),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
