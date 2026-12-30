import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../looks/look_views.dart';
import '../../looks/pages/event_form_page.dart' show LookChoice;
import '../../looks/pages/look_parts.dart';
import '../../looks/views/quiet_parts.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notifications_allowed.dart';
import '../../settings/widgets/settings_tiles.dart';
import '../day_facts.dart';
import '../fact_choice.dart';
import '../special_mornings.dart';
import '../widgets/special_parts.dart';

/// Which festivals and which facts the user wants.
class SpecialSettingsPage extends ConsumerWidget {
  const SpecialSettingsPage({super.key});

  static const Map<FactKind, (String, String)> _about =
      <FactKind, (String, String)>{
    FactKind.festival: ('diya_lamp', 'Telugu, Indian, all religions'),
    FactKind.sky: ('telescope', 'Moon, eclipses, shooting stars'),
    FactKind.person: ('crown', 'Who shares your day'),
    FactKind.history: ('rocket', 'What humanity did on it'),
    FactKind.worldDay: (
      'globe_showing_asia_australia',
      'Such as Yoga Day or Pi Day'
    ),
    FactKind.fancy: ('sparkles', '4.4.24, 12.12.12, 29 February'),
  };

  static Set<T> _with<T>(Set<T> all, T one, bool isOn) =>
      <T>{
        for (final T other in all)
          if (other != one) other,
        if (isOn) one,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FactChoice choice = ref.watch(factChoiceProvider);
    return SpecialPage(
      title: 'What makes a day special',
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: SettingsGroup(
            children: <Widget>[
              for (final MapEntry<FactKind, (String, String)> e
                  in _about.entries)
                SettingsTile.toggle(
                  picture: e.value.$1,
                  title: e.key.label,
                  subtitle: e.value.$2,
                  isOn: choice.kinds.contains(e.key),
                  onChanged: (bool on) => setFactChoice(
                      ref,
                      FactChoice(
                          kinds: _with(choice.kinds, e.key, on),
                          groups: choice.groups)),
                ),
            ],
          ),
        ),
        if (choice.kinds.contains(FactKind.festival)) ...<Widget>[
          const SliverToBoxAdapter(child: SpecialTitle('Festivals of')),
          specialSliver(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final FestivalGroup group in FestivalGroup.values)
                  LookChoice(
                    label: group.label,
                    selected: choice.groups.contains(group),
                    onTap: () => setFactChoice(
                        ref,
                        FactChoice(
                            kinds: choice.kinds,
                            groups: _with(choice.groups, group,
                                !choice.groups.contains(group)))),
                  ),
              ],
            ),
            below: 18,
          ),
        ],
        SliverToBoxAdapter(
          child: SettingsGroup(
            children: <Widget>[
              SettingsTile.toggle(
                picture: 'bell',
                title: 'Tell me in the morning',
                subtitle: ref.watch(notificationsOnProvider)
                    ? 'At 8:00, when my day has something special'
                    : 'All notifications are off on this phone',
                // The choice is kept, but nothing comes while all is off.
                isOn: ref.watch(notificationsOnProvider) &&
                    ref.watch(specialMorningsOnProvider),
                onChanged: (bool on) => _setMornings(context, ref, on),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: LookWidth(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                  'All of it is in the app. Nothing about your days leaves the '
                  'phone.',
                  style: quietText(context, 14,
                      height: 1.35, color: LookStyle.of(context).dim)),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _setMornings(
      BuildContext context, WidgetRef ref, bool on) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NotificationService phone = ref.read(notificationServiceProvider);
    if (on && !await offerNotifications(context, ref)) return;
    if (on &&
        !await phone.hasNotificationPermission() &&
        !await phone.requestPermissions()) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Notifications are off. Allow them in the settings of '
              'the phone.')));
      return;
    }
    await setSpecialMornings(ref, on);
  }
}
