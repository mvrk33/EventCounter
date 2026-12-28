import 'package:event_counter/features/care/care_status.dart';
import 'package:timezone/timezone.dart' as tz;

/// A phone in another place, whatever the zone of this computer is.
class ZoneOf extends CareZone {
  ZoneOf(String name) : _place = tz.getLocation(name);

  final tz.Location _place;

  @override
  DateTime local(int year, int month, int day, int hour, int minute) =>
      tz.TZDateTime(_place, year, month, day, hour, minute);

  @override
  DateTime momentOf(int milliseconds) =>
      tz.TZDateTime.fromMillisecondsSinceEpoch(_place, milliseconds);
}
