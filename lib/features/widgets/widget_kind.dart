import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../events/models/event_model.dart';
import '../looks/colour_scheme.dart';

/// What Android gets for one kind of widget: see WidgetBoard.kt, and
/// [boardOfDays] for the usual form.
typedef WidgetBoard = Map<String, Object?>;

/// Lists of the page for a choice, which Android shows without the app. See
/// widget_choices.dart.
enum WidgetChoiceList { event, folder, great }

/// One kind of widget for the home screen. Each has a file of its own in kinds,
/// and one of the same name in Kotlin that draws it.
@immutable
class WidgetKind {
  const WidgetKind({
    required this.name,
    required this.title,
    required this.text,
    required this.picture,
    required this.color,
    this.choices,
    this.isAlwaysSent = false,
    this.board,
    this.isReady = true,
  });

  /// The key in WidgetKinds.kt. It must never change, as it is saved.
  final String name;

  /// On the page with all widgets.
  final String title;
  final String text;

  /// The name of its Fluent picture, on a tile in [color].
  final String picture;
  final int color;

  /// What can be chosen for it.
  final WidgetChoiceList? choices;

  /// Sent before there is such a widget, so that a new one is right at once. Only
  /// for what is quick to work out and says nothing about the user.
  final bool isAlwaysSent;

  /// Works out what to show for all days ahead. Null if Android needs nothing for
  /// it. It returns null if something is not read yet: what was sent stays then.
  final WidgetBoard? Function(WidgetInput input)? board;

  /// Whether it is built, on both sides.
  final bool isReady;
}

/// A widget on the home screen.
typedef PlacedWidget = ({
  String kind,

  /// The ids that were chosen for it. Empty if it moves on by itself.
  List<String> choice,
});

/// What a [WidgetKind.board] can use. All of it is as stored at this moment.
@immutable
class WidgetInput {
  const WidgetInput({
    required this.today,
    required this.isLocked,
    required this.scheme,
    required this.events,
    required this.placed,
    required this.read,
  });

  final DateTime today;

  /// Whether the app is locked. Nothing may have a name, a note or a photo then,
  /// only days.
  final bool isLocked;

  /// Of the accent the user chose, or null.
  final ColourScheme? scheme;
  final List<EventModel> events;

  /// The widgets of this kind, none for one that [WidgetKind.isAlwaysSent].
  final List<PlacedWidget> placed;

  /// For all else, such as the folders or the facts about days. What is read here
  /// has to be listened to in widget_sync.dart.
  final T Function<T>(ProviderListenable<T> provider) read;

  /// All that is chosen in widgets of this kind, each once.
  Set<String> get chosen =>
      <String>{for (final PlacedWidget widget in placed) ...widget.choice};

  /// Whether one of them moves on by itself.
  bool get hasAutomatic =>
      placed.any((PlacedWidget widget) => widget.choice.isEmpty);
}

/// `2026-12-30`.
String widgetDay(DateTime day) => day.toIso8601String().substring(0, 10);

/// What a widget shows from each of [days] on, up to and with [end]. An entry
/// holds until the next, so a day on which nothing changes can be left out.
/// After [end], the widget asks to open the app.
WidgetBoard boardOfDays(Map<DateTime, Map<String, Object?>> days,
        {required DateTime end}) =>
    <String, Object?>{
      'days': <String, Object?>{
        for (final DateTime day in days.keys.toList()..sort())
          widgetDay(day): days[day],
      },
      'end': widgetDay(end),
    };

/// A board for each choice. Android tells the user that a choice is gone if it is
/// missing here.
WidgetBoard boardOfChoices(Map<String, WidgetBoard> boards) =>
    <String, Object?>{'of': boards};

/// All boards for the widgets on the home screen, by the names of their kinds.
/// Null for one keeps what Android has, and it deletes those that are missing.
Map<String, WidgetBoard?> widgetBoards(
  Iterable<WidgetKind> kinds, {
  required List<PlacedWidget> placed,
  required WidgetInput Function(List<PlacedWidget> placed) input,
}) {
  final Map<String, WidgetBoard?> boards = <String, WidgetBoard?>{};
  for (final WidgetKind kind in kinds) {
    final WidgetBoard? Function(WidgetInput)? board = kind.board;
    final List<PlacedWidget> own = <PlacedWidget>[
      for (final PlacedWidget widget in placed)
        if (widget.kind == kind.name) widget,
    ];
    if (!kind.isReady || board == null || own.isEmpty && !kind.isAlwaysSent) {
      continue;
    }
    try {
      boards[kind.name] = board(input(own));
    } catch (e, stack) {
      // One that fails must not hold up the others, nor the habits.
      debugPrint('The widget ${kind.name} failed: $e\n$stack');
      boards[kind.name] = null;
    }
  }
  return boards;
}
