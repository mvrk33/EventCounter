import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../looks/look_views.dart';
import '../looks/pages/look_parts.dart';
import '../looks/views/quiet_parts.dart';
import '../special/widgets/special_parts.dart';
import 'home_screen.dart';
import 'widget_kind.dart';
import 'widget_kinds.dart';

/// All widgets for the home screen, each with a button that adds it.
class WidgetsPage extends ConsumerWidget {
  const WidgetsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Until Android has answered, nothing jumps.
    final bool canAdd = ref.watch(canAddWidgetsProvider).valueOrNull ?? true;
    return SpecialPage(
      title: 'Widgets',
      slivers: <Widget>[
        if (!canAdd) specialSliver(const _AddThemYourself()),
        SliverToBoxAdapter(
          child: LookCard(
            indent: _WidgetRow.textStart,
            children: <Widget>[
              for (final WidgetKind kind in <WidgetKind>[
                ...widgetKinds.where((WidgetKind kind) => kind.isReady),
                ...olderWidgets,
              ])
                _WidgetRow(
                  kind,
                  onAdd: canAdd ? () => _add(context, ref, kind) : null,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _add(
      BuildContext context, WidgetRef ref, WidgetKind kind) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // Android asks where to put it.
    if (await ref.read(homeScreenProvider).add(kind.name)) return;
    messenger.showSnackBar(const SnackBar(content: Text(_howTo)));
  }

  static const String _howTo =
      'Hold a free place on your home screen, tap Widgets, and look for Event '
      'Counter.';
}

/// For home screens that do not let apps add anything.
class _AddThemYourself extends StatelessWidget {
  const _AddThemYourself();

  @override
  Widget build(BuildContext context) => const SpecialCard(
        child: SpecialRow(
          lead: FluentPicture('mobile_phone', 40),
          title: 'Add them on the home screen',
          text: WidgetsPage._howTo,
        ),
      );
}

class _WidgetRow extends StatelessWidget {
  const _WidgetRow(this.kind, {required this.onAdd});

  final WidgetKind kind;
  final VoidCallback? onAdd;

  static const double _side = 12;
  static const double _tile = 46;
  static const double _gap = 12;

  /// Where the words begin.
  static const double textStart = _side + _tile + _gap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color color = lookColour(context, kind.color);
    final Widget words = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(kind.title,
              textScaler: quietScaler(context, 16, 30),
              style: quietText(context, 16,
                  weight: FontWeight.w600, height: 1.3)),
          Text(kind.text,
              style: quietText(context, 14, height: 1.3, color: style.dim)),
        ],
      ),
    );
    final Color ground =
        Color.lerp(style.card, style.accent, style.isDark ? 0.3 : 0.16)!;
    final Widget? add = onAdd == null
        ? null
        : FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ground,
              foregroundColor: readableOn(ground, style.ink, contrast: 4.5),
              elevation: 0,
              // It looks lower than the 48 that can be tapped.
              minimumSize: const Size(72, 38),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              textStyle: quietText(context, 15, weight: FontWeight.w600),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            onPressed: onAdd,
            child: Text('Add', semanticsLabel: 'Add: ${kind.title}'),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 9),
      child: Row(
        children: <Widget>[
          Container(
            width: _tile,
            height: _tile,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Color.lerp(style.card, color, style.isDark ? 0.3 : 0.15),
              borderRadius: BorderRadius.circular(_tile / 3),
            ),
            child: FluentPicture(kind.picture, 30),
          ),
          const SizedBox(width: _gap),
          Expanded(
            // With large text the button stands below the words.
            child: isTight(context) && add != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[words, add])
                : words,
          ),
          if (add != null && !isTight(context)) ...<Widget>[
            const SizedBox(width: 8),
            add,
          ],
        ],
      ),
    );
  }
}
