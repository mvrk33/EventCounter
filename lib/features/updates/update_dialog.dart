import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pin_security_service.dart';
import '../../shared/utils/links.dart';
import '../care/providers/care_provider.dart';
import '../events/providers/events_provider.dart';
import '../habits/providers/habits_provider.dart';
import '../looks/look_views.dart';
import 'release_notes.dart';
import 'update_card.dart';
import 'update_service.dart';

/// What the user says to an update they do not install now.
enum UpdateAnswer {
  /// It waits in the settings, and is not offered again by itself.
  later,

  /// It may be offered again from tomorrow on.
  notToday,
}

Future<T?> _showCard<T>(BuildContext context, Widget card) => showDialog<T>(
      context: context,
      // A tap beside it must not end a download, or count as an answer.
      barrierDismissible: false,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => card,
    );

bool _isInFront(BuildContext context) =>
    context.mounted && (ModalRoute.of(context)?.isCurrent ?? false);

/// Says what is new in [update], and downloads and installs it. Does nothing if
/// something else has been opened over the page of [context].
/// [isUnasked] if the user has not just looked for updates.
Future<void> showUpdateDialog(
    BuildContext context, UpdateService updates, AppUpdate update,
    {bool isUnasked = false}) async {
  if (!_isInFront(context)) return;
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  updates.markOffered(update).ignore();
  final UpdateAnswer? answer = await _showCard<UpdateAnswer>(
      context, UpdateDialog(updates: updates, update: update));
  if (answer == UpdateAnswer.notToday) {
    await updates.remindTomorrow();
    return;
  }
  await updates.markShown(update);
  if (isUnasked) {
    messenger.showSnackBar(const SnackBar(
        content: Text('To update later, tap Check now in the settings.')));
  }
}

enum _Step { offer, downloading, ready, downloadFailed, installFailed }

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.updates, required this.update});

  final UpdateService updates;
  final AppUpdate update;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  _Step _step = _Step.offer;
  int _bytes = 0;
  File? _file;

  /// What went wrong, or what to do before the update can be installed.
  String? _message;
  bool _isInstalling = false;

  late final List<NoteBlock> _notes =
      readReleaseNotes(widget.update.notes, version: widget.update.version);

  UpdateFile? get _apk => widget.update.apk;

  static String _millions(int bytes) => (bytes / 1000000).toStringAsFixed(0);

  /// Kept on one line with its unit.
  String get _size => '${_millions(_apk!.size)}\u00A0MB';

  void _show(_Step step, [String? message]) => setState(() {
        _step = step;
        _message = message;
      });

  Future<void> _download() async {
    final UpdateFile apk = _apk!;
    widget.updates.markStarted(widget.update).ignore();
    _bytes = 0;
    _show(_Step.downloading);
    try {
      final File file = await widget.updates.download(
        apk,
        isCancelled: () => !mounted,
        onProgress: (int bytes) {
          // One step for every percent is enough to look at.
          if (mounted && (bytes - _bytes) * 100 >= apk.size) {
            setState(() => _bytes = bytes);
          }
        },
      );
      if (!mounted) return;
      _file = file;
      _show(_Step.ready);
      await _install();
    } catch (e) {
      debugPrint('Downloading the update failed: $e');
      if (!mounted) return;
      _show(
          _Step.downloadFailed,
          'Check your connection and that the phone has free storage, then '
          'try again.');
    }
  }

  Future<void> _install() async {
    // A second tap would open Android's screen twice.
    if (_isInstalling) return;
    _isInstalling = true;
    _Step step = _Step.ready;
    String? message;
    try {
      final InstallStart start = await widget.updates.install(_file!);
      switch (start) {
        case InstallStart.started:
          break;
        case InstallStart.needsPermission:
          message = 'Allow Event Counter to install updates, come back and tap '
              'Install.';
        case InstallStart.refused:
          // For example because Android has cleared it away. Then load it again.
          _file = null;
          step = _Step.installFailed;
          message = 'This file cannot be installed as an update. Try again to '
              'download it once more.';
      }
    } catch (e) {
      debugPrint('Installing the update failed: $e');
      step = _Step.installFailed;
      message = 'Android could not open the update.';
    }
    _isInstalling = false;
    if (mounted) _show(step, message);
  }

  void _close([UpdateAnswer? answer]) => Navigator.of(context).pop(answer);

  @override
  Widget build(BuildContext context) {
    final AppUpdate update = widget.update;
    return UpdateCard(
      state: switch (_step) {
        _Step.offer => 'New version',
        _Step.downloading => 'Downloading',
        _Step.ready => 'Ready to install',
        _Step.downloadFailed => 'The download failed',
        _Step.installFailed => 'The installation failed',
      },
      isProblem: _step == _Step.downloadFailed || _step == _Step.installFailed,
      title: 'Event Counter ${update.version}',
      detail: <String>[
        if (update.installed != null) 'You have ${update.installed}',
        if (_apk != null) _size,
      ].join(' · '),
      text: _notes.isEmpty ? null : ReleaseNotes(_notes),
      footnote: 'Your events, habits and settings are kept.',
      lowerHeight: 158,
      step: (_step, _message),
      lower: (bool isLow) => _FadeIn(
        key: ValueKey<_Step>(_step),
        child: switch (_step) {
          _Step.offer => _offer(isLow),
          _Step.downloading => _progress(),
          _Step.ready => _ready(isLow),
          _Step.downloadFailed || _Step.installFailed => _failure(),
        },
      ),
    );
  }

  Widget _browserButton() => _QuietButton(
        'Open in the browser',
        () => openLink(context, widget.update.page),
        isAside: true,
      );

  Widget _offer(bool isLow) {
    final Widget answers = _ButtonRow(<Widget>[
      _QuietButton('Later', () => _close(UpdateAnswer.later)),
      // Nothing comes up by itself otherwise.
      if (widget.updates.isAutomatic)
        _QuietButton('Not today', () => _close(UpdateAnswer.notToday)),
      if (isLow && _apk != null) _browserButton(),
    ]);
    return _apk == null
        ? _Lower(<Widget>[
            const _Hint('This version has no file that the app can install on '
                'this phone.'),
            _MainButton('Open in the browser',
                () => openLink(context, widget.update.page)),
            answers,
          ])
        : _Lower(<Widget>[
            _MainButton('Update now', _download),
            answers,
            if (!isLow) _browserButton(),
          ]);
  }

  Widget _progress() => _Lower(<Widget>[
        _Progress(
          value: _bytes / _apk!.size,
          amount: '${_millions(_bytes)} of $_size',
        ),
        // Closing the card also ends the download.
        _QuietButton('Cancel', _close),
      ]);

  Widget _ready(bool isLow) => _Lower(<Widget>[
        _MainButton('Install', _install),
        _Hint(
          _message ??
              'Android asks you to confirm. If you have to allow updates '
                  'first, do so and come back.',
          isImportant: _message != null,
          above: isLow ? 6 : 10,
          below: isLow ? 2 : 10,
        ),
        _QuietButton('Later', () => _close(UpdateAnswer.later)),
      ]);

  Widget _failure() => _Lower(<Widget>[
        _Hint(_message!, isImportant: true),
        _MainButton('Try again', _file == null ? _download : _install),
        _ButtonRow(<Widget>[
          _QuietButton('Close', _close),
          _browserButton(),
        ]),
      ]);
}

/// Fills the space it gets from top to bottom.
class _Lower extends StatelessWidget {
  const _Lower(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
}

/// Lets a new step appear softly.
class _FadeIn extends StatelessWidget {
  const _FadeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 180),
          builder: (_, double opacity, Widget? child) => Opacity(
              opacity: opacity, alwaysIncludeSemantics: true, child: child),
          child: child,
        );
}

class _MainButton extends StatelessWidget {
  const _MainButton(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      );
}

class _QuietButton extends StatelessWidget {
  const _QuietButton(this.label, this.onPressed, {this.isAside = false});

  final String label;
  final VoidCallback onPressed;

  /// Whether it is another way, and not an answer.
  final bool isAside;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(
          foregroundColor:
              isAside ? Theme.of(context).colorScheme.onSurfaceVariant : null,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          textStyle: Theme.of(context)
              .textTheme
              .labelLarge!
              .copyWith(fontSize: isAside ? 14 : 15),
        ),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      );
}

/// Beside each other, or below each other if the text is large.
class _ButtonRow extends StatelessWidget {
  const _ButtonRow(this.buttons);

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        children: buttons,
      );
}

/// A sentence about what to do next.
class _Hint extends StatelessWidget {
  const _Hint(this.text,
      {this.isImportant = false, this.above = 0, this.below = 10});

  final String text;

  /// Read aloud when it appears.
  final bool isImportant;
  final double above;
  final double below;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: above, bottom: below),
      child: Semantics(
        liveRegion: isImportant,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium!.copyWith(
              height: 1.35,
              color: isImportant
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value, required this.amount});

  /// From 0 to 1.
  final double value;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final LookStyle? style = theme.extension<LookStyle>();
    final BorderSide outline = style?.outline ?? BorderSide.none;
    final TextStyle text = theme.textTheme.bodyMedium!.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
    final int quarter = (value * 4).floor() * 25;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Read aloud three times and not with every percent.
          Semantics(
            liveRegion: true,
            container: true,
            label: quarter == 0 ? null : '$quarter percent downloaded',
            excludeSemantics: true,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.fromBorderSide(outline),
              ),
              child: LinearProgressIndicator(
                value: value,
                minHeight: outline == BorderSide.none ? 8 : 16,
                borderRadius: BorderRadius.circular(8),
                color: style?.button ?? theme.colorScheme.primary,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(child: Text(amount, style: text)),
              const SizedBox(width: 12),
              Text('${(value * 100).floor()}\u00A0%', style: text),
            ],
          ),
        ],
      ),
    );
  }
}

/// Says once what is new after an update.
class JustUpdatedDialog extends StatelessWidget {
  const JustUpdatedDialog({super.key, required this.update});

  final AppUpdate update;

  @override
  Widget build(BuildContext context) => UpdateCard(
        state: 'Just updated',
        title: 'Event Counter ${update.version}',
        text: ReleaseNotes(
            readReleaseNotes(update.notes, version: update.version)),
        lower: (bool isLow) => Padding(
          padding: EdgeInsets.only(bottom: isLow ? 6 : 8),
          child: _MainButton('Continue', () => Navigator.of(context).pop()),
        ),
      );
}

/// Asks whether the app may look for updates, and remembers the answer.
Future<void> _askForConsent(BuildContext context, UpdateService updates) async {
  final bool? agreed = await _showCard<bool>(context, const _ConsentDialog());
  // Null if Back was pressed. Then ask again another time.
  if (agreed != null) await updates.setAutomatic(agreed);
}

class _ConsentDialog extends StatelessWidget {
  const _ConsentDialog();

  @override
  Widget build(BuildContext context) => UpdateCard(
        title: 'Look for updates?',
        text: Text(
          'Event Counter can ask GitHub about once a day whether there is a new '
          'version. GitHub then sees the internet address of your phone, like '
          'any website you visit. Nothing about you or your events is sent.\n\n'
          'You can change this in the settings, and look for updates there '
          'yourself.',
          style: Theme.of(context)
              .textTheme
              .bodyMedium!
              .copyWith(fontSize: 15, height: 1.45),
        ),
        lower: (_) => _Lower(<Widget>[
          _MainButton('Yes', () => Navigator.of(context).pop(true)),
          const SizedBox(height: 4),
          _QuietButton('No, thanks', () => Navigator.of(context).pop(false)),
        ]),
      );
}

/// Checks because the user asked for it, so it always says how that went.
Future<void> checkForUpdate(BuildContext context, UpdateService updates) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  AppUpdate? update;
  try {
    update = await updates.check();
  } catch (e) {
    debugPrint('Looking for an update failed: $e');
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not look for updates. Check your connection and '
            'try again.')));
    return;
  }
  if (update == null) {
    messenger.showSnackBar(
        const SnackBar(content: Text('You have the latest version.')));
    return;
  }
  if (context.mounted) await showUpdateDialog(context, updates, update);
}

/// Says what is new after an update. Asks once whether the app may look for
/// updates, and if so, tells the user about a new version. All that when the app
/// is opened, one thing at a time, and not while the user is in the middle of
/// something or the app is locked.
class UpdateNotice extends ConsumerStatefulWidget {
  const UpdateNotice({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends ConsumerState<UpdateNotice> {
  late final AppLifecycleListener _listener;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(updateServiceProvider).cleanUp().ignore();
      _check();
    });
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  bool get _hasItems =>
      ref.read(eventsProvider).isNotEmpty ||
      ref.read(habitsProvider).isNotEmpty ||
      ref.read(careProvider).isNotEmpty;

  static Future<bool> _isUsed(UpdateService updates) async {
    try {
      return await updates.isUsed;
    } catch (_) {
      return false;
    }
  }

  bool get _canShow => _isInFront(context) && !ref.read(appLockedProvider);

  Future<void> _check() async {
    if (_isChecking || !mounted || !_canShow) return;
    _isChecking = true;
    try {
      final UpdateService updates = ref.read(updateServiceProvider);
      final AppUpdate? installed = await updates.justInstalled();
      if (!mounted || !_canShow) return;
      if (installed != null) {
        updates.markWelcomed().ignore();
        await _showCard<void>(context, JustUpdatedDialog(update: installed));
        return;
      }
      // Not as the first thing somebody sees of the app.
      if (updates.isUndecided && _hasItems && await _isUsed(updates)) {
        if (!mounted || !_canShow) return;
        await _askForConsent(context, updates);
      }
      final AppUpdate? update = await updates.checkQuietly();
      if (update == null || !mounted || !_canShow) return;
      await showUpdateDialog(context, updates, update, isUnasked: true);
    } finally {
      _isChecking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appLockedProvider, (_, bool isLocked) {
      if (!isLocked) _check();
    });
    return widget.child;
  }
}
