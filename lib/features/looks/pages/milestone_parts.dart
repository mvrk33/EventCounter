import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import '../views/scene_art.dart';
import 'look_parts.dart';

SceneArt _artOf(BuildContext context, EventModel event, Milestone milestone) =>
    SceneArt.of(milestoneEvent(event, milestone), Theme.of(context).brightness,
        LookStyle.of(context).scheme);

/// The milestones on the page of [event]: the next one on a card in its colour,
/// then those after it, and the last ones that were reached.
class MilestoneList extends StatelessWidget {
  const MilestoneList({
    super.key,
    required this.event,
    required this.ahead,
    required this.reached,
    required this.today,
  });

  final EventModel event;

  /// Never empty.
  final List<Milestone> ahead;
  final List<Milestone> reached;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _NextMilestone(event: event, milestone: ahead.first, today: today),
          for (final Milestone milestone in ahead.skip(1))
            _row(
              context,
              isCalm(event) ? 'spiral_calendar' : SceneArt.medal,
              milestone,
              DateHelpers.plural(
                  DateHelpers.daysBetween(today, milestone.day), 'day'),
            ),
          for (final Milestone milestone in reached)
            _row(
                context,
                isLoss(event) ? 'spiral_calendar' : 'check_mark_button',
                milestone,
                isLoss(event) ? '' : 'reached',
                isReached: true),
        ],
      );

  Widget _row(
      BuildContext context, String picture, Milestone milestone, String trail,
      {bool isReached = false}) {
    final Color dim = LookStyle.of(context).dim;
    final Widget end = Text(trail,
        style: quietText(context, 15,
            weight: isReached ? FontWeight.w400 : FontWeight.w600,
            color: isReached ? dim : null));
    final bool tight = isTight(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(
          spacing: 14,
          children: <Widget>[
            FluentPicture(picture, 30),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(milestone.label,
                      style: quietText(context, 16,
                          weight: FontWeight.w600, height: 1.3)),
                  Text(longDate(milestone.day),
                      style: quietText(context, 14, height: 1.35, color: dim)),
                  if (tight) end,
                ],
              ),
            ),
            if (!tight) end,
          ],
        ),
      ),
    );
  }
}

class _NextMilestone extends StatelessWidget {
  const _NextMilestone(
      {required this.event, required this.milestone, required this.today});

  final EventModel event;
  final Milestone milestone;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final int left = DateHelpers.daysBetween(today, milestone.day);
    final int all = DateHelpers.daysBetween(event.date, milestone.day);
    TextStyle white(double size, FontWeight weight, [double height = 1.3]) =>
        quietText(context, size,
            weight: weight, height: height, color: Colors.white);
    final Widget count = left == 0
        ? Text('Today', style: white(18, FontWeight.w700))
        : Text.rich(
            TextSpan(children: <InlineSpan>[
              TextSpan(text: '$left\n', style: white(24, FontWeight.w700, 1.1)),
              TextSpan(
                  text: '${left == 1 ? 'day' : 'days'} '
                      '${isLoss(event) ? 'until' : 'to go'}',
                  style: white(13, FontWeight.w500)),
            ]),
            textAlign: isTight(context) ? null : TextAlign.end,
          );
    return MergeSemantics(
      child: WaveCard(
        color: _artOf(context, event, milestone).cardColour,
        radius: 20,
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: <Widget>[
              Row(
                spacing: 12,
                children: <Widget>[
                  FluentPicture(
                      isCalm(event)
                          ? _artOf(context, event, milestone).pictures.large
                          : SceneArt.medal,
                      42),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(milestone.label,
                            style: white(17, FontWeight.w700)),
                        Text(longDate(milestone.day),
                            style: white(14, FontWeight.w400)),
                        if (isTight(context)) count,
                      ],
                    ),
                  ),
                  if (!isTight(context)) count,
                ],
              ),
              // What is left is said in words already.
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: all <= 0 ? 0 : (all - left) / all,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(4),
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.28),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
