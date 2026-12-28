import '../../events/models/event_model.dart';
import '../../folders/models/folder.dart';

/// "Mum's birthday, Goa trip and 2 more".
String someNames(Iterable<EventModel> events, {int shown = 3}) {
  final List<String> names = <String>[
    for (final EventModel event in events.take(shown)) event.title,
  ];
  final int more = events.length - names.length;
  return joined(<String>[...names, if (more > 0) '$more more']);
}

/// "Home, Pet and Car".
String joined(List<String> parts) => parts.length < 2
    ? parts.join()
    : '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';

/// What the events of [categories] are called: "Birthdays", or "Health and Pet
/// events".
String categoryEvents(List<String> categories) =>
    categories.length == 1 && categories.single == 'Birthday'
        ? FolderKind.birthdays.title
        : '${joined(categories)} events';
