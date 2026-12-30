import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/views/quiet_parts.dart';
import '../../looks/views/top_sliver.dart';
import '../day_facts.dart';
import '../pages/sky_of_day.dart';
import 'night_sky.dart';

/// The night sky behind the top of Discover.
class TonightGround extends StatelessWidget {
  const TonightGround({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(gradient: nightGradient),
        child: CustomPaint(
          painter: StarsPainter(seed: 61, count: 90),
          child: SizedBox.expand(),
        ),
      );
}

const List<String> _numbers = <String>[
  'no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', //
  'nine',
];

/// "And six more things about today".
String moreAboutToday(int more) => more == 0
    ? 'Tap for the sky of today'
    : 'And ${more < 10 ? _numbers[more] : more} more '
        '${more == 1 ? 'thing' : 'things'} about today';

/// How much there is to know of today besides the Moon.
int _countOfToday(WidgetRef ref) => ref
    .watch(dayFactsProvider)
    .on(ref.watch(todayProvider), choice: ref.watch(factChoiceProvider))
    .where((DayFact fact) => !fact.id.startsWith('moon'))
    .length;

/// The Moon of tonight in the sky of Discover. A tap tells what is special about
/// today.
class TonightPicture extends ConsumerWidget {
  const TonightPicture({super.key, this.margin = 0});

  final double margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    // Nothing is known of tonight before the facts are read.
    final bool isKnown = facts is! NoFacts;
    final MoonNight moon = facts.moonOn(today);
    final double moonSize = isTight(context) ? 64 : 104;
    Text words(String text, double size, [FontWeight? weight]) => Text(text,
        textScaler: quietScaler(context, size, 36),
        style: quietText(context, size,
            weight: weight ?? FontWeight.w400,
            height: 1.3,
            color: Colors.white));
    return Semantics(
      container: true,
      button: isKnown,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: isKnown ? () => openSky(context, day: today) : null,
          child: Container(
            constraints: BoxConstraints(
                minHeight: math.min(
                    206, MediaQuery.sizeOf(context).height * 0.36)),
            padding: EdgeInsets.fromLTRB(margin + 24, 8, margin + 24,
                TopSliver.sheetOverlap + 14),
            child: Row(
              spacing: 14,
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: <Widget>[
                      words(longDate(today), 14.5),
                      if (isKnown) ...<Widget>[
                        words('${moon.name} tonight', 25, FontWeight.w700),
                        words(moreAboutToday(_countOfToday(ref)), 14.5),
                      ] else
                        words('What makes a day special', 25, FontWeight.w700),
                    ],
                  ),
                ),
                if (isKnown) MoonPicture(moon, moonSize),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The same in one line, for the page that is scrolled.
class TonightCard extends ConsumerWidget {
  const TonightCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    final MoonNight moon = facts.moonOn(today);
    final bool isKnown = facts is! NoFacts;
    Text line(String text, double size, FontWeight weight) => Text(text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textScaler:
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
        style: quietText(context, size,
            weight: weight, height: 1.3, color: Colors.white));
    return Semantics(
      container: true,
      button: isKnown,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: isKnown ? () => openSky(context, day: today) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              spacing: 13,
              children: <Widget>[
                if (isKnown) MoonPicture(moon, 38),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      line(isKnown ? '${moon.name} tonight' : 'Discover', 16.5,
                          FontWeight.w700),
                      line(longDate(today), 13, FontWeight.w400),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
