import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../care/providers/care_reminders_provider.dart';
import '../../care/providers/care_provider.dart';
import '../../care/services/care_reminders.dart';
import '../../events/providers/events_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/care_form_page.dart';
import '../../looks/pages/care_list_page.dart';
import '../../looks/pages/care_page.dart';
import '../../looks/pages/care_parts.dart';
import '../../looks/pages/event_page.dart';
import '../../looks/pages/look_parts.dart';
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
    final List<DatedCare> care = ref.watch(datedCareProvider);
    final bool remindsOfCare = ref.watch(careRemindersOnProvider);
    return LookSettingsPage(
      page: LookPage.reminders,
      title: 'Reminders',
      subtitle: 'What comes again and again',
      isOff: isOff,
      children: <Widget>[
        if (isOff)
          LookSection(
            title: 'Notifications are off',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _permissionStatus.isPermanentlyDenied
                      ? 'Nothing will appear. Allow them in the settings of '
                          'your phone.'
                      : 'Nothing will appear until you allow them.',
                  style: style.body(
                      textStyle: TextStyle(
                          fontSize: 16, height: 1.3, color: style.ink)),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _allow,
                  child: Text(_permissionStatus.isPermanentlyDenied
                      ? 'Open settings'
                      : 'Allow notifications'),
                ),
              ],
            ),
          ),
        _CareOverview(care),
        LookSection(
          title: 'When to tell you',
          isLast: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (ref.watch(careRemindersProvider).isSupported) ...<Widget>[
                _switchRow(
                  icon: Icons.notifications_active_outlined,
                  title: 'Reminders in folders',
                  subtitle: 'On this phone, at their times',
                  isOff: isOff,
                  value: remindsOfCare,
                  onChanged: isAllowed
                      ? ref.read(careRemindersOnProvider.notifier).set
                      : null,
                ),
                if (isAllowed && remindsOfCare) const ExactHint(),
              ],
              _switchRow(
                icon: Icons.alarm_rounded,
                title: 'Habits',
                subtitle: habitTime == null
                    ? 'Once a day, at a time you choose'
                    : 'Every day at ${habitTime.format(context)}',
                isOff: isOff,
                value: habitTime != null,
                onChanged: !isAllowed
                    ? null
                    : (bool on) => on ? _pickHabitTime() : _setHabitTime(null),
                more: habitTime != null && isAllowed
                    ? TextButton(
                        onPressed: _pickHabitTime,
                        child: const Text('Change'),
                      )
                    : null,
              ),
              _switchRow(
                icon: Icons.wb_sunny_outlined,
                title: 'Every morning at 8',
                subtitle: 'To look at what is coming up',
                isOff: isOff,
                value:
                    ref.read(notificationServiceProvider).isMorningReminderOn,
                onChanged: isAllowed ? _setMorning : null,
              ),
              const SizedBox(height: 10),
              Text(
                'When to be reminded of an event is chosen in the event itself.',
                style: style.body(
                    textStyle: TextStyle(
                        fontSize: 15, height: 1.35, color: style.dim)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _switchRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isOff,
    required bool value,
    required ValueChanged<bool>? onChanged,
    Widget? more,
  }) =>
      LookRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        isOff: isOff,
        trailing: <Widget>[
          if (more != null) more,
          // The row says its title already, unless it has two things to tap.
          Semantics(
            label: more == null ? null : title,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ],
      );
}

/// The reminders themselves: the first few of them, and the way to all.
class _CareOverview extends StatelessWidget {
  const _CareOverview(this.all);

  /// Those that are due come first.
  final List<DatedCare> all;

  static const int _shown = 5;

  /// Of those that are due. With hundreds, the page would open slowly.
  static const int _shownDue = 30;

  @override
  Widget build(BuildContext context) {
    void open(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    final int due = all.where((DatedCare c) => c.status.isOpen).length;
    final int shown =
        math.min(all.length, due.clamp(_shown, _shownDue));
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: Text(
                  'For medicine, plants, a dog\'s nails and the like: the app '
                  'tells you when it is time, and remembers when you did it.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            for (final DatedCare item in all.take(shown))
              CareRow(
                item,
                key: ValueKey<String>(item.task.id),
                showsFolder: true,
                onOpen: () => open(CarePage(id: item.task.id)),
              ),
            if (all.length > shown)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextButton(
                    onPressed: () => open(const CareListPage()),
                    child: Text('All ${all.length} reminders'),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: all.isEmpty
                  ? FilledButton.icon(
                      onPressed: () => open(const CareFormPage()),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add a reminder'),
                    )
                  : OutlinedButton.icon(
                      onPressed: () => open(const CareFormPage()),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add a reminder'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
