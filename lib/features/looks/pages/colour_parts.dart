import 'package:material_ui/material_ui.dart';

import '../look_views.dart';
import 'look_parts.dart';

/// Colours to choose from, in as many even columns as their names have room
/// for.
class SwatchGrid extends StatelessWidget {
  const SwatchGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints size) {
          final double wanted = 68 * textScaleOf(context);
          final int columns = (size.maxWidth / wanted).floor().clamp(2, 5);
          return Wrap(
            children: <Widget>[
              for (final Widget child in children)
                SizedBox(width: size.maxWidth / columns - 0.01, child: child),
            ],
          );
        },
      );
}

/// One colour to choose, with its name below. The name says the same as the
/// colour, and the check says which one is chosen.
class ColourSwatch extends StatelessWidget {
  const ColourSwatch({
    super.key,
    required this.name,
    this.accent,
    this.page,
    required this.isChosen,
    required this.onTap,
  });

  final String name;

  /// Shows the accent of this one, as a dot.
  final LookStyle? accent;

  /// Shows the page of this one, with a card on it. Without either, it is there
  /// to make a colour.
  final LookStyle? page;
  final bool isChosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    // The ring around the chosen one stands a little away from it.
    const double ring = 5;
    const double size = 42;
    final Color check =
        accent?.onButton ?? accent?.onAccent ?? page?.ink ?? style.ink;
    final Widget mark = Icon(
      isChosen ? Icons.check_rounded : Icons.add_rounded,
      size: 22,
      color: check,
    );
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: isChosen,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(ring - 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 2,
                      color: isChosen ? style.ink : Colors.transparent,
                    ),
                  ),
                  child: Container(
                    width: size,
                    height: size,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent?.button ??
                          accent?.accent ??
                          page?.ground ??
                          style.soft,
                    ),
                    foregroundDecoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: style.line, width: 1.5),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        if (page case final LookStyle page)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              height: size / 2,
                              decoration: BoxDecoration(
                                color: page.soft,
                                border:
                                    Border(top: BorderSide(color: page.line)),
                              ),
                            ),
                          ),
                        if (isChosen || (accent == null && page == null)) mark,
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: style.body(
                    textStyle: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      color: isChosen ? style.ink : style.dim,
                      fontWeight: isChosen ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of a few words, beside each other or, if they are too long for that,
/// below each other.
class WordChoice<T> extends StatelessWidget {
  const WordChoice({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChanged,
  });

  final List<(T, String)> choices;
  final T chosen;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final List<Widget> buttons = <Widget>[
      for (final (T value, String word) in choices)
        Semantics(
          button: true,
          inMutuallyExclusiveGroup: true,
          checked: value == chosen,
          child: Material(
            color: value == chosen ? style.accent : style.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(style.buttonRadius),
              side: value == chosen
                  ? style.edge.copyWith(color: style.accent)
                  : style.edge,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(value),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  heightFactor: 1,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Text(
                      word,
                      textAlign: TextAlign.center,
                      style: style.body(
                        textStyle: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: value == chosen ? style.onAccent : style.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
    return isTight(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: buttons,
          )
        : Row(
            spacing: 8,
            children: <Widget>[
              for (final Widget button in buttons) Expanded(child: button),
            ],
          );
  }
}
