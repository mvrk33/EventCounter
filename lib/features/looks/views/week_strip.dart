import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../events/models/event_model.dart';
import '../../events/utils/calm.dart';
import '../../special/day_facts.dart';
import '../../special/great_day_words.dart';
import '../../special/pages/great_day_page.dart';
import '../../special/widgets/great_day_actions.dart';
import '../../special/pages/sky_of_day.dart';
import '../look_views.dart';
import '../main_days.dart';
import '../pages/look_parts.dart';
import '../pages/shown_sheet.dart';
import '../row_words.dart';
import 'quiet_parts.dart';
import 'row_says.dart';

/// The next seven days beside each other: those with something in the colour of
/// it, with its picture. With large text they can be scrolled sideways.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.week,
    required this.actions,
    required this.colourOf,
    required this.row,
    this.margin = 0,
  });

  final List<WeekDay> week;
  final LookActions actions;

  /// Dark enough for white words.
  final Color Function(EventModel event) colourOf;

  /// How the look draws an event below its heading, for the sheet of a day.
  final Widget Function(
      BuildContext context, EventModel event, VoidCallback onTap) row;
  final double margin;

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double scale = _scaler(context).scale(14) / 14;
          // A little less at the sides of a small phone, so that each day stays
          // large enough for a finger.
          final double side = margin + (box.maxWidth < 380 ? 11 : 15) - _gap / 2;
          final double room = (box.maxWidth - 2 * side) / week.length;
          final double least = math.max(48, 46 * scale);
          final double width = math.max(least, room);
          final Widget days = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final WeekDay day in week)
                SizedBox(width: width, child: _Day(day, this)),
            ],
          );
          return room >= least
              ? Padding(
                  padding: EdgeInsets.symmetric(horizontal: side), child: days)
              : SingleChildScrollView(
                  key: const PageStorageKey<String>('week'),
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: side),
                  child: days,
                );
        },
      );

  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.7);

  void _open(BuildContext context, WeekDay day) {
    if (day.events.isEmpty && day.great.isEmpty) {
      actions.addEventOn(day.day);
    } else if (day.events.length == 1 && day.great.isEmpty) {
      actions.openEvent(day.events.single);
    } else {
      _showDay(context, day, this);
    }
  }
}

class _Day extends StatelessWidget {
  const _Day(this.day, this.strip);

  final WeekDay day;
  final WeekStrip strip;

  static String nameOf(EventModel event) {
    final (:String title, :String? about) = rowWords(event);
    return about == null ? title : '$title, $about';
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final (:DateTime day, :List<EventModel> events, :List<GreatDay> great) =
        this.day;
    final EventModel? event = events.firstOrNull;
    final GreatDay? feast = great.firstOrNull;
    final int count = events.length + great.length;
    final bool isToday = DateHelpers.sameDay(day, DateTime.now());
    final Color? color = event != null
        ? strip.colourOf(event)
        : feast != null
            ? cardColour(colourOf(feast))
            : null;
    final TextScaler scaler = WeekStrip._scaler(context);
    Text line(String text, double size, FontWeight weight, Color ink) =>
        Text(text,
            maxLines: 1,
            softWrap: false,
            textScaler: scaler,
            style: quietText(context, size,
                weight: weight, height: 1.3, color: ink));
    final BorderRadius corners = BorderRadius.circular(16);
    void open() => strip._open(context, this.day);
    final Widget box = Container(
      height: 40 + scaler.scale(12) * 1.3 + scaler.scale(18) * 1.3 + 13,
      decoration: BoxDecoration(
        borderRadius: corners,
        color: color == null ? style.card : null,
      ),
      child: CustomPaint(
        painter: color == null ? null : WavePainter(color),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: open,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const SizedBox(height: 5),
                line(DateFormat('EEE').format(day), 12, FontWeight.w400,
                    color == null ? style.dim : Colors.white),
                line('${day.day}', 18, FontWeight.w700,
                    color == null ? style.ink : Colors.white),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: count == 0
                      ? Center(
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color.lerp(style.card, style.dim, 0.4),
                            ),
                          ),
                        )
                      : Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            if (event != null)
                              QuietEmoji(shownEmoji(event), size: 25)
                            else
                              FluentPicture(feast!.picture, 30,
                                  isOnColour: true),
                            if (count > 1)
                              Align(
                                alignment: Alignment.bottomRight,
                                child: Container(
                                  height: 18,
                                  constraints:
                                      const BoxConstraints(minWidth: 18),
                                  margin: const EdgeInsets.only(
                                      right: 2, bottom: 2),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 2.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Center(
                                    widthFactor: 1,
                                    child: Text('+${count - 1}',
                                        textScaler: TextScaler.noScaling,
                                        style: quietText(context, 11,
                                            weight: FontWeight.w700,
                                            height: 1.2,
                                            color: const Color(0xFF1F1A17))),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 3),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      label: <String>[
        longDate(day),
        if (isToday) 'today',
        if (count == 0)
          'nothing yet, add an event'
        else ...<String>[
          if (event != null) nameOf(event) else feast!.name,
          if (count > 1) 'and ${count - 1} more',
        ],
      ].join(', '),
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Container(
          margin: const EdgeInsets.symmetric(
              horizontal: WeekStrip._gap / 2 - 1.5, vertical: 1),
          padding: const EdgeInsets.all(1.5),
          // Today, if there is something to celebrate or to do.
          foregroundDecoration: isToday && color != null
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(18.5),
                  border: Border.all(color: style.ink, width: 2),
                )
              : null,
          child: Padding(
            padding: EdgeInsets.all(isToday && color != null ? 2 : 0),
            child: ClipRRect(borderRadius: corners, child: box),
          ),
        ),
      ),
    );
  }
}

/// All of one day, and a way to add something.
Future<void> _showDay(BuildContext context, WeekDay day, WeekStrip strip) async {
  final VoidCallback? chosen = await showModalBottomSheet<VoidCallback>(
    context: context,
    backgroundColor: LookStyle.of(context).ground,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheet) {
      void choose(VoidCallback what) => Navigator.of(sheet).pop(what);
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SheetTitle(longDate(day.day)),
              ),
              for (final EventModel event in day.events)
                RowSays(
                  isOnItsDay: true,
                  child: Builder(
                    builder: (BuildContext context) => strip.row(context, event,
                        () => choose(() => strip.actions.openEvent(event))),
                  ),
                ),
              for (final GreatDay great in day.great) ...<Widget>[
                _GreatRow(great,
                    onTap: () => choose(() => _openGreat(context, great))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: GreatDayActions(great,
                      onDo: (ValueChanged<BuildContext> what) =>
                          choose(() {
                            if (context.mounted) what(context);
                          })),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: OutlinedButton(
                  onPressed: () =>
                      choose(() => strip.actions.addEventOn(day.day)),
                  child: const Text('New event on this day'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  chosen?.call();
}

void _openGreat(BuildContext context, GreatDay great) {
  if (!context.mounted) return;
  final GreatDay? known = ProviderScope.containerOf(context, listen: false)
      .read(dayFactsProvider)
      .greatDay(great.id);
  if (known == null && great.kind == FactKind.sky) {
    openSky(context, day: great.start);
  } else {
    Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => GreatDayPage(known ?? great)));
  }
}

/// A festival among the events of a day.
class _GreatRow extends StatelessWidget {
  const _GreatRow(this.great, {required this.onTap});

  final GreatDay great;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 20, 8),
            child: Row(
              spacing: 14,
              children: <Widget>[
                SizedBox.square(
                    dimension: 54,
                    child: Center(child: FluentPicture(great.picture, 36))),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      QuietName(great.name, size: 16.5),
                      Text(great.text,
                          style: quietText(context, 13.5,
                              height: 1.35,
                              color: LookStyle.of(context).dim)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
