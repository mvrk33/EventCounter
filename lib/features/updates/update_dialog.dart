import 'dart:async';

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
import 'update_flow.dart';
import 'update_service.dart';

/// Says what is new in the update of [flow], from the page about updates.
Future<void> showWhatIsNew(BuildContext context, UpdateFlow flow) =>
    _showCard<void>(context, UpdateDialog(flow: flow, isFromPage: true));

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
    {bool isUnasked = false, UpdateFlow? flow}) async {
  if (!_isInFront(context)) return;
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  updates.markOffered(update).ignore();
  final UpdateFlow way = (flow ?? UpdateFlow(updates))..found(update);
  final UpdateAnswer? answer =
      await _showCard<UpdateAnswer>(context, UpdateDialog(flow: way));
  if (answer == UpdateAnswer.notToday) {
    await updates.remindTomorrow();
    return;
  }
  await updates.markShown(update);
  if (isUnasked) {
    messenger.showSnackBar(const SnackBar(
        content: Text('It waits for you in the settings, under Updates.')));
  }
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.flow, this.isFromPage = false});

  /// Has an update.
  final UpdateFlow flow;

  /// Whether the page about updates is behind it. It has the other answers, and
  /// closing the card then changes nothing.
  final bool isFromPage;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  UpdateFlow get _flow => widget.flow;
  late final AppUpdate _update = _flow.update!;
  late final List<NoteBlock> _notes =
      readReleaseNotes(_update.notes, version: _update.version);

  UpdateFile? get _apk => _update.apk;

  @override
  void dispose() {
    // Not while the page is being taken down.
    if (!widget.isFromPage) scheduleMicrotask(_flow.cancel);
    super.dispose();
  }

  void _close([UpdateAnswer? answer]) => Navigator.of(context).pop(answer);

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _flow, builder: _card);

  Widget _card(BuildContext context, Widget? _) {
    final UpdateStep step = _flow.step;
    return UpdateCard(
      state: switch (step) {
        UpdateStep.offer => 'New version',
        UpdateStep.downloading => 'Downloading',
        UpdateStep.ready => 'Ready to install',
        UpdateStep.downloadFailed => 'The download failed',
        UpdateStep.installFailed => 'The installation failed',
      },
      isProblem: step == UpdateStep.downloadFailed ||
          step == UpdateStep.installFailed,
      title: 'Event Counter ${_update.version}',
      detail: <String>[
        if (_update.installed != null) 'You have ${_update.installed}',
        if (_apk case final UpdateFile apk) megabytes(apk.size),
      ].join(' · '),
      text: _notes.isEmpty ? null : ReleaseNotes(_notes),
      footnote: 'Your events, habits and settings are kept.',
      lowerHeight: 158,
      step: (step, _flow.message),
      lower: (bool isLow) => _FadeIn(
        key: ValueKey<UpdateStep>(step),
        child: switch (step) {
          UpdateStep.offer => _offer(isLow),
          UpdateStep.downloading => _progress(),
          UpdateStep.ready => _ready(isLow),
          UpdateStep.downloadFailed || UpdateStep.installFailed => _failure(),
        },
      ),
    );
  }

  Widget _browserButton() => _QuietButton(
        'Open in the browser',
        () => openLink(context, _update.page),
        isAside: true,
      );

  Widget _offer(bool isLow) {
    final Widget answers = _ButtonRow(<Widget>[
      if (widget.isFromPage)
        _QuietButton('Close', _close)
      // Nothing comes up by itself otherwise.
      else if (_flow.updates.isAutomatic) ...<Widget>[
        _QuietButton('Not now', () => _close(UpdateAnswer.notToday)),
        _QuietButton('Skip this version', () => _close(UpdateAnswer.later)),
      ] else
        _QuietButton('Not now', () => _close(UpdateAnswer.later)),
      if (isLow && _apk != null) _browserButton(),
    ]);
    return _apk == null
        ? _Lower(<Widget>[
            const _Hint('This version has no file that the app can install on '
                'this phone.'),
            _MainButton('Open in the browser',
                () => openLink(context, _update.page)),
            answers,
          ])
        : _Lower(<Widget>[
            _MainButton('Update now', _flow.download),
            answers,
            if (!isLow) _browserButton(),
          ]);
  }

  Widget _progress() => _Lower(<Widget>[
        UpdateProgress(bytes: _flow.bytes, size: _apk!.size),
        widget.isFromPage
            ? _QuietButton('Cancel', _flow.cancel)
            // Closing the card also ends the download.
            : _QuietButton('Cancel', _close),
      ]);

  Widget _ready(bool isLow) => _Lower(<Widget>[
        _MainButton('Install', _flow.install),
        _Hint(
          _flow.message ??
              'Android asks you to confirm. If you have to allow updates '
                  'first, do so and come back.',
          isImportant: _flow.message != null,
          above: isLow ? 6 : 10,
          below: isLow ? 2 : 10,
        ),
        _QuietButton('Not now', () => _close(UpdateAnswer.later)),
      ]);

  Widget _failure() => _Lower(<Widget>[
        _Hint(_flow.message!, isImportant: true),
        _MainButton('Try again', _flow.tryAgain),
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

/// "14 MB", kept on one line with its unit.
String megabytes(int bytes) => '${_millions(bytes)}\u00A0MB';

String _millions(int bytes) => (bytes / 1000000).toStringAsFixed(0);

/// How much of an update has come.
class UpdateProgress extends StatelessWidget {
  const UpdateProgress(
      {super.key, required this.bytes, required this.size, this.color});

  final int bytes;
  final int size;

  /// Of the bar and the words, on a coloured card.
  final Color? color;

  double get value => (bytes / size).clamp(0, 1).toDouble();
  String get amount => '${_millions(bytes)} of ${megabytes(size)}';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final LookStyle? style = theme.extension<LookStyle>();
    final BorderSide outline =
        color == null ? style?.outline ?? BorderSide.none : BorderSide.none;
    final TextStyle text = theme.textTheme.bodyMedium!.copyWith(
        color: color ?? theme.colorScheme.onSurfaceVariant,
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
                color: color ?? style?.button ?? theme.colorScheme.primary,
                backgroundColor: color?.withValues(alpha: 0.3) ??
                    theme.colorScheme.surfaceContainerHighest,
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
          'version, and once a week for newer dates of festivals. GitHub then sees the internet address of your phone, like '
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
      final UpdateFlow flow = ref.read(updateFlowProvider);
      // On its way already, from the page about updates.
      if (flow.isBusy || flow.step == UpdateStep.ready) return;
      final AppUpdate? update = await updates.checkQuietly();
      if (update == null || !mounted || !_canShow) return;
      await showUpdateDialog(context, updates, update,
          isUnasked: true, flow: flow);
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
