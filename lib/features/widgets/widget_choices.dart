import 'package:intl/intl.dart';

import '../../shared/widgets/fluent_picture.dart' show fluentNameOf;
import '../events/models/event_model.dart';
import '../events/providers/filtered_events_provider.dart' show byTitle;
import '../events/utils/calm.dart';
import '../folders/models/folder.dart';
import '../folders/providers/folders_provider.dart';
import '../special/day_facts.dart';
import '../special/great_day_words.dart';
import 'kinds/folder_widget.dart' show folderEntry;
import 'kinds/wait_widget.dart' show waitEntry;
import 'widget_events.dart';
import 'widget_kind.dart';

/// More than this, nobody looks through a list on the home screen.
const int _most = 100;

/// What can be chosen when a widget is added, for the page in
/// WidgetChoiceActivity.kt: each with its id, title, detail, picture and emoji.
/// Only the [lists] that are needed. While the app is locked, the user's own are
/// left out.
Map<String, Object?> widgetChoices(
        WidgetInput input, Set<WidgetChoiceList> lists) =>
    <String, Object?>{
      for (final WidgetChoiceList list in lists)
        // Without its list, Android does not think that a great day is gone.
        if (list != WidgetChoiceList.great ||
            input.read(dayFactsProvider) is! NoFacts)
          list.name: switch (list) {
            WidgetChoiceList.event =>
              input.isLocked ? const <Object?>[] : _events(input),
            WidgetChoiceList.folder =>
              input.isLocked ? const <Object?>[] : _folders(input),
            WidgetChoiceList.great => _greatDays(input),
          },
    };

Map<String, Object?> _row(String id, String title, String detail,
        {String picture = '', String emoji = '', Object? widget}) =>
    <String, Object?>{
      'i': id,
      't': title,
      if (detail.isNotEmpty) 'd': detail,
      if (picture.isNotEmpty) 'p': picture,
      if (emoji.isNotEmpty) 'e': emoji,
      // What the widget needs if it is chosen while the app does not run.
      if (widget != null) 'w': widget,
    };

/// Those that come first, and then those that are over, the latest first.
List<Map<String, Object?>> _events(WidgetInput input) {
  final DateTime today = input.today;
  final List<({DateTime day, EventModel event})> all =
      <({DateTime day, EventModel event})>[
    for (final EventModel event in input.events)
      (day: event.occurrenceOnOrAfter(today), event: event),
  ];
  all.sort((({DateTime day, EventModel event}) a,
      ({DateTime day, EventModel event}) b) {
    final bool isOver = a.day.isBefore(today);
    if (isOver != b.day.isBefore(today)) return isOver ? 1 : -1;
    final int byDay = isOver ? b.day.compareTo(a.day) : a.day.compareTo(b.day);
    return byDay != 0 ? byDay : byTitle(a.event, b.event);
  });
  // It stays true while the app is closed, unlike a number of days.
  final DateFormat date = DateFormat('d MMMM y', 'en_US');
  return <Map<String, Object?>>[
    for (final (day: _, :EventModel event) in all.take(_most))
      _row(event.id, event.title, date.format(event.date),
          picture: fluentNameOf(shownEmoji(event)) ?? '',
          emoji: shownEmoji(event),
          widget: widgetEvent(event, input)),
  ];
}

List<Map<String, Object?>> _folders(WidgetInput input) =>
    <Map<String, Object?>>[
      for (final Folder folder in input.read(foldersProvider))
        _row(folder.id, folder.name, '',
            picture: fluentNameOf(folder.emoji) ?? '',
            emoji: folder.emoji,
            widget: folderEntry(folder, input, most: 5)),
    ];

/// The next time of each, chosen by its series: next year it is Ugadi again.
List<Map<String, Object?>> _greatDays(WidgetInput input) {
  final DateTime today = input.today;
  final Set<String> seen = <String>{};
  return <Map<String, Object?>>[
    for (final GreatDay day in input
        .read(dayFactsProvider)
        .greatDays(today, DateTime(today.year + 13, 12, 31),
            choice: input.read(factChoiceProvider)))
      if (seen.add(day.series))
        _row(day.series, day.name, whenOf(day),
            picture: day.picture,
            widget: waitEntry(day, isLocked: input.isLocked)),
  ];
}
