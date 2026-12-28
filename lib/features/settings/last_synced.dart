import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../looks/look_views.dart';

/// "Last synced today, 22:58", with the clock of the phone.
String lastSyncedText(BuildContext context, DateTime? at, {DateTime? now}) {
  if (at == null) return 'Not synced yet';
  final DateTime day = at.toLocal();
  final DateTime today = now ?? DateTime.now();
  final String date = DateHelpers.sameDay(day, today)
      ? 'today'
      : DateHelpers.sameDay(
              day, DateTime(today.year, today.month, today.day - 1))
          ? 'yesterday'
          : shortDate(day);
  final String time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(day),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
  return 'Last synced $date, $time';
}
