import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/user_context_provider.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../events/providers/events_provider.dart';
import '../../looks/look_views.dart';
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

  /// The page in the style of a look.
  Widget _inLook(LookStyle style) {
    // Until the phone has answered, what it said last time.
    final bool isAllowed = _loadingPermission
        ? ref.read(_wasGrantedProvider)
        : _permissionStatus.isGranted;
    final bool isOff = !isAllowed && !_loadingPermission;
    final TimeOfDay? habitTime = _habitTime;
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
        LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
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

  @override
  Widget build(BuildContext context) {
    if (LookStyle.maybeOf(context) case final LookStyle style) {
      return _inLook(style);
    }
    final notificationService = ref.read(notificationServiceProvider);
    final TimeOfDay? habitTime = _habitTime;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: <Widget>[
            // ── Header ────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Reminders',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1.0,
                            )),
                    const SizedBox(height: 4),
                    Text(
                      'Manage your reminders & permissions.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.65),
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: <Widget>[
                    // ── Permissions group ───────────────────────────────────
                    _NotifGroup(
                      children: <Widget>[
                        _NotifRow(
                          icon: Icons.notifications_active_rounded,
                          iconColor: const Color(0xFF5E6AD2),
                          title: 'Notification permission',
                          subtitle: _permissionStatus.isGranted
                              ? 'Notifications are enabled ✓'
                              : _permissionStatus.isPermanentlyDenied
                                  ? 'Permanently denied – open Settings to enable'
                                  : 'Allow Event Counter to send reminders',
                          trailing: _loadingPermission
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : _permissionStatus.isGranted
                                  ? Icon(Icons.check_circle_rounded,
                                      color: Colors.green.shade600)
                                  : FilledButton(
                                      onPressed: _allow,
                                      style: FilledButton.styleFrom(
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                      child: Text(
                                        _permissionStatus.isPermanentlyDenied
                                            ? 'Settings'
                                            : 'Allow',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                    ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // ── Live event notifications ──────────────────────────
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'LIVE EVENT ALERTS',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                        ),
                      ),
                    ),
                    _NotifGroup(
                      children: <Widget>[
                        _NotifRow(
                          icon: Icons.wb_sunny_rounded,
                          iconColor: Colors.amber,
                          title: 'Daily morning reminder',
                          subtitle: 'Every day at 8 AM',
                          trailing: Switch(
                            value: notificationService.isMorningReminderOn,
                            onChanged: _permissionStatus.isGranted
                                ? _setMorning
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // ── Habit reminders group ─────────────────────────────
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'HABIT REMINDERS',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                        ),
                      ),
                    ),
                    _NotifGroup(
                      children: <Widget>[
                        _NotifRow(
                          icon: Icons.alarm_rounded,
                          iconColor: Colors.orange,
                          title: 'Daily habit reminder',
                          subtitle: habitTime == null
                              ? 'Off'
                              : 'Every day at ${habitTime.format(context)}',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (habitTime != null)
                                TextButton(
                                  onPressed: _permissionStatus.isGranted
                                      ? _pickHabitTime
                                      : null,
                                  child: const Text('Change'),
                                ),
                              Switch(
                                value: habitTime != null,
                                onChanged: !_permissionStatus.isGranted
                                    ? null
                                    : (bool on) => on
                                        ? _pickHabitTime()
                                        : _setHabitTime(null),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // ── Info box ──────────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.1)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(Icons.info_outline_rounded,
                              color: scheme.primary, size: 20),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Event reminders are also configured individually when you create or edit an event.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w600,
                                    height: 1.4,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Helper widgets ──────────────────────────────────────────────────────────

class _NotifGroup extends ConsumerWidget {
  const _NotifGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStressed = ref.watch(userContextProvider
        .select((UserContext c) => c.stressLevel == UserStressLevel.high));
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LiquidGlassContainer(
      color: scheme.primary,
      opacity: isStressed ? 0.15 : 0.05,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.2 : 0.5),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }
}

class _NotifRow extends StatelessWidget {
  const _NotifRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.65),
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 12),
            // Shrinks where large text would leave no room for it.
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.5),
              child: FittedBox(fit: BoxFit.scaleDown, child: trailing),
            ),
          ],
        ],
      ),
    );
  }
}
