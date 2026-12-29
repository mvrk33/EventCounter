import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/links.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../updates/update_service.dart';
import '../widgets/settings_tiles.dart';

const String _developerUrl = 'https://github.com/mvrk33';
const String _sourceUrl = '$_developerUrl/EventCounter';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.updates});

  /// Null where something else brings the updates.
  final UpdateService? updates;

  @override
  Widget build(BuildContext context) => LookSettingsPage(
        page: LookPage.settings,
        title: 'About',
        subtitle: 'Event Counter is free and open source',
        children: <Widget>[
          if (updates case final UpdateService updates)
            SettingsGroup(
              children: <Widget>[
                ValueListenableBuilder<Box<dynamic>>(
                  valueListenable: updates.automaticChanges,
                  builder: (_, __, ___) => SettingsTile.toggle(
                    picture: 'repeat',
                    title: 'Look for updates',
                    subtitle: 'Asks GitHub about once a day',
                    isOn: updates.isAutomatic,
                    onChanged: updates.setAutomatic,
                  ),
                ),
              ],
            ),
          SettingsGroup(
            children: <Widget>[
              SettingsTile(
                picture: 'shield',
                title: 'Privacy policy',
                leavesApp: true,
                onTap: () => openLink(context, privacyPolicyUrl),
              ),
              SettingsTile(
                picture: 'globe',
                title: 'Source code',
                leavesApp: true,
                onTap: () => openLink(context, _sourceUrl),
              ),
              SettingsTile(
                picture: 'heart',
                title: 'Developer',
                subtitle: 'Venkata Rajesh Murala',
                leavesApp: true,
                onTap: () => openLink(context, _developerUrl),
              ),
              SettingsTile(
                picture: 'file',
                title: 'Licences',
                subtitle: 'Of what the app is made with',
                onTap: () => showLicensePage(
                    context: context, applicationName: 'Event Counter'),
              ),
            ],
          ),
        ],
      );
}
