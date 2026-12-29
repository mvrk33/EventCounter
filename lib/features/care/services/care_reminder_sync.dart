import '../../notifications/inbox_sync.dart';
import 'care_reminders.dart';

/// Keeps the care reminders of Android up to date, in the order that
/// [CareReminders] asks for.
class CareReminderSync extends InboxSync<CareTick> {
  CareReminderSync({
    required CareReminders reminders,
    required Future<bool> Function(CareTick tick) save,
    required CareReminderPlan Function() plan,
  })  : _reminders = reminders,
        _save = save,
        _plan = plan;

  final CareReminders _reminders;
  final Future<bool> Function(CareTick tick) _save;
  final CareReminderPlan Function() _plan;

  @override
  Future<List<CareTick>?> readInbox() => _reminders.readInbox();

  @override
  Future<bool> save(CareTick tick) => _save(tick);

  @override
  Future<bool> confirm(List<CareTick> ticks) => _reminders.confirm(ticks);

  @override
  Future<bool> sendPlan() => _reminders.sendPlan(_plan());
}
