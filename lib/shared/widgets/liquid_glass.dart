import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';


class LiquidGlassContainer extends ConsumerWidget {
  final Widget child;
  final double borderRadius;
  final double opacity;
  final Color? color;

  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 24.0,
    this.opacity = 0.06, // Clean, subtle look
    this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // The app's own setting, which can differ from the phone's.
    final isDark = theme.brightness == Brightness.dark;

    // Static, clean colors without expensive gradients or animations
    final effectiveOpacity = isDark ? opacity * 1.5 : opacity;
    final surfaceColor = color ?? (isDark ? Colors.black : Colors.white);
    final borderColor = (color ?? theme.colorScheme.primary)
        .withValues(alpha: isDark ? 0.15 : 0.1);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      // No BackdropFilter: these cards sit on a plain background, where a blur
      // is invisible but still costs an extra render pass per card and frame.
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          color: surfaceColor.withValues(alpha: effectiveOpacity),
          border: Border.all(
            color: borderColor,
            width: 1.0,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// The main button of a screen, always in the same comfortable size.
class AdaptiveButton extends StatelessWidget {
  final VoidCallback onPressed;
  final Widget child;
  final bool primary;

  const AdaptiveButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.primary = true,
  });

  @override
  Widget build(BuildContext context) {
    void press() {
      HapticFeedback.selectionClick();
      onPressed();
    }

    return primary
        ? FilledButton(onPressed: press, child: child)
        : OutlinedButton(onPressed: press, child: child);
  }
}
