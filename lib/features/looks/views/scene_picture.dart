import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/fluent_picture.dart';
import 'scene_art.dart';

/// The pictures of a scene on a strip of ground, with the sky above. They keep
/// to the right, as the number stands on the left.
class ScenePicture extends StatelessWidget {
  const ScenePicture(this.art,
      {super.key,
      required this.scale,
      this.ground = 0,
      this.hasCorner = true});

  final SceneArt art;

  /// The size of a unit: a phone is 360 wide.
  final double scale;

  /// How high the strip is.
  final double ground;

  /// Whether the upper right corner is free for a small picture. Not where
  /// buttons stand.
  final bool hasCorner;

  /// Of the large one, in units.
  static const double _large = 124;

  /// All of them have a little space around what they show.
  static const double _space = 0.05;

  @override
  Widget build(BuildContext context) {
    final SceneColors colors = art.colors;
    final ScenePictures pictures = art.pictures;
    Widget at(String name, double size,
            {required double right, required double above}) =>
        Positioned(
          right: right * scale,
          bottom: ground + (above - size * _space) * scale,
          child: FluentPicture(name, size * scale),
        );
    return ColoredBox(
      color: colors.sky,
      child: Stack(
        children: <Widget>[
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: ground,
            child: ColoredBox(color: colors.ground),
          ),
          if (!art.isMemorial) ...<Widget>[
            if (hasCorner) at(pictures.small2, 38, right: 16, above: 138),
            at(pictures.small1, 44, right: 138, above: 52),
          ],
          at(pictures.large, _large, right: 10, above: 0),
        ],
      ),
    );
  }
}
