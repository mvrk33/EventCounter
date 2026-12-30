import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../look_board.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'count_in_sheet.dart';
import 'look_parts.dart';

/// [category] as it is said of several events.
String categoryName(String category) => switch (category) {
      'Birthday' => 'Birthdays',
      'Anniversary' => 'Anniversaries',
      'Milestone' => 'Milestones',
      'Vehicle' => 'Vehicles',
      'Pet' => 'Pets',
      _ => category,
    };

/// The name of the Fluent picture for [category], or for all if it is null.
String categoryPicture(String? category) => switch (category) {
      null => 'spiral_calendar',
      'Birthday' => 'birthday_cake',
      'Anniversary' => 'ring',
      'Travel' => 'airplane',
      'Health' => 'stethoscope',
      'Fitness' => 'running_shoe',
      'Work' => 'briefcase',
      'Finance' => 'money_bag',
      'Education' => 'graduation_cap',
      'Milestone' => 'trophy',
      'Home' => 'house',
      'Vehicle' => 'automobile',
      'Pet' => 'dog_face',
      'Habit' => 'fire',
      'Personal' => 'red_heart',
      'Food' => 'fork_and_knife_with_plate',
      _ => 'pushpin',
    };

/// Asks which events to show, and how to count all of them. Everything changes
/// at once behind it.
Future<void> showShownSheet(BuildContext context,
        {required ValueChanged<String?> onCategory}) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LookStyle.of(context).ground,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ShownSheet(onCategory: onCategory),
    );

class _ShownSheet extends ConsumerWidget {
  const _ShownSheet({required this.onCategory});

  /// Null for all.
  final ValueChanged<String?> onCategory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<String> categories = ref.watch(usedCategoriesProvider);
    final String? chosen = ref.watch(lookCategoryProvider);
    final List<DatedEvent> events = ref.watch(datedEventsProvider);
    int countOf(String? category) => category == null
        ? events.length
        : events.where((DatedEvent e) => e.event.category == category).length;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SheetTitle('Show'),
            _grid(context, <Widget>[
              for (final String? category in <String?>[null, ...categories])
                _KindCard(
                  category: category,
                  count: countOf(category),
                  isChosen: category == chosen,
                  onTap: () => onCategory(category),
                ),
            ]),
            const SizedBox(height: 18),
            const SheetTitle('Count in'),
            CountInPicker(
              chosen: ref.watch(countInProvider),
              onChosen: (CountIn countIn) => setCountIn(ref, countIn),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                  ref.watch(lookLayoutProvider) == LookLayout.cards
                      ? 'For all events. Hold a card down to change one.'
                      : 'For all events. Tap a number to change one.',
                  style: quietText(context, 14,
                      height: 1.35, color: LookStyle.of(context).dim)),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _grid(BuildContext context, List<Widget> cards) {
    const double gap = 8;
    return LayoutBuilder(
      builder: (_, BoxConstraints box) {
        final int columns = isTight(context)
            ? 2
            : math.max(3, (box.maxWidth + gap) ~/ 150);
        final double width = (box.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final Widget card in cards)
              // Rounding must not move the last one to the next line.
              SizedBox(width: width - 0.01, child: card),
          ],
        );
      },
    );
  }
}

/// Above a part of a sheet.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(title,
              textScaler: quietScaler(context, 20, 32),
              style: quietText(context, 20,
                  weight: FontWeight.w700, height: 1.25)),
        ),
      );
}

/// A kind of events with its picture and how many there are.
class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.category,
    required this.count,
    required this.isChosen,
    required this.onTap,
  });

  final String? category;
  final int count;
  final bool isChosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final String name = switch (category) {
      null => 'All',
      final String category => categoryName(category),
    };
    return Semantics(
      container: true,
      button: true,
      selected: isChosen,
      label: '$name, $count',
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        decoration: style.boxOf(20),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: isChosen ? Border.all(color: style.accent, width: 2.5) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
              child: Column(
                children: <Widget>[
                  FluentPicture(categoryPicture(category), 30),
                  const SizedBox(height: 2),
                  // A long one gets a little smaller rather than being cut.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(name,
                        softWrap: false,
                        textScaler: quietScaler(context, 14, 22),
                        style: quietText(context, 14,
                            weight: FontWeight.w600, height: 1.3)),
                  ),
                  Text('$count',
                      style: quietText(context, 13,
                          height: 1.3, color: style.dim)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
