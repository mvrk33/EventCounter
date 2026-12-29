import '../events/models/event_model.dart';
import '../events/utils/milestones.dart';
import 'look_board.dart' show careIdIn;

/// The words of [event] in a list, in the app and in the widget: its plain name,
/// and what stands before the date below it. That is "1000 days" for a milestone,
/// "turns 60" for a birthday whose year is known, "reminder" for a reminder, and
/// null for any other event.
({String title, String? about}) rowWords(EventModel event) {
  if (milestoneLabel(event) case final String label) {
    return (title: event.title.substring('$label: '.length), about: label);
  }
  return (
    title: event.title,
    about: careIdIn(event.id) == null ? ageLabel(event) : 'reminder',
  );
}
