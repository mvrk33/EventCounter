import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'folder_parts.dart';

/// Order, layout and a new folder in one menu, which leaves the rest of the page
/// to the events.
class EventMenuButton extends ConsumerWidget {
  const EventMenuButton({super.key, required this.onNewFolder, this.color});

  final VoidCallback onNewFolder;

  /// Of the icon and its dot, if not those of the look.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookStyle style = LookStyle.of(context);
    final EventSort sort = ref.watch(
        eventFiltersProvider.select((EventFilters filters) => filters.sort));
    final LookLayout layout = ref.watch(lookLayoutProvider);
    final bool inMonths = ref.watch(countsInMonthsProvider);
    // Another order than usual should not be forgotten.
    final bool isChanged = sort != EventSort.nearest;
    PopupMenuEntry<void> heading(String text) => PopupMenuItem<void>(
          enabled: false,
          height: 34,
          child: Text(text,
              style: style.body(
                  textStyle: TextStyle(fontSize: 13, color: style.dim))),
        );
    return PopupMenuButton<void>(
      tooltip: 'Order and view',
      icon: Badge(
        isLabelVisible: isChanged,
        backgroundColor: color ?? style.accent,
        child: Icon(Icons.filter_list_rounded,
            color: color ?? style.ink,
            semanticLabel: isChanged ? sort.label : null),
      ),
      itemBuilder: (_) => <PopupMenuEntry<void>>[
        heading('Order'),
        for (final EventSort option in EventSort.values)
          CheckedPopupMenuItem<void>(
            checked: option == sort,
            onTap: () => ref.read(eventFiltersProvider.notifier).update(
                (EventFilters filters) => filters.copyWith(sort: option)),
            child: Text(option.label),
          ),
        const PopupMenuDivider(),
        heading('Show as'),
        for (final LookLayout option in LookLayout.values)
          CheckedPopupMenuItem<void>(
            checked: option == layout,
            onTap: () => setLookLayout(ref, option),
            child: Text(option.label),
          ),
        const PopupMenuDivider(),
        heading('Count in'),
        for (final (String label, bool isMonths) in const <(String, bool)>[
          ('Days', false),
          ('Months and years', true),
        ])
          CheckedPopupMenuItem<void>(
            checked: isMonths == inMonths,
            onTap: () => setCountsInMonths(ref, isMonths),
            child: Text(label),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<void>(
          onTap: onNewFolder,
          // As the options above, with their ticks.
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            titleTextStyle: Theme.of(context)
                .popupMenuTheme
                .labelTextStyle
                ?.resolve(<WidgetState>{}),
            leading: Icon(Icons.create_new_folder_outlined, color: style.ink),
            title: const Text(newFolderLabel),
          ),
        ),
      ],
    );
  }
}

/// Switches between days, and months and years, for everything that is counted.
class CountUnitSwitch extends StatelessWidget {
  const CountUnitSwitch(
      {super.key, required this.inMonths, required this.onChanged});

  final bool inMonths;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => PillSwitch(
        isSecond: inMonths,
        onChanged: onChanged,
        first: ('Days', 'Count in days'),
        second: ('Months', 'Count in months and years'),
      );
}

/// Two choices on one tinted pill, the chosen one on a white one.
class PillSwitch extends StatelessWidget {
  const PillSwitch(
      {super.key,
      required this.first,
      required this.second,
      required this.isSecond,
      required this.onChanged,
      this.isWide = false});

  /// What is written, and what screen readers say.
  final (String, String) first;
  final (String, String) second;
  final bool isSecond;
  final ValueChanged<bool> onChanged;

  /// As wide as there is room, both halves the same.
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    Widget half((String, String) words, bool isLast) {
      final (String label, String spoken) = words;
      final bool selected = isLast == isSecond;
      final Widget button = Semantics(
        container: true,
        button: true,
        selected: selected,
        label: spoken,
        excludeSemantics: true,
        onTap: () => onChanged(isLast),
        child: InkWell(
          onTap: () => onChanged(isLast),
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: isWide ? null : 1,
              heightFactor: 1,
              child: Container(
                width: isWide ? double.infinity : null,
                alignment: isWide ? Alignment.center : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: !selected
                      ? null
                      : style.isDark
                          ? Color.lerp(style.soft, style.ink, 0.2)
                          : style.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(label,
                    style: style.body(
                        textStyle: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? style.ink : style.dim))),
              ),
            ),
          ),
        ),
      );
      return isWide ? Expanded(child: button) : button;
    }

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
          // Lower than what can be tapped.
          Positioned.fill(
            child: Center(
              child: FractionallySizedBox(
                heightFactor: 0.7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: style.isDark
                        ? style.soft
                        : Color.lerp(style.ground, style.ink, 0.06),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Row(
              mainAxisSize: isWide ? MainAxisSize.max : MainAxisSize.min,
              children: <Widget>[
                half(first, false),
                half(second, true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The categories in use, in one line of plain words that scrolls sideways.
class CategoryLine extends StatelessWidget {
  const CategoryLine({
    super.key,
    required this.categories,
    required this.chosen,
    required this.onChosen,
    required this.side,
    required this.color,
  });

  final List<String> categories;

  /// Null for all.
  final String? chosen;
  final ValueChanged<String?> onChosen;

  /// Left and right of the words, inside the part that scrolls.
  final double side;

  /// Of the chosen one.
  final Color color;

  /// Half of the space between two words.
  static const double _gap = 9;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        // Without its own key it would share the position of the page.
        key: const PageStorageKey<String>('categories'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: side - _gap),
        child: Row(
          children: <Widget>[
            for (final String? category in <String?>[null, ...categories])
              _word(context, category),
          ],
        ),
      );

  Widget _word(BuildContext context, String? category) {
    final LookStyle style = LookStyle.of(context);
    final bool selected = category == chosen;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => onChosen(category),
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _gap),
              // The first word begins where everything else does.
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  category ?? 'All',
                  style: style.body(
                      textStyle: TextStyle(
                          fontSize: 15,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? color : style.dim)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
