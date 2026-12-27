import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../habits/models/habit_model.dart';

/// The places an event can be pictured at. All are drawn in the same units:
/// 360 wide, with the band for the name starting at [SceneArt.horizon].
enum Scene {
  balloon(
    crop: Rect.fromLTWH(222, 70, 124, 124),
    skies: <int>[0xBFE0FF, 0xFFE0C2, 0xD9D4FB],
    ink: 0x152F5C,
    ground: 0x2C5AA0,
    tint: 0xEDF5FD,
    deep: 0x2C5AA0,
    nightSkies: <int>[0x13244B, 0x231F4F, 0x0F3148],
    nightInk: 0xFFE3A8,
    nightGround: 0x15305E,
  ),
  birthday(
    crop: Rect.fromLTWH(172, 124, 152, 130),
    skies: <int>[0xFFB9C6, 0xFFCBB0, 0xE6C8F5],
    ink: 0x5A1238,
    ground: 0xB81F4B,
    tint: 0xFFF0F2,
    deep: 0xA81B45,
    nightSkies: <int>[0x3A1747, 0x2B1A52, 0x471A3A],
    nightInk: 0xFFD3B5,
    nightGround: 0x74163A,
  ),
  flight(
    crop: Rect.fromLTWH(160, 98, 176, 144),
    skies: <int>[0x8FD0F8, 0xB9D4FF, 0xFFD3B8],
    ink: 0x0C3557,
    ground: 0xFFFFFF,
    tint: 0xEAF5FD,
    deep: 0x125A8F,
    nightSkies: <int>[0x14284F, 0x261F55, 0x0E3350],
    nightInk: 0xCDE8FF,
    nightGround: 0x2C3F6E,
  ),
  beach(
    crop: Rect.fromLTWH(176, 112, 158, 132),
    skies: <int>[0x9FE3DF, 0xFFD8AE, 0xAEDCF7],
    ink: 0x053F56,
    ground: 0x0B6078,
    tint: 0xE4F5F4,
    deep: 0x0B6078,
    nightSkies: <int>[0x0F2B4D, 0x2A2258, 0x0A3346],
    nightInk: 0xBFF1EA,
    nightGround: 0x07364A,
  ),
  concert(
    crop: Rect.fromLTWH(190, 118, 138, 114),
    skies: <int>[0x232C66, 0x3A2060, 0x123A5C],
    ink: 0xFFE08A,
    ground: 0x121738,
    tint: 0xE9EDFB,
    deep: 0x2F3D96,
    nightSkies: <int>[0x0E1235, 0x1D0F3C, 0x08203A],
    nightInk: 0xFFE08A,
    nightGround: 0x090C22,
  ),
  school(
    crop: Rect.fromLTWH(200, 116, 144, 134),
    skies: <int>[0xC8DEF5, 0xFFE2B8, 0xCDEBD8],
    ink: 0x17305A,
    ground: 0x2F4A7D,
    tint: 0xEDF3FB,
    deep: 0x2F4A7D,
    nightSkies: <int>[0x16244A, 0x2B2150, 0x10343F],
    nightInk: 0xFFE2A6,
    nightGround: 0x1B2D54,
  ),
  sport(
    crop: Rect.fromLTWH(164, 134, 140, 118),
    skies: <int>[0xFFD785, 0xFFC4A0, 0xCFE9F2],
    ink: 0x4C2410,
    ground: 0x1B6446,
    tint: 0xEFF6E6,
    deep: 0x1B6446,
    nightSkies: <int>[0x2A2352, 0x3A1F46, 0x14304C],
    nightInk: 0xFFD9A0,
    nightGround: 0x103F30,
  ),
  nature(
    crop: Rect.fromLTWH(180, 110, 150, 126),
    skies: <int>[0xC6EFD8, 0xD3ECF7, 0xFDEEC2],
    ink: 0x0D4A40,
    ground: 0x14614F,
    tint: 0xEAF7EF,
    deep: 0x14614F,
    nightSkies: <int>[0x0F3340, 0x152A4A, 0x26304A],
    nightInk: 0xD5F5C9,
    nightGround: 0x0B3B34,
  ),
  home(
    crop: Rect.fromLTWH(178, 122, 146, 134),
    skies: <int>[0x2B5876, 0x46497F, 0x2A6470],
    ink: 0xFFE7B0,
    ground: 0x17364B,
    tint: 0xE8F1F6,
    deep: 0x22536F,
    nightSkies: <int>[0x0F2136, 0x1C1B40, 0x0B2A33],
    nightInk: 0xFFDE97,
    nightGround: 0x0A1B28,
  ),
  love(
    crop: Rect.fromLTWH(196, 118, 136, 134),
    skies: <int>[0xE9DCF7, 0xFFD9D4, 0xFBE6C8],
    ink: 0x4A1D56,
    ground: 0x7B3F8C,
    tint: 0xF7F0FB,
    deep: 0x7B3F8C,
    nightSkies: <int>[0x2B1C50, 0x401C46, 0x1B2550],
    nightInk: 0xFFD6E4,
    nightGround: 0x452257,
  ),
  work(
    crop: Rect.fromLTWH(196, 126, 156, 130),
    skies: <int>[0xD5E3EE, 0xF6DCC0, 0xD8DCF4],
    ink: 0x1F3346,
    ground: 0x34506B,
    tint: 0xEFF4F8,
    deep: 0x34506B,
    nightSkies: <int>[0x15233B, 0x241F48, 0x102E3C],
    nightInk: 0xFFE0A0,
    nightGround: 0x1B2C40,
  ),
  money(
    crop: Rect.fromLTWH(192, 128, 138, 126),
    skies: <int>[0xD4F0D0, 0xFFF0BF, 0xCFEEE9],
    ink: 0x1D4422,
    ground: 0x2A6B3C,
    tint: 0xEFF8EC,
    deep: 0x2A6B3C,
    nightSkies: <int>[0x12332F, 0x24264C, 0x10304A],
    nightInk: 0xFFE59B,
    nightGround: 0x17442A,
  ),
  dog(
    crop: Rect.fromLTWH(172, 146, 134, 112),
    skies: _petSkies,
    ink: 0x4F2A10,
    ground: 0x8A4A1C,
    tint: 0xFDF3E7,
    deep: 0x8A4A1C,
    nightSkies: _petNights,
    nightInk: 0xFFDDB0,
    nightGround: 0x4B2A17,
  ),
  cat(
    crop: Rect.fromLTWH(172, 146, 134, 112),
    skies: _petSkies,
    ink: 0x4F2A10,
    ground: 0x8A4A1C,
    tint: 0xFDF3E7,
    deep: 0x8A4A1C,
    nightSkies: _petNights,
    nightInk: 0xFFDDB0,
    nightGround: 0x4B2A17,
  ),
  food(
    crop: Rect.fromLTWH(166, 134, 148, 124),
    skies: <int>[0xFFD0B3, 0xFFE3A3, 0xDCEBC4],
    ink: 0x5C1F10,
    ground: 0xA8391A,
    tint: 0xFFF2EA,
    deep: 0xA8391A,
    nightSkies: <int>[0x3B1C2C, 0x2A1F45, 0x30271F],
    nightInk: 0xFFD79A,
    nightGround: 0x651F12,
  ),
  winter(
    crop: Rect.fromLTWH(190, 112, 144, 142),
    skies: <int>[0xCFE6F2, 0xE6DEF5, 0xFBDDD6],
    ink: 0x1C3D4F,
    ground: 0xE9F4FA,
    tint: 0xF3F8FB,
    deep: 0x9C2232,
    nightSkies: <int>[0x14234A, 0x271D4C, 0x0E2F42],
    nightInk: 0xFFE9B8,
    nightGround: 0x2E4672,
  ),
  fireworks(
    crop: Rect.fromLTWH(218, 46, 142, 120),
    skies: <int>[0x2A1F5C, 0x123F5F, 0x4A1C4F],
    ink: 0xFFE08A,
    ground: 0x171038,
    tint: 0xF0ECFB,
    deep: 0x4B3796,
    nightSkies: <int>[0x140E34, 0x08213A, 0x290F31],
    nightInk: 0xFFE08A,
    nightGround: 0x0B0820,
  ),
  road(
    crop: Rect.fromLTWH(156, 144, 148, 110),
    skies: <int>[0xBFE6F0, 0xFFDCB0, 0xD6E2FB],
    ink: 0x123C4A,
    ground: 0x3C4654,
    tint: 0xEEF4F6,
    deep: 0x1F6276,
    nightSkies: <int>[0x122A44, 0x29204B, 0x0E333D],
    nightInk: 0xFFE2A0,
    nightGround: 0x1E2531,
  );

  const Scene({
    required this.crop,
    required this.skies,
    required this.ink,
    required this.ground,
    required this.tint,
    required this.deep,
    required this.nightSkies,
    required this.nightInk,
    required this.nightGround,
  });

  /// What a stamp shows.
  final Rect crop;

  /// One of three, by event. [ink] can be read on all of them.
  final List<int> skies;
  final int ink;
  final int ground;

  /// The page around the scene, and its buttons and marks.
  final int tint;
  final int deep;
  final List<int> nightSkies;
  final int nightInk;
  final int nightGround;

  /// What the title says comes first, then the emoji, then the category.
  static Scene of(EventModel event) {
    for (final (Scene scene, RegExp words, _, _) in _signs) {
      if (words.hasMatch(event.title)) return scene;
    }
    final String emoji = event.emoji.replaceAll('\uFE0F', '');
    if (emoji.isNotEmpty) {
      for (final (Scene scene, _, String emojis, _) in _signs) {
        if (emojis.contains(emoji)) return scene;
      }
    }
    for (final (Scene scene, _, _, String category) in _signs) {
      if (category == event.category) return scene;
    }
    return Scene.balloon;
  }
}

const List<int> _petSkies = <int>[0xFFE3B3, 0xC9E9F7, 0xFFD2C4];
const List<int> _petNights = <int>[0x26234E, 0x122E48, 0x3A1F42];

RegExp _words(String any) => RegExp('\\b(?:$any)\\b', caseSensitive: false);

/// How a scene is recognised: words, emojis, category. The first match counts,
/// so the more telling ones come first: a dog's birthday is a birthday.
final List<(Scene, RegExp, String, String)> _signs =
    <(Scene, RegExp, String, String)>[
  (
    Scene.birthday,
    _words(r'birthdays?|b-?day|sweet sixteen|turns \d+'),
    '🎂🎁🎈🥳🍰🧁',
    'Birthday'
  ),
  (
    Scene.winter,
    _words(r'christmas|xmas|advent|winter|snow|ski(?:ing)?|santa'),
    '🎄🎅⛄☃❄⛷🏂🦌',
    ''
  ),
  (
    Scene.fireworks,
    _words(r"new year(?:'?s)?|nye|diwali|deepavali|fireworks|festivals?|eid|"
        r'holi|hanukkah|thanksgiving|halloween|independence day'),
    '🎆🎇🪔🧨🎊🏮',
    'Milestone'
  ),
  (
    Scene.work,
    _words(r'work(?! ?out)|jobs?|office|deadline|meeting|interview|conference|'
        r'presentation|internship|promotion|retire(?:ment|s|d)?|project'),
    '💼🏢📊📈💻🗂📋👔',
    'Work'
  ),
  (
    Scene.love,
    _words(r'wedding|marriage|married|engage(?:d|ment)|anniversary|'
        r'valentine\S*|honeymoon|first date|love|relationship|together'),
    '💍💒👰🤵❤💕💖💗💘💝💞💑💏🌹💐🥂',
    'Anniversary'
  ),
  (
    Scene.beach,
    _words(r'beach|islands?|summer|seaside|ocean|sea|cruise|bali|goa|'
        r'hawaii|maldives|surf(?:ing)?'),
    '🏝🏖🌴🌊🏄🐚⛱🛳🚢',
    ''
  ),
  (
    Scene.concert,
    _words(r'concerts?|gigs?|music|karaoke|party|show|theat(?:re|er)|'
        r'movies?|cinema|premiere|band|dance|opera'),
    '🎵🎶🎤🎸🎉🎭🎬🎧🎹🥁🎷🎫🍿💃🪩',
    ''
  ),
  (
    Scene.school,
    _words(r'exams?|school|class(?:es)?|college|university|graduat\w*|'
        r'course|semester|term|study|studies|thesis|test|scholarship'),
    '🎓📚🏫📝✏📖🎒',
    'Education'
  ),
  (
    Scene.money,
    _words(r'salary|pay ?day|rent|bills?|loan|mortgage|tax(?:es)?|debt|'
        r'savings?|invest\w*|insurance|budget|emi|money'),
    '💰💵💸💳🏦🪙🧾💶💷',
    'Finance'
  ),
  (
    Scene.road,
    _words(r'cars?|motor(?:bike|cycle)|scooter|truck|road ?trip|driving|'
        r'driver\S*|licen[cs]e|bike'),
    '🚗🚙🏍🛵🚚🚘🛣🔧🚌🏎',
    'Vehicle'
  ),
  (
    Scene.flight,
    _words(r'flights?|fly(?:ing)?|trips?|travel\w*|vacation|holidays?|'
        r'airport|tour|visit|backpacking'),
    '✈🛫🛬🧳🌍🌎🌏🗺🗼🗽',
    'Travel'
  ),
  (
    Scene.sport,
    _words(r'marathon|run(?:ning)?|race|gym|work ?out|fitness|sports?|match|'
        r'yoga|swim(?:ming)?|cycling|football|cricket|tennis|training|'
        r'triathlon'),
    '🏃🏋🚴🏊🧘⚽🏀🏏🎾🏆🥇💪🏅👟',
    'Fitness'
  ),
  (Scene.cat, _words(r'cats?|kittens?|kitty'), '🐱🐈😺', ''),
  (
    Scene.dog,
    _words(r'dogs?|pupp(?:y|ies)|pets?|vet|rabbit|parrot'),
    '🐶🐕🐾🦴🐩🐰🐹🦜',
    'Pet'
  ),
  (
    Scene.home,
    _words(r'home|house\w*|mov(?:e|ed|ing)|apartment|flat|renovation'),
    '🏡🏠🔑📦🛋🔨',
    'Home'
  ),
  (
    Scene.food,
    _words(r'dinner|lunch|brunch|breakfast|restaurant|food|bbq|barbecue|'
        r'coffee|cook(?:ing)?'),
    '🍽🍕🍔🍜🍣☕🍳🥗🍝🍰🍷🍻',
    'Food'
  ),
  (
    Scene.nature,
    _words(r'quit|sober|smok\w*|health\w*|doctor|dentist|surgery|garden|'
        r'hik(?:e|ing)|camp(?:ing)?|spring|baby|meditat\w*|diet|therapy'),
    '🌱🌿🌳🌲🌸🌷🚭🩺💊🏥🦷🏕⛺🥾👶🍼🧠💧',
    'Health'
  ),
  (Scene.nature, _words('habits?|streak'), '', 'Habit'),
];

/// The colours of a scene by day or by night.
@immutable
class SceneColors {
  const SceneColors._({
    required this.sky,
    required this.ink,
    required this.ground,
    required this.onGround,
    required this.tint,
    required this.card,
    required this.deep,
    required this.onDeep,
  });

  factory SceneColors.of(Scene scene, int seed, {required bool night}) {
    final int variant = _chance(seed, 0, 3);
    if (night) {
      final Color deep = _rgb(scene.deep);
      final Color tint = Color.lerp(_rgb(0x0E1322), deep, 0.14)!;
      return SceneColors._(
        sky: _rgb(scene.nightSkies[variant]),
        ink: _rgb(scene.nightInk),
        ground: _rgb(scene.nightGround),
        onGround: Colors.white,
        tint: tint,
        card: Color.lerp(tint, Colors.white, 0.09)!,
        deep: Color.lerp(deep, Colors.white, 0.6)!,
        onDeep: _rgb(0x10182B),
      );
    }
    final Color ground = _rgb(scene.ground);
    return SceneColors._(
      sky: _rgb(scene.skies[variant]),
      ink: _rgb(scene.ink),
      ground: ground,
      onGround:
          ground.computeLuminance() > 0.35 ? _rgb(scene.ink) : Colors.white,
      tint: _rgb(scene.tint),
      card: Colors.white,
      deep: _rgb(scene.deep),
      onDeep: Colors.white,
    );
  }

  final Color sky;

  /// On [sky].
  final Color ink;
  final Color ground;
  final Color onGround;
  final Color tint;
  final Color card;
  final Color deep;
  final Color onDeep;
}

/// A scene as one event has it. The same event always gets the same picture.
@immutable
class SceneArt {
  const SceneArt._(
      this.scene, this.seed, this.accent, this.candles, this.night);

  factory SceneArt.of(EventModel event, Brightness brightness) {
    final int all = event.checklist.length;
    final int done = event.checklist.where(event.checklistDone.contains).length;
    // hashCode may differ between versions of Dart, and with it the picture.
    int seed = 7;
    for (final int unit in event.id.codeUnits) {
      seed = (seed * 31 + unit) & 0xFFFFFF;
    }
    return SceneArt._(
      Scene.of(event),
      seed,
      _harmonious(Color(event.color)),
      all == 0 ? 3 : (3 * done / all).floor(),
      brightness == Brightness.dark,
    );
  }

  /// For when there is no event.
  const SceneArt.empty(Brightness brightness, {Scene scene = Scene.balloon})
      : this._(scene, 4, const Color(0xFFEE5577), 3,
            brightness == Brightness.dark);

  /// Where the picture ends and the band begins, in the units of the drawings.
  static const double horizon = 254;

  final Scene scene;
  final int seed;

  /// One thing in the picture has the colour of the event.
  final Color accent;

  /// How many of the three on the cake are lit: one for each third of the
  /// checklist.
  final int candles;
  final bool night;

  SceneColors get colors => SceneColors.of(scene, seed, night: night);

  @override
  bool operator ==(Object other) =>
      other is SceneArt &&
      other.scene == scene &&
      other.seed == seed &&
      other.accent == accent &&
      other.candles == candles &&
      other.night == night;

  @override
  int get hashCode => Object.hash(scene, seed, accent, candles, night);
}

Color _rgb(int rgb) => Color(0xFF000000 | rgb);

/// A number from 0 up to [count] that only depends on [seed] and [index].
int _chance(int seed, int index, int count) {
  // Random gives nearly the same first numbers for seeds that are close.
  int bits = (seed ^ index * 0x9E3779B1) & 0xFFFFFFFF;
  bits = (bits ^ bits >> 15) * 0x85EBCA6B & 0xFFFFFFFF;
  bits = (bits ^ bits >> 13) * 0xC2B2AE35 & 0xFFFFFFFF;
  return (bits ^ bits >> 16) % count;
}

/// Any colour, made strong but not glaring, so that it fits in every scene.
Color _harmonious(Color color) {
  final HSLColor hsl = HSLColor.fromColor(color.withValues(alpha: 1));
  return hsl
      .withSaturation(math.min(hsl.saturation, 0.72))
      .withLightness(hsl.lightness.clamp(0.4, 0.66))
      .toColor();
}

/// Draws a scene, or only its [Scene.crop] for a stamp.
class ScenePainter extends CustomPainter {
  /// The picture stands on the lower edge of the canvas and keeps to the right;
  /// the sky fills the rest. The ground goes on below the canvas, so the parent
  /// has to clip it.
  const ScenePainter(this.art,
      {required double this.scale, this.inset = 0, this.below = 0});

  const ScenePainter.stamp(this.art)
      : scale = null,
        inset = 0,
        below = 0;

  final SceneArt art;

  /// The size of a drawing unit.
  final double? scale;

  /// How far the picture is moved in from the right, to make way for a button.
  final double inset;

  /// How much ground to draw below the canvas.
  final double below;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect crop = art.scene.crop;
    final double unit =
        scale ?? math.max(size.width / crop.width, size.height / crop.height);
    final Offset origin = scale == null
        ? -crop.topLeft * unit
        : Offset(size.width - inset - 360 * unit,
            size.height - SceneArt.horizon * unit);
    final Rect area = Offset.zero & Size(size.width, size.height + below);
    canvas
      ..save()
      ..clipRect(area)
      ..translate(origin.dx, origin.dy)
      ..scale(unit);
    _Pen(
      canvas,
      art,
      Rect.fromLTWH(-origin.dx / unit, -origin.dy / unit, area.width / unit,
          area.height / unit),
    ).drawScene();
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter old) =>
      old.art != art ||
      old.scale != scale ||
      old.inset != inset ||
      old.below != below;
}

final RegExp _pathToken = RegExp(r'-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?|[a-zA-Z]');
final Map<String, Path> _paths = <String, Path>{};

/// Reads the path of an SVG drawing, which is shorter than the calls it stands
/// for and can be opened in a drawing program. Knows M L H V C S Q T A Z.
Path _path(String data) {
  // Some are worked out for one event, so there is no end to them.
  if (_paths.length > 600) _paths.clear();
  return _paths[data] ??= _readPath(data);
}

Path _readPath(String data) {
  final List<String> tokens = <String>[
    for (final Match m in _pathToken.allMatches(data)) m[0]!,
  ];
  final Path path = Path();
  int i = 0;
  double number() => double.parse(tokens[i++]);
  String command = '';
  Offset at = Offset.zero;
  Offset start = Offset.zero;
  Offset control = Offset.zero;
  while (i < tokens.length) {
    if (RegExp('[a-zA-Z]').hasMatch(tokens[i])) command = tokens[i++];
    final bool relative = command == command.toLowerCase();
    final Offset from = relative ? at : Offset.zero;
    Offset point() => from + Offset(number(), number());
    Offset? bend;
    switch (command.toUpperCase()) {
      case 'M':
        start = at = point();
        path.moveTo(at.dx, at.dy);
        command = relative ? 'l' : 'L';
      case 'L':
        at = point();
        path.lineTo(at.dx, at.dy);
      case 'H':
        at = Offset(from.dx + number(), at.dy);
        path.lineTo(at.dx, at.dy);
      case 'V':
        at = Offset(at.dx, from.dy + number());
        path.lineTo(at.dx, at.dy);
      case 'C':
        final Offset a = point();
        bend = point();
        at = point();
        path.cubicTo(a.dx, a.dy, bend.dx, bend.dy, at.dx, at.dy);
      case 'S':
        final Offset a = at * 2 - control;
        bend = point();
        at = point();
        path.cubicTo(a.dx, a.dy, bend.dx, bend.dy, at.dx, at.dy);
      case 'Q':
        bend = point();
        at = point();
        path.quadraticBezierTo(bend.dx, bend.dy, at.dx, at.dy);
      case 'T':
        bend = at * 2 - control;
        at = point();
        path.quadraticBezierTo(bend.dx, bend.dy, at.dx, at.dy);
      case 'A':
        final Radius radius = Radius.elliptical(number(), number());
        final double rotation = number();
        final bool large = number() == 1;
        final bool clockwise = number() == 1;
        at = point();
        path.arcToPoint(at,
            radius: radius,
            rotation: rotation,
            largeArc: large,
            clockwise: clockwise);
      case 'Z':
        path.close();
        at = start;
      default:
        throw FormatException('Cannot draw this', data, i);
    }
    control = bend ?? at;
  }
  return path;
}

class _Pen {
  _Pen(this.canvas, this.art, this.view) : colors = art.colors;

  final Canvas canvas;
  final SceneArt art;
  final SceneColors colors;

  /// The part of the drawing that can be seen.
  final Rect view;

  bool get night => art.night;

  /// How a thing of this colour looks here: at night dark and bluish, unless
  /// a lamp is near.
  Color shade(Color color) => night
      ? Color.lerp(
          Color.from(
              alpha: color.a,
              red: color.r * 0.46 + 0.02,
              green: color.g * 0.49 + 0.03,
              blue: color.b * 0.63 + 0.09),
          color,
          _lamp)!
      : color;

  double _lamp = 0;

  /// What a scene is about can be seen at night as well.
  void near(VoidCallback draw, [double lamp = 0.45]) {
    _lamp = lamp;
    draw();
    _lamp = 0;
  }

  Color c(int rgb) => shade(_rgb(rgb));

  /// Something that shines by itself.
  Color lit(int rgb) => _rgb(rgb);
  Color byNight(Color day, Color night) => this.night ? night : day;
  Color get accent =>
      night ? Color.lerp(shade(art.accent), art.accent, 0.4)! : art.accent;
  Color get cloud => night
      ? Color.lerp(colors.sky, Colors.white, 0.13)!
      : Colors.white.withValues(alpha: 0.92);

  /// The same for this event every time: from 0 to 1, and one of a few.
  double some(int index) => _chance(art.seed, index, 1000) / 1000;
  double between(int index, double a, double b) => a + (b - a) * some(index);
  T one<T>(int index, List<T> of) => of[_chance(art.seed, index, of.length)];

  void fill(String path, Color color) =>
      canvas.drawPath(_path(path), Paint()..color = color);

  void line(String path, Color color, [double width = 3]) => canvas.drawPath(
      _path(path),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);

  void box(double x, double y, double w, double h, Color color,
          [double radius = 0]) =>
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, w, h), Radius.circular(radius)),
          Paint()..color = color);

  void dot(double x, double y, double radius, Color color) =>
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);

  void at(double x, double y, double scale, VoidCallback draw,
      {double turn = 0, bool flip = false}) {
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(turn * math.pi / 180)
      ..scale(flip ? -scale : scale, scale);
    draw();
    canvas.restore();
  }

  /// Rings instead of a blur, which would be slow.
  void glow(double x, double y, double radius, [int rgb = 0xFFD98A]) {
    for (final double part in <double>[1, 0.7, 0.45]) {
      dot(x, y, radius * part, _rgb(rgb).withValues(alpha: 0.13));
    }
  }

  void cloudAt(double x, double y, double scale) => at(
      x,
      y,
      scale,
      () => fill(
          'M0 0a14 14 0 0 1 4-27 22 22 0 0 1 41-6 18 18 0 0 1 27 14A10 10 0 0 1 '
          '72 0z',
          cloud));

  void tree(double x, double y, double scale, int crown) => at(x, y, scale, () {
        box(-4, -30, 8, 30, c(0x5B3A3A));
        fill('M0-92c22 0 32 26 28 44s-14 24-28 24-24-6-28-24 6-44 28-44z',
            c(crown));
        fill('M0-92c22 0 32 26 28 44s-14 24-28 24c14-10 20-40 0-68z',
            Colors.black.withValues(alpha: 0.07));
      });

  /// The sun, or at night the moon with the stars.
  void sunOrMoon(double x, double y, double radius, [int sun = 0xFFCC55]) {
    if (!night) {
      dot(x, y, radius, lit(sun));
      return;
    }
    stars();
    final double moon = radius * 0.72;
    dot(x, y, moon * 1.7, Colors.white.withValues(alpha: 0.05));
    dot(x, y, moon, lit(0xFFEFC2));
    if (some(90) < 0.6) {
      dot(x - moon * 0.42, y - moon * 0.22, moon * 0.86, colors.sky);
    } else {
      dot(x - moon * 0.3, y - moon * 0.2, moon * 0.2, lit(0xEBD69C));
      dot(x + moon * 0.3, y + moon * 0.35, moon * 0.15, lit(0xEBD69C));
    }
  }

  void stars() {
    // Counted by width, so that a wide screen has as many to the inch.
    final int count = (view.width / 13).ceil();
    for (int i = 0; i < count; i++) {
      dot(
          view.left + between(200 + i, 0, view.width),
          between(300 + i, view.top, 190),
          i % 4 == 0 ? 1.7 : 1,
          Colors.white.withValues(alpha: i % 3 == 0 ? 0.8 : 0.45));
    }
  }

  void heart(double x, double y, double size, Color color) =>
      at(x, y, size, () => fill('M0 6C-12-3-7-12 0-6 7-12 12-3 0 6z', color));

  /// Repeats something over the visible width, always at the same places.
  void across(double step, void Function(double x, int index) draw,
      {double to = 420}) {
    for (int i = (view.left / step).floor() - 1; i * step < to; i++) {
      draw(i * step, i.abs());
    }
  }

  void drawScene() {
    canvas.drawRect(view, Paint()..color = colors.sky);
    if (view.bottom > SceneArt.horizon) {
      canvas.drawRect(
          Rect.fromLTRB(
              view.left, SceneArt.horizon - 0.5, view.right, view.bottom),
          Paint()..color = colors.ground);
    }
    switch (art.scene) {
      case Scene.balloon:
        _balloon();
      case Scene.birthday:
        near(_birthday, 0.62);
      case Scene.flight:
        _flight();
      case Scene.beach:
        _beach();
      case Scene.concert:
        _concert();
      case Scene.school:
        _school();
      case Scene.sport:
        _sport();
      case Scene.nature:
        _nature();
      case Scene.home:
        _home();
      case Scene.love:
        _love();
      case Scene.work:
        _work();
      case Scene.money:
        _money();
      case Scene.dog:
      case Scene.cat:
        _pet(isCat: art.scene == Scene.cat);
      case Scene.food:
        near(_food, 0.62);
      case Scene.winter:
        _winter();
      case Scene.fireworks:
        _fireworks();
      case Scene.road:
        _road();
    }
  }

  void _balloon() {
    // Beside the balloon, not on the left: there it would be under the number.
    if (night) sunOrMoon(between(1, 332, 342), between(14, 40, 50), 17);
    cloudAt(between(2, 170, 200), between(3, 190, 204), 0.6);
    cloudAt(between(4, 296, 330), between(5, 84, 100), 0.5);
    if (some(6) < 0.6) {
      at(between(7, 176, 206), between(8, 150, 172), 0.3,
          () => _envelope(c(0x7A6BD0), c(0xFFFFFF)));
    }
    fill('M-3000 256V230H-60q80-34 160-6t150-6 170 2v36z', c(0x77BB99));
    if (night) {
      // A village down there.
      for (int i = 0; i < 5; i++) {
        final double x = between(20 + i, 30 + i * 62, 60 + i * 62);
        box(x, 238, 10, 9, c(0xDDB890));
        fill('M${x - 2} 238l7-6 7 6z', c(0xBB5544));
        box(x + 3, 241, 4, 4, lit(0xFFD977));
      }
    }
    tree(between(9, 110, 160), 255, 0.5, 0x338866);
    tree(between(10, 318, 340), 254, 0.7, 0x338866);
    final double x = between(11, 276, 290);
    final double y = between(12, 126, 142);
    if (night) glow(x, y - 4, 86, 0xFFB45A);
    at(x, y, 1, () => _envelope(byNight(accent, art.accent), lit(0xFFCC55)),
        turn: between(13, -5, 5));
  }

  void _envelope(Color color, Color stripe) {
    fill(
        'M0-58c34 0 50 26 50 48S26 30 12 46h-24C-26 30-50 12-50-10s16-48 '
        '50-48z',
        color);
    fill(
        'M0-58c18 0 26 26 26 48S14 30 6 46H-6C-14 30-26 12-26-10S-18-58 0'
        '-58z',
        stripe);
    fill('M0-58c6 0 8 26 8 48S5 30 2 46h-4C-5 30-8 12-8-10S-6-58 0-58z', color);
    line('M-11 46l3 16M11 46L8 62', c(0x113355), 2);
    if (night) fill('M0 62q-7-8 0-16 7 8 0 16z', lit(0xFFE28A));
    box(-11, 60, 22, 17, c(0x884433), 4);
  }

  void _birthday() {
    if (night) stars();
    final (Color, Color) icing = one(1, <(Color, Color)>[
      (accent, c(0xFFCC44)),
      (c(0xFFCC44), accent),
      (accent, c(0x66BBAA)),
    ]);
    // Lamps on a string by night, flags by day.
    line('M170-900V-120C180 70 240 120 420 50',
        byNight(c(0x882255), c(0xC08AA0)), 1.6);
    for (int i = 0; i < 8; i++) {
      final double t = 0.52 + i * 0.062;
      final double u = 1 - t;
      final double x = u * u * u * 170 +
          3 * u * u * t * 180 +
          3 * u * t * t * 240 +
          t * t * t * 420;
      final double y = u * u * u * -120 +
          3 * u * u * t * 70 +
          3 * u * t * t * 120 +
          t * t * t * 50;
      if (night) {
        glow(x, y + 5, 11);
        dot(x, y + 5, 3.4, lit(0xFFE49A));
      } else {
        fill('M${x - 7} ${y - 1}h14l-7 14z',
            c(<int>[0xFFFFFF, 0xFFCC44, 0x228888][i % 3]));
      }
    }
    final double drift = between(2, -10, 8);
    line('M${330 + drift} 150C334 190 326 220 330 256', c(0x882255), 2);
    line('M${294 + drift} 128C298 170 306 210 316 256', c(0x882255), 2);
    dot(294 + drift, 104, 23, c(0xFFCC44));
    fill('M${289 + drift} 132h10l-5-8z', c(0xFFCC44));
    dot(330 + drift, 124, 28, accent);
    fill('M${325 + drift} 158h10l-5-9z', accent);
    for (final (double x, double y) in <(double, double)>[
      (286, 96),
      (321, 114)
    ]) {
      line('M${x + drift} ${y}q2-7 8-9', c(0xFFFFFF).withValues(alpha: 0.6), 3);
    }

    final int gift = one(3, <int>[0x228888, 0x6A5BC0, 0x2F7FC0]);
    final double lid = between(4, 192, 206);
    at(between(5, -14, 14), 0, 1, () {
      box(42, lid + 6, 62, 254 - lid - 6, c(gift), 4);
      box(38, lid - 3, 70, 14,
          shade(Color.lerp(_rgb(gift), Colors.black, 0.2)!), 4);
      box(67, lid - 3, 12, 257 - lid, c(0xFFCC55));
      at(73, lid - 3, 0.85, () {
        fill(
            'M0 0c-28-4-26-26-10-20 8 3 10 12 10 20 0-8 2-17 10-20 16-6 18 16'
            '-10 20z',
            c(0xFFCC55));
      });
    });

    at(248, 255, 0.92, () {
      if (night && art.candles > 0) glow(0, -112, 62);
      box(-82, -9, 164, 9, c(0xFFFFFF), 4);
      box(-66, -51, 132, 46, c(0xFFEEEE), 9);
      fill('M-66-31v-11q0-9 9-9h114q9 0 9 9v11${'a9 9 0 0 1-22 0' * 6}z',
          icing.$1);
      box(-44, -89, 88, 40, c(0xFFEEEE), 9);
      fill(
          'M-44-71v-9q0-9 9-9h70q9 0 9 9v9${'a9 9 0 0 1-22 0' * 4}z', icing.$2);
      for (int i = 0; i < 3; i++) {
        final double x = -24.0 + i * 24;
        box(x - 3, -111, 6, 23, c(i.isOdd ? 0x228888 : 0xAA2244), 2);
        if (i < art.candles) {
          fill('M$x-131c8 9 7 18 0 18s-8-9 0-18z', lit(0xFF7A1A));
          dot(x, -118, 3, lit(0xFFDD88));
        } else {
          line('M$x-112v-3', c(0x551133), 2);
        }
      }
    });

    final StringBuffer cloth = StringBuffer();
    final double from = (view.left / 24).floor() * 24.0 - 24;
    cloth.write('M$from 250h${432 - from}v8');
    for (double x = 432; x > from; x -= 24) {
      cloth.write('a12 10 0 0 1-24 0');
    }
    fill('${cloth}z', Color.lerp(colors.ground, Colors.white, 0.16)!);
  }

  void _flight() {
    sunOrMoon(between(1, 312, 332), between(2, 62, 76), 21);
    final double y = between(9, 160, 178);
    line('M40 ${y + 70}L176 ${y + 22}', cloud, 5);
    line('M70 ${y + 78}L186 ${y + 36}', cloud, 3);
    cloudAt(between(3, 30, 60), between(4, 206, 222), 1.1);
    cloudAt(between(5, 262, 290), between(6, 222, 236), 1.1);
    cloudAt(between(7, 160, 200), between(8, 112, 124), 0.5);
    at(256, y, 0.98, () {
      fill('M-66-6l-20-34h16l26 26z', accent);
      fill('M-20-10L8-52h16L16-12z', c(0x115588));
      fill(
          'M-84-6c10-12 30-14 60-14h66c20 0 34 8 36 16s-14 16-40 16h-60c-30 0'
          '-52-6-62-18z',
          byNight(Colors.white, lit(0xB9C6E8)));
      line('M-72 4q20 5 46 5h70', accent, 3);
      fill('M56-18c12 2 20 7 22 14H56z', byNight(c(0x115588), lit(0xFFE9A8)));
      for (final double x in <double>[-36, -20, -4, 12, 28]) {
        dot(x, -8, 3.6, byNight(c(0x115588), lit(0xFFD977)));
      }
      fill('M-14 2h32L-18 44h-16z', accent);
      if (night) {
        glow(-26, 43, 14, 0xFF6655);
        dot(-26, 43, 2.6, lit(0xFF7766));
        glow(79, 2, 20);
      }
    }, turn: between(10, -22, -14));
    across(
        62, (double x, int i) => dot(x, 264, 21.0 + i % 3 * 6, colors.ground));
  }

  void _beach() {
    final double sunX = between(1, 290, 326);
    sunOrMoon(sunX, between(2, 72, 90), 30);
    cloudAt(between(3, 176, 216), between(4, 116, 130), 0.55);
    canvas.drawRect(Rect.fromLTRB(view.left, 206, 420, 258),
        Paint()..color = byNight(c(0x33BBBB), lit(0x17556F)));
    if (night) {
      for (int i = 0; i < 4; i++) {
        box(sunX - 16 + i * 4, 210.0 + i * 6, 32 - i * 8, 2.4,
            lit(0xFFEFC2).withValues(alpha: 0.6), 1.2);
      }
    }
    across(97, (double x, int i) {
      line('M${x + i % 2 * 22} ${218 + i % 3 * 7}h24', c(0xCCEEEE), 2.6);
    });
    at(between(5, 56, 104), 215, between(6, 0.72, 0.95), () {
      fill('M-26 0h52l-8 13h-36z', c(0xBB3344));
      fill('M-2-48v44h-22z', c(0xFFFFFF));
      fill('M3-54V-4h24z', accent);
      if (night) {
        glow(20, -4, 14);
        dot(20, -4, 2.8, lit(0xFFE49A));
      }
    }, flip: some(7) < 0.4);
    fill('M146 258c14-34 50-46 86-46s84 12 104 46z', c(0xFFDDAA));
    final double lean = between(8, -6, 6);
    near(() {
      _palm(248, 220, 1, lean);
      if (some(9) < 0.7) _palm(284, 224, 0.7, lean + 6);
    }, 0.25);
    if (night) {
      glow(206, 230, 30, 0xFF9A45);
      line('M197 236l18-4M197 232l18 4', c(0x884433), 4);
      fill('M206 214c9 9 8 19 0 19s-9-10 0-19z', lit(0xFF8A2A));
      fill('M206 222c4 5 4 10 0 10s-4-5 0-10z', lit(0xFFE28A));
    } else {
      line('M190 238l10-26', c(0xFFFFFF));
      fill('M178 215a24 24 0 0 1 44 12z', c(0xEE5577));
      fill('M192 220l9-13 7 17z', c(0xFFFFFF));
    }
    final double from = (view.left / 60).floor() * 60.0 - 60;
    final int waves = ((420 - from) / 60).ceil();
    fill('M$from 254${'q15-13 30 0t30 0' * waves}v14H${from}z', colors.ground);
  }

  void _palm(double x, double y, double scale, double lean) =>
      at(x, y, scale, () {
        line('M0 0C-2-30 4-62 14-92', c(0x8A4B32), 8);
        canvas.translate(14, -92);
        for (final (int i, int angle)
            in <int>[-8, 28, 62, 150, 186, 222].indexed) {
          canvas
            ..save()
            ..rotate((20 - angle) * math.pi / 180);
          if (angle > 90) canvas.scale(1, -1);
          fill('M0 0c12-20 34-22 48-6-18-4-32 0-48 6z',
              c(i.isOdd ? 0x1F8A5F : 0x136B4C));
          canvas.restore();
        }
        dot(-2, 5, 5, c(0x5B2D22));
        dot(6, 5, 5, c(0x7A3F2C));
      }, turn: lean);

  void _concert() {
    // The lamps are on by day as well: a concert is an evening.
    final double sway = between(1, -14, 14);
    final Color beam = Color.lerp(colors.sky, _rgb(0x6A6AE0), 0.3)!;
    final Color strong = Color.lerp(colors.sky, _rgb(0x8A7BF0), 0.42)!;
    fill('M206 0h22l${-60 + sway} 230h-80z', beam);
    fill('M330 0h30v150l-10 80h${-40 + sway}z', beam);
    fill('M262 0h24l46 230H${212 + sway}z', strong);
    for (final double x in <double>[217, 274, 345]) {
      box(x - 13, view.top - 9, 26, 15 - view.top, colors.ground, 5);
      box(x - 9, 4, 18, 6, lit(0xFFDD88), 3);
    }
    final int amps = one(2, <int>[1, 2]);
    for (int i = 0; i < amps; i++) {
      final double x = 30.0 + i * 54;
      box(x, 172, 48, 60, colors.ground, 5);
      dot(x + 24, 186, 7, c(0x5555AA));
      dot(x + 24, 209, 14, c(0x5555AA));
      dot(x + 24, 209, 5, colors.ground);
    }
    canvas.drawRect(Rect.fromLTRB(view.left, 228, 420, 260),
        Paint()..color = byNight(_rgb(0xDD5577), _rgb(0x9C3560)));
    canvas.drawRect(Rect.fromLTRB(view.left, 228, 420, 234),
        Paint()..color = lit(0xFF88AA));
    final double drums = between(3, 158, 172);
    dot(drums, 208, 21, lit(0xFFCC44));
    dot(drums, 208, 14, lit(0xFFEEDD));
    line(
        'M${drums - 36} 184h26M${drums - 24} 184v46M${drums + 22} 178h28'
        'M${drums + 37} 178v52',
        lit(0xFFCC44));

    final Color skin = _skin();
    at(between(4, 252, 266), 229, 1.05, () {
      line('M-4-39l-9 39M4-39l10 39', lit(0xFFDD88), 9);
      box(-12, -79, 24, 44, art.accent, 9);
      line('M-8-71l-16 18 20 8M9-71l14-6', art.accent, 7);
      at(1, -91, 1, () => _head(skin, 11));
      line('M-19-53l48-20', lit(0xFFCC44), 5);
      dot(-15, -50, 12, lit(0xFFCC44));
      dot(-15, -50, 4, lit(0x884433));
    });
    for (int i = 0; i < 5; i++) {
      final double x = between(30 + i, 190, 340);
      final double y = between(40 + i, 100, 160);
      line('M$x $y v-11l7-2', lit(0xFFE08A).withValues(alpha: 0.75), 2);
      dot(x - 2.5, y, 3, lit(0xFFE08A).withValues(alpha: 0.75));
    }
    across(30, (double x, int i) {
      dot(x, 250.0 + i % 3 * 3, 13, colors.ground);
      if (i % 3 == 1) {
        line('M${x - 12} 258l-6-26M${x + 12} 258l5-28', colors.ground, 7);
      }
    });
  }

  Color _skin() => lit(one(80, <int>[0x884433, 0xC68642, 0xF1C27D, 0x5C3A21]));

  /// A head with one of three hair styles, around the origin.
  void _head(Color skin, double radius) {
    final Color hair = lit(one(81, <int>[0x221133, 0x4A2A1A, 0x8A4A20]));
    at(0, 0, radius / 11, () {
      if (one(82, <int>[0, 1, 2]) == 1) {
        fill('M-12 0q-3 14-4 18 6 1 10-4z', hair);
      }
      dot(0, 0, 11, skin);
      fill('M-12 0a12 12 0 0 1 24-2c-8-4-14-4-24 2z', hair);
    });
  }

  void _school() {
    sunOrMoon(between(1, 326, 340), between(2, 64, 78), 20,
        one(3, <int>[0xFFFFFF, 0xFFCC55]));
    cloudAt(between(4, 30, 90), between(5, 184, 200), 0.65);
    fill('M-3000 256V230H-60q60-26 130-10t130 0 130-6 90 10v32z', c(0x99CCAA));
    final Color window = byNight(c(0x113355), lit(0xFFD977));
    final int brick = one(6, <int>[0xDD6655, 0xC9795A, 0xB65A6A]);
    at(272, 256, 0.95, () {
      line('M0-184v-24', c(0x113355), 2);
      fill('M1-208h20l-5 6 5 6H1z', accent);
      box(-19, -150, 38, 70, c(brick));
      fill('M-25-150l25-34 25 34z', c(0x113355));
      if (night) glow(0, -128, 22);
      dot(0, -128, 12, byNight(Colors.white, lit(0xFFE9A8)));
      line('M0-135v7h5', _rgb(0x113355), 2);
      box(-91, -78, 182, 78, c(brick));
      box(-91, -84, 182, 9, c(0xFFEEDD));
      fill('M-45-82l45-26 45 26z', c(0xFFEEDD));
      box(-41, -80, 82, 80, c(0xEEDDBB));
      for (final double x in <double>[-35, -14, 7, 28]) {
        box(x, -76, 8, 68, c(0xFFFFFF));
      }
      box(-7, -48, 14, 42, window, 7);
      for (final (int i, double x) in <double>[-81, -61, 51, 71].indexed) {
        // Somebody always works late, but not everybody.
        final bool dark = night && some(20 + i) < 0.35;
        box(x, -64, 11, 19, dark ? c(0x113355) : window, 5);
        box(x, -34, 11, 19, window, 5);
      }
      box(-53, -6, 106, 7, c(0xFFFFFF));
    });
    tree(between(7, 136, 158), 256, between(8, 0.75, 0.95), 0x448866);
    tree(between(9, 344, 356), 257, 1, 0x448866);
    if (some(10) < 0.6) tree(between(11, 50, 100), 256, 0.6, 0x5C9A6E);
  }

  void _sport() {
    sunOrMoon(between(1, 262, 280), between(2, 84, 96), 26, 0xFF8844);
    if (night) cloudAt(330, 96, 0.4);
    fill('M-3000 256V214H-60q80-60 170-14t130-46 180 40v62z', c(0xCCDD77));
    fill('M-3000 256V238H-60q90-50 180-10t130-22 170 0v50z', c(0x66AA55));
    fill(
        'M150 256c70-10 120-16 96-30s-6-22 34-34 18-24-4-30c18 8 14 14-14 22s'
        '-66 26-38 40-20 18-114 32z',
        byNight(c(0xFFEECC), lit(0xA9A3C8)));
    line('M286 162v-40', c(0x442211));
    fill('M287 122h36l-8 10 8 10h-36z', accent);
    if (night) {
      for (final (double x, double y) in <(double, double)>[
        (300, 178), (252, 200), (262, 226), //
      ]) {
        glow(x, y - 12, 13);
        line('M$x ${y}v-10', c(0x442211), 2);
        dot(x, y - 12, 2.8, lit(0xFFE49A));
      }
    }
    tree(between(3, 28, 60), 252, 0.7, 0x338855);
    if (some(4) < 0.6) tree(between(5, 92, 124), 250, 0.5, 0x4A9A5E);
    tree(between(6, 334, 348), 250, 0.75, 0x338855);
    near(_runner);
    fill('M-3000 257H-60q120-11 240-3t240-3v12H-3000z', colors.ground);
  }

  void _runner() {
    final Color skin = shade(_skin());
    at(between(7, 186, 206), 250, 1.12, () {
      line('M0-34l-5 20 12 8-4 14M-5-14l-8 10-14-2', skin, 6.5);
      line('M2-52L-3-30', accent, 12);
      line('M1-50l-12 8 4 10M4-49l8 11 10-5', skin, 5);
      at(7, -67, 1, () => _head(skin, 8));
      line('M-5-15l4-14', c(0x224477), 9);
      line('M-3-73q9-4 17 1', c(0xFFFFFF), 2.4);
      if (night) {
        fill('M14-68l58-10v26z', lit(0xFFE9A8).withValues(alpha: 0.25));
        dot(14, -68, 2.4, lit(0xFFF3C8));
      }
    });
  }

  void _nature() {
    sunOrMoon(between(1, 310, 336), between(2, 62, 78), 21);
    cloudAt(between(3, 170, 200), between(4, 104, 120), 0.5);
    if (some(5) < 0.6) {
      fill('M40 240l66-74 38 40 26-26 62 60z', c(0x9FD3C4));
      fill('M106 166l-17 19 10 4 8-5 9 6 7-6z', c(0xFFFFFF));
    }
    fill(
        'M-3000 257V240H-60c60-34 160-44 260-28s150 14 220 40v6z', c(0x77CC99));
    final double x = between(6, 236, 262);
    at(x, 232, between(7, 0.78, 0.92), () {
      box(-7, -64, 15, 66, c(0x774433), 4);
      line('M1-40l16-14', c(0x774433), 6);
      dot(-28, -72, 28, c(0x339966));
      dot(28, -74, 30, c(0x339966));
      dot(0, -104, 36, c(0x33AA77));
      final Color fruit = byNight(
          one(8, <Color>[_rgb(0xFFDD88), _rgb(0xF2788A)]), lit(0xFFDD88));
      for (final (double a, double b) in <(double, double)>[
        (-14, -112), (38, -66), (14, -90), (-34, -68), (20, -120), //
      ]) {
        dot(a, b, 4.6, fruit);
      }
    });
    // A bench under the tree, in the colour of the event.
    at(x + between(9, 46, 56), 238, 0.9, () {
      line('M-16 0v-14M16 0v-14', c(0x5B3A3A), 3);
      box(-21, -17, 42, 5, accent, 2);
      box(-21, -29, 42, 5, accent, 2);
      line('M-16-14v-14M16-14v-14', c(0x5B3A3A), 3);
    });
    tree(between(10, 96, 140), 252, 0.52, 0x339966);
    for (int i = 0; i < 9; i++) {
      final double fx = between(20 + i, 10, 350);
      final double fy = between(40 + i, 243, 251);
      line('M$fx ${fy + 5}v-5', c(0x2A7A55), 1.6);
      dot(fx, fy, 2.6, i.isEven ? accent : c(0xFFFFFF));
    }
    if (night) {
      for (int i = 0; i < 10; i++) {
        final double fx = between(60 + i, 130, 350);
        final double fy = between(80 + i, 170, 238);
        glow(fx, fy, 6, 0xF4FF9A);
        dot(fx, fy, 1.6, lit(0xF4FF9A));
      }
    } else {
      at(between(11, 314, 322), between(12, 118, 136), 1, () {
        line('M0 0q6-7 12 0q6-7 12 0M22-14q5-6 10 0q5-6 10 0',
            colors.ink.withValues(alpha: 0.6), 2);
      });
    }
  }

  void _home() {
    stars();
    final double moonX = between(1, 316, 334);
    dot(moonX, 66, 20, lit(0xFFEEAA));
    dot(moonX - 8, 60, 17, colors.sky);
    final bool deep = night;
    Color dusk(int rgb) =>
        deep ? Color.lerp(_rgb(rgb), _rgb(0x0B1430), 0.42)! : _rgb(rgb);
    fill('M-3000 256V234H-60q120-46 230-20t250 0v42z', dusk(0x447766));
    final int wall = one(2, <int>[0xEEBB88, 0xE8D2B0, 0xD9A7A0]);
    at(between(3, 246, 262), 254, 1, () {
      box(24, -134, 16, 42, dusk(0xAA4444));
      if (deep || some(4) < 0.5) {
        for (final (int i, double s) in <double>[4, 6, 8.5].indexed) {
          dot(33 + i * 7, -144 - i * 13, s,
              Colors.white.withValues(alpha: 0.22 - i * 0.05));
        }
      }
      box(-56, -78, 112, 80, dusk(wall));
      fill('M-70-74L0-128l70 54z', dusk(0xDD5555));
      if (deep) {
        glow(-34, -45, 30);
        glow(38, -45, 30);
      }
      dot(0, -94, 9, lit(0xFFDD88));
      line('M0-103v18M-9-94h18', dusk(0xDD5555), 2);
      box(-12, -44, 24, 46, deep ? shade(art.accent) : art.accent, 3);
      dot(6, -20, 2, lit(0xFFDD88));
      for (final double x in <double>[-46, 26]) {
        box(x, -58, 24, 26, lit(0xFFDD88), 3);
        line('M${x + 12}-58v26M$x-45h24', dusk(0xDD5555), 2);
      }
    });
    tree(between(5, 336, 350), 256, 0.95, deep ? 0x3F7F70 : 0x225555);
    if (some(6) < 0.6) tree(between(7, 120, 158), 256, 0.6, 0x2A6A5E);
    // The lamp at the gate.
    final double lamp = between(8, 60, 100);
    glow(lamp, 210, deep ? 30 : 20);
    line('M$lamp 254v-40', dusk(0x223344), 3.5);
    dot(lamp, 210, 5.5, lit(0xFFE49A));
    across(17, (double x, int i) {
      box(x, 238, 5, 17, dusk(0xD8E2E4), 2);
    }, to: 150);
    canvas.drawRect(Rect.fromLTRB(view.left, 243, 155, 246),
        Paint()..color = dusk(0xD8E2E4));
  }

  void _love() {
    sunOrMoon(between(1, 322, 338), between(2, 62, 74), 19, 0xFFD9A0);
    cloudAt(between(3, 160, 190), between(4, 116, 134), 0.5);
    fill('M-3000 256V230H-60q110-28 220-10t260-4v40z', c(0x9CCB8E));
    fill('M252 256c-6-14 0-24 6-30h12c8 10 12 20 26 30z',
        c(0xFFF6EE).withValues(alpha: 0.8));
    tree(between(5, 336, 350), 252, 0.8, 0x5FA878);
    if (some(6) < 0.6) tree(between(7, 128, 156), 250, 0.6, 0x74B585);
    line('M212 240V176a52 52 0 0 1 104 0V240', c(0xFFF6EE), 7);
    final int side = one(8, <int>[0xFFFFFF, 0xFFD98A, 0xF59AB0]);
    for (int i = 0; i <= 12; i++) {
      final double angle = math.pi * (1 + i / 12);
      final double x = 264 + math.cos(angle) * 52;
      final double y = 176 + math.sin(angle) * 52;
      dot(x + 4, y + 5, 6, c(0x5FA878));
      dot(x, y, 6.0 + _chance(art.seed, 20 + i, 4),
          i % 3 == 0 ? c(side) : (i % 3 == 1 ? accent : c(0xF7B6C6)));
    }
    if (night) {
      line('M20 150Q110 196 212 150M316 160q24 14 60 0', c(0xFFF6EE), 1.4);
      for (int i = 0; i < 7; i++) {
        final double t = (i + 0.5) / 7;
        final double x = 20 + 192 * t;
        final double y = 150 + 92 * t * (1 - t);
        glow(x, y + 4, 10);
        dot(x, y + 4, 3, lit(0xFFE49A));
      }
      glow(264, 178, 40);
    }
    near(_couple);
    for (int i = 0; i < 4; i++) {
      heart(between(40 + i, 176, 344), between(50 + i, 92, 150),
          between(60 + i, 0.5, 0.95), (i.isEven ? accent : c(0xF59AB0)));
    }
    for (int i = 0; i < 3; i++) {
      at(44.0 + i * 34 + between(9, 0, 8), 252, 1, () {
        line('M0 0v-28M0-13h14v13', c(0xFFFFFF));
      });
    }
  }

  void _couple() {
    final Color skin = shade(_skin());
    // The veil first, then the two of them.
    fill('M244 190q-22 26-20 54h20z', c(0xFFFFFF).withValues(alpha: 0.7));
    fill('M249 199q8 0 9 10l3 12 9 25h-42l12-25 1-12q1-10 8-10z', c(0xFFFFFF));
    dot(250, 190, 8.4, skin);
    fill('M240 192a10 10 0 0 1 19-7c-7-1-12 1-19 7z', c(0x5A3020));
    fill('M269 246v-36q0-12 10-12t10 12v36h-8v-20h-4v20z', c(0x2F3557));
    fill('M276 198h6l-3 14z', c(0xFFFFFF));
    dot(279, 188, 8.4, skin);
    fill('M270 187a9.500 9.500 0 0 1 18-2c-6-3-11-3-18 2z', c(0x221133));
    line('M257 211l8 5M272 208l-6 8', skin, 3.4);
    dot(263, 214, 4, accent);
    dot(268, 216, 4, c(0xF7B6C6));
    dot(265, 219, 3.4, c(0xFFFFFF));
  }

  void _work() {
    sunOrMoon(between(1, 298, 314), between(2, 66, 78), 22);
    cloudAt(between(3, 60, 120), between(4, 178, 192), 0.55);
    // The town behind, as far as the screen is wide.
    across(38, (double x, int i) {
      final double height = 26.0 + _chance(art.seed, 100 + i, 34);
      box(x, 254 - height, 33, height, c(0xA9BED0));
      if (night) {
        for (int w = 0; w < 3; w++) {
          if (_chance(art.seed, 150 + i * 3 + w, 3) > 0) {
            box(x + 5 + w * 9, 254 - height + 7, 4, 5,
                lit(0xFFD977).withValues(alpha: 0.7));
          }
        }
      }
    });
    final List<(double, double, double, int)> towers =
        <(double, double, double, int)>[
      (196, 40, between(5, 56, 74), 0x6C8CA8),
      (292, 34, between(6, 84, 108), 0x5B7A99),
      (238, 50, between(7, 112, 134), 0x47678A),
      (330, 44, between(8, 126, 156), 0x3D5B7C),
    ];
    for (final (int t, (double x, double w, double h, int color))
        in towers.indexed) {
      box(x, 254 - h, w, h, c(color), 3);
      final int columns = (w - 6) ~/ 11;
      final int rows = (h - 26) ~/ 15;
      final double margin = (w - columns * 11 + 4) / 2;
      for (int i = 0; i < columns * rows; i++) {
        final bool on = _chance(art.seed, 400 + t * 60 + i, 5) < 2;
        box(
            x + margin + i % columns * 11,
            264 - h + i ~/ columns * 15,
            7,
            9,
            night
                ? (on ? lit(0xFFD977) : c(0x24384F))
                : (on ? c(0xFFE9B8) : c(0xCFE3F2)),
            1.5);
      }
    }
    line('M263 ${254 - towers[2].$3}v-20', c(0x47678A), 3);
    if (night) {
      glow(263, 234 - towers[2].$3, 12, 0xFF6655);
      dot(263, 234 - towers[2].$3, 2.6, lit(0xFF7766));
    }
    // The café downstairs.
    box(240, 234, 46, 20, byNight(c(0xFFF3DC), lit(0xFFDD96)), 2);
    fill(
        'M236 226h54l3 12q-5 5-10 0-5 5-10 0-5 5-10 0-5 5-10 0-5 5-10 0-5 5'
        '-10 0z',
        accent);
    box(258, 240, 10, 14, c(0x24384F), 2);
    tree(between(9, 176, 192), 256, 0.5, 0x4E8F78);
    tree(318, 256, 0.42, 0x4E8F78);
    near(_walker);
  }

  /// On the way to the office.
  void _walker() {
    final Color skin = shade(_skin());
    at(between(10, 104, 146), 254, 0.92, () {
      line('M0-24l-8 24M1-24l9 24', c(0x24384F), 6);
      line('M1-45L0-26', accent, 12);
      line('M3-46l10 18', accent, 5);
      dot(2, -60, 7.4, skin);
      fill('M-6-60a8 8 0 0 1 16-3c-6-2-10-1-16 3z', c(0x221133));
      box(6, -28, 17, 13, c(0x8A5A34), 2);
      line('M11-28v-4h7v4', c(0x8A5A34), 2);
    });
  }

  void _money() {
    sunOrMoon(between(1, 322, 338), between(2, 64, 78), 20);
    cloudAt(between(3, 176, 206), between(4, 108, 124), 0.45);
    fill('M-3000 256V234H-60q100-34 220-12t260-8v42z', c(0x8CCB86));
    tree(between(5, 336, 350), 252, 0.72, 0x3F9A5E);
    final int highest = one(6, <int>[0, 1, 2]);
    for (int i = 0; i < 3; i++) {
      final int coins = i == highest ? 8 : 3 + _chance(art.seed, 20 + i, 4);
      final double x = 38.0 + i * 36;
      for (int n = 0; n < coins; n++) {
        box(
            x + (n.isOdd ? 1.5 : 0),
            247.0 - n * 7,
            28,
            7,
            byNight(lit(n.isOdd ? 0xE9A92E : 0xFFCC4D),
                lit(n.isOdd ? 0xA8772A : 0xC9983A)),
            3);
      }
      if (i == highest) {
        line('M${x + 14} ${254 - coins * 7}v-16', c(0x2F8A4E), 3);
        at(x + 14, 240.0 - coins * 7, 1, () {
          fill('M0 0q-2-14-16-14 1 14 16 14z', c(0x3FAE63));
          fill('M0-3q2-14 16-14-1 14-16 14z', c(0x2F9A55));
        });
      }
    }
    if (night) glow(262, 150, 44);
    at(between(7, 256, 268), 252, 1, () => near(_pig));
  }

  void _pig() {
    for (final double x in <double>[-28, -12, 14, 28]) {
      box(x - 6, -22, 12, 23, c(0xE27F98), 4);
    }
    line('M44-50q14-2 9-12t-11 1', c(0xE27F98), 3.4);
    fill('M-48-46a48 35 0 1 0 96 0a48 35 0 1 0-96 0z', c(0xF7A1B5));
    fill('M-26-74l2-22 20 13z', c(0xE27F98));
    fill('M-58-46a10 13 0 1 0 20 0a10 13 0 1 0-20 0z', c(0xE27F98));
    dot(-51, -49, 1.9, c(0x8A3A52));
    dot(-51, -42, 1.9, c(0x8A3A52));
    dot(-31, -57, 3, c(0x4A1A2A));
    box(-9, -80, 24, 4, c(0x8A3A52), 2);
    fill('M-34-24l-14-8v17zM-34-24l14-8v17z', accent);
    dot(-34, -24, 4, accent);
    dot(3, -99, 14, lit(0xFFCC4D));
    dot(3, -99, 10, lit(0xF0AE2E));
    line('M3-104v10', lit(0xFFF0B8), 3);
  }

  void _pet({required bool isCat}) {
    sunOrMoon(between(1, 318, 336), between(2, 66, 80), 21);
    cloudAt(between(3, 164, 196), between(4, 112, 128), 0.5);
    fill('M-3000 256V232H-60q100-30 230-12t250-6v42z', c(0x9CC77E));
    across(20, (double x, int i) {
      fill('M$x 254v-24l6-7 6 7v24z', c(0xFFF7EA));
    }, to: 150);
    canvas.drawRect(
        Rect.fromLTRB(view.left, 238, 152, 242), Paint()..color = c(0xFFF7EA));
    tree(between(5, 340, 352), 252, 0.85, 0x5E9E5A);
    if (isCat) {
      // A basket with a cushion.
      box(258, 224, 74, 30, c(0xB67A45), 10);
      line('M264 234h62M264 243h62', c(0x8F5A2E), 2.4);
      box(263, 216, 64, 13, accent, 6);
    } else {
      if (night) glow(300, 212, 40);
      box(266, 200, 70, 54, c(0xD9A066));
      line('M266 218h70M266 236h70', c(0xB98048), 2);
      fill('M256 204l45-38 45 38z', accent);
      fill('M286 254v-24a15 15 0 0 1 30 0v24z',
          byNight(c(0x4A2A1A), lit(0xFFC96B)));
    }
    near(() => _animal(isCat: isCat));
    final double ball = between(8, 162, 178);
    dot(ball, 247, 8, isCat ? accent : c(0xD9423A));
    line(
        isCat
            ? 'M${ball - 6} 243q7 0 12 8M${ball - 7} 249q7-2 11-8'
                'M${ball + 7} 250q-6 8-22 4'
            : 'M${ball - 7} 245q8 5 14-1',
        c(0xFFFFFF),
        1.8);
  }

  void _animal({required bool isCat}) {
    final int coat = isCat
        ? one(6, <int>[0xE8923F, 0x6A6F80, 0xF3E3CC])
        : one(6, <int>[0xC98A4B, 0xF1DDBB, 0x7A5138]);
    final Color fur = c(coat);
    final Color dark = shade(Color.lerp(_rgb(coat), _rgb(0x3A1E10), 0.5)!);
    at(between(7, 208, 226), 255, 1.02, () {
      if (isCat) {
        line('M20-6q26 2 22-22-2-12 8-14', fur, 7);
        fill('M-18 0q-6-46 12-60h20q18 20 16 60z', fur);
        line('M10-44l12-3M12-34l14-2', dark, 3);
        at(0, 7, 1, () {
          fill('M-20-86l-2-20 16 9zM0-97l14-10 2 21z', fur);
          dot(-3, -82, 18, fur);
          line('M-3-100v7M-10-98l2 6M4-98l-2 6', dark, 2.4);
          dot(-10, -84, 2.7, byNight(_rgb(0x2A1A12), lit(0xB8F27A)));
          dot(4, -84, 2.7, byNight(_rgb(0x2A1A12), lit(0xB8F27A)));
          fill('M-6-78h6l-3 4z', c(0xE57388));
          line('M-14-76l-13-2M-14-73l-12 3M9-76l12-2M9-73l12 3', dark, 1.4);
          line('M-14-65q12 7 23 0', accent, 4.4);
        });
        box(-14, -7, 14, 8, fur, 4);
      } else {
        line('M26-8q18 0 20-22', fur, 7);
        fill('M-14 0q-4-44 14-60h16q20 22 18 60z', fur);
        fill('M-20-74q-14 0-14 9t16 9h12V-74z', shade(_rgb(coat)));
        dot(0, -76, 18, fur);
        fill('M6-92q20 0 19 24-1 12-8 8T6-92z', dark);
        dot(-32, -70, 3.8, _rgb(0x2A1A12));
        dot(-8, -80, 2.6, _rgb(0x2A1A12));
        line('M-24-61q6 3 12-1', dark, 2);
        box(-14, -7, 16, 8, fur, 4);
        line('M-12-60q12 8 24 0', accent, 5);
        dot(-1, -53, 3.4, lit(0xFFD35A));
      }
    });
  }

  void _food() {
    final double lamp = between(1, 262, 280);
    for (final (int i, double x) in <double>[lamp, lamp + 66].indexed) {
      final double y = (i == 0 ? 92 : 74) + between(2 + i, -6, 6);
      line('M$x ${math.min(view.top, 0)}V$y', c(0x5C3A2E), 2.4);
      if (night) {
        fill('M${x - 18} ${y + 16}h36l46 ${238 - y}H${x - 64}z',
            lit(0xFFD98A).withValues(alpha: 0.12));
      }
      dot(x, y + 17, 7, byNight(c(0xFFF0C8), lit(0xFFE9A8)));
      fill('M${x - 22} ${y + 17}a22 20 0 0 1 44 0z',
          i == 0 ? c(0x3E7C78) : c(0xE3A02E));
    }
    canvas.drawRect(
        Rect.fromLTRB(view.left, 246, 420, 258), Paint()..color = c(0xE9B27C));
    canvas.drawRect(
        Rect.fromLTRB(view.left, 254, 420, 258), Paint()..color = c(0xC98C55));

    final double bowl = between(4, 234, 246);
    final Color steam = Colors.white.withValues(alpha: night ? 0.28 : 0.65);
    line('M${bowl - 18} 172q-8-9 0-17t0-17M${bowl + 4} 166q-8-9 0-17t0-17',
        steam, 4);
    at(bowl, 246, 1, () {
      line('M20-46L76-90M28-44l52-36', c(0x8A4B32), 3.6);
      fill('M-50-42a50 15 0 1 0 100 0a50 15 0 1 0-100 0z', c(0xFFF3DF));
      fill('M-44-42a44 11 0 1 0 88 0a44 11 0 1 0-88 0z', c(0xE58A3A));
      line('M-34-42q8-9 16 0t16 0 16 0M-26-46q8-8 16 0t16 0', c(0xFFDD88), 3.6);
      dot(24, -46, 9, c(0xFFFFFF));
      dot(24, -46, 4.6, c(0xFFB52E));
      final int herb = one(5, <int>[0x5BA35B, 0xD9423A]);
      dot(-28, -48, 4, c(herb));
      dot(-20, -51, 3.4, c(herb));
      fill('M-54-42H54q-4 30-28 40h-52q-24-10-28-40z', accent);
      line('M-49-30q12 7 24.500 0t24.500 0 24.500 0 24.500 0',
          c(0xFFFFFF).withValues(alpha: 0.75), 3);
      box(-22, -4, 44, 5, shade(Color.lerp(art.accent, Colors.black, 0.25)!),
          2);
    });
    final int cup = one(6, <int>[0x3E7C78, 0xF4F0E6, 0x6A5BC0]);
    at(between(7, 322, 334), 246, 1, () {
      line('M14-22q14-2 12 9t-13 6', c(cup), 4);
      box(-15, -30, 30, 31, c(cup), 6);
      line('M-4-37q-6-6 0-12t0-12', steam, 3.4);
    });
    at(between(8, 78, 112), 246, 1, () {
      fill('M-44-8h88q-6 9-18 9h-52q-12 0-18-9z', c(0xFFFFFF));
      final int cake = one(9, <int>[0xE9C48F, 0x9A5B3A, 0xF2B2B8]);
      for (final double x in <double>[-24, 0, 24]) {
        fill('M${x - 12}-8a12 13 0 0 1 24 0z', c(cake));
        dot(x, -21, 3, accent);
      }
    });
  }

  void _winter() {
    if (night) {
      sunOrMoon(between(1, 326, 338), 68, 22);
    } else {
      dot(between(1, 322, 338), 70, 20, lit(0xFFF6DC));
    }
    fill('M-3000 256V210H-60l60-20 70 26 60-34 70 40 80-46 140 60v20z',
        byNight(_rgb(0xB9D3E6), _rgb(0x24386A)));
    final Color snow = byNight(Colors.white, _rgb(0x8FA3D6));
    fill('M-3000 258V232H-60q100-26 210-8t270-10v44z', snow);
    for (final double x in <double>[
      between(2, 160, 186),
      between(3, 336, 352),
    ]) {
      at(x, 240, 0.42, () => _fir(false));
    }
    if (night) glow(262, 176, 74);
    at(between(4, 256, 268), 244, 1, () => _fir(true));
    for (final (int i, int color)
        in <int>[0xD9423A, 0x3E7CC0, 0xFFCC4D].indexed) {
      final double x = 222.0 + i * 34 + between(20 + i, -4, 4);
      final double h = between(30 + i, 14, 22);
      box(x, 252 - h, 22, h, i == 1 ? accent : c(color), 2);
      box(x + 9, 252 - h, 4, h, c(0xFFF7E6));
    }
    at(between(5, 62, 118), 252, between(6, 0.85, 1.05), () {
      line('M-14-32l-18-12M14-32l18-10', c(0x5B3A2A), 2.6);
      dot(0, -14, 19, snow);
      dot(0, -40, 14, snow);
      dot(0, -60, 10.5, snow);
      if (!night) {
        line('M-13-28q13 9 26 0M-9-50q9 6 18 0', _rgb(0xBFD5E4), 2);
      }
      line('M-10-51q10 6 20 0l5 13', accent, 5);
      dot(-3, -62, 1.6, _rgb(0x1C2A3A));
      dot(4, -62, 1.6, _rgb(0x1C2A3A));
      fill('M1-59l13 2-13 2z', c(0xF08A2E));
      box(-8, -82, 16, 14, c(0x2A2F45), 1);
      box(-13, -70, 26, 4, c(0x2A2F45), 2);
    });
    final int flakes = (view.width / 11).ceil();
    for (int i = 0; i < flakes; i++) {
      dot(
          view.left + between(500 + i, 0, view.width),
          between(600 + i, math.max(view.top, -40), 236),
          between(700 + i, 1.2, 2.8),
          Colors.white.withValues(alpha: night ? 0.55 : 0.95));
    }
  }

  void _fir(bool decorated) {
    box(-7, -16, 14, 20, c(0x6A4030));
    fill('M0-78l46 66q-46 12-92 0z', c(0x1F6E4E));
    fill('M0-104l37 56q-37 11-74 0z', c(0x27805B));
    fill('M0-130l27 44q-27 9-54 0z', c(0x2F9168));
    if (!decorated) return;
    const List<(double, double)> places = <(double, double)>[
      (-30, -18), (-10, -14), (12, -14), (32, -19), (-20, -36), (2, -32), //
      (22, -38), (-20, -54), (0, -50), (18, -56), (-10, -72), (9, -70),
      (-9, -90), (10, -92), (0, -106),
    ];
    for (final (int i, (double x, double y)) in places.indexed) {
      final Color bulb = lit(<int>[0xFFCC4D, 0xF2566A, 0xF7F2E2][i % 3]);
      if (night) glow(x, y, 7);
      dot(x, y, 3.2, i % 3 == 1 ? art.accent : bulb);
    }
    if (night) glow(0, -133, 18);
    fill(
        'M0-145l3.500 8 8.500 1-6.500 6 2 8.500-7.500-4.500-7.500 4.500 2-8.500'
        '-6.500-6 8.500-1z',
        lit(0xFFD35A));
  }

  void _fireworks() {
    stars();
    final int warm = one(1, <int>[0xFFCC55, 0xFF8866, 0x7FE0D0]);
    _burst(between(2, 288, 300), between(3, 88, 104), 46, art.accent, 14);
    _burst(between(4, 226, 244), between(5, 156, 170), 26, lit(warm), 10);
    _burst(between(6, 326, 340), between(7, 166, 180), 22, lit(0xFF9BC0), 10);
    _burst(between(8, 60, 130), between(9, 176, 188), 17, lit(0x9BB8FF), 9);
    line('M${between(10, 176, 200)} 232q6-22 2-40',
        lit(0xFFE08A).withValues(alpha: 0.7), 2);
    across(34, (double x, int i) {
      final double height = 22.0 + _chance(art.seed, 100 + i, 28);
      box(x, 254 - height, 35, height + 2, colors.ground);
      if (_chance(art.seed, 200 + i, 3) == 0) {
        fill('M$x ${255 - height}l17-15 18 15z', colors.ground);
      }
      for (int w = 0; w < 4; w++) {
        if (_chance(art.seed, 300 + i * 4 + w, 5) < 3) {
          box(x + 6 + w % 2 * 14, 260 - height + w ~/ 2 * 11, 6, 6,
              lit(0xFFD977), 1);
        }
      }
    });
    // Little lamps on the wall in front.
    across(45, (double x, int i) {
      glow(x + 12, 246, 11);
      fill('M${x + 12} 236c5 6 4 12 0 12s-5-6 0-12z', lit(0xFFB03A));
      fill('M${x + 3} 248h18q-3 8-9 8t-9-8z', lit(0xC9683A));
    });
  }

  void _burst(double x, double y, double radius, Color color, int rays) {
    if (night) dot(x, y, radius * 1.15, color.withValues(alpha: 0.08));
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = radius / 15
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < rays; i++) {
      final Offset way = Offset.fromDirection(i * 2 * math.pi / rays + 0.2);
      final Offset middle = Offset(x, y);
      canvas.drawLine(
          middle + way * radius * 0.34, middle + way * radius * 0.8, paint);
      canvas.drawCircle(middle + way * radius, radius / 13, paint);
      final Offset between =
          Offset.fromDirection((i + 0.5) * 2 * math.pi / rays + 0.2);
      canvas.drawCircle(middle + between * radius * 0.6, radius / 22,
          Paint()..color = lit(0xFFF3C8));
    }
  }

  void _road() {
    sunOrMoon(between(1, 262, 290), between(2, 78, 92), 24);
    cloudAt(between(3, 160, 190), between(4, 112, 124), 0.45);
    final double peak = between(5, 296, 316);
    fill('M${peak - 110} 236L$peak 128l90 108z', c(0x8FB3C4));
    fill('M$peak 128l-24 24 13 5 10-6 12 8 9-11z', c(0xFFFFFF));
    fill('M60 236l70-66 78 66z', c(0xA6C5D1));
    fill('M-3000 256V224H-60q90-30 200-8t280-10v50z', c(0x8CC28A));
    if (some(6) < 0.5) {
      tree(between(7, 40, 70), 234, 0.6, 0x4A9468);
      tree(between(8, 92, 120), 236, 0.45, 0x5BA676);
    } else {
      // A signpost.
      final double x = between(7, 60, 110);
      line('M$x 236v-36', c(0x6A4A34), 4);
      fill('M${x - 20} 196h34l8 8-8 8h-34z', c(0xFFF3DC));
      line('M${x - 13} 204h20', c(0x6A4A34), 2.4);
    }
    tree(between(9, 338, 350), 236, 0.6, 0x4A9468);
    canvas.drawRect(Rect.fromLTRB(view.left, 232, 420, 260),
        Paint()..color = colors.ground);
    across(46, (double x, int i) {
      box(x, 249, 26, 3, byNight(_rgb(0xFFE9A8), _rgb(0x9A93A0)), 1.5);
    });
    at(between(10, 214, 232), 240, 1, () {
      if (night) {
        fill('M60-18L170-34V8L62-8z', lit(0xFFE9A8).withValues(alpha: 0.28));
      }
      if (some(11) < 0.65) {
        box(-24, -63, 26, 14, c(0xB5703A), 3);
        box(4, -59, 18, 10, c(0xE3B14A), 3);
        line('M-28-49h54', c(0x33404D), 2.4);
      }
      fill(
          'M-62-2v-16q0-8 10-10l16-3 16-16q4-4 10-4h26q8 0 12 5l14 15 12 3q8 '
          '2 8 10v16z',
          accent);
      fill('M-24-31l10-11q2-2 6-2h6v13z', byNight(c(0xDDF1F8), lit(0xFFDD96)));
      fill('M4-31v-13h10q4 0 6 3l8 10z', byNight(c(0xDDF1F8), lit(0xFFDD96)));
      box(54, -21, 8, 7, lit(0xFFF0B8), 3);
      box(-62, -21, 5, 7, lit(0xE5483A), 2);
      line('M-6-22h7', c(0xFFFFFF), 2.4);
      for (final double x in <double>[-35, 35]) {
        dot(x, -1, 11, _rgb(0x1A2029));
        dot(x, -1, 5, c(0xD5DDE4));
      }
    });
  }
}

/// A postage stamp around its child: paper with a toothed edge.
class StampPainter extends CustomPainter {
  const StampPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()..color = color;
    canvas.drawRect((Offset.zero & size).deflate(4), paint);
    final int across = (size.width / 8).round();
    final int down = (size.height / 8).round();
    final double stepX = (size.width - 8) / (across - 1);
    final double stepY = (size.height - 8) / (down - 1);
    for (int i = 0; i < across; i++) {
      canvas
        ..drawCircle(Offset(4 + i * stepX, 4), 3.7, paint)
        ..drawCircle(Offset(4 + i * stepX, size.height - 4), 3.7, paint);
    }
    for (int i = 1; i < down - 1; i++) {
      canvas
        ..drawCircle(Offset(4, 4 + i * stepY), 3.7, paint)
        ..drawCircle(Offset(size.width - 4, 4 + i * stepY), 3.7, paint);
    }
  }

  @override
  bool shouldRepaint(StampPainter old) => old.color != color;
}

/// What the suns of a habit rise behind.
enum Land {
  books,
  hills,
  sea,
  mountains,
  town;

  /// Something that fits the habit, or simply the next one.
  static Land of(HabitModel habit, int index) {
    for (final (Land land, RegExp words) in _habitSigns) {
      if (words.hasMatch(habit.title)) return land;
    }
    return values[(index + 1) % values.length];
  }

  static final List<(Land, RegExp)> _habitSigns = <(Land, RegExp)>[
    (books, _words(r'read(?:ing)?|books?|study|learn|write|writing|journal')),
    (sea, _words(r'water|swim(?:ming)?|drink|shower|sail')),
    (hills, _words(r'walk(?:ing)?|run(?:ning)?|garden|cycle|cycling')),
    (mountains, _words(r'gym|work ?out|exercise|train(?:ing)?|climb|stretch')),
  ];
}

/// The colours of a habit's band. The sky is the habit's own colour, deep
/// enough for white text.
@immutable
class LandColors {
  const LandColors._(this.sky, this.ground, this.below);

  factory LandColors.of(Color color, {required bool night}) {
    final HSLColor own = HSLColor.fromColor(color.withValues(alpha: 1));
    HSLColor sky =
        own.withSaturation(math.min(own.saturation, 0.68)).withLightness(0.42);
    final double most = night ? 0.05 : 0.15;
    while (sky.toColor().computeLuminance() > most) {
      sky = sky.withLightness(sky.lightness - 0.01);
    }
    return LandColors._(
      sky.toColor(),
      sky.withLightness(sky.lightness * 0.62).toColor(),
      Color.lerp(sky.toColor(), Colors.white, night ? 0.22 : 0.34)!,
    );
  }

  final Color sky;
  final Color ground;

  /// A sun that has not risen.
  final Color below;
}

/// Seven suns over a landscape at the bottom of the canvas. A day that was done
/// has its sun up. [today] is how far the last one has come.
class SunsPainter extends CustomPainter {
  const SunsPainter({
    required this.land,
    required this.colors,
    required this.days,
    required this.today,
    required this.night,
    this.inset = 12,
  });

  final Land land;
  final LandColors colors;
  final List<bool> days;
  final double today;
  final bool night;

  /// On both sides of the suns, so that they stand over the names of the days.
  final double inset;

  static const double height = 112;
  static const Color sun = Color(0xFFFFD34D);

  @override
  void paint(Canvas canvas, Size size) {
    final double top = size.height - height;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawColor(colors.sky, BlendMode.src)
      ..translate(0, top);
    if (night) {
      for (int i = 0; i < size.width / 16; i++) {
        canvas.drawCircle(
            Offset(_chance(land.index, i, 1000) / 1000 * size.width,
                _chance(land.index, 200 + i, 1000) / 1000 * size.height - top),
            i % 3 == 0 ? 1.5 : 1,
            Paint()..color = Colors.white.withValues(alpha: 0.4));
      }
    }
    final double step = (size.width - 2 * inset) / days.length;
    for (final (int i, bool done) in days.indexed) {
      final double up = i == days.length - 1 ? today : (done ? 1 : 0);
      final Offset at = Offset(inset + step * (i + 0.5), 66 - 26 * up);
      if (night && up > 0) {
        canvas.drawCircle(
            at, 24, Paint()..color = sun.withValues(alpha: 0.12 * up));
      }
      canvas.drawCircle(
          at, 18, Paint()..color = Color.lerp(colors.below, sun, up)!);
    }
    // The drawings are 360 wide; on a wide screen there are more of them.
    final double unit = (size.width / 360).clamp(1, 1.2);
    canvas.scale(unit, 1);
    for (double x = 0; x < size.width / unit; x += 360) {
      canvas
        ..save()
        ..translate(x, 0);
      _drawLand(canvas);
      canvas.restore();
    }
    canvas.restore();
  }

  void _drawLand(Canvas canvas) {
    final Paint ground = Paint()..color = colors.ground;
    void fill(String path, Color color) =>
        canvas.drawPath(_path(path), Paint()..color = color);
    void tree(double x, double y) {
      final Color crown =
          Color.lerp(colors.sky, Colors.white, night ? 0.12 : 0.24)!;
      canvas
        ..drawRect(Rect.fromLTWH(x - 1.5, y - 10, 3, 14),
            Paint()..color = const Color(0xFF5B3A3A))
        ..drawOval(
            Rect.fromLTWH(x - 9, y - 30, 18, 23), Paint()..color = crown);
    }

    final Color mark = Color.lerp(colors.below, Colors.white, 0.35)!;
    switch (land) {
      case Land.books:
        canvas.drawPath(
            _path('M-1 113V66h19v-9h70v9h18v-6h14v-9h74v9h8v6h60v-9h88v9h11v47'
                'z'),
            ground);
        for (final (double x, double y) in <(double, double)>[
          (28, 60), (128, 54), (272, 60), //
        ]) {
          canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromLTWH(x, y, 34, 3), const Radius.circular(1)),
              Paint()..color = mark);
        }
      case Land.hills:
        canvas.drawPath(
            _path('M-1 113V68q61-24 121-6t120-4 121 10v45z'), ground);
        tree(60, 64);
        tree(204, 68);
        tree(300, 60);
      case Land.sea:
        canvas
          ..save()
          ..translate(108, 58)
          ..scale(0.55);
        fill('M-26 0h52l-8 13h-36z', const Color(0xFFF2546F));
        fill('M-2-48v44h-22z', Colors.white);
        fill('M3-54V-4h24z', const Color(0xFFCFE0FF));
        canvas.restore();
        canvas.drawPath(
            _path('M0 113V64${'q15-10 30 0t30 0' * 6}v49z'), ground);
      case Land.mountains:
        canvas.drawPath(
            _path('M-1 113V70l44-22 40 20 50-30 46 30 40-18 52 20 50-28 40 28v'
                '43z'),
            ground);
        fill('M133 38l-16 10 9 2 8-3 9 4 6-3zM321 42l-14 8 8 2 7-3 8 3 5-3z',
            mark);
      case Land.town:
        canvas.drawPath(
            _path('M-1 113V62h27v-8h30v14h22V50h12l10-8 10 8h12v16h34V56h26v10h'
                '20V46h30v18h26v-6l16-10 16 10v8h34V52h24v10h13v51z'),
            ground);
        for (final (double x, double y) in <(double, double)>[
          (34, 60), (46, 60), (94, 56), (106, 56), (166, 62), (212, 53), //
          (222, 62), (274, 60), (332, 58),
        ]) {
          canvas.drawRect(Rect.fromLTWH(x, y, 5, 5),
              Paint()..color = night ? const Color(0xFFFFD977) : mark);
        }
    }
  }

  @override
  bool shouldRepaint(SunsPainter old) =>
      old.land != land ||
      old.colors.sky != colors.sky ||
      old.today != today ||
      old.night != night ||
      old.inset != inset ||
      !identical(old.days, days) && old.days.join() != days.join();
}
