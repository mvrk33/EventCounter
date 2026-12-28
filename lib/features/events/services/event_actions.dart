import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screenshot/screenshot.dart';

import '../../../shared/utils/date_helpers.dart';
import '../models/event_model.dart';
import 'event_share_service.dart';

/// The lines below the title on a shared picture. With the date and its year, as
/// the number is only right on the day it is shared.
String shareSubtitle(EventModel event) {
  final DateTime date = DateHelpers.effectiveDate(event);
  final bool isToday = DateHelpers.sameDay(date, DateTime.now());
  return '${event.category == 'Other' ? '' : '${event.category} • '}'
      '${isToday ? 'Today' : DateHelpers.eventCountDescription(event)}\n'
      '${DateFormat('EEEE d MMMM y').format(date)}';
}

/// Shares a picture of [event].
Future<void> shareEvent(EventModel event) async {
  const EventShareService shareService = EventShareService();
  await GoogleFonts.pendingFonts();
  final bytes = await ScreenshotController().captureFromWidget(
    shareService.buildShareCard(
      emoji: event.emoji,
      title: event.title,
      subtitle: shareSubtitle(event),
      color: Color(event.color),
    ),
    // The default waits a full second.
    delay: const Duration(milliseconds: 20),
    pixelRatio: 1,
    targetSize: const Size(1080, 1350),
  );
  await shareService.shareCardImage(bytes);
}
