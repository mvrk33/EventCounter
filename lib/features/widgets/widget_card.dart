import 'dart:ui' show Brightness, Color;

import '../../shared/widgets/fluent_picture.dart' show fluentNameOf;
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../looks/colour_scheme.dart';
import '../looks/look_views.dart' show readableOn;
import '../looks/views/scene_art.dart';

/// What the card of an event looks like on the home screen: the same colour and
/// picture as in the app. White words can be read on the colour.
({int color, String picture}) widgetCardOf(
    EventModel event, ColourScheme? scheme) {
  // By day, as the widgets keep their colours at night.
  final SceneArt art = SceneArt.of(event, Brightness.light, scheme);
  return (color: rgbOf(art.cardColour), picture: art.pictures.large);
}

/// What a row of a list looks like, as EventRow in the app draws it: the picture of
/// the emoji on a tile in the colour of the event. Not those of its card. The
/// picture is empty if only the phone can show the emoji.
({int color, String picture}) widgetRowOf(
        EventModel event, ColourScheme? scheme) =>
    (
      color: rgbOf(readableOn(const Color(0xFFFFFFFF),
          scheme?.colourOf(shownColour(event)) ?? Color(shownColour(event)),
          contrast: 4.5)),
      picture: fluentNameOf(shownEmoji(event)) ?? '',
    );

int rgbOf(Color color) => color.toARGB32() & 0xFFFFFF;
