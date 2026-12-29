import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../shared/utils/links.dart';
import '../../care/providers/care_provider.dart';
import '../../events/providers/events_provider.dart';
import '../../habits/providers/habits_provider.dart';
import '../../looks/app_icon_picture.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../updates/update_dialog.dart';
import '../../updates/update_flow.dart';
import '../../updates/update_service.dart';
import '../last_synced.dart';
import '../widgets/settings_tiles.dart';
import 'files_screen.dart';

/// Whether there is a newer version, and the way to it. The same page as in
/// Spendlight.
class UpdatesScreen extends ConsumerStatefulWidget {
  const UpdatesScreen({super.key, required this.version});

  /// The one that is installed.
  final String version;

  @override
  ConsumerState<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends ConsumerState<UpdatesScreen> {
  /// The start of the page, where it says how a look goes.
  final GlobalKey _start = GlobalKey();

  void _look() {
    final BuildContext? start = _start.currentContext;
    if (start != null) Scrollable.ensureVisible(start);
    ref.read(updateFlowProvider).look();
  }

  String? _lastLook(UpdateService updates) {
    final DateTime? at = updates.lookedAt;
    return at == null ? null : 'Last looked: ${momentText(context, at)}';
  }

  @override
  Widget build(BuildContext context) {
    final UpdateFlow flow = ref.watch(updateFlowProvider);
    final UpdateService updates = flow.updates;
    final AppUpdate? update = flow.update;
    final LookStyle style = LookStyle.of(context);
    final bool isOnlyHere =
        ref.watch(authStateChangesProvider).valueOrNull == null &&
            (ref.watch(eventsProvider).isNotEmpty ||
                ref.watch(habitsProvider).isNotEmpty ||
                ref.watch(careProvider).isNotEmpty);
    return LookSettingsPage(
      page: LookPage.settings,
      title: 'Updates',
      subtitle: 'New versions of Event Counter',
      children: <Widget>[
        KeyedSubtree(key: _start, child: _card(flow)),
        if (update != null)
          SettingsGroup(
            children: <Widget>[
              if (isOnlyHere && !flow.isBusy)
                SettingsTile(
                  picture: 'download',
                  title: 'Save a backup first',
                  subtitle: 'Everything is only on this phone',
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const FilesScreen())),
                ),
              SettingsTile(
                picture: 'info',
                title: 'What is new',
                onTap: () => showWhatIsNew(context, flow),
              ),
            ],
          ),
        SettingsGroup(
          children: <Widget>[
            ValueListenableBuilder<Box<dynamic>>(
              valueListenable: updates.automaticChanges,
              builder: (_, __, ___) => SettingsTile.toggle(
                picture: 'calendar',
                title: 'Look for updates',
                subtitle: 'About once a day, while it is open',
                isOn: updates.isAutomatic,
                onChanged: updates.setAutomatic,
              ),
            ),
            // The card has this button when there is nothing else to do.
            if (update != null)
              SettingsTile(
                picture: 'repeat',
                title: 'Check now',
                subtitle: _lastLook(updates),
                // It leads to no other page.
                hasArrow: false,
                onTap: flow.isBusy ? null : _look,
              ),
          ],
        ),
        LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Text(
              'Updates come from GitHub, which then sees the internet address '
              'of your phone, as with any visit. Nothing about you or your '
              'events is sent.',
              style: style.body(
                  textStyle:
                      TextStyle(fontSize: 14, height: 1.35, color: style.dim)),
            ),
          ),
        ),
      ],
    );
  }

  /// How it stands, and the one thing to do about it.
  Widget _card(UpdateFlow flow) {
    final UpdateService updates = flow.updates;
    final AppUpdate? update = flow.update;
    final String installed = 'Version ${widget.version}';
    final String? lastLook = _lastLook(updates);
    if (flow.isLooking) {
      return UpdateHero(
        title: 'Looking for a newer version',
        text: installed,
        children: const <Widget>[UpdateButton('Check now', null)],
      );
    }
    if (flow.couldNotLook) {
      return UpdateHero(
        problem: 'Could not look for updates. Check your connection and try '
            'again.',
        title: installed,
        text: lastLook,
        children: <Widget>[UpdateButton('Try again', _look)],
      );
    }
    if (update == null) {
      final String? newer = updates.newerThan(widget.version);
      return switch ((lastLook, newer)) {
        (null, _) => UpdateHero(
            title: installed,
            text: 'Event Counter has not looked\nfor a newer one yet.',
            children: <Widget>[UpdateButton('Check now', _look)],
          ),
        // Found before the app was closed.
        (final String last, final String newer) => UpdateHero(
            title: 'Version $newer is here',
            text: 'You have ${widget.version}\n$last',
            children: <Widget>[UpdateButton('Check now', _look)],
          ),
        (final String last, null) => UpdateHero(
            title: 'You have the newest version',
            text: '$installed\n$last',
            children: <Widget>[
              UpdateButton('Check now', _look, isOutlined: true)
            ],
          ),
      };
    }

    final UpdateFile? apk = update.apk;
    final bool isSkipped = updates.isSkipped(update);
    final bool isOffer = flow.step == UpdateStep.offer;
    Widget browser() => UpdateLink(
        'Open in the browser', () => openLink(context, update.page));
    Widget skip() => UpdateLink('Skip this version', flow.skip);
    return UpdateHero(
      sign: 'New version',
      title: 'Event Counter ${update.version}',
      text: <String>[
        <String>[
          'You have ${widget.version}',
          if (apk != null) megabytes(apk.size),
        ].join(' · '),
        if (apk == null)
          'It has no file that the app can install on this phone.'
        else if (isSkipped)
          'You skipped this version, so it does not come up by itself.'
        else if (isOffer)
          'An update only replaces the app.\nYour events stay.',
      ].join('\n'),
      children: switch (flow.step) {
        _ when apk == null => <Widget>[
            UpdateButton('Open in the browser',
                () => openLink(context, update.page)),
            if (!isSkipped) skip(),
          ],
        UpdateStep.offer => <Widget>[
            UpdateButton('Update now', flow.download),
            if (!isSkipped) skip(),
          ],
        UpdateStep.downloading => <Widget>[
            Builder(
              builder: (BuildContext context) => UpdateProgress(
                bytes: flow.bytes,
                size: apk.size,
                color: settingsCardColours(context).ink,
              ),
            ),
            const UpdateHint('You can use Event Counter meanwhile. Keep it open '
                'until this is done.'),
            UpdateButton('Cancel', flow.cancel, isOutlined: true),
          ],
        UpdateStep.ready => <Widget>[
            UpdateHint(flow.message ?? 'Ready to install', isImportant: true),
            UpdateButton('Install', flow.install),
          ],
        UpdateStep.downloadFailed || UpdateStep.installFailed => <Widget>[
            UpdateHint(flow.message!, isImportant: true),
            UpdateButton('Try again', flow.tryAgain),
            browser(),
          ],
      },
    );
  }
}

/// The coloured card at the top of the page.
class UpdateHero extends StatelessWidget {
  const UpdateHero({
    super.key,
    this.sign,
    this.problem,
    required this.title,
    this.text,
    required this.children,
  });

  /// Above the title, in small letters.
  final String? sign;
  final String? problem;
  final String title;
  final String? text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final (:Color ground, :Color ink) = settingsCardColours(context);
    TextStyle words(double size, FontWeight weight) => style.body(
        textStyle: TextStyle(
            fontSize: size, height: 1.35, fontWeight: weight, color: ink));
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Material(
          color: ground,
          borderRadius: settingsCorners(style),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Large text needs all of the room.
                if (!isTight(context)) ...<Widget>[
                  const Center(
                      child: AppIconPicture(AppIcon.classic, size: 68)),
                  const SizedBox(height: 16),
                ],
                if (problem case final String problem) ...<Widget>[
                  Semantics(
                    liveRegion: true,
                    child: Text(problem,
                        textAlign: TextAlign.center,
                        style: words(15, FontWeight.w600)),
                  ),
                  const SizedBox(height: 10),
                ],
                if (sign case final String sign)
                  Text(sign,
                      textAlign: TextAlign.center,
                      style: words(14, FontWeight.w700)),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(title,
                      textAlign: TextAlign.center,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.5),
                      style: words(sign == null ? 21 : 25, FontWeight.w700)),
                ),
                if (text case final String text) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(text,
                      textAlign: TextAlign.center,
                      style: words(15, FontWeight.w400)),
                ],
                const SizedBox(height: 18),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// On an [UpdateHero]: the colours of the card, the other way round.
class UpdateButton extends StatelessWidget {
  const UpdateButton(this.label, this.onPressed,
      {super.key, this.isOutlined = false});

  final String label;
  final VoidCallback? onPressed;

  /// For what is not needed now.
  final bool isOutlined;

  @override
  Widget build(BuildContext context) {
    final (:Color ground, :Color ink) = settingsCardColours(context);
    const Size size = Size.fromHeight(52);
    final Widget text = Text(label, textAlign: TextAlign.center);
    return isOutlined
        ? OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              backgroundColor: Colors.transparent,
              foregroundColor: ink,
              side: BorderSide(color: ink, width: 1.5),
            ),
            onPressed: onPressed,
            child: text,
          )
        : FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: size,
              backgroundColor: ink,
              foregroundColor: ground,
              disabledBackgroundColor: ink.withValues(alpha: 0.25),
              disabledForegroundColor: ink,
            ),
            onPressed: onPressed,
            child: text,
          );
  }
}

class UpdateLink extends StatelessWidget {
  const UpdateLink(this.label, this.onPressed, {super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Center(
          child: TextButton(
            style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: settingsCardColours(context).ink),
            onPressed: onPressed,
            child: Text(label, textAlign: TextAlign.center),
          ),
        ),
      );
}

class UpdateHint extends StatelessWidget {
  const UpdateHint(this.text, {super.key, this.isImportant = false});

  final String text;

  /// Read aloud when it appears.
  final bool isImportant;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Semantics(
          liveRegion: isImportant,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: LookStyle.of(context).body(
                textStyle: TextStyle(
                    fontSize: 15,
                    height: 1.35,
                    fontWeight:
                        isImportant ? FontWeight.w600 : FontWeight.w400,
                    color: settingsCardColours(context).ink)),
          ),
        ),
      );
}
