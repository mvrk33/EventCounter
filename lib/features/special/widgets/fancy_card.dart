import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/fluent_picture.dart';
import '../../events/models/event_model.dart';
import '../../events/utils/milestones.dart';
import '../../looks/views/scene_art.dart';
import '../../looks/views/scenery.dart';
import '../../share/share_card.dart';
import '../fancy.dart';

/// The card of a special date, always 1080 units wide like a ShareCard. Without
/// [progress] it is still and finished, as it is shared.
class FancyCard extends StatelessWidget {
  const FancyCard({
    super.key,
    required this.fancy,
    required this.event,
    this.isStory = false,
    this.hasMark = true,
    this.names,
    this.reached,
    this.progress,
    this.today,
  });

  final Fancy fancy;
  final EventModel event;
  final bool isStory;
  final bool hasMark;

  /// "Meera & Arjun", if the user has written it.
  final String? names;

  /// "1000 days" on the page of that milestone, where the card counts to it and
  /// not to today.
  final String? reached;

  /// 0 to 1 of its movement.
  final Animation<double>? progress;

  /// To which is counted, if not to today.
  final DateTime? today;

  /// How long the movement takes: every part has its place in it.
  static const Duration duration = Duration(milliseconds: 2600);

  /// What screen readers say.
  String get label {
    final _Scene scene = _Scene(this)..build();
    return 'Card: ${scene.said.join('. ')}';
  }

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: label,
        excludeSemantics: true,
        child: MediaQuery.withNoTextScaling(
          child: SizedBox.fromSize(
            size: ShareCard.sizeOf(isStory: isStory),
            child: ClipRect(
              child: DefaultTextStyle.merge(
                style: const TextStyle(
                    decoration: TextDecoration.none, letterSpacing: 0),
                // As in a ShareCard: again once the font is there.
                child: ListenableBuilder(
                  listenable: PaintingBinding.instance.systemFonts,
                  builder: (_, __) => Stack(children: _Scene(this).build()),
                ),
              ),
            ),
          ),
        ),
      );
}

final RegExp _wedding = RegExp(
    r'\b(?:wedding|marriage|married|vivah|shaadi|shadi|pelli)\b|शादी|विवाह|పెళ్లి|'
    r'వివాహ',
    caseSensitive: false);
final RegExp _birthOf = RegExp(
    r"^(.+?)(?:['’]s?)? (?:(?:\d+\w* )?(?:birthday|b-?day)|(?:was |is )?born)$|"
    r'^birth(?:day)? of (.+)$',
    caseSensitive: false);

/// "Aarav was born", which goes on after "The day".
final RegExp _happened = RegExp(
    r'^(?!(?:the|our first) )\S.* (?:was born|got (?:married|engaged)|moved in|'
    r'arrived|came home)$',
    caseSensitive: false);

/// What the card says of the event.
class _Words {
  _Words(this.fancy, EventModel event, String? names, this.reached,
      DateTime today)
      : _event = event,
        today = DateHelpers.normalizeDay(today),
        _names = names == null || names.trim().isEmpty ? null : names.trim(),
        _label = milestoneLabel(event);

  final Fancy fancy;
  final EventModel _event;
  final DateTime today;
  final String? _names;

  /// See [FancyCard.reached].
  final String? reached;

  /// "1000 days" for a milestone.
  final String? _label;

  String get _title => _label == null
      ? _event.title.trim()
      : _event.title.replaceFirst('$_label: ', '').trim();

  /// The first day of the event, or that of the milestone.
  DateTime get start => DateHelpers.normalizeDay(_event.date);

  String get who => _names ?? _title;
  bool get isWedding => _wedding.hasMatch(_title);

  /// "Anu and Ravi", and nothing else.
  bool get isCouple =>
      RegExp(r'^[^\s\d]+ (?:&|\+|and) [^\s\d]+$').hasMatch(who);
  RegExpMatch? get _birth => _birthOf.firstMatch(_title);

  /// "Aarav" for "Aarav was born".
  String get person => _names ?? _birth?[1] ?? _birth?[2] ?? _title;

  /// "The day Aarav was born".
  String get happened => _names == null && _happened.hasMatch(_title)
      ? '${start.day == fancy.day.day && start.month == fancy.day.month ? 'The day' : 'The month'} $_title'
      : who;

  static String date(DateTime day) => DateFormat('d MMMM yyyy').format(day);
  static String fullDate(DateTime day) =>
      DateFormat('EEEE d MMMM yyyy').format(day);

  int get _passed => DateHelpers.daysBetween(start, today);

  /// "14 years", "7 months", "12 days", "12 days to go" or "1000 days". With
  /// [isLong] also "4 years 10 months".
  String span({bool isLong = false}) {
    if (_label ?? reached case final String label) return label;
    if (_passed == 0) return 'Today';
    if (_passed < 0) return '${DateHelpers.plural(-_passed, 'day')} to go';
    final int months = DateHelpers.monthsBetween(start, today,
        isLeapDayInMarch: _event.isLeapDayInMarch);
    if (months == 0) return DateHelpers.plural(_passed, 'day');
    final int rest = months % 12;
    return <String>[
      if (months >= 12) DateHelpers.plural(months ~/ 12, 'year'),
      if (months < 12 || isLong && rest > 0)
        DateHelpers.plural(rest, 'month'),
    ].join(' ');
  }

  /// "1000 days married".
  String get spanMarried =>
      isWedding && ((_label ?? reached) != null || _passed > 0) ? '${span()} married' : span();

  /// "Our house, since 12 December 2012".
  String get since => _label != null || _passed <= 0
      ? '$who, ${date(start)}'
      : '$who, since ${date(start)}';

  String get whoAndSpan => '$who, ${span(isLong: true)}';

  /// "Ira, real birthday number 6 in 2028".
  String get leap {
    final bool isKnown = _label == null &&
        _passed > 0 &&
        (_event.recurrence == EventRecurrence.once || knowsFirstDay(_event));
    if (!isKnown || _birth == null && !isWedding) {
      return _event.recurrence == EventRecurrence.once ? since : who;
    }
    int count = 0;
    int year = start.year;
    // Not in 1900 and 2100.
    bool isLeap() => DateTime(year, 2, 29).day == 29;
    do {
      year++;
      if (isLeap()) count++;
    } while (!isLeap() || DateTime(year, 2, 29).isBefore(today));
    final String name = isWedding ? who : person;
    final String kind = isWedding ? 'anniversary' : 'birthday';
    final String when =
        DateHelpers.sameDay(DateTime(year, 2, 29), today) ? 'today' : 'in $year';
    return '$name, real $kind number $count $when';
  }
}

/// Puts one card together. The places are those of the design, for a height of
/// 1350. On a story, what is at the top moves down by [_t], and the rest by [_m]:
/// above and below them are the buttons of the app where it is shown.
class _Scene {
  _Scene(this.card)
      : words = _Words(card.fancy, card.event, card.names, card.reached,
            card.today ?? DateTime.now()),
        size = ShareCard.sizeOf(isStory: card.isStory);

  final FancyCard card;
  final _Words words;
  final Size size;

  /// What is written, from top to bottom.
  final List<String> said = <String>[];

  /// Where that is, so that no star is behind the letters.
  final List<Rect> _written = <Rect>[];

  Fancy get _fancy => card.fancy;
  bool get _isStory => card.isStory;
  double get _t => _isStory ? 190 : 0;
  double get _m => _isStory ? 290 : 0;

  static const Color _gold = Color(0xFFF0BF55);
  static const Color _sand = Color(0xFFFFD98A);
  static const Color _yellow = Color(0xFFFFD45E);
  static const Color _navy = Color(0xFF141D3F);
  static const Color _wine = Color(0xFF7A1230);
  static const Color _night = Color(0xFF141938);
  static const Color _dust = Color(0xFFC9CBD6);
  static const Color _ink = Color(0xFF1A1D33);

  List<Widget> build() => switch (_fancy.kind) {
        FancyKind.leapDay => _leapDay(),
        FancyKind.sameNumbers => _sameNumbers(),
        FancyKind.dayIsMonth => _dayIsMonth(),
        FancyKind.mirror => _mirror(),
        FancyKind.countingUp => _countingUp(),
        FancyKind.fancyCount => _fancyCount(),
        FancyKind.eclipse => _eclipse(),
        FancyKind.fullMoon => _fullMoon(),
        FancyKind.shootingStars => _shootingStars(),
        FancyKind.longestDay => _longestDay(),
        FancyKind.moonLanding => _moonLanding(),
        FancyKind.piDay => _piDay(),
        FancyKind.pushkaralu => _pushkaralu(),
        FancyKind.ugadi => _ugadi(),
        FancyKind.bornWith => _bornWith(),
        FancyKind.firstSteps => _firstSteps(),
      };

  // Letters.

  static TextStyle _sans(double size, FontWeight weight, Color color,
          {double height = 1.2, double spacing = 0}) =>
      GoogleFonts.poppins(
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: height,
          letterSpacing: spacing * size);

  static TextStyle _serif(double size, Color color, {bool isItalic = false}) =>
      TextStyle(
          fontFamily: 'CardSerif',
          fontWeight: FontWeight.w500,
          fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
          fontSize: size,
          color: color,
          height: 1.15);

  /// [text] in the middle, in a line that begins at [y]. If it is very long,
  /// smaller and in two lines.
  Widget _line(double y, String text, TextStyle style,
      {double x = 72, double width = 936, double? height, int lines = 2}) {
    final double high = height ?? style.fontSize! * 1.5;
    if (text.isNotEmpty) {
      said.add(text);
      final double wide =
          math.min(width, text.length * style.fontSize! * 0.62 + 20);
      _written.add(Rect.fromCenter(
          center: Offset(x + width / 2, y + high / 2),
          width: wide,
          height: high));
    }
    return Positioned(
      left: x,
      top: y,
      child: FittingText(text,
          box: Size(width, high),
          style: style,
          maxLines: lines,
          align: TextAlign.center,
          alignment: Alignment.center),
    );
  }

  Widget _w4(double y, double size, String text, Color color) =>
      _line(y, text, _sans(size, FontWeight.w400, color));
  Widget _w6(double y, double size, String text, Color color) =>
      _line(y, text, _sans(size, FontWeight.w600, color));
  Widget _w7(double y, double size, String text, Color color) =>
      _line(y, text, _sans(size, FontWeight.w700, color));

  List<Widget> _mark(Color color) => <Widget>[
        if (card.hasMark)
          Positioned(
            left: 72,
            top: size.height - 52,
            child: FittingText('Event Counter',
                box: const Size(936, 36),
                style: _sans(26, FontWeight.w400, color),
                align: TextAlign.center),
          ),
      ];

  // Parts.

  /// What does not move, painted only once.
  Widget _ground(Color color, [void Function(Canvas canvas)? paint]) =>
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Drawn((Canvas canvas, _) {
              canvas.drawColor(color, BlendMode.src);
              paint?.call(canvas);
            }, null),
          ),
        ),
      );

  /// What is painted anew for each step from [begin] to [end], in seconds.
  Widget _drawn(void Function(Canvas canvas, double t) paint,
          {double begin = 0, double end = 2.6, Curve curve = Curves.linear}) =>
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Drawn(
                (Canvas canvas, double t) =>
                    paint(canvas, _part(t, begin, end, curve)),
                card.progress),
          ),
        ),
      );

  static double _part(double t, double begin, double end, Curve curve) {
    final double seconds = t * FancyCard.duration.inMilliseconds / 1000;
    return curve
        .transform(((seconds - begin) / (end - begin)).clamp(0, 1).toDouble());
  }

  /// [child] with its movement from [begin] to [end], in seconds. [change]
  /// gives its place, or null as long as it is not seen.
  Widget _moving(Widget child, Matrix4? Function(double t) change,
      {double begin = 0,
      required double end,
      Curve curve = _swing,
      Alignment alignment = Alignment.center}) {
    Widget at(double t, Widget child) {
      final Matrix4? matrix = change(_part(t, begin, end, curve));
      return Visibility.maintain(
        visible: matrix != null,
        child: Transform(
            alignment: alignment,
            transform: matrix ?? Matrix4.identity(),
            child: child),
      );
    }

    final Animation<double>? progress = card.progress;
    return progress == null
        ? at(1, child)
        : AnimatedBuilder(
            animation: progress,
            builder: (_, Widget? child) => at(progress.value, child!),
            child: RepaintBoundary(child: child),
          );
  }

  /// Quick, and a little too far at the end.
  static const Curve _swing = Cubic(0.2, 0.8, 0.3, 1.1);

  static Matrix4 _shift(double x, double y) =>
      Matrix4.translationValues(x, y, 0);

  Widget _picture(String name, double x, double y, double width,
          {double turn = 0}) =>
      Positioned(
        left: x,
        top: y,
        child: Transform.rotate(
            angle: turn * math.pi / 180, child: FluentPicture(name, width)),
      );

  /// The large picture of the event.
  String get _own {
    if (words.isWedding || words.isCouple) return 'two_hearts';
    final SceneArt art = SceneArt.of(card.event, Brightness.light);
    // A calendar says nothing, as the date is large on the card.
    return art.pictures.large == 'spiral_calendar'
        ? 'sparkles'
        : art.pictures.large;
  }

  static void _path(Canvas canvas, Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);

  Path _down(Path path) => path
    ..lineTo(1080, size.height)
    ..lineTo(0, size.height)
    ..close();

  /// Stars all over, but not behind the words.
  void Function(Canvas) _stars(int seed,
          {Color color = Colors.white, List<Rect> free = const <Rect>[]}) =>
      (Canvas canvas) {
        final math.Random random = math.Random(seed);
        for (int i = 0; i < (_isStory ? 120 : 84); i++) {
          final Offset at = Offset(random.nextDouble() * 1080,
              random.nextDouble() * size.height);
          final double radius = 1.8 + 3.9 * random.nextDouble();
          final double light = 0.45 + 0.5 * random.nextDouble();
          if (_written.followedBy(free).any((Rect r) => r.contains(at))) {
            continue;
          }
          canvas.drawCircle(
              at, radius, Paint()..color = color.withValues(alpha: light));
        }
      };

  /// Tiles that flip into place, one after the other.
  List<Widget> _tiles(double top, List<String> texts,
      {required Color ground,
      required Color ink,
      double height = 330,
      double widest = 280}) {
    final int count = texts.length;
    final double gap = count > 4 ? 24 : 27;
    final double width =
        math.min(widest, (900 - gap * (count - 1)) / count);
    final double first = (1080 - width * count - gap * (count - 1)) / 2;
    return <Widget>[
      for (final (int i, String text) in texts.indexed)
        Positioned(
          left: first + i * (width + gap),
          top: top,
          child: _moving(
            Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                  color: ground, borderRadius: BorderRadius.circular(44)),
              child: Stack(children: <Widget>[
                Positioned(
                  left: 8,
                  // The digits stand a little high in their line.
                  top: 20,
                  child: FittingText(text,
                      box: Size(width - 16, height),
                      style: _sans(190, FontWeight.w700, ink,
                          height: 1, spacing: -0.02),
                      align: TextAlign.center,
                      alignment: Alignment.center),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: height / 2 - 2.5,
                  height: 5,
                  child: ColoredBox(color: ink.withValues(alpha: 0.33)),
                ),
              ]),
            ),
            (double t) => t <= 0
                ? null
                : (Matrix4.identity()
                  ..setEntry(3, 2, 0.0009)
                  ..rotateX((t - 1) * 95 * math.pi / 180)),
            begin: 0.22 * i,
            end: 0.22 * i + 1,
          ),
        ),
    ];
  }

  // The cards.

  List<Widget> _leapDay() {
    const Color green = Color(0xFF1F8553);
    const Color ink = Color(0xFF1F1A17);
    Widget number(String text) => Padding(
          padding: const EdgeInsets.only(top: 34),
          child: FittingText(text,
              box: const Size(500, 340),
              style: _sans(310, FontWeight.w700, ink, height: 1, spacing: -0.04),
              align: TextAlign.center,
              alignment: Alignment.center),
        );
    final double y = _isStory ? 330 : 0;
    return <Widget>[
      _ground(green, (Canvas canvas) {
        _path(
            canvas,
            _down(Path()
              ..moveTo(0, 990 + y)
              ..quadraticBezierTo(300, 910 + y, 620, 980 + y)
              ..quadraticBezierTo(940, 1050 + y, 1080, 950 + y)),
            const Color(0xFF176A42));
        canvas
          ..drawOval(
              Rect.fromCenter(
                  center: Offset(540, 1152 + y), width: 720, height: 132),
              Paint()..color = const Color(0xFF5FBF7F))
          ..drawShadow(
              Path()
                ..addRRect(RRect.fromRectAndRadius(
                    Rect.fromLTWH(290, 210 + y - (_isStory ? 40 : 0), 500, 540),
                    const Radius.circular(60))),
              Colors.black,
              22,
              false);
      }),
      _w6(70 + _t, 64, _fancy.text, Colors.white),
      Positioned(
        left: 290,
        top: 210 + y - (_isStory ? 40 : 0),
        width: 500,
        height: 540,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(60),
          child: ColoredBox(
            color: Colors.white,
            child: Column(children: <Widget>[
              Container(
                width: 500,
                height: 140,
                color: const Color(0xFFFFC533),
                child: FittingText('FEBRUARY',
                    box: const Size(500, 140),
                    style: _sans(62, FontWeight.w600, ink),
                    align: TextAlign.center,
                    alignment: Alignment.center),
              ),
              number('29'),
            ]),
          ),
        ),
      ),
      // The page of the day before, which turns up and is gone.
      if (card.progress != null)
        Positioned(
          left: 290,
          top: 350 + y - (_isStory ? 40 : 0),
          child: _moving(
            Container(
              width: 500,
              height: 400,
              decoration: const BoxDecoration(
                color: Color(0xFFFFFDF8),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(60)),
              ),
              child: Align(alignment: Alignment.topCenter, child: number('28')),
            ),
            (double t) => t >= 0.94
                ? null
                : (Matrix4.identity()
                  ..setEntry(3, 2, 0.0007)
                  ..rotateX(-t * 95 * math.pi / 180)),
            begin: 0.15,
            end: 1,
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
          ),
        ),
      Positioned(
        left: 350,
        top: 740 + y,
        child: _moving(
          const FluentPicture('frog', 380),
          _leap,
          begin: 0.6,
          end: 2.4,
          curve: Curves.linear,
          alignment: Alignment.bottomCenter,
        ),
      ),
      _w6(1206 + y, 52, words.leap, Colors.white),
      ..._mark(Colors.white),
    ];
  }

  /// Two leaps onto the leaf, flat for a moment when it lands.
  static Matrix4 _leap(double t) {
    const double first = 0.46;
    const double pause = 0.1;
    double x = 0;
    double high = 0;
    double flat = 0;
    double turn = 0;
    double jump(double part, double height) =>
        4 * height * part * (1 - part);
    if (t < first) {
      final double part = t / first;
      x = ui.lerpDouble(-560, -190, part)!;
      high = jump(part, 190);
      turn = -0.14 * math.sin(part * math.pi);
    } else if (t < first + pause) {
      x = -190;
      flat = math.sin((t - first) / pause * math.pi);
    } else if (t < 0.88) {
      final double part = (t - first - pause) / (0.88 - first - pause);
      x = ui.lerpDouble(-190, 0, part)!;
      high = jump(part, 120);
      turn = 0.09 * math.sin(part * math.pi);
    } else {
      flat = math.sin((t - 0.88) / 0.12 * math.pi);
    }
    return Matrix4.translationValues(x, -high, 0)
      ..rotateZ(turn)
      ..multiply(Matrix4.diagonal3Values(1 + 0.07 * flat, 1 - 0.11 * flat, 1));
  }

  List<Widget> _sameNumbers() {
    final List<Widget> lines = <Widget>[
      _line(146 + _t, _fancy.text,
          _sans(70, FontWeight.w600, Colors.white, height: 1.25),
          x: 160, width: 760, height: 200),
      _line(836 + _m, words.span(), _serif(150, _gold), lines: 1),
      _w4(1030 + _m, 58, words.since, Colors.white),
    ];
    said.insert(1, _fancy.title);
    return <Widget>[
      _ground(_navy, _stars(46, color: _gold)),
      ...lines,
      ..._tiles(430 + _m * 0.8, _fancy.numbers, ground: _gold, ink: _navy),
      _picture(_own, 460, 1122 + _m, 160),
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _dayIsMonth() {
    final double end = _isStory ? 440 : 0;
    return <Widget>[
      _ground(_wine, (Canvas canvas) {
        _path(
            canvas,
            _down(Path()
              ..moveTo(0, 1200 + end)
              ..quadraticBezierTo(300, 1130 + end, 600, 1190 + end)
              ..quadraticBezierTo(880, 1240 + end, 1080, 1160 + end)),
            const Color(0xFF5C0C23));
      }),
      const Positioned(
        left: 0,
        top: 0,
        child: RepaintBoundary(
          child: CustomPaint(
              size: Size(1080, 150), painter: GarlandPainter(hasLamps: true)),
        ),
      ),
      _w6(230 + _t, 66, _fancy.text, Colors.white),
      ..._tiles(430 + _m * 0.8, _fancy.numbers,
          ground: Colors.white, ink: _wine),
      _line(784 + _m * 0.95, words.spanMarried,
          _serif(120, _gold, isItalic: true),
          x: 40, width: 1000, lines: 1),
      _w4(938 + _m * 0.95, 50, words.who, Colors.white),
      if (words.isWedding)
        Positioned(
            left: 402,
            top: 1020 + end,
            child: const RepaintBoundary(
                child: DecorPicture(Decor.arch, width: 256)))
      else
        _picture(_own, 430, 1038 + end, 220),
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _mirror() {
    const Color ink = Color(0xFF3B1F63);
    const Color line = Color(0xFF7A4FC4);
    const Color number = Color(0xFF5B2FA8);
    final double y = _isStory ? 250 : 0;
    Widget half(int side) => Positioned(
          left: side < 0 ? 28 : 556,
          top: 451 + y,
          child: _moving(
            FittingText(_fancy.numbers[side < 0 ? 0 : 1],
                box: const Size(496, 300),
                style: _sans(215, FontWeight.w700, number,
                    height: 1, spacing: -0.02),
                align: side < 0 ? TextAlign.end : TextAlign.start,
                alignment:
                    side < 0 ? Alignment.centerRight : Alignment.centerLeft),
            (double t) => _shift((1 - t) * 540 * side, 0),
            end: 1.3,
            curve: const Cubic(0.3, 0.7, 0.3, 1.04),
          ),
        );
    final List<Widget> lines = <Widget>[
      _w6(110 + _t, 66, _fancy.text, ink),
      _w7(880 + y, 64, _Words.date(_fancy.day), ink),
      _w6(1196 + _m, 52, words.whoAndSpan, ink),
    ];
    return <Widget>[
      _ground(const Color(0xFFE5D8FB), (Canvas canvas) {
        for (double at = 300 + y; at <= 820 + y; at += 24) {
          canvas.drawCircle(Offset(540, at), 3.2, Paint()..color = line);
        }
      }),
      half(-1),
      half(1),
      // It opens from the middle, once they have met.
      _drawn((Canvas canvas, double t) {
        if (t <= 0) return;
        canvas
          ..save()
          ..clipRect(Rect.fromLTRB(
              540 - 400 * t, 740 + y, 540 + 400 * t, 860 + y))
          ..drawPath(
              Path()
                ..moveTo(160, 760 + y)
                ..relativeQuadraticBezierTo(190, 150, 380, 0)
                ..relativeQuadraticBezierTo(190, 150, 380, 0),
              Paint()
                ..color = line
                ..style = PaintingStyle.stroke
                ..strokeWidth = 10
                ..strokeCap = StrokeCap.round)
          ..restore();
      }, begin: 0.9, end: 1.8, curve: Curves.easeOut),
      ...lines,
      Positioned(
        left: 440,
        top: 986 + _m * 0.95,
        child: _moving(
          FluentPicture(_own, 200),
          (double t) => t <= 0 ? null : Matrix4.diagonal3Values(t, t, 1),
          begin: 1.1,
          end: 1.9,
          curve: Curves.easeOutBack,
        ),
      ),
      ..._mark(ink),
    ];
  }

  List<Widget> _countingUp() {
    const Color ink = Color(0xFF3B1F77);
    final double base = 1090 + _m;
    return <Widget>[
      _ground(const Color(0xFF6A3FB5)),
      _w7(130 + _t, 72, _fancy.text, Colors.white),
      for (final (int i, String text) in _fancy.numbers.indexed)
        Positioned(
          left: 90 + i * 310,
          top: base - 330 - i * 150,
          width: 280,
          height: 330 + i * 150,
          child: ClipRect(
            clipper: const _FromAbove(),
            child: OverflowBox(
              alignment: Alignment.topCenter,
              // Longer than it is seen, for when it goes a little too high.
              maxHeight: 400 + i * 150,
              child: _moving(
                Container(
                  width: 280,
                  height: 400 + i * 150,
                  alignment: Alignment.topCenter,
                  decoration: const BoxDecoration(
                    color: _yellow,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(40)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 17),
                    child: FittingText(text,
                        box: const Size(264, 260),
                        style: _sans(170, FontWeight.w700, ink, height: 1),
                        align: TextAlign.center,
                        alignment: Alignment.center),
                  ),
                ),
                (double t) => _shift(0, (1 - t) * (330 + i * 150)),
                begin: 0.3 * i,
                end: 0.3 * i + 1,
              ),
            ),
          ),
        ),
      _w4(1128 + _m, 56, _Words.date(_fancy.day), Colors.white),
      _w6(1210 + _m, 52, words.who, _sand),
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _fancyCount() {
    final bool isAhead = !isMilestone(card.event) &&
        _fancy.day.isBefore(DateHelpers.normalizeDay(card.event.date));
    final String count = _fancy.numbers.join();
    final List<Widget> lines = <Widget>[
      _w6(120 + _t, 64, _fancy.text, Colors.white),
      _line(820 + _m, isAhead ? 'days to go' : 'days',
          _serif(130, _gold, isItalic: true),
          lines: 1),
      _w4(
          1110 + _m,
          56,
          '${words.who}, '
          '${_Words.date(isAhead ? card.event.date : _fancy.day)}',
          Colors.white),
    ];
    said.insert(1, count);
    return <Widget>[
      _ground(const Color(0xFF3A0F2A), _stars(20)),
      ...lines,
      ..._tiles(430 + _m * 0.9, _fancy.numbers,
          ground: _gold, ink: _navy, height: 290, widest: 240),
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _eclipse() {
    const Color ground = Color(0xFF0A0D22);
    final Offset sun = Offset(540, 520 + _m);
    final List<Widget> lines = <Widget>[
      _w7(950 + _m, 74, _fancy.title, Colors.white),
      _w4(1060 + _m, 52, _fancy.text, Colors.white),
      _w6(1196 + _m, 50, words.who, _sand),
    ];
    return <Widget>[
      _ground(
          ground,
          _stars(3,
              free: <Rect>[Rect.fromCircle(center: sun, radius: 400)])),
      _drawn((Canvas canvas, double t) {
        // The light around it is seen only once the Sun is covered.
        final double dark = Curves.easeIn.transform(t);
        void glow(double radius, Color color, double alpha) {
          final double edge = 268 / radius;
          canvas.drawCircle(
              sun,
              radius,
              Paint()
                ..shader = ui.Gradient.radial(
                    sun,
                    radius,
                    <Color>[
                      color.withValues(alpha: alpha),
                      color.withValues(alpha: alpha),
                      color.withValues(alpha: alpha * 0.36),
                      color.withValues(alpha: 0),
                    ],
                    <double>[0, edge, edge + (1 - edge) * 0.4, 1]));
        }

        glow(560, const Color(0xFFFF8A3D), 0.24 + 0.26 * dark);
        glow(400, const Color(0xFFFFB545), 0.45 + 0.5 * dark);
        canvas
          ..drawCircle(sun, 272, Paint()..color = _yellow)
          ..save()
          // Only in front of the Sun: beside it the Moon is not seen.
          ..clipPath(Path()
            ..addOval(Rect.fromCircle(center: sun, radius: 273)))
          ..drawCircle(sun + Offset(-600 * (1 - t), 150 * (1 - t)),
              t < 1 ? 268 : 269, Paint()..color = ground)
          ..restore();
      }, end: 2.4, curve: Curves.easeInOut),
      ...lines,
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _fullMoon() {
    final double y = _isStory ? 260 : 0;
    const Color pale = Color(0xFFFFF3CF);
    final List<Widget> lines = <Widget>[
      _w7(1040 + _m, 74, _fancy.title, Colors.white),
      _w4(1140 + _m, 52,
          _fancy.text.isEmpty ? _Words.fullDate(_fancy.day) : _fancy.text,
          Colors.white),
      _w6(1218 + _m, 50, words.who, pale),
    ];
    return <Widget>[
      _ground(const Color(0xFF27306E), _stars(5)),
      Positioned(
        left: 210,
        top: 190 + y,
        child: _moving(
          CustomPaint(
            size: const Size(660, 660),
            painter: _Drawn((Canvas canvas, _) {
              canvas.drawCircle(
                  const Offset(330, 330), 330, Paint()..color = pale);
              for (final (double x, double y, double r)
                  in const <(double, double, double)>[
                (220, 240, 58),
                (430, 430, 82),
                (440, 190, 36),
                (240, 460, 40),
              ]) {
                canvas.drawCircle(Offset(x, y), r,
                    Paint()..color = const Color(0xFFE6D6A4));
              }
            }, null),
          ),
          (double t) => _shift(0, (1 - t) * 860),
          end: 2.2,
          curve: Curves.easeOutCubic,
        ),
      ),
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Drawn(
                (Canvas canvas, _) => _path(
                    canvas,
                    _down(Path()
                      ..moveTo(0, 980 + _m)
                      ..quadraticBezierTo(260, 900 + _m, 560, 970 + _m)
                      ..quadraticBezierTo(860, 1040 + _m, 1080, 940 + _m)),
                    const Color(0xFF171B45)),
                null),
          ),
        ),
      ),
      ...lines,
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _shootingStars() {
    const Color hills = Color(0xFF10152F);
    final double y = _isStory ? 200 : 0;
    final List<Widget> lines = <Widget>[
      _w7(1040 + _m, 74, _fancy.title, Colors.white),
      _w4(1140 + _m, 52, _fancy.text, Colors.white),
      _w6(1218 + _m, 50, words.who, const Color(0xFFBCD0FF)),
    ];
    return <Widget>[
      _ground(const Color(0xFF1B2A5E), _stars(9)),
      _drawn((Canvas canvas, double t) {
        for (final (int i, (double x, double top))
            in const <(double, double)>[
          (720, 170),
          (960, 300),
          (490, 390),
          (870, 600),
          (250, 130),
        ].indexed) {
          final double part =
              _part(t, i * 0.32, i * 0.32 + 1.2, Curves.easeOutCubic);
          if (part <= 0) continue;
          // From the upper right to its place, as long as it is fast.
          const double angle = -38 * math.pi / 180;
          final double away = (1 - part) * 900;
          final double long = 300 + 260 * (1 - part);
          canvas
            ..save()
            ..translate(x, top + y)
            ..rotate(angle)
            ..translate(away, 0)
            ..drawRRect(
                RRect.fromLTRBR(-150, -3.5, long - 150, 3.5,
                    const Radius.circular(4)),
                Paint()
                  ..shader = ui.Gradient.linear(
                      const Offset(-150, 0), Offset(long - 150, 0), <Color>[
                    Colors.white.withValues(alpha: math.min(1, part * 2)),
                    Colors.white.withValues(alpha: 0),
                  ]))
            ..drawCircle(const Offset(-147, 0), 6,
                Paint()..color = Colors.white.withValues(alpha: math.min(1, part * 2)))
            ..restore();
        }
      }),
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Drawn(
                (Canvas canvas, _) => _path(
                    canvas,
                    _down(Path()
                      ..moveTo(0, 1010 + _m)
                      ..lineTo(240, 800 + _m)
                      ..lineTo(420, 960 + _m)
                      ..lineTo(650, 740 + _m)
                      ..lineTo(1080, 1040 + _m)),
                    hills),
                null),
          ),
        ),
      ),
      ...lines,
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _longestDay() {
    final Offset middle = Offset(540, 860 + _m);
    const double radius = 430;
    return <Widget>[
      _ground(const Color(0xFFFFC94D), (Canvas canvas) {
        for (int i = 0; i <= 46; i++) {
          canvas.drawCircle(
              middle + Offset.fromDirection(math.pi + i * math.pi / 46, radius),
              4.5,
              Paint()..color = Colors.white);
        }
      }),
      Positioned(
        left: middle.dx - 110,
        top: middle.dy - radius - 110,
        child: _moving(
          const FluentPicture('sun', 220),
          (double t) {
            final Offset at = Offset.fromDirection(
                    math.pi + t * math.pi / 2, radius) +
                const Offset(0, radius);
            return _shift(at.dx, at.dy)..rotateZ((t - 1) * 1.6);
          },
          end: 2.4,
          curve: Curves.easeInOutCubic,
        ),
      ),
      Positioned(
        left: 0,
        top: middle.dy,
        child: RepaintBoundary(
          child: SizedBox(
              width: 1080,
              height: size.height - middle.dy,
              child: const ColoredBox(color: Color(0xFFC4501B))),
        ),
      ),
      _w7(110 + _t, 74, _fancy.text, const Color(0xFF5A2606)),
      _w7(930 + _m, 130, _fancy.title, Colors.white),
      _w4(1130 + _m, 56, words.whoAndSpan, Colors.white),
      ..._mark(Colors.white),
    ];
  }

  /// The ground of the Moon.
  void _moonGround(Canvas canvas, double edge, double top) => _path(
      canvas,
      Path()
        ..moveTo(-100, edge)
        ..quadraticBezierTo(540, top, 1180, edge)
        ..lineTo(1180, size.height)
        ..lineTo(-100, size.height)
        ..close(),
      _dust);

  List<Widget> _moonLanding() {
    final List<Widget> lines = <Widget>[
      _line(130 + _t, _fancy.title,
          _sans(74, FontWeight.w700, Colors.white, height: 1.22),
          x: 100, width: 560, height: 190),
      _line(1138 + _m, _fancy.text, _sans(52, FontWeight.w600, _ink)),
      _line(1212 + _m, words.happened, _sans(48, FontWeight.w400, _ink)),
    ];
    return <Widget>[
      _ground(_night, (Canvas canvas) {
        _stars(12)(canvas);
        _moonGround(canvas, 1010 + _m, 760 + _m);
        for (final Rect hole in <Rect>[
          Rect.fromLTWH(150, 1056 + _m, 160, 44),
          Rect.fromLTWH(750, 1040 + _m, 220, 56),
          Rect.fromLTWH(420, 960 + _m, 90, 22),
        ]) {
          canvas.drawOval(hole, Paint()..color = const Color(0xFFAEB1C0));
        }
      }),
      _picture('globe_showing_asia_australia', 770, 120 + _t, 190),
      // Dust, for a moment.
      _drawn((Canvas canvas, double t) {
        if (t <= 0 || t >= 1) return;
        final Paint paint = Paint()
          ..color = const Color(0xFFE4E5EC)
              .withValues(alpha: 0.9 * math.sin(math.pi * math.sqrt(t)));
        for (final int side in <int>[-1, 1]) {
          for (int i = 0; i < 3; i++) {
            canvas.drawCircle(
                Offset(600 + side * (30 + t * (90 + 50 * i)),
                    892 + _m - t * 26 * i),
                16 + 24.0 * t - 3 * i,
                paint);
          }
        }
      }, begin: 1.35, end: 2.5),
      Positioned(
        left: 440,
        top: 562 + _m,
        child: _moving(
          Transform.rotate(
              angle: -math.pi / 4, child: const FluentPicture('rocket', 320)),
          (double t) => _shift(330 * (1 - t) * (1 - t), -820 * (1 - t))
            ..rotateZ(0.5 * (1 - t)),
          end: 1.9,
          curve: Curves.easeOutCubic,
        ),
      ),
      ...lines,
      ..._mark(_ink),
    ];
  }

  static const String _digits =
      '3.14159265358979323846264338327950288419716939937510';

  List<Widget> _piDay() {
    const Color deep = Color(0xFF0F5C56);
    const Color ink = Color(0xFF0F3F3B);
    final double y = _isStory ? 260 : 0;
    return <Widget>[
      _ground(const Color(0xFFA9E3DA)),
      Positioned(
        left: 140,
        top: 180 + y,
        child: _moving(
          CustomPaint(
            size: const Size(800, 800),
            painter: _Drawn((Canvas canvas, _) {
              canvas.translate(400, 400);
              final List<TextPainter> letters = <TextPainter>[
                for (final String digit in _digits.split(''))
                  TextPainter(
                    text: TextSpan(
                        text: digit, style: _sans(63, FontWeight.w600, deep)),
                    textDirection: TextDirection.ltr,
                  )..layout(),
              ];
              final double all = letters.fold(
                  0, (double sum, TextPainter p) => sum + p.width);
              // One space between the end and the beginning.
              final double part = 2 * math.pi / (all + 60);
              double at = 30;
              for (final TextPainter letter in letters) {
                canvas
                  ..save()
                  ..rotate((at + letter.width / 2) * part);
                letter.paint(canvas, Offset(-letter.width / 2, -388));
                canvas.restore();
                at += letter.width;
                letter.dispose();
              }
            }, null),
          ),
          (double t) => Matrix4.rotationZ((t - 1) * 1.5 * math.pi),
          end: 2.6,
          curve: Curves.easeOutCubic,
        ),
      ),
      Positioned(
        left: 340,
        top: 380 + y,
        child: FittingText('π',
            box: const Size(400, 400),
            style: _sans(330, FontWeight.w700, deep, height: 1),
            align: TextAlign.center,
            alignment: Alignment.center),
      ),
      _w7(1016 + _m, 74, _fancy.title, ink),
      _w4(1118 + _m, 52, _fancy.text, ink),
      _w6(1206 + _m, 50, words.who, ink),
      ..._mark(ink),
    ];
  }

  /// The river, with waves that move to one side and lie still at the end.
  void _wave(Canvas canvas, double y, double high, double shift, Color color) {
    final Path path = Path()..moveTo(-480 + shift, y);
    for (int i = 0; i < 14; i++) {
      path.relativeQuadraticBezierTo(70, i.isEven ? -high : high, 140, 0);
    }
    _path(
        canvas,
        path
          ..lineTo(1480 + shift, size.height)
          ..lineTo(-480 + shift, size.height)
          ..close(),
        color);
  }

  List<Widget> _pushkaralu() {
    Widget lamp(double x, double y, double width, double phase) => Positioned(
          left: x,
          top: y + _m,
          child: _moving(
            FluentPicture('diya_lamp', width),
            (double t) {
              // From the left with the river, up and down as it goes.
              final double calm = 1 - t;
              final double swing = math.sin(t * 5 * math.pi + phase) *
                  math.min(1, calm * 3);
              return _shift(-260 * calm * calm, 16 * swing)
                ..rotateZ(0.06 * swing);
            },
            end: 2.6,
            curve: Curves.easeOutSine,
          ),
        );
    return <Widget>[
      _ground(const Color(0xFFC4501B), (Canvas canvas) {
        canvas.drawCircle(Offset(540, 700 + _m), 190,
            Paint()..color = const Color(0xFFFFD98A));
      }),
      _drawn(
          (Canvas canvas, double t) => _wave(canvas, 760 + _m, 46,
              -280 * (1 - t), const Color(0xFF1486A8)),
          curve: Curves.easeOutSine),
      lamp(150, 650, 170, 0),
      lamp(810, 680, 150, 2),
      _drawn(
          (Canvas canvas, double t) => _wave(
              canvas, 900 + _m, 40, 280 * (1 - t), const Color(0xFF0C6483)),
          curve: Curves.easeOutSine),
      lamp(480, 730, 210, 1),
      _line(106 + _t, _fancy.title,
          _sans(96, FontWeight.w700, Colors.white, height: 1.1),
          x: 90, width: 900, height: 232),
      _w4(350 + _t, 54, _fancy.text, Colors.white),
      _w7(1040 + _m, 70, _Words.date(_fancy.day), Colors.white),
      _w4(1150 + _m, 52, words.who, Colors.white),
      ..._mark(Colors.white),
    ];
  }

  static const List<(String, Color)> _tastes = <(String, Color)>[
    ('Sweet', Color(0xFFA0561D)),
    ('Sour', Color(0xFF8A6612)),
    ('Salty', Color(0xFF4F6F7C)),
    ('Bitter', Color(0xFF357A40)),
    ('Hot', Color(0xFFC2362B)),
    ('Tangy', Color(0xFFB4560F)),
  ];

  List<Widget> _ugadi() {
    const Color brown = Color(0xFF7A2A08);
    const double line = 40;
    return <Widget>[
      _ground(const Color(0xFFFFD973)),
      _drawn((Canvas canvas, double t) {
        // On a story it hangs lower, below the name of who shows it.
        final double y = line + (_isStory ? 60 : 0);
        final Paint cord = Paint()
          ..color = const Color(0xFFC79A3A)
          ..strokeWidth = 8.6;
        canvas.drawLine(Offset(0, y), Offset(1080, y), cord);
        const int count = 11;
        const double gap = 1080 / count;
        for (int i = 0; i < count; i++) {
          final double x = (i + 0.5) * gap;
          final double sway = 0.24 *
              (1 - t) *
              math.sin(t * 6 * math.pi + 0.9 + i * 0.5);
          canvas
            ..save()
            ..translate(x, y)
            ..rotate(sway);
          _path(
              canvas,
              Path()
                ..relativeQuadraticBezierTo(-34.6, 59.4, 0, 140.4)
                ..relativeQuadraticBezierTo(34.6, -59.4, 0, -140.4)
                ..close(),
              i.isEven ? const Color(0xFF3F9B4B) : const Color(0xFF2F8240));
          canvas
            ..drawLine(
                Offset.zero,
                const Offset(0, 108),
                Paint()
                  ..color = const Color(0xFF1D5C2C)
                  ..strokeWidth = 3)
            ..restore();
        }
        for (int i = 0; i <= count; i++) {
          canvas.drawCircle(
              Offset(i * gap, y + 8.6),
              19.4,
              Paint()
                ..color = i.isEven
                    ? const Color(0xFFF26A2E)
                    : const Color(0xFFFFB52E));
        }
      }),
      _w7(300 + _t, 150, _fancy.title, brown),
      _w6(530 + _t, 56,
          _fancy.text.isEmpty ? 'and ${words.who}' : _fancy.text, brown),
      for (final (int i, (String name, Color color)) in _tastes.indexed)
        Positioned(
          left: 110 + (i % 3) * 300,
          top: 680 + _m + (i ~/ 3) * 210,
          child: _moving(
            Container(
              width: 260,
              height: 170,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(44)),
              child: FittingText(name,
                  box: const Size(260, 170),
                  style: _sans(54, FontWeight.w700, Colors.white),
                  align: TextAlign.center,
                  alignment: Alignment.center),
            ),
            (double t) => t <= 0 ? null : Matrix4.diagonal3Values(t, t, 1),
            begin: 0.3 + 0.16 * i,
            end: 0.9 + 0.16 * i,
          ),
        ),
      _w6(
          1122 + _m,
          54,
          words.isWedding
              ? 'Six tastes, like every year together'
              : 'Six tastes for the new year',
          brown),
      _w4(1212 + _m, 48, _Words.fullDate(_fancy.day), brown),
      ..._mark(brown),
    ];
  }

  List<Widget> _bornWith() {
    final double y = _isStory ? 260 : 0;
    // The day of the great person, and the picture that belongs to them.
    final String day = _fancy.numbers.isEmpty ? '' : _fancy.numbers.first;
    final String picture =
        _fancy.numbers.length > 1 ? _fancy.numbers[1] : 'glowing_star';
    final bool isRocket = picture == 'rocket';
    final List<Widget> lines = <Widget>[
      _w4(110 + _t, 62, 'You share your day with', Colors.white),
      _w7(676 + y, 84, _fancy.title, Colors.white),
      _w6(796 + y, 50, _fancy.text, _sand),
      _w4(934 + _m, 56, day, Colors.white),
      _w7(1016 + _m, 56, _Words.date(_fancy.day), Colors.white),
      _line(1118 + _m, words.person, _serif(112, _sand, isItalic: true),
          height: 160),
    ];
    return <Widget>[
      _ground(const Color(0xFF22306B), _stars(44)),
      Positioned(
        left: 370,
        top: 270 + y,
        child: _moving(
          FluentPicture(picture, 340),
          (double t) => isRocket
              ? _shift(-900 * (1 - t), 900 * (1 - t))
              : (_shift(0, 900 * (1 - t))..rotateZ((t - 1) * 1.2)),
          end: 1.9,
          curve: const Cubic(0.3, 0.7, 0.3, 1.03),
        ),
      ),
      ...lines,
      ..._mark(Colors.white),
    ];
  }

  List<Widget> _firstSteps() {
    final double y = _isStory ? 60 : 0;
    final List<Widget> lines = <Widget>[
      _line(326 + _t + y, _fancy.title,
          _sans(78, FontWeight.w700, Colors.white, height: 1.2),
          x: 220, width: 640, height: 200),
      _w4(552 + _t + y, 54, _fancy.text, Colors.white),
      _line(1204 + _m, words.happened, _sans(52, FontWeight.w600, _ink)),
    ];
    return <Widget>[
      _ground(_night, (Canvas canvas) {
        _stars(51)(canvas);
        _moonGround(canvas, 960 + _m, 760 + _m);
      }),
      _drawn((Canvas canvas, double t) {
        for (final (int i, (double x, double top, double scale))
            in const <(double, double, double)>[
          (375, 1010, 1.04),
          (515, 958, 0.97),
          (655, 912, 0.9),
        ].indexed) {
          final double part =
              _part(t, 0.25 + 0.6 * i, 0.65 + 0.6 * i, Curves.easeOut);
          if (part <= 0) continue;
          canvas
            ..save()
            ..translate(x, top + _m + 85)
            ..rotate(0.1)
            ..scale(scale * (1.12 - 0.12 * part));
          final Paint sole = Paint()
            ..color = const Color(0xFF8D90A2).withValues(alpha: part);
          final Paint tread = Paint()
            ..color = const Color(0xFFB9BBC8).withValues(alpha: part)
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round;
          canvas
            ..drawRRect(
                RRect.fromLTRBAndCorners(-46, -88, 46, 40,
                    topLeft: const Radius.circular(46),
                    topRight: const Radius.circular(46),
                    bottomLeft: const Radius.circular(22),
                    bottomRight: const Radius.circular(22)),
                sole)
            ..drawRRect(
                RRect.fromLTRBAndCorners(-40, 48, 40, 92,
                    topLeft: const Radius.circular(8),
                    topRight: const Radius.circular(8),
                    bottomLeft: const Radius.circular(36),
                    bottomRight: const Radius.circular(36)),
                sole);
          for (double line = -56; line <= 24; line += 20) {
            canvas.drawLine(Offset(-28, line), Offset(28, line), tread);
          }
          canvas
            ..drawLine(const Offset(-22, 66), const Offset(22, 66), tread)
            ..restore();
        }
      }),
      _picture('crescent_moon', 770, 120 + _t, 180),
      ...lines,
      ..._mark(_ink),
    ];
  }
}

/// Cuts off only what is below: a step grows out of the ground.
class _FromAbove extends CustomClipper<Rect> {
  const _FromAbove();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -size.height, size.width, size.height);

  @override
  bool shouldReclip(_FromAbove old) => false;
}

/// Paints for a progress of 0 to 1, or for the end if there is none.
class _Drawn extends CustomPainter {
  _Drawn(this.draw, this.progress) : super(repaint: progress);

  final void Function(Canvas canvas, double t) draw;
  final Animation<double>? progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    draw(canvas, progress?.value ?? 1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Drawn old) => true;
}

/// A [FancyCard] in the width there is, which moves once when it is first seen
/// and again when it is tapped. It stands still where the phone asks for that.
class MovingFancyCard extends StatefulWidget {
  const MovingFancyCard(
      {super.key,
      required this.fancy,
      required this.event,
      this.names,
      this.reached});

  final Fancy fancy;
  final EventModel event;
  final String? names;
  final String? reached;

  @override
  State<MovingFancyCard> createState() => _MovingFancyCardState();
}

class _MovingFancyCardState extends State<MovingFancyCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress =
      AnimationController(vsync: this, duration: FancyCard.duration);

  /// What it is in, down to the page: it can be below the edge at first.
  List<ScrollPosition> _around = const <ScrollPosition>[];
  bool _isStill = false;
  bool _wasSeen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isStill = MediaQuery.disableAnimationsOf(context);
    if (_isStill) {
      _progress.value = 1;
      _wasSeen = true;
    }
    _leaveScrolling();
    if (_wasSeen) return;
    final List<ScrollPosition> around = <ScrollPosition>[];
    ScrollableState? scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      around.add(scrollable.position..addListener(_look));
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    _around = around;
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void didUpdateWidget(MovingFancyCard old) {
    super.didUpdateWidget(old);
    final bool isOther = old.fancy.kind != widget.fancy.kind ||
        old.fancy.title != widget.fancy.title ||
        old.event.id != widget.event.id;
    if (isOther && _wasSeen) _play();
  }

  @override
  void dispose() {
    _leaveScrolling();
    _progress.dispose();
    super.dispose();
  }

  void _leaveScrolling() {
    for (final ScrollPosition position in _around) {
      position.removeListener(_look);
    }
    _around = const <ScrollPosition>[];
  }

  /// Begins once the middle of the card is on the screen.
  void _look() {
    if (!mounted || _wasSeen) return;
    final RenderObject? box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    final Offset middle = box.localToGlobal(box.size.center(Offset.zero));
    if (!(Offset.zero & MediaQuery.sizeOf(context)).contains(middle)) return;
    _wasSeen = true;
    _leaveScrolling();
    _play();
  }

  void _play() {
    if (!_isStill) _progress.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final FancyCard card = FancyCard(
      fancy: widget.fancy,
      event: widget.event,
      names: widget.names,
      reached: widget.reached,
      hasMark: false,
      progress: _progress,
    );
    return Semantics(
      container: true,
      image: true,
      button: !_isStill,
      label: card.label,
      onTapHint: _isStill ? null : 'play again',
      onTap: _isStill ? null : _play,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _isStill ? null : _play,
        child: AspectRatio(
          aspectRatio: 1080 / 1350,
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: FittedBox(child: card),
            ),
          ),
        ),
      ),
    );
  }
}
