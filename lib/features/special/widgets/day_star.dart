import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../my_days.dart';
import '../pages/sky_of_day.dart';

/// A small star with an orbit on the card of an [event] whose day is special. A
/// tap shows why. Nothing if it is not, and never on a hard day.
class DayStar extends ConsumerWidget {
  const DayStar({super.key, required this.event, this.hasGround = false});

  /// Also one of a milestone, see milestoneEvent.
  final EventModel event;

  /// Whether it brings a piece of the night along: gold can hardly be seen on a
  /// light page or picture.
  final bool hasGround;

  static const Color _night = Color(0xFF1B2145);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SpecialDay? special = ref.watch(specialDaysProvider).of(event);
    if (special == null) return const SizedBox.shrink();
    void open() => openSky(context,
        day: special.day,
        other: special.other,
        event: event,
        fancy: special.fancy);
    return Semantics(
      container: true,
      button: true,
      label: 'Something special about this day',
      onTap: open,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          onTap: open,
          radius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: !hasGround
                ? _TurningStar()
                : Padding(
                    padding: const EdgeInsets.all(3),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                          color: _night, shape: BoxShape.circle),
                      child: FittedBox(
                        child: SizedBox.square(
                            dimension: 52, child: _TurningStar()),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Turns so slowly that a few pictures a second are enough, and only while it
/// can be seen.
class _TurningStar extends StatefulWidget {
  // Not const: a card that is built again may have moved.
  // ignore: prefer_const_constructors_in_immutables
  _TurningStar();

  @override
  State<_TurningStar> createState() => _TurningStarState();
}

class _TurningStarState extends State<_TurningStar> {
  static const Duration _step = Duration(milliseconds: 60);

  final ValueNotifier<double> _angle = ValueNotifier<double>(0);
  late final AppLifecycleListener _app;

  /// The pages and lists that it is in.
  final List<(ScrollableState, ScrollPosition)> _scrolled =
      <(ScrollableState, ScrollPosition)>[];
  ValueListenable<TickerModeData>? _ticks;
  Timer? _timer;
  bool _isStill = false;

  /// Not while it is taken out of a list, when it has no place.
  bool _isIn = true;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onStateChange: (_) => _update());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isStill = MediaQuery.disableAnimationsOf(context);
    final ValueListenable<TickerModeData> ticks =
        TickerMode.getValuesNotifier(context);
    if (ticks != _ticks) {
      _ticks?.removeListener(_update);
      _ticks = ticks..addListener(_update);
    }
    _leaveScrolled();
    for (ScrollableState? s = Scrollable.maybeOf(context);
        s != null;
        s = Scrollable.maybeOf(s.context)) {
      _scrolled.add((s, s.position));
      s.position
        ..addListener(_onJump)
        ..isScrollingNotifier.addListener(_update);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void didUpdateWidget(_TurningStar old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  /// What moves by itself says when it begins and ends, a jump does not.
  void _onJump() {
    if (!_scrolled.any(((ScrollableState, ScrollPosition) s) =>
        s.$2.isScrollingNotifier.value)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _update());
    }
  }

  void _leaveScrolled() {
    for (final (_, ScrollPosition position) in _scrolled) {
      position
        ..removeListener(_onJump)
        ..isScrollingNotifier.removeListener(_update);
    }
    _scrolled.clear();
  }

  bool get _isSeen {
    final AppLifecycleState? app = WidgetsBinding.instance.lifecycleState;
    if (_isStill ||
        !(_ticks?.value.enabled ?? true) ||
        (app != null && app != AppLifecycleState.resumed)) {
      return false;
    }
    final Rect? place = _placeOf(context);
    if (place == null) return false;
    // MediaQuery has only the size of a column on a tablet.
    final FlutterView view = View.of(context);
    return (Offset.zero & view.physicalSize / view.devicePixelRatio)
            .overlaps(place) &&
        _scrolled.every(((ScrollableState, ScrollPosition) s) =>
            !s.$1.mounted || (_placeOf(s.$1.context)?.overlaps(place) ?? true));
  }

  /// On the screen.
  static Rect? _placeOf(BuildContext context) =>
      switch (context.findRenderObject()) {
        final RenderBox box when box.attached && box.hasSize =>
          box.localToGlobal(Offset.zero) & box.size,
        _ => null,
      };

  void _update() {
    if (!mounted || !_isIn) return;
    if (!_isSeen) {
      _timer?.cancel();
      _timer = null;
    } else {
      // Around once in half a minute.
      _timer ??= Timer.periodic(_step, (Timer timer) {
        // It can be moved away without anything that says so.
        if (timer.tick % 16 == 0 && !_isSeen) return _update();
        _angle.value = (_angle.value + 0.0126) % (2 * math.pi);
      });
    }
  }

  @override
  void deactivate() {
    _isIn = false;
    _timer?.cancel();
    _timer = null;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _isIn = true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ticks?.removeListener(_update);
    _leaveScrolled();
    _app.dispose();
    _angle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: _StarPainter(_angle)));
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.angle) : super(repaint: angle);

  final ValueListenable<double> angle;

  static const Color _gold = Color(0xFFFFE08A);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final Paint line = Paint()
      ..color = _gold.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final Paint gold = Paint()..color = _gold;
    for (final (int turn, double start) in const <(int, double)>[
      (1, 0.5),
      (-1, 2.2),
    ]) {
      canvas
        ..save()
        ..rotate(start + angle.value * turn)
        ..drawOval(
            Rect.fromCenter(center: Offset.zero, width: 44, height: 17), line)
        ..drawCircle(const Offset(22, 0), 1.7, gold)
        ..restore();
    }
    // Four points with sides that curve in.
    final Path star = Path()..moveTo(0, -12);
    for (final (double cx, double cy, double x, double y)
        in const <(double, double, double, double)>[
      (1.8, -1.8, 12, 0),
      (1.8, 1.8, 0, 12),
      (-1.8, 1.8, -12, 0),
      (-1.8, -1.8, 0, -12),
    ]) {
      star.quadraticBezierTo(cx, cy, x, y);
    }
    canvas
      ..drawPath(
          star,
          Paint()
            ..color = const Color(0x55000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3))
      ..drawPath(star, gold);
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.angle != angle;
}
