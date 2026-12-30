import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/hive_boxes.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../care/care_status.dart';
import '../../care/care_words.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_provider.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'care_actions.dart';
import 'care_page.dart';
import 'care_parts.dart';
import 'look_parts.dart';

/// Where reminders can be seen as cards or as a list. Each keeps its own.
enum CarePlace {
  tab('care_cards_tab', false),
  folder('care_cards_folder', true);

  const CarePlace(this.key, this.usual);

  final String key;

  /// Until the user has chosen.
  final bool usual;
}

/// Whether the reminders in a [CarePlace] are cards.
final StateProviderFamily<bool, CarePlace> careCardsProvider =
    StateProvider.family<bool, CarePlace>((Ref ref, CarePlace place) =>
        Hive.isBoxOpen(HiveBoxes.settings) &&
                Hive.box<dynamic>(HiveBoxes.settings).get(place.key) is bool
            ? Hive.box<dynamic>(HiveBoxes.settings).get(place.key) as bool
            : place.usual);

/// The heading of reminders, with the button for cards or a list at its end.
class CareHeading extends ConsumerWidget {
  const CareHeading(this.title,
      {super.key, required this.count, required this.place});

  final String title;
  final int count;

  /// Null without the button.
  final CarePlace? place;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 16, 0),
          // Below each other if the text is large.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              QuietGroupTitle(title, count: count, noun: 'reminder'),
              if (place case final CarePlace place) _switch(context, ref, place),
            ],
          ),
        ),
      );

  Widget _switch(BuildContext context, WidgetRef ref, CarePlace place) {
    final LookStyle style = LookStyle.of(context);
    final bool asCards = ref.watch(careCardsProvider(place));
    void change() {
      ref.read(careCardsProvider(place).notifier).state = !asCards;
      Hive.box<dynamic>(HiveBoxes.settings).put(place.key, !asCards);
    }

    return Semantics(
      container: true,
      button: true,
      label: asCards ? 'Shown as cards' : 'Shown as a list',
      onTapHint: asCards ? 'show them as a list' : 'show them as cards',
      excludeSemantics: true,
      onTap: change,
      child: InkWell(
        onTap: change,
        borderRadius: BorderRadius.circular(20),
        child: ConstrainedBox(
          // Drawn lower than what can be tapped.
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: style.boxOf(20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: <Widget>[
                  Icon(
                      asCards
                          ? Icons.grid_view_rounded
                          : Icons.format_list_bulleted_rounded,
                      size: 17,
                      color: style.ink),
                  Text(asCards ? 'Cards' : 'List',
                      style: quietText(context, 13.5,
                          weight: FontWeight.w600, height: 1.25)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reminders as cards side by side, all of a row as high as the highest. As a
/// sliver, which builds only the rows that are seen.
class CareCards extends StatelessWidget {
  const CareCards({super.key, required this.items});

  final List<DatedCare> items;

  static const double _gap = 9;

  /// The same for a page that is no list. Only for a few.
  static Widget box(List<DatedCare> items) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final int columns = _columns(context, box.maxWidth);
          return Column(children: <Widget>[
            for (int row = 0; row * columns < items.length; row++)
              _row(items, row, columns),
          ]);
        },
      );

  static int _columns(BuildContext context, double width) {
    // Three quarters of what the text grows: two still fit with slightly larger
    // text on a phone.
    final double least =
        136 * (1 + (textScaleOf(context) - 1).clamp(0, 3) * 0.75);
    return math.max(
        1,
        math.min(4,
            (math.min(width, 680) - 2 * LookCard.side + _gap) ~/ (least + _gap)));
  }

  static Widget _row(List<DatedCare> items, int row, int columns) => LookWidth(
        child: Padding(
          padding:
              const EdgeInsets.fromLTRB(LookCard.side, 0, LookCard.side, _gap),
          child: EvenHeight(
            child: Row(
              spacing: _gap,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = row * columns; i < (row + 1) * columns; i++)
                  Expanded(
                    child: i < items.length
                        ? CareCard(items[i],
                            // One that is held stays the same if another is done.
                            key: ValueKey<String>(items[i].task.id))
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (BuildContext context, SliverConstraints box) {
          final int columns = _columns(context, box.crossAxisExtent);
          return SliverList.builder(
            itemCount: (items.length / columns).ceil(),
            itemBuilder: (_, int row) => _row(items, row, columns),
          );
        },
      );
}

/// A reminder as a card: in its colour while it is due, and otherwise with how
/// near the next time is.
class CareCard extends StatelessWidget {
  const CareCard(this.item, {super.key});

  final DatedCare item;

  @override
  Widget build(BuildContext context) {
    final CareTask task = item.task;
    final CareStatus status = item.status;
    final CareSlot? slot = status.slot;
    final LookStyle style = LookStyle.of(context);
    final DateTime now = DateTime.now();
    final Color color = shapeColor(context, task.color);
    final bool isOpen = status.isOpen;
    final bool isToday = slot != null && DateHelpers.sameDay(slot.at, now);
    void open() => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CarePage(id: task.id)));
    final Widget content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 140),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    QuietEmoji(task.emoji, size: 40, isOnColour: isOpen),
                    // One for another day would soon be ticked by mistake.
                    if (isOpen || isToday)
                      Expanded(
                          child: _done(context, task, slot!, color, isOpen)),
                  ],
                ),
                const SizedBox(height: 8),
                QuietName(task.title,
                    size: 15.5,
                    maxLines: isTight(context) ? null : 2,
                    color: isOpen ? Colors.white : style.ink),
                Text(
                  task.isUnderstood
                      ? careWhen(status, now, careClock(context))
                      : 'Update the app to use this',
                  style: quietText(context, 13.5,
                      height: 1.35, color: isOpen ? Colors.white : style.dim),
                ),
              ],
            ),
            if (slot != null && !isOpen)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: careProgress(task, status, now),
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(9),
                    color: readableOn(style.card, color),
                    backgroundColor: style.soft,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      child: isOpen
          ? WaveCard(
              color: color,
              radius: style.cardRadius,
              margin: EdgeInsets.zero,
              onTap: open,
              child: content,
            )
          : Container(
              decoration: style.cardBox,
              clipBehavior: Clip.antiAlias,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: open, child: content),
              ),
            ),
    );
  }

  Widget _done(BuildContext context, CareTask task, CareSlot slot, Color color,
      bool isOpen) {
    final Widget button = CareDoneButton(
      name: task.title,
      isOpen: isOpen,
      side: 12,
      onPressed: () => tickCare(context, task, slot),
    );
    return Align(
      alignment: Alignment.topRight,
      heightFactor: 1,
      // Rather a little smaller than on two lines.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: isOpen
          ? FilledButtonTheme(
              data: FilledButtonThemeData(
                style: FilledButtonTheme.of(context).style?.copyWith(
                      backgroundColor:
                          const WidgetStatePropertyAll<Color>(Colors.white),
                      foregroundColor: WidgetStatePropertyAll<Color>(
                          readableOn(Colors.white, color, contrast: 4.5)),
                    ),
              ),
              child: button,
            )
          : button,
      ),
    );
  }
}

/// Several choices on one tinted pill, the chosen one on a white one. With large
/// text or on a very small phone, on two lines.
class LookSegments extends StatelessWidget {
  const LookSegments({
    super.key,
    required this.labels,
    required this.chosen,
    required this.onChosen,
  });

  /// What is written, and what screen readers say.
  final List<(String, String)> labels;

  /// Null for none.
  final int? chosen;
  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final int columns = isTight(context)
        ? math.min(2, labels.length)
        : labels.length;
    return Container(
      decoration: BoxDecoration(
        color: style.isDark
            ? style.soft
            : Color.lerp(style.ground, style.ink, 0.06),
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: <Widget>[
            for (int row = 0; row < labels.length; row += columns)
              Row(
                children: <Widget>[
                  for (int i = row; i < row + columns; i++)
                    Expanded(
                        child: i < labels.length
                            ? _segment(context, style, i)
                            : const SizedBox()),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _segment(BuildContext context, LookStyle style, int i) {
    final (String label, String spoken) = labels[i];
    final bool selected = i == chosen;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: spoken,
      excludeSemantics: true,
      onTap: () => onChosen(i),
      child: InkWell(
        onTap: () => onChosen(i),
        borderRadius: BorderRadius.circular(21),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Container(
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: !selected
                  ? null
                  : style.isDark
                      ? Color.lerp(style.soft, style.ink, 0.2)
                      : style.card,
              borderRadius: BorderRadius.circular(21),
              boxShadow: selected ? style.softShadow : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  style: quietText(context, 14.5,
                      weight: selected ? FontWeight.w700 : FontWeight.w500,
                      height: 1.25,
                      color: selected ? style.ink : style.dim)),
            ),
          ),
        ),
      ),
    );
  }
}
