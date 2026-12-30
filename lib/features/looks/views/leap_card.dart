import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../look_views.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';

/// Of the card of a birthday on 29 February, which has its own. Null for all
/// others, and where the user has chosen an accent.
Color? leapColour(BuildContext context, EventModel event) =>
    event.isYearlyLeapDay &&
            !isCalm(event) &&
            LookStyle.of(context).scheme == null
        ? const Color(0xFF1A7A4B)
        : null;

/// A frog that is about to leap, on a hill.
class LeapScene extends StatelessWidget {
  const LeapScene(this.color, this.words, this.size, {super.key});

  final Color color;
  final List<Rect> words;
  final Size size;

  /// The largest place that no words are in, as low as possible. Null if there
  /// is none.
  Rect? get _place {
    for (double side = 108; side > 40; side -= 8) {
      for (double top = size.height - 48 - side; top > 0; top -= 8) {
        final Rect place =
            Rect.fromLTWH(size.width - side - 36, top, side, side);
        if (!words.any((Rect w) => w.overlaps(place))) return place;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: WavePainter(color),
      child: Stack(
        children: <Widget>[
          Positioned(
            left: -size.width * 0.2,
            right: -size.width * 0.2,
            top: size.height * 0.62,
            height: size.width,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: Color.lerp(color, Colors.black, 0.2),
                shape: const OvalBorder(),
              ),
            ),
          ),
          if (_place case final Rect place)
            Positioned.fromRect(
                rect: place, child: FluentPicture('frog', place.width)),
        ],
      ),
    );
  }
}

/// Whether a page of the calendar stands beside the number of [event]: for what
/// began on 29 February.
bool hasLeapLeaf(EventModel event) =>
    event.isYearlyLeapDay && !isLoss(event) && !EventCount.of(event).isPast;

/// "FEB 29", as torn from a calendar.
class LeapLeaf extends StatelessWidget {
  const LeapLeaf({super.key});

  static const double width = 75;
  static const double height = 84;
  static const Color _ink = Color(0xFF1F1A17);

  @override
  Widget build(BuildContext context) {
    Widget line(String text, double size, double height, Color? color) =>
        Container(
          height: height,
          color: color,
          alignment: Alignment.center,
          child: Text(text,
              textScaler: TextScaler.noScaling,
              style: quietText(context, size,
                  weight: FontWeight.w700, height: 1, color: _ink)),
        );
    return Semantics(
      label: '29 February',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Container(
          width: width,
          height: height,
          color: Colors.white,
          child: Column(
            children: <Widget>[
              line('Feb', 13, 25, const Color(0xFFFFC430)),
              line('29', 42, 59, null),
            ],
          ),
        ),
      ),
    );
  }
}
