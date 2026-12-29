import 'package:material_ui/material_ui.dart';

import '../../shared/utils/date_helpers.dart';
import '../looks/look_views.dart';

/// "Last synced today, 22:58", with the clock of the phone.
String lastSyncedText(BuildContext context, DateTime? at, {DateTime? now}) {
  if (at == null) return 'Not synced yet';
  return 'Last synced ${momentText(context, at, now: now)}';
}

/// "today, 08:18", "yesterday, 08:18" or "Mon 28 Dec, 08:18".
String momentText(BuildContext context, DateTime at, {DateTime? now}) {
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
  return '$date, $time';
}
