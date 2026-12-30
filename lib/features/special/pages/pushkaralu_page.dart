import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../great_day_words.dart';
import '../waiting_days.dart';
import '../widgets/special_parts.dart';
import 'great_day_page.dart';
import 'plan_visit_page.dart';

/// The twelve rivers in the order in which Jupiter visits them.
const List<String> rivers = <String>[
  'Ganga', 'Narmada', 'Saraswati', 'Yamuna', 'Godavari', 'Krishna', //
  'Kaveri', 'Bhima', 'Pushkaravahini', 'Tungabhadra', 'Sindhu', 'Pranahita',
];

/// Other names of the same rivers.
const Map<String, int> _otherNames = <String, int>{
  'ganges': 0,
  'sarasvati': 2,
  'cauvery': 6,
  'bheema': 7,
  'tamraparni': 7,
  'pushkar': 8,
  'brahmaputra': 8,
  'indus': 10,
};

/// Which of [rivers] this Pushkaralu is at, or null.
int? riverIndex(GreatDay day) {
  if (!isPushkaralu(day)) return null;
  final String river = day.series.split('-').skip(1).join();
  final int known =
      rivers.indexWhere((String r) => river.startsWith(r.toLowerCase()));
  if (known >= 0) return known;
  for (final MapEntry<String, int> e in _otherNames.entries) {
    if (river.startsWith(e.key)) return e.value;
  }
  return null;
}

/// Twelve rivers, of which Jupiter visits a new one about every year.
class PushkaraluPage extends ConsumerStatefulWidget {
  const PushkaraluPage({super.key});

  @override
  ConsumerState<PushkaraluPage> createState() => _PushkaraluPageState();
}

class _PushkaraluPageState extends ConsumerState<PushkaraluPage> {
  final ScrollController _scroll = ScrollController();

  /// Null for the one that is next.
  int? _chosen;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _choose(int river, {bool isBelow = false}) {
    setState(() => _chosen = river);
    // Its years are above the list.
    if (isBelow) {
      MediaQuery.disableAnimationsOf(context)
          ? _scroll.jumpTo(0)
          : _scroll.animateTo(0,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final DateTime today = ref.watch(todayProvider);
    final DayFacts facts = ref.watch(dayFactsProvider);
    // The next time at each river, by date.
    final Map<int, GreatDay> next = <int, GreatDay>{};
    for (final GreatDay day
        in facts.greatDays(today, DateTime(today.year + 13, 12, 31))) {
      if (riverIndex(day) case final int river) {
        next.putIfAbsent(river, () => day);
      }
    }
    final int? now = next.keys.firstOrNull;
    final int chosen = _chosen ?? now ?? 4;
    final GreatDay? day = next[chosen];
    return SpecialPage(
      title: 'Pushkaralu',
      controller: _scroll,
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: 340,
                    maxHeight: math.max(
                        260, MediaQuery.sizeOf(context).height * 0.6)),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: RiverWheel(
                      chosen: chosen, jupiter: now, onChosen: _choose),
                ),
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 12),
            child: SpecialNote('Jupiter visits a new river about every year. '
                'Turn the wheel or tap a river.'),
          ),
        ),
        if (day != null)
          specialSliver(
            SpecialCard(
              isChosen: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _RiverLine(day, today: today),
                  Divider(height: 22, color: style.line),
                  Text('All its years',
                      style: quietText(context, 14,
                          weight: FontWeight.w700, height: 1.6)),
                  for (final GreatDay one in facts.series(day.series))
                    _YearLine(one, today: today),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: <Widget>[
                      if (day.isExact)
                        FilledButton(
                          onPressed: () =>
                              openPage<void>(context, PlanVisitPage(day)),
                          child: const Text('Plan a visit'),
                        )
                      else
                        WaitButton(day),
                      TextButton(
                        onPressed: () => openGreatDay(context, day),
                        child: Text('About ${riverOf(day)}'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          SliverToBoxAdapter(
              child: SpecialNote('Nothing is known of the ${rivers[chosen]} '
                  'yet.')),
        if (next.length > 1)
          const SliverToBoxAdapter(child: SpecialTitle('The rivers in turn')),
        SliverList.list(
          children: <Widget>[
            for (final MapEntry<int, GreatDay> e in next.entries)
              if (e.key != chosen)
                SpecialBox(
                  below: 8,
                  child: SpecialCard(
                    onTap: () => _choose(e.key, isBelow: true),
                    child: _RiverLine(e.value, today: today),
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

/// A river, the last time and the next time.
class _RiverLine extends StatelessWidget {
  const _RiverLine(this.day, {required this.today});

  final GreatDay day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final (:String number, :String unit) = countTo(day, today);
    Widget pair(String top, String below, CrossAxisAlignment side,
            {Color? color}) =>
        Column(
          crossAxisAlignment: side,
          children: <Widget>[
            Text(top,
                textScaler: quietScaler(context, 15.5, 29),
                style: quietText(context, 15.5,
                    weight: FontWeight.w700, height: 1.3)),
            Text(below,
                style: quietText(context, 13,
                    height: 1.35,
                    weight: color == null ? FontWeight.w400 : FontWeight.w600,
                    color: color ?? style.dim)),
          ],
        );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 4,
      children: <Widget>[
        pair(
            riverOf(day),
            <String>[
              if (unit.isNotEmpty) '$number $unit',
              if (day.last case final DateTime last) 'last in ${last.year}',
            ].join(', '),
            CrossAxisAlignment.start),
        pair(
            // Two dates do not fit beside the name.
            whenOf(day.isExact ? _firstDayOf(day) : day),
            statusOf(day).toLowerCase(),
            CrossAxisAlignment.end,
            color: day.isOfficial
                ? readableOn(style.card, const Color(0xFF0F6A45), contrast: 4.5)
                : null),
      ],
    );
  }

  static GreatDay _firstDayOf(GreatDay day) => GreatDay(
      id: day.id,
      series: day.series,
      name: day.name,
      start: day.start,
      text: day.text,
      picture: day.picture,
      kind: day.kind);
}

class _YearLine extends StatelessWidget {
  const _YearLine(this.day, {required this.today});

  final GreatDay day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final bool isOver = lastDayOf(day).isBefore(today);
    final LookStyle style = LookStyle.of(context);
    return InkWell(
      onTap: () => openGreatDay(context, day),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${whenOf(day)}${isOver || day.isOfficial ? '' : ', expected'}',
                style: quietText(context, 14.5,
                    height: 1.35, color: isOver ? style.dim : style.ink),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: style.dim, size: 20),
          ],
        ),
      ),
    );
  }
}

/// The rivers around the Sun, with Jupiter at the one it visits.
class RiverWheel extends StatefulWidget {
  const RiverWheel(
      {super.key,
      required this.chosen,
      required this.jupiter,
      required this.onChosen});

  /// Of [rivers].
  final int chosen;
  final int? jupiter;
  final ValueChanged<int> onChosen;

  @override
  State<RiverWheel> createState() => _RiverWheelState();
}

class _RiverWheelState extends State<RiverWheel> {
  static const double _step = math.pi / 6;

  /// Where the finger was, and how far it has turned since the last river.
  double _last = 0;
  double _turned = 0;

  /// From the top, with the clock.
  static double _angleAt(Offset at, Size size) {
    final Offset d = at - size.center(Offset.zero);
    return math.atan2(d.dx, -d.dy);
  }

  void _turn(DragUpdateDetails details, Size size) {
    final double angle = _angleAt(details.localPosition, size);
    double by = angle - _last;
    if (by > math.pi) by -= 2 * math.pi;
    if (by < -math.pi) by += 2 * math.pi;
    _last = angle;
    _turned += by;
    final int steps = (_turned / _step).truncate();
    if (steps == 0) return;
    _turned -= steps * _step;
    widget.onChosen((widget.chosen + steps) % 12);
  }

  @override
  Widget build(BuildContext context) {
    final int chosen = widget.chosen;
    void go(int by) => widget.onChosen((chosen + by) % 12);
    return Semantics(
      container: true,
      label: 'Wheel of the twelve rivers',
      value: rivers[chosen],
      increasedValue: rivers[(chosen + 1) % 12],
      decreasedValue: rivers[(chosen + 11) % 12],
      onIncrease: () => go(1),
      onDecrease: () => go(11),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final Size size = box.biggest;
          return RawGestureDetector(
            gestures: <Type, GestureRecognizerFactory>{
              TapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                TapGestureRecognizer.new,
                (TapGestureRecognizer tap) =>
                    tap.onTapUp = (TapUpDetails details) {
                  final double angle = _angleAt(details.localPosition, size);
                  widget.onChosen((angle / _step).round() % 12);
                },
              ),
              _TurnRecognizer:
                  GestureRecognizerFactoryWithHandlers<_TurnRecognizer>(
                _TurnRecognizer.new,
                (_TurnRecognizer turn) => turn
                  ..size = size
                  ..onStart = (DragStartDetails details) {
                    _last = _angleAt(details.localPosition, size);
                    _turned = 0;
                  }
                  ..onUpdate =
                      (DragUpdateDetails details) => _turn(details, size),
              ),
            },
            child: TweenAnimationBuilder<double>(
              // The short way round.
              tween: Tween<double>(end: _shown(chosen).toDouble()),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              builder: (_, double at, __) => CustomPaint(
                size: size,
                painter: _WheelPainter(
                  at: at,
                  chosen: chosen,
                  jupiter: widget.jupiter,
                  font: quietText(context, 12, color: Colors.white),
                  scale: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.15),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  late int _at = widget.chosen;

  /// [chosen] as a number that is at most half a turn from the last one.
  int _shown(int chosen) {
    final int by = (chosen - _at) % 12;
    return _at += by > 6 ? by - 12 : by;
  }
}

/// A drag along the ring of a wheel, in any direction. One towards its middle or
/// away from it, and one that begins in the middle, are left to the page, which
/// scrolls.
class _TurnRecognizer extends PanGestureRecognizer {
  Size size = Size.zero;
  Offset _from = Offset.zero;
  Offset _at = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _from = _at = event.localPosition;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _at = event.localPosition;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
      PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) {
    final Offset out = _from - size.center(Offset.zero);
    final Offset moved = _at - _from;
    // Before the page, which begins to scroll at this distance.
    if (out.distance < size.shortestSide * 0.2 ||
        moved.distance <
            computeHitSlop(pointerDeviceKind, gestureSettings) * 0.8) {
      return false;
    }
    final double along = (out.dx * moved.dy - out.dy * moved.dx).abs();
    final double inOut = (out.dx * moved.dx + out.dy * moved.dy).abs();
    return along > inOut;
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter(
      {required this.at,
      required this.chosen,
      required this.jupiter,
      required this.font,
      required this.scale});

  /// Where the coloured part is, in rivers.
  final double at;
  final int chosen;
  final int? jupiter;
  final TextStyle font;
  final TextScaler scale;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = size.shortestSide / 340;
    final Offset middle = size.center(Offset.zero);
    const double step = math.pi / 6;
    Offset on(double river, double r) {
      final double angle = river * step - math.pi / 2;
      return middle + Offset(math.cos(angle), math.sin(angle)) * r * unit;
    }

    canvas
      ..drawCircle(middle, 168 * unit, Paint()..color = const Color(0xFF0F2A4D))
      ..drawArc(
          Rect.fromCircle(center: middle, radius: 168 * unit),
          (at - 0.5) * step - math.pi / 2,
          step,
          true,
          Paint()..color = cardColour(riverBlue));
    final Paint dots = Paint()..color = Colors.white.withValues(alpha: 0.35);
    for (int i = 0; i < 45; i++) {
      canvas.drawCircle(on(i * 12 / 45, 72), 1.1 * unit, dots);
    }
    canvas
      ..drawCircle(
          middle,
          44 * unit,
          Paint()
            ..color = const Color(0x59FFD45E)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6 * unit)
      ..drawCircle(middle, 34 * unit, Paint()..color = const Color(0xFFFFD45E));
    if (jupiter case final int jupiter) {
      final Offset place = on(jupiter.toDouble(), 72);
      final Rect box = Rect.fromCircle(center: place, radius: 13 * unit);
      canvas
        ..drawCircle(place, 15 * unit, Paint()..color = Colors.white)
        ..drawCircle(
            place,
            13 * unit,
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0xFFF1C78E),
                  Color(0xFFC98B55),
                  Color(0xFFF1D3A8),
                  Color(0xFFB87443),
                ],
              ).createShader(box));
    }
    for (final (int i, String name) in rivers.indexed) {
      final double side = math.cos(i * step - math.pi / 2);
      final TextPainter text = TextPainter(
        text: TextSpan(
            text: name,
            style: font.copyWith(
                fontSize: (i == chosen ? 13.5 : 12) * unit,
                fontWeight: i == chosen ? FontWeight.w700 : FontWeight.w400)),
        textDirection: TextDirection.ltr,
        textScaler: scale,
      )..layout();
      // Names at the sides are wide, and nearer to the middle.
      final Offset place = on(
          i.toDouble(),
          switch (side.abs()) {
            > 0.95 => 114,
            > 0.8 => 121,
            > 0.3 => 128,
            _ => 142,
          });
      text
        ..paint(canvas, place - Offset(text.width / 2, text.height / 2))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.at != at ||
      old.chosen != chosen ||
      old.jupiter != jupiter ||
      old.font != font ||
      old.scale != scale;
}
