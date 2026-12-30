import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_fields.dart';
import '../../looks/views/quiet_parts.dart' show FluentPicture;
import '../../share/share_page.dart' show sharePicture;
import '../../share/share_store.dart';
import '../day_facts.dart';
import '../fancy.dart';
import '../widgets/fancy_card.dart';
import '../widgets/night_sky.dart';
import '../widgets/special_parts.dart';

/// The special card that goes with [fact], or null if there is none for it.
Fancy? fancyOfFact(DayFact fact, DateTime day) {
  final String id = fact.id.toLowerCase();
  final FancyKind? kind = switch (fact.kind) {
    FactKind.sky when id.contains('eclipse') => FancyKind.eclipse,
    FactKind.sky when id.contains('full') => FancyKind.fullMoon,
    FactKind.sky when id.contains('meteor') || id.contains('shooting') =>
      FancyKind.shootingStars,
    FactKind.sky when id.contains('solstice') && day.month == DateTime.june =>
      FancyKind.longestDay,
    FactKind.history when id.contains('moon') => FancyKind.moonLanding,
    FactKind.worldDay when day.month == DateTime.march && day.day == 14 =>
      FancyKind.piDay,
    FactKind.festival when id.contains('pushkar') => FancyKind.pushkaralu,
    FactKind.festival when id.contains('ugadi') => FancyKind.ugadi,
    _ => null,
  };
  return kind == null || fact.weight < 3
      ? null
      : Fancy(kind, day, fact.title, fact.text);
}

/// Shows the picture of a day, and shares it.
class ShareDayPage extends StatefulWidget {
  const ShareDayPage({
    super.key,
    required this.day,
    required this.about,
    required this.moon,
    required this.facts,
    this.event,
    this.fancy = const <Fancy>[],
    this.share = sharePicture,
  });

  final DateTime day;

  /// The name of the event, or empty.
  final String about;
  final MoonNight moon;

  /// The most special first.
  final List<DayFact> facts;
  final EventModel? event;
  final List<Fancy> fancy;
  final Future<void> Function(Uint8List png, Rect? origin) share;

  @override
  State<ShareDayPage> createState() => _ShareDayPageState();
}

class _ShareDayPageState extends State<ShareDayPage> {
  final GlobalKey _card = GlobalKey();
  final GlobalKey _button = GlobalKey();
  bool _isBusy = false;

  late final List<Fancy> _fancy = widget.event == null
      ? const <Fancy>[]
      : <Fancy>[
          ...widget.fancy,
          for (final DayFact fact in widget.facts)
            if (fancyOfFact(fact, widget.day) case final Fancy fancy) fancy,
        ];

  /// Null for the sky.
  late Fancy? _chosen = _fancy.firstOrNull;

  Future<void> _share() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final RenderRepaintBoundary card =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // In the units of the card, whatever its size on the screen.
      final ui.Image image = await card.toImage();
      final ByteData? png;
      try {
        png = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      final RenderBox? button =
          _button.currentContext?.findRenderObject() as RenderBox?;
      await widget.share(
          png!.buffer.asUint8List(),
          button == null
              ? null
              : button.localToGlobal(Offset.zero) & button.size);
    } catch (error) {
      debugPrint('Sky not shared: $error');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            content: Text('The card could not be shared.')));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Fancy? chosen = _chosen;
    final bool hasMark = const ShareStore().hasMark;
    return SpecialPage(
      title: 'Share',
      bottom: LookBottomBar(
        child: SizedBox(
          key: _button,
          width: double.infinity,
          child: FilledButton(
            onPressed: _isBusy ? null : _share,
            child: const Text('Share'),
          ),
        ),
      ),
      slivers: <Widget>[
        if (_fancy.isNotEmpty)
          SliverToBoxAdapter(
            child: ChoiceLine<Fancy?>(
              choices: <(Fancy?, String)>[
                for (final Fancy fancy in _fancy) (fancy, fancy.title),
                (null, 'The sky'),
              ],
              chosen: chosen,
              onChosen: (Fancy? fancy) => setState(() => _chosen = fancy),
            ),
          ),
        specialSliver(
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: (MediaQuery.sizeOf(context).height * 0.6)
                      .clamp(240, 620)),
              child: AspectRatio(
                aspectRatio: 1080 / 1350,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: style.softShadow),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: FittedBox(
                      child: RepaintBoundary(
                        key: _card,
                        child: SizedBox(
                          width: 1080,
                          height: 1350,
                          child: chosen == null
                              ? SkyCard(
                                  day: widget.day,
                                  about: widget.about,
                                  moon: widget.moon,
                                  facts: widget.facts,
                                  hasMark: hasMark)
                              : FancyCard(
                                  fancy: chosen,
                                  event: widget.event!,
                                  hasMark: hasMark),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The sky of a day as a picture of 1080 x 1350.
class SkyCard extends StatelessWidget {
  const SkyCard({
    super.key,
    required this.day,
    required this.about,
    required this.moon,
    required this.facts,
    this.hasMark = true,
  });

  final DateTime day;
  final String about;
  final MoonNight moon;
  final List<DayFact> facts;
  final bool hasMark;

  static TextStyle _style(double size, FontWeight weight,
          [Color color = Colors.white]) =>
      GoogleFonts.poppins(
          fontSize: size,
          fontWeight: weight,
          height: 1.25,
          letterSpacing: 0,
          color: color);

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: nightGradient),
          child: CustomPaint(
            painter: const StarsPainter(seed: 20, count: 150, size: 3),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(72, 60, 72, 48),
              child: Column(
                children: <Widget>[
                  SizedBox(
                    height: 400,
                    width: 936,
                    child: CustomPaint(
                      painter: OrbitsPainter(
                          const AlwaysStoppedAnimation<double>(0.08)),
                      child: Center(child: MoonPicture(moon, 290)),
                    ),
                  ),
                  const SizedBox(height: 28),
                  FittedBox(
                    child: Text(DateFormat('EEEE d MMMM y').format(day),
                        style: _style(66, FontWeight.w700)),
                  ),
                  if (about.isNotEmpty)
                    Text(about,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _style(
                            40, FontWeight.w500, const Color(0xFFFFE08A))),
                  const SizedBox(height: 36),
                  Expanded(
                    child: Column(
                      spacing: 20,
                      children: <Widget>[
                        for (final DayFact fact in facts.take(3))
                          SizedBox(
                            height: 166,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                  color: const Color(0x1FFFFFFF),
                                  borderRadius: BorderRadius.circular(44)),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 30),
                                child: Row(
                                  spacing: 30,
                                  children: <Widget>[
                                    if (fact.id.startsWith('moon'))
                                      MoonPicture(moon, 100)
                                    else
                                      FluentPicture(fact.picture, 104,
                                          isOnColour: true),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(fact.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  _style(40, FontWeight.w700)),
                                          Text(fact.text,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  _style(30, FontWeight.w400)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (hasMark)
                    Text('Event Counter', style: _style(26, FontWeight.w400)),
                ],
              ),
            ),
          ),
        ),
      );
}
