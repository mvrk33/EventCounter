/// The colours the user has chosen, on top of those of the look. Only choices:
/// [styleWith] turns them into colours that can be read.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/hive_boxes.dart';
import 'colour_math.dart';
import 'look_views.dart';

const String lookColoursKey = 'look_colours';
const String themeModeKey = 'theme_mode';

Box<dynamic>? get _settings => Hive.isBoxOpen(HiveBoxes.settings)
    ? Hive.box<dynamic>(HiveBoxes.settings)
    : null;

final StateProvider<ThemeMode> themeModeProvider = StateProvider<ThemeMode>(
    (Ref ref) =>
        ThemeMode.values.asNameMap()[_settings?.get(themeModeKey)] ??
        ThemeMode.system);

/// A colour without its lightness, which decides whether it can be read and is
/// therefore never a choice.
@immutable
class Tint {
  const Tint(this.hue, this.strength)
      : assert(hue >= 0 && hue < 360),
        assert(strength >= 0 && strength <= 100);

  static Tint? fromStored(Object? stored) => switch (stored) {
        {'hue': final int hue, 'strength': final int strength}
            when hue >= 0 && hue < 360 && strength >= 0 && strength <= 100 =>
          Tint(hue, strength),
        _ => null,
      };

  /// Around the colour circle.
  final int hue;

  /// Percent of the most colour there can be.
  final int strength;

  Map<String, Object?> toStored() =>
      <String, Object?>{'hue': hue, 'strength': strength};

  @override
  bool operator ==(Object other) =>
      other is Tint && other.hue == hue && other.strength == strength;

  @override
  int get hashCode => Object.hash(hue, strength);
}

@immutable
class LookColours {
  const LookColours({
    this.accent,
    this.background,
    this.trueBlack = false,
    this.strongText = false,
  });

  /// Reads what [toStored] wrote. Anything unclear becomes the default on its
  /// own, so that the rest is kept.
  factory LookColours.fromStored(Object? stored) => stored is! Map
      ? const LookColours()
      : LookColours(
          accent: Tint.fromStored(stored['accent']),
          background: Tint.fromStored(stored['background']),
          trueBlack: stored['black'] == true,
          strongText: stored['strong'] == true,
        );

  /// For what can be pressed or is chosen. Null is the one of the look.
  final Tint? accent;

  /// For pages, cards and lines. Null is the one of the look.
  final Tint? background;

  /// In the dark, a page without any light.
  final bool trueBlack;
  final bool strongText;

  bool get hasOwnColours => accent != null || background != null;

  Map<String, Object?> toStored() => <String, Object?>{
        'accent': accent?.toStored(),
        'background': background?.toStored(),
        'black': trueBlack,
        'strong': strongText,
      };

  LookColours withAccent(Tint? accent) => LookColours(
      accent: accent,
      background: background,
      trueBlack: trueBlack,
      strongText: strongText);

  LookColours withBackground(Tint? background) => LookColours(
      accent: accent,
      background: background,
      trueBlack: trueBlack,
      strongText: strongText);

  LookColours change({bool? trueBlack, bool? strongText}) => LookColours(
      accent: accent,
      background: background,
      trueBlack: trueBlack ?? this.trueBlack,
      strongText: strongText ?? this.strongText);

  @override
  bool operator ==(Object other) =>
      other is LookColours &&
      other.accent == accent &&
      other.background == background &&
      other.trueBlack == trueBlack &&
      other.strongText == strongText;

  @override
  int get hashCode => Object.hash(accent, background, trueBlack, strongText);
}

final NotifierProvider<LookColoursNotifier, LookColours> lookColoursProvider =
    NotifierProvider<LookColoursNotifier, LookColours>(LookColoursNotifier.new);

class LookColoursNotifier extends Notifier<LookColours> {
  @override
  LookColours build() => LookColours.fromStored(_settings?.get(lookColoursKey));

  void change(LookColours Function(LookColours now) change) {
    state = change(state);
    _settings?.put(lookColoursKey, state.toStored());
  }
}

/// Ready-made accents by their names. Null is the one of the look.
const Map<String, Tint?> readyAccents = <String, Tint?>{
  'Original': null,
  'Blue': Tint(255, 90),
  'Sea': Tint(205, 85),
  'Leaf': Tint(135, 80),
  'Amber': Tint(75, 95),
  'Coral': Tint(30, 85),
  'Berry': Tint(355, 80),
  'Violet': Tint(295, 75),
  'Slate': Tint(250, 25),
};

/// Ready-made backgrounds by their names. Null is the one of the look.
const Map<String, Tint?> readyBackgrounds = <String, Tint?>{
  'Original': null,
  'Grey': Tint(0, 0),
  'Sky': Tint(235, 75),
  'Sage': Tint(150, 70),
  'Sand': Tint(85, 75),
  'Rose': Tint(10, 70),
  'Lilac': Tint(300, 75),
};

/// Names a colour the way it looks on the screen, for people who cannot see it
/// or tell it apart.
String tintName(Tint tint, {required bool isDark}) {
  if (tint.strength < 6) return 'Grey';
  final String name = switch (tint.hue) {
    // As dark as it has to be on a light page, yellow is brown or olive.
    >= 45 && < 90 when !isDark => 'Brown',
    >= 90 && < 115 when !isDark => 'Olive',
    < 15 || >= 335 => 'Pink',
    < 45 => 'Red',
    < 75 => 'Orange',
    < 115 => 'Yellow',
    < 130 => 'Lime',
    < 160 => 'Green',
    < 210 => 'Teal',
    < 245 => 'Sky blue',
    < 275 => 'Blue',
    < 305 => 'Violet',
    _ => 'Purple',
  };
  return tint.strength <= 35 ? 'Greyish ${name.toLowerCase()}' : name;
}

/// The hue and strength of any colour, for an accent. How light it is does not
/// count.
Tint accentTintOf(Color color) {
  final (:double l, :double c, :double h) = toOklch(color);
  final int hue = h.round() % 360;
  final double most = maxChroma(l < 0.62 ? 0.48 : 0.76, hue.toDouble());
  return Tint(hue, c < 0.004 ? 0 : (100 * c / most).round().clamp(0, 100));
}

/// The same for a page. Pages take very little colour, so what is a strong one
/// for them would be next to nothing for a button.
Tint backgroundTintOf(Color color) {
  final (:double l, :double c, :double h) = toOklch(color);
  final double most = l < 0.62 ? _darkPage : _lightPage;
  return Tint(
      h.round() % 360, c < 0.002 ? 0 : (100 * c / most).round().clamp(0, 100));
}

/// The most colour a page can take before it stops being one.
const double _lightPage = 0.035;
const double _darkPage = 0.045;

/// Whether the text of [style] is lighter than its pages. Not the brightness of
/// the theme, as a look can be dark in both.
bool isDarkStyle(LookStyle style) =>
    style.ink.computeLuminance() > style.ground.computeLuminance();

/// What an accent must not be mistaken for: a habit that is done.
bool _isLikeDone(Color accent, Color done) =>
    colourDistance(accent, done) < 0.10;

/// The accent that is used on [base], and whether it had to give way to the
/// colour for what is done.
({Tint tint, bool isMoved}) accentUsed(LookStyle base, LookColours colours) {
  final Tint wanted = colours.accent!;
  final _Room room = _Room(base, colours);
  bool isFree(Tint tint) => !_isLikeDone(room.accent(tint), room.done);
  if (isFree(wanted)) return (tint: wanted, isMoved: false);
  for (int step = 5; step <= 180; step += 5) {
    for (final int by in <int>[step, -step]) {
      final Tint tint = Tint((wanted.hue + by) % 360, wanted.strength);
      if (isFree(tint)) return (tint: tint, isMoved: true);
    }
  }
  return (tint: wanted, isMoved: false);
}

/// [base] with the [colours] of the user.
///
/// A background gives its hue to pages, cards, fields and lines, an accent to
/// what can be pressed or is chosen. Everything that has to be read is made
/// lighter or darker until it can be. The colour for what is done keeps its hue.
LookStyle styleWith(LookStyle base, LookColours colours) {
  final bool isBlack = colours.trueBlack && isDarkStyle(base);
  if (!colours.hasOwnColours && !isBlack && !colours.strongText) return base;

  final _Room room = _Room(base, colours);
  final Color? accent = colours.accent == null
      ? null
      : room.accent(accentUsed(base, colours).tint);
  return base.copyWith(
    ground: room.ground,
    card: room.card,
    soft: room.soft,
    line: room.line,
    ink: room.ink,
    dim: room.dim,
    accent: accent ?? room.kept(base.accent),
    onAccent: accent == null ? null : room.onAccent,
    link: accent ?? room.kept(base.link),
    button: accent,
    onButton: accent == null ? null : room.onAccent,
    chosen: accent == null ? null : room.chosen,
    done: room.done,
    error: base.error == null ? null : room.kept(base.error!),
    fieldLine:
        base.fieldLine == null ? null : room.kept(base.fieldLine!, least: 3),
    outline: room.lined(base.outline),
    box: room.box(base.box),
    body: colours.strongText ? _heavier(base.body) : null,
  );
}

/// The pages of a look in the colours of the user, and what lies on them.
class _Room {
  _Room(this.base, this.colours);

  final LookStyle base;
  final LookColours colours;

  late final bool isDark = isDarkStyle(base);
  late final bool _isBlack = isDark && colours.trueBlack;

  late final Color ground = _isBlack
      ? const Color(0xFF000000)
      : _paper(base.ground, most: _lightPage, top: 0.955);
  late final Color card =
      _paper(base.card, most: 0.012, top: 0.985, black: 0.2);
  late final Color soft =
      _paper(base.soft, most: 0.045, top: 0.925, black: 0.27);
  late final Color line = _paper(base.line, most: 0.05, top: 0.86);

  /// [most] is the most colour it takes in the light, and [top] how light it
  /// may be with that. White could not take any. [black] is how light it may be
  /// on a black page.
  Color _paper(Color color,
      {required double most, required double top, double? black}) {
    final (:double l, :double c, :double h) = toOklch(color);
    final double lightness = _isBlack && black != null ? math.min(l, black) : l;
    final Tint? tint = colours.background;
    if (tint == null) {
      return lightness == l ? color : fromOklch(lightness, c, h);
    }
    final double part = tint.strength / 100;
    // A look with a colourful page keeps one.
    final double chroma =
        math.max(isDark ? _darkPage : most, math.min(c, 0.08)) * part;
    return fromOklch(
        isDark ? lightness : math.min(lightness, 1 - (1 - top) * part),
        chroma,
        tint.hue.toDouble());
  }

  late final List<Color> _papers = <Color>[ground, card, soft];

  /// Behind chips and the like that are chosen.
  late final Color chosen = switch (colours.accent) {
    null => base.chosen ?? base.doneSoft,
    final Tint tint => fromOklch(
        isDark ? 0.33 : 0.91, 0.06 * tint.strength / 100, tint.hue.toDouble()),
  };

  late final Color ink = _keptOn(base.ink, <Floor>[
        for (final Color paper in <Color>[..._papers, base.doneSoft, chosen])
          (against: paper, least: 4.5),
      ]) ??
      (isDark ? Colors.white : Colors.black);

  late final Color dim = kept(
    colours.strongText ? Color.lerp(base.dim, ink, 0.55)! : base.dim,
    least: colours.strongText ? 7 : 4.5,
  );

  /// Never worse to see than in the look itself, which may use it for shapes.
  late final Color done = _done(4.5) ?? _done(3) ?? base.done;

  Color? _done(double most) {
    Floor as(Color paper, Color before) => (
          against: paper,
          least: math.min(most, contrast(base.done, before)),
        );
    return _keptOn(base.done, <Floor>[
      as(ground, base.ground),
      as(card, base.card),
      as(soft, base.soft),
      as(base.onDone, base.onDone),
    ]);
  }

  /// [color] with its hue, and as it is if it can be read.
  Color kept(Color color, {double least = 4.5}) =>
      _keptOn(color, <Floor>[
        for (final Color paper in _papers) (against: paper, least: least),
      ]) ??
      ink;

  Color? _keptOn(Color color, List<Floor> floors) {
    if (meets(color, floors)) return color;
    final (:double l, :double c, :double h) = toOklch(color);
    return readable(l, (_) => c, h, floors, isDark: isDark);
  }

  late final Color onAccent =
      isDark ? const Color(0xFF101214) : const Color(0xFFFFFFFF);

  Color accent(Tint tint) =>
      readable(
        // The same for all, so that all can be read alike.
        isDark ? 0.78 : 0.50,
        (double l) => maxChroma(l, tint.hue.toDouble()) * tint.strength / 100,
        tint.hue.toDouble(),
        <Floor>[
          for (final Color paper in _papers) (against: paper, least: 4.5),
          (against: onAccent, least: 4.5),
          (against: chosen, least: 3),
        ],
        isDark: isDark,
      ) ??
      ink;

  /// Lines that a look has written out have to follow as well.
  BorderSide lined(BorderSide side) =>
      side.color == base.line ? side.copyWith(color: line) : side;

  BoxDecoration? box(BoxDecoration? box) {
    if (box == null) return null;
    return box.copyWith(
      color: box.color == base.card
          ? card
          : box.color == base.ground
              ? ground
              : null,
      border: switch (box.border) {
        final Border border => Border(
            top: lined(border.top),
            right: lined(border.right),
            bottom: lined(border.bottom),
            left: lined(border.left)),
        _ => null,
      },
    );
  }
}

/// [font] in its next weight, up to 700: some fonts have no files above it.
LookFont _heavier(LookFont font) => ({TextStyle? textStyle}) {
      final TextStyle usual = font(textStyle: textStyle);
      final int weight = (usual.fontWeight ?? FontWeight.w400).value;
      for (int next = weight + 100; next <= 700; next += 100) {
        final TextStyle heavier = font(
            textStyle: (textStyle ?? const TextStyle())
                .copyWith(fontWeight: FontWeight(next)));
        if ((heavier.fontWeight ?? FontWeight.w400).value > weight) {
          return heavier;
        }
      }
      return usual;
    };
