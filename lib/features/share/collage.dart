import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/fluent_picture.dart';
import '../events/utils/calm.dart';
import '../looks/views/scenery.dart';
import 'share_card.dart';
import 'share_words.dart';

/// As many photos as a collage has room for.
const int mostPhotos = 6;

/// Where the photos of a collage are, and the words between or below them. A
/// card is 1080 wide. [areWide] if all photos were taken sideways.
({List<Rect> photos, Rect words}) collageOf(int count,
    {required bool isStory, required bool hasMark, bool areWide = false}) {
  const double side = 33;
  const double gap = 25;
  const double width = 1080 - 2 * side;
  // As drawn: the wide one of two side by side, and the other.
  const double wide = 611;
  const double narrow = width - wide - gap;
  final double end = (isStory ? 1860 : 1290) + (hasMark ? 0 : 27);
  final double band = isStory ? 384 : 314;
  final double room = end - side - band;
  Rect at(double x, double y, double w, double h) =>
      Rect.fromLTWH(side + x, y, w, h);

  // One wide photo and two on top of each other, or the other way round.
  List<Rect> three(double y, double h, {bool isFlipped = false}) {
    final double half = (h - gap) / 2;
    return isFlipped
        ? <Rect>[
            at(0, y, narrow, half),
            at(0, y + half + gap, narrow, half),
            at(narrow + gap, y, wide, h),
          ]
        : <Rect>[
            at(0, y, wide, h),
            at(wide + gap, y, narrow, half),
            at(wide + gap, y + half + gap, narrow, half),
          ];
  }

  List<Rect> two(double y, double h, double first) => <Rect>[
        at(0, y, first, h),
        at(first + gap, y, width - first - gap, h),
      ];

  // On a post, few photos would be low and wide with the words between them,
  // which cuts off heads.
  if (count <= 1 || (count <= 3 && !isStory && !(count == 2 && areWide))) {
    return (
      photos: switch (count) {
        <= 1 => <Rect>[at(0, side, width, room)],
        2 => two(side, room, (width - gap) / 2),
        _ => three(side, room),
      },
      words: at(0, side + room, width, band),
    );
  }
  final double top = room *
      switch (count) {
        2 || 4 || 6 => 0.5,
        3 => 0.52,
        _ => 0.59,
      };
  final double low = room - top;
  final double y = side + top + band;
  return (
    photos: switch (count) {
      2 => <Rect>[at(0, side, width, top), at(0, y, width, low)],
      3 => <Rect>[at(0, side, width, top), ...two(y, low, (width - gap) / 2)],
      4 => <Rect>[...two(side, top, wide), ...two(y, low, narrow)],
      5 => <Rect>[...three(side, top), ...two(y, low, narrow)],
      _ => <Rect>[...three(side, top), ...three(y, low, isFlipped: true)],
    },
    words: at(0, side + top, width, band),
  );
}

/// A photo that fills its place. Faces are more often above the middle.
class CardPhoto extends StatelessWidget {
  const CardPhoto(this.image, {super.key});

  final ui.Image image;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
        child: RawImage(
            image: image,
            fit: BoxFit.cover,
            alignment: image.height > image.width
                ? const Alignment(0, -0.35)
                : Alignment.center,
            filterQuality: FilterQuality.high),
      );
}

/// A small scene that stands where a photo will be.
enum _View { arch, sea, night, home, cake, plane, park, baby, own, quiet }

/// The scenery of the event in the place of its photo number [index], until the
/// user has chosen photos.
class ScenePhoto extends StatelessWidget {
  const ScenePhoto(this.card, this.index, {super.key});

  final ShareCard card;
  final int index;

  /// So many are in a collage without photos.
  static const int count = 5;

  List<_View> get _views => isCalm(card.event)
      ? const <_View>[_View.quiet]
      : switch (card.words.kind) {
          // No bride and groom for a first date.
          CardKind.rings when !isAboutMarriage(card.event.title) =>
            const <_View>[
              _View.night, _View.park, _View.sea, _View.home, _View.own, //
            ],
          CardKind.rings => const <_View>[
              _View.arch, _View.sea, _View.night, _View.home, _View.cake, //
            ],
          CardKind.cake => const <_View>[
              _View.cake, _View.sea, _View.park, _View.home, _View.night, //
            ],
          CardKind.ticket => const <_View>[
              _View.sea, _View.plane, _View.night, _View.home, _View.park, //
            ],
          CardKind.windows => const <_View>[
              _View.baby, _View.park, _View.night, _View.home, _View.cake, //
            ],
          _ => const <_View>[
              _View.own, _View.sea, _View.night, _View.home, _View.park, //
            ],
        };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints room) {
          final Size size = room.biggest;
          final List<_View> views = _views;
          final _View view = views[index % views.length];
          // The drawing has 120 units in the width, or fewer if it is low.
          final double u = size.width / 120 < size.height / 92
              ? size.width / 120
              : size.height / 92;
          final double left = (size.width - 120 * u) / 2;
          Widget at(double x, double y, Widget child) => Positioned(
              left: left + x * u, top: size.height - y * u, child: child);
          Widget decor(Decor decor, double x, double y, double width,
                  [Color? color]) =>
              at(x, y, DecorPicture(decor, width: width * u, color: color));
          Widget picture(String name, double x, double y, double width) =>
              at(x, y, FluentPicture(name, width * u));
          const Color green = Color(0xFF3F8A66);
          const Color light = Color(0xFF5FA878);
          final (Color sky, Color ground, List<Widget> things) =
              switch (view) {
            _View.arch => (
                const Color(0xFFF7C9A0),
                const Color(0xFF8FBF7F),
                <Widget>[decor(Decor.arch, 30, 66, 60)],
              ),
            _View.sea => (
                const Color(0xFFA8DCF0),
                const Color(0xFF2F9FB0),
                <Widget>[
                  decor(Decor.boat, 14, 52, 34),
                  decor(Decor.palm, 62, 66, 56),
                ],
              ),
            _View.night => (
                const Color(0xFF2D3A78),
                const Color(0xFF1B2452),
                <Widget>[
                  picture('crescent_moon', 78, 88, 24),
                  if (card.words.kind == CardKind.rings)
                    picture('bouquet', 36, 56, 48)
                  else ...<Widget>[
                    decor(Decor.fir, 22, 58, 26),
                    decor(Decor.fir, 48, 46, 20),
                  ],
                ],
              ),
            _View.home => (
                const Color(0xFFCFE3F7),
                const Color(0xFF7FB57A),
                <Widget>[
                  decor(Decor.house, 38, 66, 62),
                  decor(Decor.tree, 8, 50, 24, green),
                ],
              ),
            _View.cake => (
                const Color(0xFFF9D3DF),
                const Color(0xFFD99AB0),
                <Widget>[
                  decor(Decor.balloon, 8, 86, 20, const Color(0xFFD42A6B)),
                  picture('birthday_cake', 34, 66, 56),
                ],
              ),
            _View.plane => (
                const Color(0xFFBFE0FF),
                const Color(0xFF8FC98A),
                <Widget>[
                  decor(Decor.cloud, 4, 62, 34),
                  picture('airplane', 38, 88, 54),
                ],
              ),
            _View.park => (
                const Color(0xFFFFE2B8),
                const Color(0xFF8FBF7F),
                <Widget>[
                  picture('sun', 82, 88, 24),
                  decor(Decor.tree, 14, 60, 30, green),
                  decor(Decor.fruitTree, 46, 56, 38),
                ],
              ),
            _View.baby => (
                const Color(0xFFCDEAF7),
                const Color(0xFF8FC98A),
                <Widget>[
                  decor(Decor.balloon, 90, 84, 16, const Color(0xFFF0774A)),
                  picture('baby', 32, 64, 54),
                ],
              ),
            _View.own => (
                Color.lerp(card.artAt(Brightness.light).cardColour,
                    Colors.white, 0.72)!,
                Color.lerp(card.artAt(Brightness.light).cardColour,
                    Colors.white, 0.4)!,
                <Widget>[
                  picture(card.artAt(Brightness.light).pictures.large, 32, 66,
                      56),
                ],
              ),
            _View.quiet => (
                Color.lerp(
                    const Color(0xFFD5DEE6), const Color(0xFFE4E1DC), index / 5)!,
                const Color(0xFFA9B8B0),
                <Widget>[
                  if (index.isEven)
                    decor(Decor.tree, 40, 62, 32, light)
                  else
                    decor(Decor.cloud, 36, 66, 40),
                ],
              ),
          };
          return ColoredBox(
            color: sky,
            child: Stack(
              children: <Widget>[
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: size.height * 0.34,
                  child: ColoredBox(color: ground),
                ),
                ...things,
              ],
            ),
          );
        },
      );
}
