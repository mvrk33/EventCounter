import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../care/providers/care_reminders_provider.dart';
import '../../care/services/care_reminders.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/care_actions.dart';
import '../../looks/pages/care_parts.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/views/event_row.dart';
import '../../looks/views/quiet_parts.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notifications_allowed.dart';
import '../../special/special_mornings.dart';

/// When the app tells about events, reminders and habits, and the morning.
class NotificationTimesScreen extends ConsumerWidget {
  const NotificationTimesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool? isAllowed = ref.watch(notificationsAllowedProvider).valueOrNull;
    final bool areOn = ref.watch(notificationsOnProvider);
    // The others keep what was chosen, for when these are on again.
    final bool isOff = isAllowed == false || !areOn;
    final bool? canCome = isAllowed == null ? null : isAllowed && areOn;
    final bool remindsOfCare = ref.watch(careRemindersOnProvider);
    final String nine = careClock(context)(_eventMinute);
    final String eight = careClock(context)(_morningMinute);
    ValueChanged<bool>? ifItCan(ValueChanged<bool> set) =>
        canCome == true ? set : null;
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Notifications',
      subtitle: '',
      isOff: isOff,
      children: <Widget>[
        if (isAllowed == false) const _NotAllowed(),
        LookCard(children: <Widget>[
          _Row(
            emoji: '📱',
            title: 'All notifications',
            subtitle: areOn
                ? 'Everything that is on below'
                : 'Paused. What you chose below is kept',
            isOff: isAllowed == false,
            isOn: areOn,
            onChanged: isAllowed != true
                ? null
                : ref.read(notificationsOnProvider.notifier).set,
          ),
        ]),
        const SizedBox(height: 12),
        LookCard(indent: _Row.textStart, children: <Widget>[
          _Row(
            emoji: '🗓️',
            title: 'Events',
            subtitle: 'At $nine, on the days chosen in each event',
            isOff: isOff,
            isOn: ref.watch(eventRemindersOnProvider),
            onChanged:
                ifItCan(ref.read(eventRemindersOnProvider.notifier).set),
          ),
          _Row(
            emoji: '🏅',
            title: 'Milestones',
            subtitle: 'Such as 1000 days, on the day at $nine',
            isOff: isOff,
            isOn: ref.watch(milestoneRemindersOnProvider),
            onChanged:
                ifItCan(ref.read(milestoneRemindersOnProvider.notifier).set),
          ),
          if (ref.watch(careRemindersProvider).isSupported)
            _Row(
              emoji: '🔔',
              title: 'Reminders',
              subtitle: 'Each at its own time',
              isOff: isOff,
              isOn: remindsOfCare,
              onChanged:
                  ifItCan(ref.read(careRemindersOnProvider.notifier).set),
              below: canCome == true && remindsOfCare
                  ? const ExactHint()
                  : null,
            ),
          HabitTimeRow(isAllowed: canCome),
        ]),
        const SizedBox(height: 12),
        LookCard(indent: _Row.textStart, children: <Widget>[
          _MorningRow(isAllowed: canCome),
          _Row(
            emoji: '✨',
            title: 'Special days',
            subtitle: 'At $eight, when your day has something special',
            isOff: isOff,
            isOn: ref.watch(specialMorningsOnProvider),
            onChanged: ifItCan((bool on) => setSpecialMornings(ref, on)),
          ),
        ]),
      ],
    );
  }

  static const int _morningMinute = 8 * 60;

  /// See [eventReminders].
  static const int _eventMinute = 9 * 60;
}

/// The first thing on the page while nothing would come.
class _NotAllowed extends StatelessWidget {
  const _NotAllowed();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: LookCard(children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: <Widget>[
                Text('Notifications are off. Nothing will appear until you '
                    'allow them.',
                    style: quietText(context, 16, height: 1.3)),
                FilledButton(
                  onPressed: () => allowNotifications(context),
                  child: const Text('Allow notifications',
                      textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ]),
      );
}

/// What the app can tell about, with its switch.
class _Row extends StatelessWidget {
  const _Row({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.isOff,
    required this.isOn,
    required this.onChanged,
    this.more,
    this.below,
  });

  final String emoji;
  final String title;
  final String subtitle;

  /// See [LookRow.isOff].
  final bool isOff;
  final bool isOn;
  final ValueChanged<bool>? onChanged;

  /// Another button before the switch.
  final Widget? more;
  final Widget? below;

  static const double _side = 14;

  /// Where the words begin.
  static const double textStart = _side + 46 + 12;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LookRow(
            leading: PictureTile(emoji,
                color: 0,
                size: 46,
                ground: Color.lerp(
                    style.card, style.accent, style.isDark ? 0.3 : 0.15)),
            title: title,
            titleStyle: quietText(context, 16,
                weight: FontWeight.w600, height: 1.3),
            subtitle: subtitle,
            isOff: isOff,
            trailing: <Widget>[
              if (more case final Widget more) more,
              // The row says its title already, unless it has two things to tap.
              Semantics(
                label: more == null ? null : title,
                child: Switch(value: isOn, onChanged: onChanged),
              ),
            ],
          ),
          if (below case final Widget below) below,
        ],
      ),
    );
  }
}

/// Once a day about the habits, with the time.
class HabitTimeRow extends ConsumerStatefulWidget {
  const HabitTimeRow({super.key, required this.isAllowed});

  /// Null while it is not known.
  final bool? isAllowed;

  @override
  ConsumerState<HabitTimeRow> createState() => _HabitTimeRowState();
}

class _HabitTimeRowState extends ConsumerState<HabitTimeRow> {
  int? get _minute =>
      ref.read(notificationServiceProvider).habitReminderMinute;

  Future<void> _pick() async {
    final int minute = _minute ?? 20 * 60;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      // The clock needs more room than a small phone has when it is turned.
      initialEntryMode: MediaQuery.sizeOf(context).height < 400
          ? TimePickerEntryMode.input
          : TimePickerEntryMode.dial,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (picked != null) await _set(picked.hour * 60 + picked.minute);
  }

  Future<void> _set(int? minute) async {
    await ref.read(notificationServiceProvider).setHabitReminder(minute);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final int? minute = _minute;
    final bool isAllowed = widget.isAllowed ?? false;
    return _Row(
      emoji: '🔥',
      title: 'Habits',
      subtitle: minute == null
          ? 'Once a day, at a time you choose'
          : 'Once a day, at ${careClock(context)(minute)}',
      isOff: widget.isAllowed == false,
      isOn: minute != null,
      onChanged:
          !isAllowed ? null : (bool on) => on ? _pick() : _set(null),
      more: minute != null && isAllowed
          ? TextButton(onPressed: _pick, child: const Text('Change'))
          : null,
    );
  }
}

class _MorningRow extends ConsumerStatefulWidget {
  const _MorningRow({required this.isAllowed});

  final bool? isAllowed;

  @override
  ConsumerState<_MorningRow> createState() => _MorningRowState();
}

class _MorningRowState extends ConsumerState<_MorningRow> {
  Future<void> _set(bool on) async {
    await ref.read(notificationServiceProvider).setMorningReminder(on);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => _Row(
        emoji: '☀️',
        title: 'Every morning',
        // It names no events: what is in it was fixed when it was set.
        subtitle: 'To look at your day, at ${careClock(context)(8 * 60)}',
        isOff: widget.isAllowed == false,
        isOn: ref.read(notificationServiceProvider).isMorningReminderOn,
        onChanged: widget.isAllowed == true ? _set : null,
      );
}

/// At the top of the habits: when to be reminded of them.
class HabitBell extends StatelessWidget {
  const HabitBell({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'When to remind',
        icon: const Icon(Icons.notifications_none_rounded),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (_) => const SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: 20),
              child: _HabitTime(),
            ),
          ),
        ),
      );
}

class _HabitTime extends ConsumerWidget {
  const _HabitTime();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Semantics(
              header: true,
              child: Text('Remind me of my habits',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          const NotificationsOffLine(),
          Material(
            type: MaterialType.transparency,
            child: HabitTimeRow(
                isAllowed: ref.watch(notificationsOnProvider)
                    ? ref.watch(notificationsAllowedProvider).valueOrNull
                    : false),
          ),
        ],
      );
}
