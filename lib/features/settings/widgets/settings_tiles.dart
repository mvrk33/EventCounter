import 'package:material_ui/material_ui.dart';

import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';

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
    final BorderRadius corners = BorderRadius.circular(style.cardRadius);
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
                decoration: style.floatingBox,
                child: Padding(
                  // The outline stays visible around a row that is tapped.
                  padding: EdgeInsets.all(style.edge.width),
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
    this.emoji,
    this.leading,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.leavesApp = false,
  })  : isOn = null,
        onChanged = null;

  /// With a switch.
  const SettingsTile.toggle({
    super.key,
    required this.emoji,
    required this.title,
    this.subtitle,
    required bool this.isOn,
    required ValueChanged<bool> this.onChanged,
  })  : leading = null,
        value = null,
        onTap = null,
        leavesApp = false;

  final String? emoji;

  /// Instead of [emoji].
  final Widget? leading;
  final String title;
  final String? subtitle;

  /// How it is set, in a word or two.
  final String? value;

  /// Null if there is nothing to do at the moment.
  final VoidCallback? onTap;

  /// Whether a tap opens the browser.
  final bool leavesApp;
  final bool? isOn;
  final ValueChanged<bool>? onChanged;

  static const double side = 16;
  static const double _picture = 32;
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
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: side, vertical: 9),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: _picture,
                      child: Center(
                        child: leading ??
                            ExcludeSemantics(
                              child: Text(emoji!,
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(
                                      fontSize: 24, height: 1.2)),
                            ),
                      ),
                    ),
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
                    ] else if (onTap != null) ...<Widget>[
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
