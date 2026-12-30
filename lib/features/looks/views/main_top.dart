import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../look_views.dart';
import '../pages/event_tools.dart';
import '../pages/look_parts.dart';
import 'quiet_parts.dart';

/// The top of the first tab: its two titles, the search and the menu, on the
/// ground of the large picture.
class MainTop extends StatelessWidget {
  const MainTop({
    super.key,
    required this.isDiscover,
    required this.hasNews,
    required this.side,
    required this.actions,
    required this.hasSearch,
    required this.hasMenu,
    required this.ground,
    required this.ink,
    required this.button,
    required this.onButton,
  });

  final bool isDiscover;

  /// Whether a dot says that there is something new to discover.
  final bool hasNews;
  final EdgeInsets side;
  final LookActions actions;

  /// Not while there is nothing to search, and nothing to order.
  final bool hasSearch;
  final bool hasMenu;

  /// What is behind it, which something else draws.
  final Color ground;
  final Color ink;

  /// Of the round buttons, and of the signs on them.
  final Color button;
  final Color onButton;

  /// Without the status bar.
  static const double height = 52;

  static double heightOf(BuildContext context) =>
      MediaQuery.paddingOf(context).top + height;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(ground),
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            height: heightOf(context),
            // The signs end where the cards do.
            padding: EdgeInsets.fromLTRB(side.left - _Titles.gap / 2,
                MediaQuery.paddingOf(context).top, side.right - 13, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _Titles(
                    isDiscover: isDiscover,
                    hasNews: hasNews,
                    onDiscover: actions.showDiscover,
                    ink: ink,
                    dim: readableOn(ground, Color.lerp(ink, ground, 0.18)!,
                        contrast: 4.5),
                    dot: readableOn(ground, const Color(0xFFFFC93C)),
                  ),
                ),
                if (hasSearch)
                  RoundGround(
                    color: button,
                    child: IconButton(
                      tooltip: 'Search',
                      icon: const Icon(Icons.search_rounded),
                      color: onButton,
                      onPressed: actions.search,
                    ),
                  ),
                if (hasMenu)
                  RoundGround(
                    color: button,
                    child: EventMenuButton(
                        onNewFolder: actions.addFolder, color: onButton),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// Two large words beside each other, the chosen one in full ink.
class _Titles extends StatelessWidget {
  const _Titles({
    required this.isDiscover,
    required this.hasNews,
    required this.onDiscover,
    required this.ink,
    required this.dim,
    required this.dot,
  });

  final bool isDiscover;
  final bool hasNews;
  final ValueChanged<bool> onDiscover;
  final Color ink;
  final Color dim;
  final Color dot;

  /// Between the words; half of it belongs to each of them.
  static const double gap = 16;
  static const double _size = 26.5;
  static const double _dotSize = 8;

  /// Between the word and the dot.
  static const double _dotSpace = 2;

  TextStyle _style(BuildContext context, double size, bool isChosen) =>
      quietText(context, size,
          weight: FontWeight.w700,
          height: 1.2,
          letterSpacing: -0.01 * size,
          color: isChosen ? ink : dim);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, BoxConstraints box) {
          final TextScaler scaler = quietScaler(context, _size, 32);
          double words = 0;
          for (final String word in const <String>['Events', 'Discover']) {
            final TextPainter painter = TextPainter(
              text: TextSpan(text: word, style: _style(context, _size, true)),
              textScaler: scaler,
              textDirection: Directionality.of(context),
            )..layout();
            words += painter.width;
            painter.dispose();
          }
          // The place of the dot is kept, so that nothing moves without it.
          const double other = 2 * gap + _dotSpace + _dotSize;
          final double size =
              _size * math.min(1, (box.maxWidth - other - 1) / words);
          return Row(
            children: <Widget>[
              _title(context, 'Events', false, size, scaler),
              _title(context, 'Discover', true, size, scaler),
            ],
          );
        },
      );

  Widget _title(BuildContext context, String word, bool opensDiscover,
      double size, TextScaler scaler) {
    final bool isChosen = opensDiscover == isDiscover;
    final bool isNew = opensDiscover && hasNews;
    return Semantics(
      container: true,
      button: true,
      selected: isChosen,
      label: isNew ? '$word, new' : word,
      excludeSemantics: true,
      onTap: () => onDiscover(opensDiscover),
      child: InkWell(
        onTap: () => onDiscover(opensDiscover),
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: gap / 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  height: 48,
                  child: Center(
                    widthFactor: 1,
                    child: Text(word,
                        maxLines: 1,
                        softWrap: false,
                        textScaler: scaler,
                        style: _style(context, size, isChosen)),
                  ),
                ),
                if (isNew)
                  Container(
                    width: _dotSize,
                    height: _dotSize,
                    margin: const EdgeInsets.only(left: _dotSpace, top: 9),
                    decoration:
                        BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
