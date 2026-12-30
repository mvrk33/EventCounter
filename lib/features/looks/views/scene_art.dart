import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/fluent_picture.dart';
import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../events/utils/milestones.dart';
import '../colour_scheme.dart';
import '../look_views.dart' show readableOn;

/// The names of pictures for [FluentPicture]: a large one, and small ones around
/// it, of which the first says the most.
typedef ScenePictures = ({
  String large,
  String small1,
  String small2,
  String small3,
});

/// What an event is about: the pictures that stand for it, and its colours.
enum Scene {
  balloon(
    pictures: (
      large: 'spiral_calendar',
      small1: 'sparkles',
      small2: 'cloud',
      small3: 'glowing_star',
    ),
    card: 0xC8431C,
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
    pictures: (
      large: 'birthday_cake',
      small1: 'balloon',
      small2: 'wrapped_gift',
      small3: 'party_popper',
    ),
    card: 0xB53A80,
    own: '🎈🎁🥳👑🧁🍰',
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
    pictures: (
      large: 'airplane',
      small1: 'cloud',
      small2: 'sun',
      small3: 'luggage',
    ),
    card: 0x2F68CE,
    own: '🌍🌎🌏🗼🗽🧳🚆🏔',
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
    pictures: (
      large: 'desert_island',
      small1: 'sun',
      small2: 'cloud',
      small3: 'spiral_shell',
    ),
    card: 0x0B7A86,
    own: '🏖🌴🚢🛳⛱',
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
    pictures: (
      large: 'guitar',
      small1: 'glowing_star',
      small2: 'microphone',
      small3: 'ticket',
    ),
    card: 0x6A4BC2,
    own: '🎤🎬🎭🎧🎹🥁🎷🎉🪩🎪🍿🎮',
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
    pictures: (
      large: 'graduation_cap',
      small1: 'books',
      small2: 'glowing_star',
      small3: 'pencil',
    ),
    card: 0x2F68CE,
    own: '📚🏫🎒📖🔬🔭🧮',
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
    pictures: (
      large: 'running_shoe',
      small1: 'trophy',
      small2: 'stopwatch',
      small3: 'glowing_star',
    ),
    card: 0xC8431C,
    own: '⚽🏀🏏🎾🏸🏆🥇🏅🥊🎽',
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
    pictures: (
      large: 'potted_plant',
      small1: 'sun',
      small2: 'droplet',
      small3: 'herb',
    ),
    card: 0x0F7A55,
    own: '🦷🩺💊🏥🍼👶🌸🌷🌳🌲🌱⛺🏕🥾🧠💉💧🩹🧬',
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
    pictures: (
      large: 'house_with_garden',
      small1: 'key',
      small2: 'sun',
      small3: 'potted_plant',
    ),
    card: 0x6A4BC2,
    own: '🏠🔑📦🛋🪴🛁🏗',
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
    pictures: (
      large: 'bouquet',
      small1: 'two_hearts',
      small2: 'ring',
      small3: 'sparkling_heart',
    ),
    card: 0xA92440,
    own: '💍🌹🥂🕯',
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
    pictures: (
      large: 'briefcase',
      small1: 'laptop',
      small2: 'alarm_clock',
      small3: 'clipboard',
    ),
    card: 0x0B7A86,
    own: '🏢💻📊🚀🤝',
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
    pictures: (
      large: 'purse',
      small1: 'coin',
      small2: 'credit_card',
      small3: 'receipt',
    ),
    card: 0x0F7A55,
    own: '🏦💳🪙🧾',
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
    pictures: (
      large: 'dog_face',
      small1: 'bone',
      small2: 'red_heart',
      small3: 'paw_prints',
    ),
    card: 0x7A4B2E,
    own: '🐕🦮🐩🐰🐹🦜🐠',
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
    pictures: (
      large: 'cat_face',
      small1: 'yarn',
      small2: 'fish',
      small3: 'paw_prints',
    ),
    card: 0x7A4B2E,
    own: '🐈',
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
    pictures: (
      large: 'steaming_bowl',
      small1: 'fork_and_knife',
      small2: 'hot_beverage',
      small3: 'cupcake',
    ),
    card: 0x0F7A55,
    own: '🍽🍕🍔🍣☕🍳🥗🍝🍰🍷🍻🥞🥘🍱',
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
    pictures: (
      large: 'snowman_without_snow',
      small1: 'snowflake',
      small2: 'evergreen_tree',
      small3: 'scarf',
    ),
    card: 0x2F68CE,
    own: '🎄🎅🦌',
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
    pictures: (
      large: 'party_popper',
      small1: 'sparkles',
      small2: 'glowing_star',
      small3: 'balloon',
    ),
    card: 0x6A4BC2,
    own: '🪔🌙🎃🕎🦃🎨🏮🎊🏆🌟🎯🚀🥇🏁👑',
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
    pictures: (
      large: 'automobile',
      small1: 'sun',
      small2: 'key',
      small3: 'fuel_pump',
    ),
    card: 0x0B7A86,
    own: '🚙🏍🛵🚌🏎🚚🚐🛻🚛🚘',
    skies: <int>[0xBFE6F0, 0xFFDCB0, 0xD6E2FB],
    ink: 0x123C4A,
    ground: 0x3C4654,
    tint: 0xEEF4F6,
    deep: 0x1F6276,
    nightSkies: <int>[0x122A44, 0x29204B, 0x0E333D],
    nightInk: 0xFFE2A0,
    nightGround: 0x1E2531,
  ),

  /// About a death, see [isLoss]: a quiet ground and one candle.
  memorial(
    pictures: (
      large: 'candle',
      small1: 'dove',
      small2: 'cloud',
      small3: 'tulip',
    ),
    card: 0x3E485C,
    own: '🕯🕊🌹🌷🌸',
    skies: <int>[0xD3DAE4, 0xD8D9E3, 0xD2DDE0],
    ink: 0x2B3547,
    ground: 0x46526A,
    tint: 0xF1F3F6,
    deep: 0x46526A,
    nightSkies: <int>[0x1A2130, 0x1E2032, 0x18242C],
    nightInk: 0xD9E0EC,
    nightGround: 0x2A3446,
  ),

  /// About another hard time, see [isHardTime].
  hard(
    pictures: (
      large: 'potted_plant',
      small1: 'herb',
      small2: 'dove',
      small3: 'cloud',
    ),
    card: 0x3B5A63,
    own: '🩺💊🏥🩹🌱',
    skies: <int>[0xCFDEE2, 0xD6DBE6, 0xD3E0D9],
    ink: 0x24424B,
    ground: 0x3F626C,
    tint: 0xF0F5F6,
    deep: 0x3F626C,
    nightSkies: <int>[0x16252B, 0x1B2233, 0x182822],
    nightInk: 0xD3E3E7,
    nightGround: 0x28424A,
  ),

  /// Two people without a wedding: a first date, a proposal, an engagement. At
  /// the end, as the colours of an accent go by the place in this list.
  romance(
    pictures: (
      large: 'two_hearts',
      small1: 'rose',
      small2: 'sparkling_heart',
      small3: 'bouquet',
    ),
    card: 0xB03052,
    own: '💍🌹🥂💕💖💗💘💞💐',
    skies: <int>[0xFFD9D4, 0xF6D8EE, 0xFBE6C8],
    ink: 0x5A1A38,
    ground: 0x8C2F52,
    tint: 0xFDF1F4,
    deep: 0x8C2F52,
    nightSkies: <int>[0x35183F, 0x2B1C50, 0x401C36],
    nightInk: 0xFFD6E4,
    nightGround: 0x54203C,
  );

  const Scene({
    required this.pictures,
    required this.card,
    this.own = '',
    required this.skies,
    required this.ink,
    required this.ground,
    required this.tint,
    required this.deep,
    required this.nightSkies,
    required this.nightInk,
    required this.nightGround,
  });

  /// By day. See [SceneArt.pictures].
  final ScenePictures pictures;

  /// Of a card with white words. See [SceneArt.cardColour].
  final int card;

  /// Emojis that say the same as the scene, only more exactly: the picture of
  /// one is the large one of an event that has it.
  final String own;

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
    if (isLoss(event)) return Scene.memorial;
    if (isHardTime(event)) return Scene.hard;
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
      if (category.isNotEmpty && category == event.category) return scene;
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
  // A wedding couple would be wrong for these, whatever the category.
  (
    Scene.romance,
    _words(r'first (?:date|kiss|met)|(?:we|i|day) (?:first )?met|'
        r'(?<!(?:business|client|grant|research) )proposal|proposed|'
        r'engage(?:d|ment)|valentine\S*'),
    '',
    ''
  ),
  (
    Scene.love,
    _words('wedding|marriage|married|anniversary|honeymoon'),
    '💍💒👰🤵',
    ''
  ),
  (
    Scene.romance,
    _words('love|relationship|together'),
    '❤💕💖💗💘💝💞💑💏🌹💐🥂',
    ''
  ),
  (Scene.love, _words('newlyweds?'), '', 'Anniversary'),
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

  factory SceneColors.of(Scene scene, int seed,
      {required bool night, Color? sky, ColourScheme? scheme}) {
    final int variant = _chance(seed, 0, 3);
    // The pictures of one accent are related, but not all the same.
    Color back(int rgb, List<double> turns, int index) =>
        scheme?.backdrop(_rgb(rgb), turns[index % turns.length]) ?? _rgb(rgb);
    Color ground(int rgb) =>
        back(rgb, const <double>[27, 0, -27, 14, -54, 54], scene.index);
    final Color above = sky ??
        back(night ? scene.nightSkies[variant] : scene.skies[variant],
            const <double>[0, 26, -26], variant);
    Color inkOf(int rgb) => scheme == null
        ? _rgb(rgb)
        : readableOn(above, ground(rgb), contrast: 4.5);
    if (night) {
      final Color deep = ground(scene.deep);
      final Color tint = Color.lerp(_rgb(0x0E1322), deep, 0.14)!;
      return SceneColors._(
        sky: above,
        ink: inkOf(scene.nightInk),
        ground: ground(scene.nightGround),
        onGround: Colors.white,
        tint: tint,
        card: Color.lerp(tint, Colors.white, 0.09)!,
        deep: Color.lerp(deep, Colors.white, 0.6)!,
        onDeep: _rgb(0x10182B),
      );
    }
    final Color ink = inkOf(scene.ink);
    final Color below = ground(scene.ground);
    return SceneColors._(
      sky: above,
      ink: ink,
      ground: below,
      onGround: below.computeLuminance() > 0.35 ? ink : Colors.white,
      tint: ground(scene.tint),
      card: Colors.white,
      deep: ground(scene.deep),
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
  const SceneArt._(this.scene, this.seed, this.night,
      {this.own, this.hasMedal = false, this.sky, this.scheme});

  /// [scheme] is that of the style, for the accent of the user.
  factory SceneArt.of(EventModel event, Brightness brightness,
      [ColourScheme? scheme]) {
    // hashCode may differ between versions of Dart, and with it the picture.
    int seed = 7;
    for (final int unit in savedEventId(event.id).codeUnits) {
      seed = (seed * 31 + unit) & 0xFFFFFF;
    }
    final Scene scene = Scene.of(event);
    final String emoji = event.emoji.replaceAll('\uFE0F', '');
    return SceneArt._(
      scene,
      seed,
      brightness == Brightness.dark,
      // Nothing is known of an event without a scene but its emoji.
      own: scene == Scene.balloon ||
              emoji.isNotEmpty && scene.own.contains(emoji)
          ? fluentNameOf(emoji)
          : null,
      hasMedal: isMilestone(event) && !isCalm(event),
      // The accent of the user may be as bright as a feast.
      scheme: scene == Scene.memorial ? null : scheme,
    );
  }

  /// For when there is no event.
  const SceneArt.empty(Brightness brightness,
      {Scene scene = Scene.balloon, ColourScheme? scheme})
      : this._(scene, 4, brightness == Brightness.dark, scheme: scheme);

  static const String medal = 'sports_medal';

  static const int emptyColor = 0xFFEE5577;

  final Scene scene;
  final int seed;
  final bool night;

  /// Instead of the large picture of the scene.
  final String? own;

  /// For a milestone, which has the card of its event with a medal on it.
  final bool hasMedal;

  /// Instead of the colour of the scene, for a night that goes on in the page.
  final Color? sky;

  final ColourScheme? scheme;

  /// Whether only the large picture is shown, with nothing around it.
  bool get isMemorial => scene == Scene.memorial;

  SceneArt withSky(Color sky) =>
      SceneArt._(scene, seed, night,
          own: own, hasMedal: hasMedal, sky: sky, scheme: scheme);

  SceneColors get colors =>
      SceneColors.of(scene, seed, night: night, sky: sky, scheme: scheme);

  /// What to show, four different ones. At night there are the moon and stars
  /// instead of the sun and clouds.
  ScenePictures get pictures {
    final ScenePictures day = scene.pictures;
    final String large = own ?? day.large;
    String small(String name) {
      final String shown = !night
          ? name
          : switch (name) {
              'sun' => 'crescent_moon',
              'cloud' => 'star',
              _ => name,
            };
      return shown == large ? day.large : shown;
    }

    return (
      large: large,
      small1: small(hasMedal ? medal : day.small1),
      small2: small(day.small2),
      small3: small(day.small3),
    );
  }

  /// Of a card with white words on it, by day and by night.
  Color get cardColour => switch (scheme) {
        null => _rgb(scene.card),
        final ColourScheme scheme => readableOn(
            Colors.white,
            scheme.backdrop(_rgb(scene.card),
                const <double>[0, 27, -27, 54, -54][scene.index % 5]),
            contrast: 4.5),
      };

  @override
  bool operator ==(Object other) =>
      other is SceneArt &&
      other.scene == scene &&
      other.seed == seed &&
      other.night == night &&
      other.own == own &&
      other.hasMedal == hasMedal &&
      other.sky == sky &&
      other.scheme == scheme;

  @override
  int get hashCode =>
      Object.hash(scene, seed, night, own, hasMedal, sky, scheme);
}

/// Below a picture with a sky, with white words on it. The ground of some
/// pictures is snow or clouds.
Color bandOf(SceneArt art) {
  final SceneColors colors = art.colors;
  return readableOn(
      Colors.white,
      !art.night && colors.onGround != Colors.white
          ? colors.deep
          : colors.ground,
      contrast: 4.5);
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
