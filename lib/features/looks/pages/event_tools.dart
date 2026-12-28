import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'folder_parts.dart';

/// The search, the order and the layout of the main screen.
class EventToolsBar extends ConsumerWidget {
  const EventToolsBar(
      {super.key, required this.onSearch, required this.onNewFolder});

  final VoidCallback onSearch;
  final VoidCallback onNewFolder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookStyle style = LookStyle.of(context);
    final EventSort sort = ref.watch(
        eventFiltersProvider.select((EventFilters filters) => filters.sort));
    final LookLayout layout = ref.watch(lookLayoutProvider);
    final BorderRadius radius = BorderRadius.circular(style.buttonRadius);
    return Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            button: true,
            child: Material(
              color: style.card,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: style.fieldEdge,
              ),
              child: InkWell(
                onTap: onSearch,
                customBorder: RoundedRectangleBorder(borderRadius: radius),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.search_rounded, size: 22, color: style.dim),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Search events',
                            style: style.body(
                                textStyle:
                                    TextStyle(fontSize: 15, color: style.dim)),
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
        _Menu<EventSort>(
          tooltip: 'Sort',
          icon: Icons.sort_rounded,
          // Another order than usual should not be forgotten.
          changedTo: sort == EventSort.nearest ? null : sort.label,
          value: sort,
          options: <(EventSort, String)>[
            for (final EventSort sort in EventSort.values) (sort, sort.label),
          ],
          onSelected: (EventSort sort) => ref
              .read(eventFiltersProvider.notifier)
              .update((EventFilters filters) => filters.copyWith(sort: sort)),
        ),
        _Menu<LookLayout>(
          tooltip: 'View',
          icon: layout.icon,
          value: layout,
          options: <(LookLayout, String)>[
            for (final LookLayout layout in LookLayout.values)
              (layout, layout.label),
          ],
          onSelected: (LookLayout layout) => setLookLayout(ref, layout),
          // Where folders can be found before there are any.
          action: (
            Icons.create_new_folder_outlined,
            newFolderLabel,
            onNewFolder
          ),
        ),
      ],
    );
  }
}

class _Menu<T> extends StatelessWidget {
  const _Menu({
    required this.tooltip,
    required this.icon,
    required this.value,
    required this.options,
    required this.onSelected,
    this.changedTo,
    this.action,
  });

  final String tooltip;
  final IconData icon;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onSelected;

  /// What it is set to, if that is not the usual.
  final String? changedTo;

  /// Something to do, below the options.
  final (IconData, String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return PopupMenuButton<T>(
      tooltip: tooltip,
      icon: Badge(
        isLabelVisible: changedTo != null,
        backgroundColor: style.accent,
        child: Icon(icon, color: style.ink, semanticLabel: changedTo),
      ),
      initialValue: value,
      onSelected: onSelected,
      itemBuilder: (_) => <PopupMenuEntry<T>>[
        for (final (T option, String label) in options)
          CheckedPopupMenuItem<T>(
            value: option,
            checked: option == value,
            child: Text(label),
          ),
        if (action
            case (
              final IconData icon,
              final String label,
              final VoidCallback onTap
            )) ...<PopupMenuEntry<T>>[
          const PopupMenuDivider(),
          PopupMenuItem<T>(
            onTap: onTap,
            // As the options above, with their ticks.
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              titleTextStyle: Theme.of(context)
                  .popupMenuTheme
                  .labelTextStyle
                  ?.resolve(<WidgetState>{}),
              leading: Icon(icon, color: style.ink),
              title: Text(label),
            ),
          ),
        ],
      ],
    );
  }
}

/// The categories in use, in one row.
class CategoryFilter extends ConsumerWidget {
  const CategoryFilter({super.key, this.padding = EdgeInsets.zero});

  /// Around the choices, inside the part that scrolls.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? chosen = ref.watch(lookCategoryProvider);
    return SingleChildScrollView(
      // Without its own key it would share the position of the page.
      key: const PageStorageKey<String>('categories'),
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        spacing: 8,
        children: <Widget>[
          for (final String? category in <String?>[
            null,
            ...ref.watch(usedCategoriesProvider),
          ])
            LookChoice(
              label: category ?? 'All',
              selected: category == chosen,
              onTap: () => ref.read(eventFiltersProvider.notifier).update(
                  (EventFilters filters) =>
                      filters.copyWith(category: category ?? 'All')),
            ),
        ],
      ),
    );
  }
}
