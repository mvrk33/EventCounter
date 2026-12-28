import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../look_views.dart';

/// How much larger than usual small text is: Android enlarges large text less.
double textScaleOf(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) / 14;

/// Whether two texts side by side would leave too little room for the words.
bool isTight(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 250 * textScaleOf(context);

/// Dark or light icons in the status bar, whichever can be seen on [color].
SystemUiOverlayStyle barStyleOn(Color color) =>
    ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

/// Makes what stands side by side in [child] as high as the highest of it.
///
/// The fonts of a look come a moment after its first frame. Flutter measures
/// again then, but still with the old letters, so that names would be cut or
/// have an empty line below them. Here everything is built anew instead.
class EvenHeight extends StatefulWidget {
  const EvenHeight({super.key, required this.child});

  final Widget child;

  @override
  State<EvenHeight> createState() => _EvenHeightState();
}

class _EvenHeightState extends State<EvenHeight> {
  int _fonts = 0;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_onFonts);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onFonts);
    super.dispose();
  }

  void _onFonts() => setState(() => _fonts++);

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
      child: KeyedSubtree(key: ValueKey<int>(_fonts), child: widget.child));
}

/// Keeps a part of a page in the middle of a tablet, in a look without cards:
/// its lines would go from one side to the other.
class LookWidth extends StatelessWidget {
  const LookWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LookStyle.of(context).box == null
      ? child
      : Center(
          heightFactor: 1,
          child: ConstrainedBox(
            // 640 between the spaces at the sides.
            constraints: const BoxConstraints(maxWidth: 680),
            child: SizedBox(width: double.infinity, child: child),
          ),
        );
}

/// Covers what scrolls below the status bar with [LookViews.barColor], if the
/// look has one.
class StatusBarStrip extends StatelessWidget {
  const StatusBarStrip({super.key, required this.color, required this.child});

  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          child,
          if (color case final Color color)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: ColoredBox(color: color),
            ),
        ],
      );
}

/// Something to know, as one quiet line that can be closed.
class LookNotice extends StatelessWidget {
  const LookNotice({
    super.key,
    this.icon,
    this.emoji,
    required this.title,
    this.text,
    this.closeLabel = 'Close',
    this.onTap,
    required this.onClose,
  });

  final IconData? icon;

  /// Instead of [icon].
  final String? emoji;
  final String title;

  /// What a tap is for.
  final String? text;
  final String closeLabel;
  final VoidCallback? onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    TextStyle words(Color color, FontWeight weight) => style.body(
        textStyle: TextStyle(
            fontSize: 14, height: 1.3, color: color, fontWeight: weight));
    final double side = style.sideSpace ?? 18;
    return Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            container: true,
            button: onTap != null,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side, 4, 8, 4),
                    child: Row(
                      spacing: 10,
                      children: <Widget>[
                        ExcludeSemantics(
                          child: emoji == null
                              ? Icon(icon, size: 19, color: style.dim)
                              : Text(emoji!,
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(
                                      fontSize: 17, height: 1.2)),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            children: <Widget>[
                              Text(title,
                                  style: words(style.ink, FontWeight.w500)),
                              if (text case final String text)
                                Text(text,
                                    style: words(style.dim, FontWeight.w400)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: closeLabel,
          icon: const Icon(Icons.close_rounded, size: 20),
          color: style.dim,
          onPressed: onClose,
        ),
        // The cross ends where the page does.
        SizedBox(width: math.max(0, side - 14)),
      ],
    );
  }
}

/// Gives the list tiles below it the texts of the look. Only for what the look
/// itself has not styled in its theme.
class LookTiles extends StatelessWidget {
  const LookTiles({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return ListTileTheme.merge(
      titleTextStyle: style.body(
          textStyle: TextStyle(
              fontSize: 16,
              height: 1.3,
              fontWeight: FontWeight.w500,
              color: style.ink)),
      subtitleTextStyle: style.body(
          textStyle: TextStyle(fontSize: 14, height: 1.3, color: style.dim)),
      child: child,
    );
  }
}

/// The settings or the reminders in the style of the look, as a tab or as a
/// page of its own.
class LookSettingsPage extends ConsumerWidget {
  const LookSettingsPage({
    super.key,
    required this.page,
    required this.title,
    required this.subtitle,
    this.isOff = false,
    required this.children,
  });

  final LookPage page;
  final String title;
  final String subtitle;

  /// See [LookViews.pageHeader].
  final bool isOff;
  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookViews views = ref.watch(lookViewsProvider);
    final LookStyle style = LookStyle.of(context);
    // Not whether it can be closed: that also counts pages on top of this one.
    final bool isTab = ModalRoute.of(context)?.isFirst ?? true;
    final Widget? header = views.pageHeader(
      context,
      page,
      title: title,
      subtitle: subtitle,
      back: isTab ? null : const BackButton(),
      isOff: isOff,
    );
    final Color? barColor = views.barColor(context);
    final Widget body = CustomScrollView(
      // Stays where it is when the look changes.
      key: PageStorageKey<String>(page.name),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: header ??
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(title,
                          style: Theme.of(context).textTheme.headlineMedium),
                    ),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: style.body(
                            textStyle: TextStyle(
                                fontSize: 15, height: 1.3, color: style.dim))),
                  ],
                ),
              ),
        ),
        SliverSafeArea(
          top: false,
          bottom: false,
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
    final Widget scaffold = Scaffold(
      // The colour of a tab is that of the main screen.
      backgroundColor: isTab ? Colors.transparent : null,
      appBar: isTab || header != null ? null : AppBar(),
      body: header == null
          ? SafeArea(bottom: false, child: body)
          : StatusBarStrip(color: barColor, child: body),
    );
    return isTab || header == null
        ? scaffold
        : AnnotatedRegion<SystemUiOverlayStyle>(
            value: barStyleOn(barColor ?? style.ground),
            child: scaffold,
          );
  }
}

/// A setting: what it is, how it is set, and a button or switch for it. With
/// large text these stand below the words.
class LookRow extends StatelessWidget {
  const LookRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.titleStyle,
    this.subtitle,
    this.trailing = const <Widget>[],
    this.sign,
    this.isOff = false,
    this.onTap,
    this.onLongPress,
  });

  final IconData? icon;

  /// Instead of [icon].
  final Widget? leading;
  final String title;

  /// If not that of a setting.
  final TextStyle? titleStyle;
  final String? subtitle;

  /// Buttons and switches.
  final List<Widget> trailing;

  /// Says what a tap on the row does, or how it is set.
  final Icon? sign;

  /// Whether it cannot be changed at the moment.
  final bool isOff;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// The width of [icon] and the space behind it.
  static const double _indent = 22 + 12;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Widget? leading = this.leading ??
        (icon == null ? null : Icon(icon, size: 22, color: style.dim));
    final bool isBelow = trailing.isNotEmpty &&
        (isTight(context) ||
            (trailing.length > 1 && MediaQuery.sizeOf(context).width < 360));
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title,
            // Larger, long words would be broken on a small phone.
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.85),
            style: titleStyle ??
                style.body(
                    textStyle: TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w500,
                        color: style.ink))),
        if (subtitle case final String subtitle)
          Text(subtitle,
              style: style.body(
                  textStyle:
                      TextStyle(fontSize: 14, height: 1.3, color: style.dim))),
      ],
    );
    final Widget controls = Opacity(
      opacity: isOff ? 0.45 : 1,
      child: isBelow
          ? Padding(
              padding:
                  EdgeInsets.only(top: 8, left: leading == null ? 0 : _indent),
              child: Wrap(
                alignment: trailing.length > 1
                    ? WrapAlignment.spaceBetween
                    : WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: trailing,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: trailing,
            ),
    );
    final Widget row = Material(
      // Shows the taps, which a card would hide.
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  spacing: 12,
                  children: <Widget>[
                    if (leading != null) leading,
                    Expanded(
                        child:
                            Opacity(opacity: isOff ? 0.55 : 1, child: words)),
                    if (trailing.isNotEmpty && !isBelow) controls,
                    if (sign case final Icon sign)
                      IconTheme.merge(
                          data: IconThemeData(color: style.dim), child: sign),
                  ],
                ),
                if (isBelow) controls,
              ],
            ),
          ),
        ),
      ),
    );
    // One button or switch is named by the words beside it.
    if (trailing.length > 1) return row;
    return MergeSemantics(
      child: trailing.isEmpty && onTap != null
          ? Semantics(button: true, child: row)
          : row,
    );
  }
}

/// A button at the end of a [LookRow].
class LookRowButton extends StatelessWidget {
  const LookRowButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        disabledForegroundColor: style.ink.withValues(alpha: 0.55),
        disabledBackgroundColor: style.card,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        textStyle: style.body(
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
