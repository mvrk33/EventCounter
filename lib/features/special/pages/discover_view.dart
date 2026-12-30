import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../great_day_events.dart';
import '../great_day_words.dart';
import '../my_days.dart';
import '../waiting_days.dart';
import '../widgets/night_sky.dart';
import '../widgets/special_parts.dart';
import '../widgets/tonight.dart';
import 'festivals_page.dart';
import 'firsts_page.dart';
import 'great_days_page.dart';
import 'kumbh_page.dart';
import 'people_page.dart';
import 'pushkaralu_page.dart';
import 'sky_of_day.dart';
import 'sky_page.dart';

/// Opens the list of great days, of which one can be added as an event.
Future<void> openGreatDays(BuildContext context) =>
    openPage<void>(context, const GreatDaysPage());

/// Festivals, rivers, the sky, great people and firsts: what the Events page
/// shows below its titles when "Discover" is chosen. Goes into a scroll view.
class DiscoverView extends ConsumerStatefulWidget {
  const DiscoverView({super.key});

  @override
  ConsumerState<DiscoverView> createState() => _DiscoverViewState();
}

class _DiscoverViewState extends ConsumerState<DiscoverView> {
  static const int _few = 3;

  bool _showsAll = false;

  @override
  Widget build(BuildContext context) {
    final List<Meeting> meetings = ref.watch(meetingsProvider);
    final List<Meeting> shown =
        _showsAll ? meetings : meetings.take(_few).toList();
    final List<WaitedDay> waiting = <WaitedDay>[
      for (final WaitedDay one in ref.watch(waitedDaysProvider))
        if (!one.day.isExact) one,
    ];
    return SliverMainAxisGroup(
      slivers: <Widget>[
        for (final MovedDay moved in ref.watch(movedDaysProvider))
          SliverToBoxAdapter(child: LookWidth(child: MovedDayNotice(moved))),
        for (final WaitedDay found in ref.watch(foundDaysProvider))
          SliverToBoxAdapter(child: LookWidth(child: FoundDayNotice(found))),
        if (meetings.isNotEmpty) ...<Widget>[
          const SliverToBoxAdapter(child: SpecialTitle('Meets your days')),
          SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (_, int i) {
              final (:GreatDay great, :MyDay mine) = shown[i];
              return SpecialBox(
                below: i == shown.length - 1 ? 0 : 10,
                child: GreatDayRow(great,
                    title: '${great.name}, '
                        '${DateFormat('d MMMM').format(mine.day)}',
                    text: onWhoseDay(mine)),
              );
            },
          ),
          if (meetings.length > _few)
            SliverToBoxAdapter(
              child: Center(
                child: TextButton(
                  onPressed: () => setState(() => _showsAll = !_showsAll),
                  child: Text(
                      _showsAll ? 'Show fewer' : 'Show all ${meetings.length}'),
                ),
              ),
            ),
        ],
        if (waiting.isNotEmpty) ...<Widget>[
          const SliverToBoxAdapter(child: SpecialTitle('Waiting for the day')),
          for (final WaitedDay one in waiting)
            specialSliver(GreatDayRow(one.day),
                below: one == waiting.last ? 0 : 10),
        ],
        const SliverToBoxAdapter(child: SpecialTitle('Plan ahead')),
        specialSliver(const _PlanAhead(), below: 28),
      ],
    );
  }
}

/// The Moon of tonight, and how much more there is to know about today.
class TodaySkyCard extends ConsumerWidget {
  const TodaySkyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    final MoonNight moon = facts.moonOn(today);
    final int more = facts
        .on(today, choice: ref.watch(factChoiceProvider))
        .where((DayFact fact) => !fact.id.startsWith('moon'))
        .length;
    Text words(String text, double size, [FontWeight? weight]) => Text(text,
        textScaler: quietScaler(context, size, 34),
        style: quietText(context, size,
            weight: weight ?? FontWeight.w400,
            height: 1.3,
            color: Colors.white));
    return Semantics(
      container: true,
      button: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: nightGradient),
          child: CustomPaint(
            painter: const StarsPainter(seed: 61, count: 46),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => openSky(context, day: today),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 128),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Row(
                      spacing: 12,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 5,
                            children: <Widget>[
                              words(longDate(today), 14),
                              words('${moon.name} tonight', 20,
                                  FontWeight.w700),
                              words(moreAboutToday(more), 14),
                            ],
                          ),
                        ),
                        MoonPicture(moon, isTight(context) ? 48 : 78),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Six large cards, two side by side.
class _PlanAhead extends ConsumerWidget {
  const _PlanAhead();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    // As far as the rarest of them.
    final List<GreatDay> all =
        facts.greatDays(today, DateTime(today.year + 13, 12, 31));
    GreatDay? next(bool Function(GreatDay) test) => all.where(test).firstOrNull;
    final GreatDay? river = next(isPushkaralu);
    final GreatDay? kumbh = next(isKumbh);
    final GreatDay? sky = next(isEclipse);
    String at(GreatDay day) => day.isExact
        ? DateFormat(day.start.year == today.year ||
                    day.start.difference(today).inDays < 330
                ? 'd MMMM'
                : 'd MMMM y')
            .format(day.start)
        : whenOf(day);
    List<Widget> tiles({required bool isNarrow}) => <Widget>[
      _PlanTile('sparkles', 'Festivals of the year',
          '${firstFestivalYear(today)} to $lastFestivalYear',
          color: const Color(0xFFB8541F), isNarrow: isNarrow,
          page: const FestivalsPage()),
      _PlanTile(
          'water_wave',
          'Pushkaralu',
          river == null
              ? 'Twelve rivers'
              : '${riverOf(river)} is ${isNow(river, today) ? 'now' : 'next'}',
          color: riverBlue,
          isNarrow: isNarrow,
          page: const PushkaraluPage()),
      _PlanTile(
          'sunrise_over_mountains',
          'Kumbh Mela',
          kumbh == null
              ? 'Four places'
              : '${placeOf(kumbh)} ${inWords(kumbh, today)}',
          color: const Color(0xFF7A3F9C),
          isNarrow: isNarrow,
          page: const KumbhPage()),
      _PlanTile('telescope', 'The sky',
          sky == null ? 'The Moon and more' : 'Eclipse, ${at(sky)}',
          color: const Color(0xFF27306E), isNarrow: isNarrow,
          page: const SkyPage()),
      _PlanTile('crown', 'Great people', 'Who shares your day',
          color: const Color(0xFF8A5A12),
          isNarrow: isNarrow,
          page: const PeoplePage()),
      _PlanTile('rocket', 'Firsts of humanity', 'What happened when',
          color: const Color(0xFFA92440),
          isNarrow: isNarrow,
          page: const FirstsPage()),
    ];
    if (isTight(context)) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: tiles(isNarrow: false));
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        // Without the space at the sides of each.
        final double width = (box.maxWidth - 10) / 2 - 24;
        double fit(double width) => fitOfWords(
            context,
            // The longest words of all titles.
            'Festivals Pushkaralu humanity',
            _PlanTile.titleStyle(context),
            _PlanTile.titleScaler(context),
            width);
        // The same in all of them.
        final bool isNarrow = fit(width - _PlanTile.pictureSize - 6) < 1;
        if (isNarrow && fit(width) < 1) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: tiles(isNarrow: false));
        }
        final List<Widget> all = tiles(isNarrow: isNarrow);
        return Column(
          spacing: 10,
          children: <Widget>[
            for (int i = 0; i < all.length; i += 2)
              EvenHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: <Widget>[
                    Expanded(child: all[i]),
                    Expanded(child: all[i + 1]),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile(this.picture, this.title, this.text,
      {required this.color, required this.page, required this.isNarrow});

  final String picture;
  final String title;
  final String text;
  final Color color;
  final Widget page;

  /// Whether the title needs the whole width, and the picture stands below it.
  final bool isNarrow;

  static const double pictureSize = 42;

  static TextStyle titleStyle(BuildContext context) => quietText(context, 16,
      weight: FontWeight.w700, height: 1.2, color: Colors.white);
  static TextScaler titleScaler(BuildContext context) =>
      quietScaler(context, 16, 30);

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        child: WaveCard(
          color: cardColour(color),
          radius: 20,
          margin: EdgeInsets.zero,
          onTap: () => openPage<void>(context, page),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 92),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 10, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 4,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: <Widget>[
                      Expanded(
                        child: Text(title,
                            textScaler: titleScaler(context),
                            style: titleStyle(context)),
                      ),
                      if (!isNarrow)
                        FluentPicture(picture, pictureSize, isOnColour: true),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 6,
                    children: <Widget>[
                      Expanded(
                        child: Text(text,
                            style: quietText(context, 13,
                                height: 1.25, color: Colors.white)),
                      ),
                      if (isNarrow) FluentPicture(picture, 32, isOnColour: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
