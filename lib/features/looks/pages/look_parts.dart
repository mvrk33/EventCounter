import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/fluent_picture.dart';
import '../look.dart';
import '../look_views.dart';

/// How much larger than usual small text is: Android enlarges large text less.
double textScaleOf(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) / 14;

/// Whether two texts side by side would leave too little room for the words.
bool isTight(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 250 * textScaleOf(context);

/// Whether the page of an event has room for two columns, each as wide as a
/// phone.
bool isWidePage(BuildContext context) =>
    MediaQuery.sizeOf(context).width >=
    760 * math.max(1, textScaleOf(context));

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

/// Keeps a part of a page in the middle of a tablet, where cards would go from
/// one side to the other.
class LookWidth extends StatelessWidget {
  const LookWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
          heightFactor: 1,
          child: ConstrainedBox(
            // 640 between the spaces at the sides.
            constraints: const BoxConstraints(maxWidth: 680),
            child: SizedBox(width: double.infinity, child: child),
          ),
        );
}

/// What belongs together on one card, with thin lines between.
class LookCard extends StatelessWidget {
  const LookCard({super.key, required this.children, this.indent = 16});

  /// Left and right of all cards.
  static const double side = 16;

  final List<Widget> children;

  /// Where the lines begin: below the words.
  final double indent;

  static Widget line(BuildContext context, double indent) => Divider(
      height: 1,
      thickness: 1,
      indent: indent,
      endIndent: side,
      color: LookStyle.of(context).line);

  @override
  Widget build(BuildContext context) => LookWidth(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: side),
          decoration: LookStyle.of(context).cardBox,
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (int i, Widget child) in children.indexed)
                ...<Widget>[if (i > 0) line(context, indent), child],
            ],
          )),
        ),
      );
}

/// The same for a long list: builds only the rows that are seen.
class LookCardList extends StatelessWidget {
  const LookCardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.indent = 16,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double indent;

  @override
  Widget build(BuildContext context) {
    if (itemCount == 0) return const SliverToBoxAdapter();
    final LookStyle style = LookStyle.of(context);
    final Radius round = Radius.circular(style.cardRadius);
    return SliverLayoutBuilder(
      builder: (_, SliverConstraints box) => SliverPadding(
        // As wide as [LookWidth].
        padding: EdgeInsets.symmetric(
            horizontal: math.max(
                LookCard.side, (box.crossAxisExtent - 680) / 2 + LookCard.side)),
        sliver: DecoratedSliver(
          decoration: style.cardBox,
          sliver: SliverList.builder(
            itemCount: itemCount,
            itemBuilder: (BuildContext context, int i) {
              final Widget row = itemBuilder(context, i);
              return KeyedSubtree(
                key: row.key,
                child: ClipRRect(
                  // A tap must not be seen outside of the corners.
                  borderRadius: BorderRadius.vertical(
                    top: i == 0 ? round : Radius.zero,
                    bottom: i == itemCount - 1 ? round : Radius.zero,
                  ),
                  child: i == 0
                      ? row
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            LookCard.line(context, indent),
                            row,
                          ],
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The one main thing of a page, on a coloured card with fine lines like those of
/// Spendlight. Words on it are white, so [color] must be dark enough for them.
class WaveCard extends StatelessWidget {
  const WaveCard({
    super.key,
    required this.color,
    this.onTap,
    this.radius = 28,
    this.margin = const EdgeInsets.fromLTRB(LookCard.side, 0, LookCard.side, 16),
    this.lines = Colors.white,
    this.hasShadow = true,
    required this.child,
  });

  final Color color;

  /// Not on another card.
  final bool hasShadow;
  final VoidCallback? onTap;
  final double radius;
  final EdgeInsets margin;

  /// What the lines and the light at the edge are drawn in, faintly.
  final Color lines;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final BorderRadius corners = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: <BoxShadow>[
            if (hasShadow && !LookStyle.of(context).isDark)
              BoxShadow(
                offset: const Offset(0, 8),
                blurRadius: 20,
                color: Color.lerp(color, Colors.black, 0.45)!
                    .withValues(alpha: 0.26),
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: corners,
          child: CustomPaint(
            painter: WavePainter(color, lines),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class WavePainter extends CustomPainter {
  const WavePainter(this.color, [this.lines = Colors.white]);

  final Color color;
  final Color lines;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    drawWaves(canvas, size, lines);
  }

  /// The lines alone, for another shape.
  static void drawWaves(Canvas canvas, Size size, [Color lines = Colors.white]) {
    final Paint line = Paint()
      ..color = lines.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final double w = size.width / 380;
    for (double y = -60; y < size.height + 60; y += 9) {
      canvas.drawPath(
          Path()
            ..moveTo(-20 * w, y + 60)
            ..cubicTo(80 * w, y + 10, 200 * w, y + 120, 400 * w, y + 30),
          line);
    }
  }

  @override
  bool shouldRepaint(WavePainter old) =>
      old.color != color || old.lines != lines;
}

/// A round white ground for a button at the top of a page.
class RoundGround extends StatelessWidget {
  const RoundGround(
      {super.key, required this.child, this.isOnPicture = false, this.color});

  final Widget child;

  /// If not that of the cards of the look.
  final Color? color;

  /// Over the picture of an event, where it lets that shine through.
  final bool isOnPicture;

  static const double size = 42;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    // Drawn smaller than the 48 that can be tapped.
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color ??
                (isOnPicture
                    ? style.card.withValues(alpha: style.isDark ? 0.5 : 0.8)
                    : style.card),
            shape: BoxShape.circle,
            border: style.isDark && !isOnPicture && color == null
                ? Border.all(color: style.line)
                : null,
            boxShadow:
                isOnPicture || color != null ? null : style.softShadow,
          ),
        ),
        child,
      ],
    );
  }
}

/// The top of a page that has no picture: the way back and the title in one
/// line, as in Spendlight.
class LookBar extends StatelessWidget implements PreferredSizeWidget {
  const LookBar({super.key, this.title, this.actions = const <Widget>[]});

  final String? title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return AppBar(
      toolbarHeight: 64,
      titleSpacing: 0,
      leadingWidth: 72,
      automaticallyImplyLeading: false,
      leading: Navigator.canPop(context)
          ? const Center(child: RoundGround(child: BackButton()))
          : null,
      title: title == null
          ? null
          : Text(title!,
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.4),
              style: style.heading(
                  textStyle: TextStyle(fontSize: 24, color: style.ink))),
      actions: <Widget>[
        for (final Widget action in actions) RoundGround(child: action),
        const SizedBox(width: 13),
      ],
    );
  }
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
                              : QuietEmoji(emoji!, size: 17),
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
    this.actions = const <Widget>[],
    this.isOff = false,
    required this.children,
  });

  final LookPage page;
  final String title;

  /// Empty for none.
  final String subtitle;

  /// Buttons at the top.
  final List<Widget> actions;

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
      actions: actions,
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
                    if (subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(subtitle,
                          style: style.body(
                              textStyle: TextStyle(
                                  fontSize: 15,
                                  height: 1.3,
                                  color: style.dim))),
                    ],
                    if (actions.isNotEmpty) Row(children: actions),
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
      appBar: isTab || header != null ? null : const LookBar(),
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
