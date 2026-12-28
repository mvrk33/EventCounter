import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'look_views.dart';
import 'pages/look_parts.dart';

/// The looks as small pictures, changed with one tap.
class LookPicker extends ConsumerWidget {
  const LookPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLook current = ref.watch(lookProvider);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;
    final LookStyle? style = LookStyle.maybeOf(context);
    // Large words need more room than the picture above them.
    final double width = 110 * textScaleOf(context).clamp(1, 1.5);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Up to the edge of the screen, if there is no card around it.
      clipBehavior: style?.box == null ? Clip.hardEdge : Clip.none,
      padding: style == null
          ? const EdgeInsets.fromLTRB(20, 14, 4, 14)
          : const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final AppLook look in AppLook.values)
            Semantics(
              button: true,
              selected: look == current,
              label: '${look.title}. ${look.description}',
              excludeSemantics: true,
              onTap: () => setLook(ref, look),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setLook(ref, look),
                child: SizedBox(
                  width: width + 14,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 14, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 110,
                          height: 176,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: look == current
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                                width: look == current ? 3 : 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: MediaQuery.withNoTextScaling(
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: 110,
                                    height: 176,
                                    // A picture may be a little taller than its frame.
                                    child: OverflowBox(
                                      alignment: Alignment.topCenter,
                                      minHeight: 176,
                                      maxHeight: double.infinity,
                                      child: look.views?.thumbnail(context) ??
                                          const _ClassicThumbnail(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: <Widget>[
                            if (look == current) ...<Widget>[
                              Icon(Icons.check_circle_rounded,
                                  size: 16, color: scheme.primary),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(look.title,
                                  style: text.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                        Text(look.description,
                            style: text.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ClassicThumbnail extends StatelessWidget {
  const _ClassicThumbnail();

  @override
  Widget build(BuildContext context) {
    Widget box(double height, int color, {double width = double.infinity}) =>
        Container(
          width: width,
          height: height,
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
              color: Color(color), borderRadius: BorderRadius.circular(8)),
        );
    return ColoredBox(
      color: const Color(0xFFF3F4FB),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Sunday',
                style: lookFont(
                    LookFontFamily.plusJakartaSans,
                    const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF515B92)))),
            const SizedBox(height: 4),
            Row(children: <Widget>[
              for (int i = 0; i < 3; i++) ...<Widget>[
                Expanded(child: box(24, 0xFFE0E1F3)),
                if (i < 2) const SizedBox(width: 5),
              ],
            ]),
            box(44, 0xFFD9DAF8),
            for (final int color in <int>[0xFF3FA79C, 0xFFEC4F85])
              Row(children: <Widget>[
                Expanded(child: box(20, 0xFFFFFFFF)),
                const SizedBox(width: 5),
                box(20, color, width: 20),
              ]),
          ],
        ),
      ),
    );
  }
}
