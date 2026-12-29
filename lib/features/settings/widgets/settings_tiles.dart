import 'package:material_ui/material_ui.dart';

import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';

/// One of the pictures in assets/pictures, which look the same on every phone.
class SettingsPicture extends StatelessWidget {
  const SettingsPicture(this.name, {super.key, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/pictures/$name.webp',
        width: size,
        height: size,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
      );
}

/// A white card with a soft shadow by day, and an outline where a shadow would
/// not be seen.
BoxDecoration settingsBox(BuildContext context) {
  final LookStyle style = LookStyle.of(context);
  final bool isDark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: style.card,
    borderRadius: BorderRadius.circular(_radiusOf(style)),
    border: isDark ? Border.fromBorderSide(style.edge) : null,
    boxShadow: isDark
        ? null
        : <BoxShadow>[
            BoxShadow(
              color: style.ink.withValues(alpha: 0.09),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
  );
}

BorderRadius settingsCorners(LookStyle style) =>
    BorderRadius.circular(_radiusOf(style));

/// Of a card in the accent: those of a button, which can be read in every look
/// and accent.
({Color ground, Color ink}) settingsCardColours(BuildContext context) {
  final ColorScheme colors = Theme.of(context).colorScheme;
  final ButtonStyle? button = Theme.of(context).filledButtonTheme.style;
  return (
    ground:
        button?.backgroundColor?.resolve(<WidgetState>{}) ?? colors.primary,
    ink: button?.foregroundColor?.resolve(<WidgetState>{}) ?? colors.onPrimary,
  );
}

double _radiusOf(LookStyle style) => style.cardRadius.clamp(16, 24).toDouble();

/// The first thing on the page: whether everything would be safe if the phone
/// was lost.
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.picture,
    required this.title,
    required this.subtitle,
    required this.isDone,
    required this.onTap,
  });

  final String picture;
  final String title;
  final String subtitle;

  /// With a tick instead of an arrow.
  final bool isDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final (:Color ground, :Color ink) = settingsCardColours(context);
    final BorderRadius corners = settingsCorners(style);
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: MergeSemantics(
          child: Semantics(
            button: true,
            child: Material(
              color: ground,
              borderRadius: corners,
              child: InkWell(
                onTap: onTap,
                borderRadius: corners,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                  child: Row(
                    children: <Widget>[
                      SettingsPicture(picture, size: 44),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(title,
                                style: style.body(
                                    textStyle: TextStyle(
                                        fontSize: 18,
                                        height: 1.3,
                                        fontWeight: FontWeight.w700,
                                        color: ink))),
                            Text(subtitle,
                                style: style.body(
                                    textStyle: TextStyle(
                                        fontSize: 14,
                                        height: 1.3,
                                        color: ink))),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                          isDone
                              ? Icons.check_circle_rounded
                              : Icons.chevron_right_rounded,
                          size: 24,
                          color: ink),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A large tile for a page that is opened often.
class SettingsShortcut {
  const SettingsShortcut({
    required this.picture,
    required this.label,
    this.spoken,
    required this.onTap,
  });

  final String picture;
  final String label;

  /// For screen readers, if it says more.
  final String? spoken;
  final VoidCallback onTap;
}

/// Three tiles side by side, or below each other with large text.
class SettingsShortcuts extends StatelessWidget {
  const SettingsShortcuts({super.key, required this.children});

  final List<SettingsShortcut> children;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    // Sooner than elsewhere, as a name must not be broken in its tile.
    final bool isBelow =
        MediaQuery.sizeOf(context).width < 300 * textScaleOf(context);
    Widget tile(SettingsShortcut item) {
      final Widget name = Text(item.label,
          textAlign: isBelow ? TextAlign.start : TextAlign.center,
          style: style.body(
              textStyle: TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: style.ink)));
      return Semantics(
        container: true,
        button: true,
        label: item.spoken ?? item.label,
        excludeSemantics: true,
        onTap: item.onTap,
        child: DecoratedBox(
          decoration: settingsBox(context),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: item.onTap,
              borderRadius: BorderRadius.circular(_radiusOf(style)),
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: isBelow ? 8 : 4, vertical: 14),
                child: isBelow
                    ? Row(children: <Widget>[
                        const SizedBox(width: 8),
                        SettingsPicture(item.picture, size: 36),
                        const SizedBox(width: 14),
                        Expanded(child: name),
                      ])
                    : Column(children: <Widget>[
                        SettingsPicture(item.picture, size: 40),
                        const SizedBox(height: 8),
                        name,
                      ]),
              ),
            ),
          ),
        ),
      );
    }

    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
        child: isBelow
            ? Column(
                spacing: 10,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children.map(tile).toList())
            : Row(
                spacing: 10,
                children: <Widget>[
                  for (final SettingsShortcut item in children)
                    Expanded(child: tile(item)),
                ]),
      ),
    );
  }
}

/// Settings that belong together, on one card with lines between them. The card
/// is that of the look, also in a look whose pages have no cards.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});

  /// Null for a single row that says it all.
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final BorderRadius corners = BorderRadius.circular(_radiusOf(style));
    return LookWidth(
      // Or a screen reader would read loose words of one part with another.
      child: Semantics(
        container: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (title case final String title)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Semantics(
                    header: true,
                    child: Text(title,
                        style: style.body(
                            textStyle: TextStyle(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: style.dim))),
                  ),
                ),
              DecoratedBox(
                decoration: settingsBox(context),
                child: Padding(
                  // The outline stays visible around a row that is tapped.
                  padding: EdgeInsets.all(
                      Theme.of(context).brightness == Brightness.dark
                          ? style.edge.width
                          : 0),
                  child: ClipRRect(
                    borderRadius: corners,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final (int i, Widget child) in children.indexed)
                          ...<Widget>[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                indent: SettingsTile.textStart,
                                endIndent: SettingsTile.side,
                                color: style.line,
                              ),
                            child,
                          ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One setting: a small picture, what it is, how it is set, and an arrow or a
/// switch. All of it can be tapped.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.picture,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.leavesApp = false,
    this.hasArrow = true,
  })  : isOn = null,
        onChanged = null;

  /// With a switch.
  const SettingsTile.toggle({
    super.key,
    required this.picture,
    required this.title,
    this.subtitle,
    required bool this.isOn,
    required ValueChanged<bool> this.onChanged,
  })  : value = null,
        onTap = null,
        leavesApp = false,
        hasArrow = false;

  /// See [SettingsPicture].
  final String picture;
  final String title;
  final String? subtitle;

  /// How it is set, in a word or two.
  final String? value;

  /// Null if there is nothing to do at the moment.
  final VoidCallback? onTap;

  /// Whether a tap opens the browser.
  final bool leavesApp;

  /// False if a tap does something here and opens nothing.
  final bool hasArrow;
  final bool? isOn;
  final ValueChanged<bool>? onChanged;

  static const double side = 16;
  static const double _picture = 28;
  static const double _gap = 14;

  /// Where the words begin.
  static const double textStart = side + _picture + _gap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool? isOn = this.isOn;
    // With large text the value or the switch stands below the words.
    final bool isBelow =
        (value != null || isOn != null) && isTight(context);
    Widget toggle() => Switch(value: isOn!, onChanged: onChanged);
    final TextStyle quiet = style.body(
        textStyle: TextStyle(fontSize: 14, height: 1.3, color: style.dim));
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title,
            // Larger, long words would be broken on a small phone.
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.85),
            style: style.body(
                textStyle: TextStyle(
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: style.ink))),
        if (subtitle case final String subtitle) Text(subtitle, style: quiet),
        if (isBelow) value == null ? toggle() : Text(value!, style: quiet),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: isOn == null ? onTap : () => onChanged!(!isOn),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: side, vertical: 9),
                child: Row(
                  children: <Widget>[
                    SettingsPicture(picture, size: _picture),
                    const SizedBox(width: _gap),
                    Expanded(child: words),
                    if (value != null && !isBelow) ...<Widget>[
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 130),
                        child: Text(value!,
                            textAlign: TextAlign.end,
                            style: quiet.copyWith(fontSize: 15)),
                      ),
                    ],
                    if (isOn != null && !isBelow) ...<Widget>[
                      const SizedBox(width: 10),
                      toggle(),
                    ] else if (onTap != null && hasArrow) ...<Widget>[
                      const SizedBox(width: 6),
                      Icon(
                          leavesApp
                              ? Icons.arrow_outward_rounded
                              : Icons.chevron_right_rounded,
                          size: leavesApp ? 18 : 22,
                          color: style.dim),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
