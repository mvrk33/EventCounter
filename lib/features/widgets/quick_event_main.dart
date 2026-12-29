import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../events/models/event_model.dart';
import '../events/utils/quick_event.dart';
import '../looks/colour_scheme.dart';
import '../notifications/notification_service.dart'
    show EventReminder, eventReminders;
import 'coming_rows.dart';
import 'widget_card.dart';

/// Runs beside the small sheet for a new event, see QuickEventActivity.kt, which
/// is on the screen before this has started. It only reads what is typed there,
/// by the same rules as the form, and touches nothing that is stored: the app may
/// have that open at the same time.
@pragma('vm:entry-point')
void quickEventMain() {
  WidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('event_counter/quick');
  channel.setMethodCallHandler((MethodCall call) async =>
      call.method == 'read'
          ? readForSheet(call.arguments as Map<Object?, Object?>)
          : null);
  channel.invokeMethod<void>('ready');
}

/// Null if there is no name in the line.
Map<String, Object?>? readForSheet(Map<Object?, Object?> asked) {
  final String? chosen = asked['date'] as String?;
  final ({EventModel event, bool hasDate})? read = readQuickEvent(
    asked['line']! as String,
    id: const Uuid().v4(),
    dayFirst: asked['dayFirst']! as bool,
    date: chosen == null ? null : DateTime.parse(chosen),
  );
  if (read == null) return null;
  final EventModel event = read.event;
  final int? hue = asked['hue'] as int?;
  final ColourScheme? scheme = hue == null
      ? null
      : ColourScheme.of(hue, asked['strength'] as int? ?? 100);
  final ({int color, String picture}) card = widgetCardOf(event, scheme);
  final DateTime now = DateTime.now();
  final DateTime date = event.date;
  final String day = DateFormat('yyyy-MM-dd', 'en_US').format(date);
  return <String, Object?>{
    'title': event.title,
    'hasDate': read.hasDate,
    'day': day,
    'when': DateFormat(date.year == now.year ? 'EEEE d MMMM' : 'EEEE d MMMM y',
            'en_US')
        .format(date),
    'repeats': event.recurrence == EventRecurrence.once
        ? null
        : event.recurrence.label.toLowerCase(),
    'color': card.color,
    'picture': card.picture,
    'event': event.toJson(),
    // For the widget that shows the next event, until the app has run.
    'entry': <String, Object?>{
      'd': day,
      't': event.title,
      'e': event.emoji,
      'r': event.recurrence.name,
      'i': event.id,
      'c': card.color,
      'p': card.picture,
    },
    // The same for the list of what is coming up, where it has no place among
    // the others yet.
    'row': comingRows(
      events: <EventModel>[event],
      reminders: const <EventModel>[],
      today: DateTime(now.year, now.month, now.day),
      scheme: scheme,
      hideNames: false,
    )
        .where((Map<String, Object> row) => row['i'] == event.id)
        .firstOrNull
      ?..remove('n'),
    // The same ones the app sets once it has the event.
    'reminders': <Map<String, Object?>>[
      for (final int before in event.reminderDays)
        for (final EventReminder reminder
            in eventReminders(event, before, now, withExtra: false))
          <String, Object?>{
            'id': reminder.id,
            'at': DateFormat("yyyy-MM-dd'T'HH:mm", 'en_US').format(reminder.at),
            'day': DateFormat('yyyy-MM-dd', 'en_US').format(reminder.day),
            'title': reminder.title,
            'body': reminder.body,
          },
    ],
  };
}
