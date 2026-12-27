import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

const String privacyPolicyUrl =
    'https://mvrk33.github.io/EventCounter/privacy/';

/// Opens [url] in the browser, or says that it could not.
Future<void> openLink(BuildContext context, String url) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  bool opened = false;
  try {
    opened = await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication);
  } on PlatformException catch (e) {
    debugPrint('Opening $url failed: $e');
  }
  if (!opened) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the link.')));
  }
}
