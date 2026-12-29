import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/links.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../widgets/settings_tiles.dart';

const String _developerUrl = 'https://github.com/mvrk33';
const String _sourceUrl = '$_developerUrl/EventCounter';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) => LookSettingsPage(
        page: LookPage.settings,
        title: 'About',
        subtitle: 'Event Counter is free and open source',
        children: <Widget>[
          SettingsGroup(
            children: <Widget>[
              SettingsTile(
                picture: 'shield',
                title: 'Privacy policy',
                leavesApp: true,
                onTap: () => openLink(context, privacyPolicyUrl),
              ),
              SettingsTile(
                picture: 'globe_showing_asia_australia',
                title: 'Source code',
                leavesApp: true,
                onTap: () => openLink(context, _sourceUrl),
              ),
              SettingsTile(
                picture: 'red_heart',
                title: 'Developer',
                subtitle: 'Venkata Rajesh Murala',
                leavesApp: true,
                onTap: () => openLink(context, _developerUrl),
              ),
              SettingsTile(
                picture: 'file_folder',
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
