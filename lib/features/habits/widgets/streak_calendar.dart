import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';

class StreakCalendar extends StatelessWidget {
  const StreakCalendar({
    required this.checkIns,
    this.accentColor,
    super.key,
  });

  final List<DateTime> checkIns;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color color = accentColor ?? scheme.primary;
    final Set<DateTime> set = checkIns.map(DateHelpers.normalizeDay).toSet();
    final List<DateTime> days = DateHelpers.lastNDays(35); // 5 weeks
    final DateTime today = DateHelpers.normalizeDay(DateTime.now());

    // Group days into weeks
    final List<List<DateTime>> weeks = <List<DateTime>>[];
    for (int i = 0; i < days.length; i += 7) {
      weeks.add(days.sublist(i, (i + 7).clamp(0, days.length)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Month label
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Last 5 weeks',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.65),
                ),
          ),
        ),
        // Day-of-week header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          // The last column is today, so the first weekday differs every day.
          children: weeks.first
              .map(
                (DateTime day) => SizedBox(
                  width: 32,
                  child: Text(
                    'MTWTFSS'[day.weekday - 1],
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.65),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: 4),
        // Calendar grid
        ...weeks.map((List<DateTime> week) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: week.map((DateTime day) {
                final bool checked = set.contains(day);
                final bool isToday = DateHelpers.sameDay(day, today);
                return Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: checked
                        ? color
                        : isToday
                            ? color.withValues(alpha: 0.1)
                            : scheme.surfaceContainerHighest
                                .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                    border: isToday
                        ? Border.all(
                            color: color.withValues(alpha: 0.4), width: 1.5)
                        : null,
                  ),
                  child: checked
                      ? const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        )
                      : isToday
                          ? Center(
                              child: Text(
                                '${day.day}',
                                // Its box has a fixed size.
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            )
                          : null,
                );
              }).toList(growable: false),
            ),
          );
        }),
      ],
    );
  }
}
