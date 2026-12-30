import 'package:intl/intl.dart';

import '../../special/day_facts.dart' show MoonNight;
import '../../special/moon_phase.dart';
import '../widget_kind.dart';

const WidgetKind moonWidget = WidgetKind(
  name: 'moon',
  title: 'The Moon tonight',
  text: 'Changes every day',
  picture: 'crescent_moon',
  color: 0xFF26357A,
  isAlwaysSent: true,
  board: moonBoard,
);

/// For more than a year, as somebody with only this widget seldom opens the app.
const int _nights = 400;

/// For each night how much of the Moon is lit, on which side, what to call it, and
/// when it is full.
WidgetBoard moonBoard(WidgetInput input) {
  final DateTime today = input.today;
  DateTime night(int by) => DateTime(today.year, today.month, today.day + by);
  // From yesterday on, which it still can be further west. One round of the
  // Moon more, for the full Moon after the last night.
  final List<(DateTime, MoonNight)> nights = <(DateTime, MoonNight)>[
    for (int i = -1; i < _nights + 31; i++) (night(i), moonOfNight(night(i))),
  ];
  final Map<DateTime, Map<String, Object?>> days =
      <DateTime, Map<String, Object?>>{};
  DateTime? full;
  // From the end, to know what follows.
  for (final (int i, (DateTime day, MoonNight moon))
      in nights.indexed.toList().reversed) {
    if (i <= _nights) {
      days[day] = <String, Object?>{
        'lit': (moon.lit * 100).round() / 100,
        'waxing': moon.isWaxing,
        'name': shortMoonName(moon.name),
        'next': <String>[
          if (moon.name == _full) 'Full again on' else 'Full on',
          DateFormat('d MMMM', 'en_US').format(full!),
        ].join(' '),
      };
    }
    if (moon.name == _full) full = day;
  }
  return boardOfDays(days, end: night(_nights - 1));
}

const String _full = 'Full Moon';

/// The names of [moonOfNight] for one line of a small widget.
String shortMoonName(String name) => switch (name) {
      'A thin crescent' => 'Thin crescent',
      'A crescent Moon' => 'Crescent',
      'Half a Moon' => 'Half Moon',
      'A bit more than half a Moon' => 'More than half',
      'A bright Moon' => 'Bright Moon',
      'An almost full Moon' => 'Almost full',
      _ => name,
    };
