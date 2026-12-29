import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../looks/look.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/habit_parts.dart';
import '../../looks/pages/look_fields.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/views/quiet_parts.dart';
import '../habit_guess.dart';
import '../models/habit_model.dart';
import '../providers/habits_provider.dart';

/// Creates a habit, or edits [existing].
Future<void> showHabitForm(BuildContext context, {HabitModel? existing}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HabitForm(existing: existing)));

class HabitForm extends ConsumerStatefulWidget {
  const HabitForm({super.key, this.existing});

  final HabitModel? existing;

  @override
  ConsumerState<HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends ConsumerState<HabitForm> {
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title);

  /// What the user chose, or what the habit had. Null while the name decides.
  late String? _emoji = widget.existing?.emoji;
  late int? _color = widget.existing?.color;

  /// Whether all pictures, or all colours, are shown.
  bool _allPictures = false;
  bool _allColors = false;
  String? _error;

  /// A second tap while saving would create the habit twice.
  bool _saving = false;

  bool get _isNew => widget.existing == null;
  String get _name => _title.text.trim();
  HabitLook? get _guess => guessHabitLook(_name);
  String get _shownEmoji => _emoji ?? (_guess ?? usualHabitLook).emoji;
  int get _shownColor => _color ?? (_guess ?? usualHabitLook).color;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final String title = _name;
    if (title.isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    final String emoji = _shownEmoji;
    final int color = _shownColor;
    setState(() => _saving = true);
    final ModalRoute<Object?>? page = ModalRoute.of(context);
    final HabitsNotifier habits = ref.read(habitsProvider.notifier);
    final HabitModel? existing = widget.existing;
    try {
      if (existing == null) {
        await habits.addHabit(title: title, color: color, emoji: emoji);
      } else {
        // Only what was changed: a sync may have brought the rest meanwhile.
        await habits.editHabit(
          existing,
          title: title == existing.title ? null : title,
          color: color == existing.color ? null : color,
          emoji: emoji == existing.emoji ? null : emoji,
        );
      }
    } catch (e) {
      debugPrint('Saving the habit failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the habit. Please try again.';
        });
      }
      return;
    }
    // The page may have been closed, or something opened over it, meanwhile.
    if (!mounted || !(page?.isActive ?? false)) return;
    Navigator.of(context)
      ..popUntil((Route<dynamic> route) => route == page)
      ..pop();
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color ground =
        ref.watch(lookViewsProvider).pageColor(context, LookPage.habits);
    // Ready ones until something is typed.
    final bool isOpen = _name.isNotEmpty || !_isNew;
    final Widget button = LookBottomBar(
      child: FilledButton(
        onPressed: _saving ? null : _save,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        child: Text(_isNew ? 'Start' : 'Save'),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyleOn(ground),
      child: Scaffold(
        backgroundColor: ground,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              // Above the keyboard, unless that leaves no room for the rest.
              final bool isLow = box.maxHeight < 330;
              return Column(
                children: <Widget>[
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(
                          bottom: 12 +
                              (isOpen
                                  ? 0
                                  : MediaQuery.paddingOf(context).bottom)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _top(context),
                          if (isOpen) _preview(context),
                          _nameField(style),
                          if (isOpen) ...<Widget>[
                            _look(context),
                            if (isLow) button,
                          ] else
                            ReadyHabits(onStarted: _close),
                        ],
                      ),
                    ),
                  ),
                  if (isOpen && !isLow) button,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  Widget _top(BuildContext context) => LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 4, 13, 8),
          child: Row(
            children: <Widget>[
              RoundGround(
                child: IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _close,
                ),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(_isNew ? 'New habit' : 'Edit habit',
                      textAlign: TextAlign.center,
                      textScaler: quietScaler(context, 17, 28),
                      style: quietText(context, 17, weight: FontWeight.w600)),
                ),
              ),
              // So that the title is in the middle.
              const SizedBox(width: 48),
            ],
          ),
        ),
      );

  /// The habit as it will be.
  Widget _preview(BuildContext context) {
    final Widget name = Text(_name.isEmpty ? 'Your habit' : _name,
        textScaler: quietScaler(context, 25, 36),
        style: quietText(context, 25,
            weight: FontWeight.w700, height: 1.2, color: Colors.white));
    final Widget start = Text(
        _isNew
            ? 'Starts today'
            : habitCardText(widget.existing!, DateTime.now()),
        style: quietText(context, 14.5, height: 1.35, color: Colors.white));
    // Large words need the whole width.
    final bool tight = isTight(context);
    return HabitWave(
      color: habitShade(context, _shownColor),
      picture: _shownEmoji,
      size: 112,
      below: tight ? name : null,
      child: tight
          ? start
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: <Widget>[name, start],
            ),
    );
  }

  Widget _nameField(LookStyle style) => LookWidth(
        // The same field when the card appears above it, or the keyboard would
        // close.
        key: const ValueKey<String>('name'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LookCard.side),
          child: Semantics(
            label: 'Name',
            child: TextField(
              controller: _title,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: quietText(context, 18, weight: FontWeight.w600),
              cursorColor: readableOn(style.card, style.accent),
              decoration: InputDecoration(
                hintText: 'What do you want to do?',
                hintStyle: quietText(context, 18, color: style.dim),
                hintMaxLines: 2,
                maintainHintSize: false,
                errorText: _error,
                errorMaxLines: 3,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _save(),
            ),
          ),
        ),
      );

  Widget _look(BuildContext context) {
    final HabitLook? guess = _guess;
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(LookCard.side, 14, LookCard.side, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                  guess != null && _emoji == null && _color == null
                      ? 'Picture and colour chosen from the name'
                      : 'Picture and colour',
                  style: quietText(context, 14,
                      height: 1.35, color: LookStyle.of(context).dim)),
            ),
            if (_allPictures)
              EmojiField(
                emoji: _shownEmoji,
                fitting: _pictures(guess, 8),
                onPicked: (String emoji) => setState(() => _emoji = emoji),
              )
            else
              _pictureRow(guess),
            if (_allColors)
              ColorField(
                color: _shownColor,
                onPicked: (int color) => setState(() => _color = color),
              )
            else
              _colorRow(guess),
          ],
        ),
      ),
    );
  }

  /// [count] to choose from: the one shown, the one for the name, and others.
  /// Choosing one leaves them where they are.
  List<String> _pictures(HabitLook? guess, int count) {
    const List<String> usual = <String>[
      '🧘', '🏋️', '👟', '❤️', '📚', '💧', '🌱', '😴', //
    ];
    final List<String> shown = <String>{
      (guess ?? usualHabitLook).emoji,
      ...usual,
    }.take(count).toList();
    if (!shown.contains(_shownEmoji)) shown[0] = _shownEmoji;
    return shown;
  }

  Widget _pictureRow(HabitLook? guess) => Row(
        spacing: 8,
        children: <Widget>[
          for (final String emoji in _pictures(guess, 4))
            Flexible(
              child: _Choice(
                label: emoji,
                isChosen: emoji == _shownEmoji,
                onTap: () => setState(() => _emoji = emoji),
                child: QuietEmoji(emoji, size: 30),
              ),
            ),
          Flexible(
            child: _Choice(
              label: 'All pictures',
              onTap: () {
                hideKeyboard();
                setState(() => _allPictures = true);
              },
              child: const Icon(Icons.more_horiz_rounded),
            ),
          ),
        ],
      );

  Widget _colorRow(HabitLook? guess) {
    final bool isNarrow = MediaQuery.sizeOf(context).width < 370;
    // Pink, violet, blue, green, orange, brown.
    final List<int> shown = <int>{
      (guess ?? usualHabitLook).color,
      for (final int i in const <int>[9, 8, 6, 3, 1, 10]) lookColors[i],
      // With the dots behind them, in one row.
    }.take(isNarrow ? 5 : 6).toList();
    if (!shown.contains(_shownColor)) shown[0] = _shownColor;
    return Wrap(
      spacing: isNarrow ? 0 : 2,
      children: <Widget>[
        for (final int color in shown)
          Semantics(
            button: true,
            selected: color == _shownColor,
            label: lookColors.contains(color)
                ? 'Colour ${lookColors.indexOf(color) + 1}'
                : 'Own colour',
            child: InkResponse(
              onTap: () => setState(() => _color = color),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: habitShade(context, color),
                    child: color == _shownColor
                        ? const Icon(Icons.check_rounded, color: Colors.white)
                        : null,
                  ),
                ),
              ),
            ),
          ),
        IconButton(
          tooltip: 'All colours',
          onPressed: () {
            hideKeyboard();
            setState(() => _allColors = true);
          },
          icon: const Icon(Icons.more_horiz_rounded),
        ),
      ],
    );
  }
}

/// A picture on a small card of its own.
class _Choice extends StatelessWidget {
  const _Choice(
      {required this.label,
      this.isChosen = false,
      required this.onTap,
      required this.child});

  final String label;
  final bool isChosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: isChosen,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: _tile(
          context,
          onTap: onTap,
          isChosen: isChosen,
          child: SizedBox(
              width: 64, height: 56, child: Center(child: child)),
        ),
      );
}

Widget _tile(BuildContext context,
    {required VoidCallback? onTap,
    bool isChosen = false,
    required Widget child}) {
  final LookStyle style = LookStyle.of(context);
  final BoxDecoration box = style.boxOf(18);
  return DecoratedBox(
    decoration: box,
    // Over the edge that it has at night.
    child: Container(
      foregroundDecoration: isChosen
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: readableOn(style.ground, style.accent), width: 2.5),
            )
          : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: child,
        ),
      ),
    ),
  );
}

/// Habits that many people have. A tap starts one at once, with its picture and
/// colour. Those that the user has already are not there.
class ReadyHabits extends ConsumerStatefulWidget {
  const ReadyHabits({super.key, this.onStarted});

  /// To close the page they are on.
  final VoidCallback? onStarted;

  static const List<String> names = <String>[
    'Drink water', 'Walk', 'Read', 'Meditate', //
    'Exercise', 'Vitamins', 'Tidy up', 'Get up early',
  ];

  @override
  ConsumerState<ReadyHabits> createState() => _ReadyHabitsState();
}

class _ReadyHabitsState extends ConsumerState<ReadyHabits> {
  /// A second tap would start it twice.
  bool _isStarting = false;

  Future<void> _start(String name, HabitLook look) async {
    if (_isStarting) return;
    setState(() => _isStarting = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HabitsNotifier habits = ref.read(habitsProvider.notifier);
    try {
      final HabitModel started = await habits.addHabit(
          title: name, color: look.color, emoji: look.emoji);
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text('$name started'),
          persist: false,
          action: SnackBarAction(
              label: 'Undo', onPressed: () => habits.deleteHabit(started.id)),
        ));
      widget.onStarted?.call();
    } catch (e) {
      debugPrint('Starting the habit failed: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not save the habit. Please try again.')));
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Set<String> there = <String>{
      for (final HabitModel habit in ref.watch(habitsProvider))
        habit.title.trim().toLowerCase(),
    };
    final List<String> names = <String>[
      for (final String name in ReadyHabits.names)
        if (!there.contains(name.toLowerCase())) name,
    ];
    if (names.isEmpty) return const SizedBox.shrink();
    final int columns = isTight(context) ? 1 : 2;
    return LookWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(LookCard.side, 14, LookCard.side, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('Tap to start at once',
                  style: quietText(context, 14,
                      height: 1.35, color: LookStyle.of(context).dim)),
            ),
            for (int i = 0; i < names.length; i += columns)
              EvenHeight(
                child: Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (int j = i; j < i + columns; j++)
                      Expanded(
                        child: j < names.length
                            ? _ready(names[j])
                            : const SizedBox(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _ready(String name) {
    final HabitLook look = guessHabitLook(name) ?? usualHabitLook;
    return Semantics(
      container: true,
      button: true,
      child: _tile(
        context,
        onTap: _isStarting ? null : () => _start(name, look),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              spacing: 12,
              children: <Widget>[
                QuietEmoji(look.emoji, size: 28),
                Expanded(
                  child: Text(name,
                      style: quietText(context, 15,
                          weight: FontWeight.w600, height: 1.3)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
