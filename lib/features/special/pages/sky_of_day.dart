import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/events_provider.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/utils/milestones.dart';
import '../../looks/pages/look_parts.dart' show isTight;
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../fancy.dart';
import '../great_day_words.dart' show nameIn;
import '../my_days.dart';
import '../widgets/night_sky.dart';
import '../widgets/special_parts.dart' show openPage;
import 'share_day_page.dart';

/// Opens the sky and all else that is special about [day] over the page. [event]
/// is the one whose day it is, and [other] a second special day of it. [route] is the
/// name by which it can be found again.
Future<void> openSky(
  BuildContext context, {
  required DateTime day,
  DateTime? other,
  EventModel? event,
  List<Fancy> fancy = const <Fancy>[],
  String? route,
}) {
  final bool isStill = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<void>(
    context: context,
    routeSettings: RouteSettings(name: route),
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x99000000),
    transitionDuration:
        isStill ? Duration.zero : const Duration(milliseconds: 380),
    transitionBuilder: (_, Animation<double> animation, __, Widget child) {
      final CurvedAnimation gentle = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: gentle,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1).animate(gentle),
          child: child,
        ),
      );
    },
    pageBuilder: (_, __, ___) =>
        SkyOfDay(day: day, other: other, event: event, fancy: fancy),
  );
}

/// What can be chosen above the facts. All has everything.
enum SkyTab {
  all('All', <FactKind>{...FactKind.values}),
  festivals('Festivals', <FactKind>{FactKind.festival, FactKind.worldDay}),
  people('People', <FactKind>{FactKind.person}),
  history('History', <FactKind>{FactKind.history}),
  sky('Sky', <FactKind>{FactKind.sky});

  const SkyTab(this.label, this.kinds);
  final String label;
  final Set<FactKind> kinds;
}

class SkyOfDay extends ConsumerStatefulWidget {
  const SkyOfDay(
      {super.key,
      required this.day,
      this.other,
      this.event,
      this.fancy = const <Fancy>[]});

  final DateTime day;
  final DateTime? other;
  final EventModel? event;
  final List<Fancy> fancy;

  @override
  ConsumerState<SkyOfDay> createState() => _SkyOfDayState();
}

class _SkyOfDayState extends ConsumerState<SkyOfDay>
    with SingleTickerProviderStateMixin {
  late DateTime _day = DateHelpers.normalizeDay(widget.day);
  late DateTime? _other =
      widget.other == null ? null : DateHelpers.normalizeDay(widget.other!);
  SkyTab _tab = SkyTab.all;
  late final AnimationController _turn =
      AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn
        ..stop()
        ..value = 0.08;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  /// The event as it is saved, also if a milestone of it was opened.
  EventModel? get _saved {
    final EventModel? event = widget.event;
    if (event == null || !isMilestone(event)) return event;
    final String id = savedEventId(event.id);
    return ref
            .read(eventsProvider)
            .where((EventModel e) => e.id == id)
            .firstOrNull ??
        event;
  }

  List<DayFact> _facts(MoonNight moon) {
    final DayFacts all = ref.watch(dayFactsProvider);
    final FactChoice choice = ref.watch(factChoiceProvider);
    final DateTime today = ref.watch(todayProvider);
    final EventModel? saved = _saved;
    final DateTime? first = saved != null && knowsFirstDay(saved)
        ? DateHelpers.normalizeDay(saved.date)
        : null;
    final List<DayFact> found = all.on(_day,
        begin: first != null && first.isBefore(_day) ? first : null,
        choice: choice);
    final Set<String> known = <String>{
      for (final DayFact fact in found) fact.id,
    };
    return <DayFact>[
      for (final Fancy fancy in widget.fancy)
        if (DateHelpers.sameDay(fancy.day, _day))
          DayFact(
              id: 'own-${fancy.kind.name}',
              kind: FactKind.fancy,
              title: fancy.title,
              text: fancy.text,
              picture: 'sparkles',
              weight: 3),
      for (final DayFact fact in found)
        // Said already, with more about this event.
        if (fact.kind != FactKind.fancy ||
            !widget.fancy.any((Fancy f) =>
                f.title == fact.title && DateHelpers.sameDay(f.day, _day)))
          if (fact.id.startsWith('star-') && saved != null && isBirthday(saved))
            _birthdayStar(fact)
          else
          // It is nobody's day, so there is nobody to share it with.
          widget.event == null && fact.kind == FactKind.person
              ? DayFact(
                  id: fact.id,
                  kind: fact.kind,
                  title: 'Born on this day: ${nameIn(fact)}',
                  text: fact.text,
                  picture: fact.picture,
                  weight: fact.weight,
                  group: fact.group,
                  year: fact.year,
                  source: fact.source)
              : fact,
      if (choice.kinds.contains(FactKind.sky) &&
          !known.any((String id) => id.startsWith('moon')))
        DayFact(
            id: 'moon',
            kind: FactKind.sky,
            title: moon.name,
            text: '${(moon.lit * 100).round()} percent of the Moon was lit.',
            picture: 'crescent_moon'),
      // On the first day itself: how far Earth has come since then.
      if (first != null && first == _day && first.isBefore(today))
        ..._since(all, first, today, choice, known),
    ];
  }

  static DayFact _birthdayStar(DayFact fact) => DayFact(
      id: fact.id,
      kind: fact.kind,
      title: 'A birthday star: ${fact.title.split(': ').last}',
      text: fact.text,
      picture: fact.picture,
      weight: fact.weight);

  static List<DayFact> _since(DayFacts all, DateTime first, DateTime today,
      FactChoice choice, Set<String> known) {
    final Set<String> ofToday = <String>{
      ...known,
      for (final DayFact fact in all.on(today, choice: choice)) fact.id,
    };
    return <DayFact>[
      for (final DayFact fact in all.on(today, begin: first, choice: choice))
        if (!ofToday.contains(fact.id)) fact,
    ];
  }

  String get _who {
    final EventModel? event = widget.event;
    final DateTime today = ref.read(todayProvider);
    if (event == null) {
      return DateHelpers.sameDay(_day, today) ? 'Today' : '';
    }
    return isMilestone(event) && DateHelpers.sameDay(event.date, _day)
        ? whoseDay(event, _day)
        : whoseDay(_saved ?? event, _day);
  }

  @override
  Widget build(BuildContext context) {
    final MoonNight moon = ref.watch(dayFactsProvider).moonOn(_day);
    final List<DayFact> facts = _facts(moon);
    final List<SkyTab> tabs = <SkyTab>[
      for (final SkyTab tab in SkyTab.values)
        if (tab == SkyTab.all ||
            facts.any((DayFact f) => tab.kinds.contains(f.kind)))
          tab,
    ];
    final SkyTab tab = tabs.contains(_tab) ? _tab : SkyTab.all;
    final List<DayFact> shown = <DayFact>[
      for (final DayFact fact in facts)
        if (tab.kinds.contains(fact.kind)) fact,
    ];
    final DayFact? great = shown
            .where((DayFact f) => f.weight >= 3)
            .firstOrNull ??
        (tab == SkyTab.all || tab == SkyTab.sky ? null : shown.firstOrNull);
    final String who = _who;
    final String date = DateFormat('EEEE d MMMM y').format(_day);
    const Color white = Colors.white;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: nightGradient),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Stack(
            children: <Widget>[
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 280,
                child: CustomPaint(painter: StarsPainter(count: 80)),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(0, 26, 0, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Semantics(
                            label: 'The Moon that night: ${moon.name}',
                            child: SizedBox(
                              height: 124,
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: OrbitsPainter(_turn),
                                  child: Center(child: MoonPicture(moon, 72)),
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                            child: Semantics(
                              header: true,
                              child: Text(date,
                                  textAlign: TextAlign.center,
                                  textScaler: quietScaler(context, 21, 32),
                                  style: quietText(context, 21,
                                      weight: FontWeight.w700,
                                      height: 1.25,
                                      color: white)),
                            ),
                          ),
                          if (who.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
                              child: Text(who,
                                  textAlign: TextAlign.center,
                                  style: quietText(context, 14.5,
                                      height: 1.35, color: white)),
                            ),
                          if (_other case final DateTime other)
                            Center(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFFFFE08A)),
                                onPressed: () => setState(() {
                                  _other = _day;
                                  _day = other;
                                  _tab = SkyTab.all;
                                }),
                                child: Text(
                                    'See ${DateFormat('d MMMM y').format(other)}',
                                    style: quietText(context, 14,
                                        weight: FontWeight.w600,
                                        color: const Color(0xFFFFE08A))),
                              ),
                            ),
                          const SizedBox(height: 8),
                          if (tabs.length > 2)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                spacing: 6,
                                children: <Widget>[
                                  for (final SkyTab one in tabs)
                                    _NightChoice(
                                      label: one.label,
                                      isChosen: one == tab,
                                      onTap: () => setState(() => _tab = one),
                                    ),
                                ],
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 7,
                              children: <Widget>[
                                if (great != null) _GreatFact(great),
                                for (final DayFact fact in shown)
                                  if (fact != great) _FactRow(fact, moon),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: white,
                        foregroundColor: const Color(0xFF1C1714),
                        minimumSize: const Size(48, 50),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(17)),
                        textStyle:
                            quietText(context, 15.5, weight: FontWeight.w600),
                      ),
                      onPressed: () => openPage<void>(
                        context,
                        ShareDayPage(
                          day: _day,
                          about: widget.event == null
                              ? ''
                              : savedTitle(widget.event!),
                          event: widget.event,
                          moon: moon,
                          facts: <DayFact>[
                            if (great != null) great,
                            for (final DayFact fact in shown)
                              if (fact != great) fact,
                          ],
                          fancy: <Fancy>[
                            for (final Fancy fancy in widget.fancy)
                              if (DateHelpers.sameDay(fancy.day, _day)) fancy,
                          ],
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 19),
                      label: Text(
                          great == null || great.kind == FactKind.sky
                              ? 'Share this sky'
                              : 'Share this day'),
                    ),
                  ),
                ],
              ),
              Positioned(
                right: 8,
                top: 8,
                child: IconButton(
                  tooltip: 'Close',
                  style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF353A5C),
                      foregroundColor: white,
                      minimumSize: const Size(42, 42)),
                  icon: const Icon(Icons.close_rounded, size: 21),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NightChoice extends StatelessWidget {
  const _NightChoice(
      {required this.label, required this.isChosen, required this.onTap});

  final String label;
  final bool isChosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: isChosen,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(
              widthFactor: 1,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: isChosen ? Colors.white : const Color(0x24FFFFFF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(label,
                    style: quietText(context, 13.5,
                        weight: FontWeight.w600,
                        color: isChosen
                            ? const Color(0xFF1C1714)
                            : Colors.white)),
              ),
            ),
          ),
        ),
      );
}

/// The one that makes the day special, on gold.
class _GreatFact extends StatelessWidget {
  const _GreatFact(this.fact);

  final DayFact fact;

  @override
  Widget build(BuildContext context) {
    const Color ink = Color(0xFF3A1F08);
    final bool isFestival = fact.kind == FactKind.festival;
    final bool tight = isTight(context);
    return MergeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFFFFD973), Color(0xFFFFB84D)],
            ),
          ),
          child: Stack(
            children: <Widget>[
              if (isFestival)
                const Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 50,
                    child: CustomPaint(painter: ToranPainter())),
              Padding(
                padding: EdgeInsets.fromLTRB(16, isFestival ? 52 : 16, 14, 14),
                child: Row(
                  spacing: 10,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: <Widget>[
                          Text(fact.title,
                              textScaler: quietScaler(context, 18, 30),
                              style: quietText(context, 18,
                                  weight: FontWeight.w700,
                                  height: 1.25,
                                  color: ink)),
                          Text(fact.text,
                              style: quietText(context, 13.5,
                                  height: 1.4, color: ink)),
                        ],
                      ),
                    ),
                    if (!tight) FluentPicture(fact.picture, 58),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow(this.fact, this.moon);

  final DayFact fact;
  final MoonNight moon;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0x17FFFFFF),
            borderRadius: BorderRadius.circular(19),
          ),
          child: Row(
            spacing: 12,
            children: <Widget>[
              if (!isTight(context))
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0x1CFFFFFF),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: fact.id.startsWith('moon')
                      ? MoonPicture(moon, 31)
                      : FluentPicture(fact.picture, 32, isOnColour: true),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(fact.title,
                        textScaler: quietScaler(context, 15.5, 29),
                        style: quietText(context, 15.5,
                            weight: FontWeight.w700,
                            height: 1.3,
                            color: Colors.white)),
                    Text(fact.text,
                        style: quietText(context, 13.5,
                            height: 1.4, color: Colors.white)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
