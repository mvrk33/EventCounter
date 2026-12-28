import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../care/models/care_task.dart';
import '../../care/providers/care_phone_stub.dart';
import '../../care/providers/care_provider.dart';
import '../../care/services/care_reminders.dart' show careRemindersProvider;
import '../../events/providers/events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/care_list_page.dart';
import '../../looks/pages/care_parts.dart';
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_parts.dart';
import '../../../shared/utils/date_helpers.dart';
import '../notification_service.dart';

/// Whether the permission was there when last checked. Not in the screen, which
/// is built anew on every visit.
final StateProvider<bool> _wasGrantedProvider =
    StateProvider<bool>((Ref ref) => false);

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen>
    with WidgetsBindingObserver {
  PermissionStatus _permissionStatus = PermissionStatus.denied;
  bool _loadingPermission = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Re-check when user comes back from app settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissionStatus();
    }
  }

  Future<void> _refreshPermissionStatus() async {
    final PermissionStatus status = await Permission.notification.status;
    if (mounted) {
      final StateController<bool> wasGranted =
          ref.read(_wasGrantedProvider.notifier);
      final bool justGranted = status.isGranted && !wasGranted.state;
      wasGranted.state = status.isGranted;
      setState(() {
        _permissionStatus = status;
        _loadingPermission = false;
      });
      if (justGranted) {
        await ref.read(eventsProvider.notifier).refreshReminders();
      }
    }
  }

  TimeOfDay? get _habitTime {
    final int? minute =
        ref.read(notificationServiceProvider).habitReminderMinute;
    return minute == null
        ? null
        : TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
  }

  Future<void> _pickHabitTime() async {
    final TimeOfDay? selected = await showTimePicker(
      context: context,
      initialTime: _habitTime ?? const TimeOfDay(hour: 20, minute: 0),
    );
    if (selected != null) await _setHabitTime(selected);
  }

  Future<void> _setHabitTime(TimeOfDay? time) async {
    await ref
        .read(notificationServiceProvider)
        .setHabitReminder(time == null ? null : time.hour * 60 + time.minute);
    if (mounted) setState(() {});
  }

  Future<void> _allow() async {
    if (_permissionStatus.isPermanentlyDenied) {
      await openAppSettings();
    } else {
      await ref.read(notificationServiceProvider).requestPermissions();
    }
    await _refreshPermissionStatus();
  }

  Future<void> _setMorning(bool on) async {
    await ref.read(notificationServiceProvider).setMorningReminder(on);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    // Until the phone has answered, what it said last time.
    final bool isAllowed = _loadingPermission
        ? ref.read(_wasGrantedProvider)
        : _permissionStatus.isGranted;
    final bool isOff = !isAllowed && !_loadingPermission;
    final TimeOfDay? habitTime = _habitTime;
    final int reminders = ref.watch(
        careProvider.select((List<CareTask> tasks) => tasks.length));
    final bool remindsOfCare = ref.watch(careRemindersOnProvider);
    return LookSettingsPage(
      page: LookPage.reminders,
      title: 'Reminders',
      subtitle: 'Manage your reminders & permissions.',
      isOff: isOff,
      children: <Widget>[
        LookSection(
          title: 'Notification permission',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LookRow(
                leading: Icon(
                    isOff
                        ? Icons.notifications_off_outlined
                        : Icons.notifications_rounded,
                    size: 24,
                    color: style.ink),
                title: isAllowed
                    ? 'Notifications are enabled'
                    : _permissionStatus.isPermanentlyDenied
                        ? 'Permanently denied – open Settings to enable'
                        : 'Allow Event Counter to send reminders',
                titleStyle: style.body(
                    textStyle:
                        TextStyle(fontSize: 16, height: 1.3, color: style.ink)),
                sign: isAllowed
                    ? Icon(Icons.check_circle_rounded,
                        size: 26, color: style.done)
                    : null,
              ),
              if (isOff) ...<Widget>[
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _allow,
                  child: Text(_permissionStatus.isPermanentlyDenied
                      ? 'Settings'
                      : 'Allow'),
                ),
              ],
            ],
          ),
        ),
        LookSection(
          title: 'Live event alerts',
          child: LookRow(
            icon: Icons.wb_sunny_rounded,
            title: 'Daily morning reminder',
            subtitle: 'Every day at 8 AM',
            isOff: isOff,
            trailing: <Widget>[
              Switch(
                value:
                    ref.read(notificationServiceProvider).isMorningReminderOn,
                onChanged: isAllowed ? _setMorning : null,
              ),
            ],
          ),
        ),
        LookSection(
          title: 'Habit reminders',
          child: LookRow(
            icon: Icons.alarm_rounded,
            title: 'Daily habit reminder',
            subtitle: habitTime == null
                ? 'Off'
                : 'Every day at ${habitTime.format(context)}',
            isOff: isOff,
            trailing: <Widget>[
              if (habitTime != null && isAllowed)
                TextButton(
                  onPressed: _pickHabitTime,
                  child: const Text('Change'),
                ),
              Semantics(
                label: 'Daily habit reminder',
                child: Switch(
                  value: habitTime != null,
                  onChanged: !isAllowed
                      ? null
                      : (bool on) =>
                          on ? _pickHabitTime() : _setHabitTime(null),
                ),
              ),
            ],
          ),
        ),
        LookSection(
          title: 'Reminders in folders',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (ref.watch(careRemindersProvider).isSupported) ...<Widget>[
                LookRow(
                  icon: Icons.notifications_active_outlined,
                  title: 'Remind me on this phone',
                  subtitle: 'Medicine, plants and the like',
                  isOff: isOff,
                  trailing: <Widget>[
                    Switch(
                      value: remindsOfCare,
                      onChanged: isAllowed
                          ? (bool on) => setCareRemindersOn(ref, on)
                          : null,
                    ),
                  ],
                ),
                if (isAllowed && remindsOfCare) const ExactHint(),
              ],
              LookRow(
                icon: Icons.checklist_rounded,
                title: 'All reminders',
                subtitle: reminders == 0
                    ? 'None yet'
                    : DateHelpers.plural(reminders, 'reminder'),
                sign: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const CareListPage())),
              ),
            ],
          ),
        ),
        LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: <Widget>[
                Icon(Icons.info_outline_rounded, size: 22, color: style.dim),
                Expanded(
                  child: Text(
                    'Event reminders are also configured individually when you '
                    'create or edit an event.',
                    style: style.body(
                        textStyle: TextStyle(
                            fontSize: 15, height: 1.35, color: style.dim)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
