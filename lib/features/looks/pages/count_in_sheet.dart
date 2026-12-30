import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/utils/milestones.dart';
import '../look_board.dart';
import '../look_views.dart';

/// Four choices side by side: days, months, years or exact.
class CountInPicker extends StatelessWidget {
  const CountInPicker(
      {super.key, required this.chosen, required this.onChosen});

  final CountIn chosen;
  final ValueChanged<CountIn> onChosen;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Widget row = Row(
      children: <Widget>[
        for (final CountIn countIn in CountIn.values)
          Expanded(child: _part(style, countIn)),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: style.isDark
            ? style.soft
            : Color.lerp(style.ground, style.ink, 0.07),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Material(type: MaterialType.transparency, child: row),
    );
  }

  Widget _part(LookStyle style, CountIn countIn) {
    final bool isChosen = countIn == chosen;
    return Semantics(
      container: true,
      button: true,
      selected: isChosen,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        onTap: () => onChosen(countIn),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: !isChosen
                  ? null
                  : style.isDark
                      ? Color.lerp(style.soft, style.ink, 0.2)
                      : style.card,
              borderRadius: BorderRadius.circular(21),
            ),
            // All four stay beside each other with large text too.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(countIn.label,
                  softWrap: false,
                  style: style.body(
                      textStyle: TextStyle(
                          fontSize: 15,
                          height: 1.3,
                          fontWeight:
                              isChosen ? FontWeight.w700 : FontWeight.w500,
                          color: isChosen
                              ? style.ink
                              : readableOn(
                                  Color.lerp(style.ground, style.ink, 0.07)!,
                                  style.dim,
                                  contrast: 4.5)))),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks how to count: for all events, or only for the one with [eventId].
Future<void> showCountInSheet(BuildContext context, {String? eventId}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Consumer(
            builder: (BuildContext context, WidgetRef ref, _) {
              final CountIn all = ref.watch(countInProvider);
              final Map<String, CountIn> own = ref.watch(countInOfProvider);
              final CountIn chosen = eventId == null
                  ? all
                  : own[eventId] ?? own[savedEventId(eventId)] ?? all;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                        eventId == null ? 'Count all events in' : 'Count in',
                        style: Theme.of(context).textTheme.titleLarge),
                  ),
                  CountInPicker(
                    chosen: chosen,
                    onChosen: (CountIn countIn) => eventId == null
                        ? setCountIn(ref, countIn)
                        : setCountInOf(ref, eventId, countIn),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
