import 'package:flutter/widgets.dart';

import '../../events/models/event_model.dart';
import '../../events/utils/milestones.dart';
import '../main_days.dart';

/// What the row or card of an event below says more, or less, than anywhere else.
/// Every look has its own rows, and screen readers hear it too.
class RowSays extends InheritedWidget {
  const RowSays(
      {super.key, this.notes, this.isOnItsDay = false, required super.child});

  /// By the id of the saved event. Only on the main screen.
  final Map<String, RowNote>? notes;

  /// Whether the row stands below a heading with the date of the event.
  final bool isOnItsDay;

  static RowSays? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RowSays>();

  static bool onItsDay(BuildContext context) =>
      _of(context)?.isOnItsDay ?? false;

  /// "1 year on 1 March", or null.
  static String? noteOf(BuildContext context, EventModel event) {
    final RowNote? note = _of(context)?.notes?[savedEventId(event.id)];
    return note == null ? null : noteWords(event, note);
  }

  @override
  bool updateShouldNotify(RowSays old) =>
      old.notes != notes || old.isOnItsDay != isOnItsDay;
}
