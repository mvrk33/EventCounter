import 'dart:math' as math;

import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../colour_scheme.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'look_parts.dart';

export '../colour_scheme.dart' show lookColors, nearestLookColor;

/// Asks before a form with changes is closed without saving them.
Future<bool> confirmDiscard(BuildContext context, String title) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(title),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    ) ??
    false;

/// Says why a form of something that was there stays open: what was typed can
/// still be copied from it.
void sayNotSaved(BuildContext context, String kind, {required bool isGone}) =>
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
          content: Text(isGone
              ? 'Not saved: this $kind was deleted meanwhile.'
              : 'Not saved: a newer version of the app has changed this $kind. '
                  'Update the app to edit it.')));

/// The main button of a page, always in view below what scrolls.
class LookBottomBar extends StatelessWidget {
  const LookBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        // Without cards, nothing else ends the page above the button.
        border: style.box == null ? null : Border(top: style.edge),
      ),
      child: SafeArea(
        child: LookWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// In a look with one left edge, a choice begins there and not the space around
/// it.
class _AtEdge extends StatelessWidget {
  const _AtEdge({required this.space, required this.child});

  final double space;
  final Widget child;

  @override
  Widget build(BuildContext context) => LookStyle.of(context).sideSpace == null
      ? child
      : Transform.translate(offset: Offset(-space, 0), child: child);
}

/// Before something opens over a form: the keyboard would come back after it, and
/// cover the button that saves.
void hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

/// Scrolls a form to the field with [key], which says what is wrong. It is near
/// the top, but with large text or a phone on its side not always in view there.
Future<void> showField(ScrollController scroll, GlobalKey key) async {
  scroll.jumpTo(0);
  while (true) {
    // The message has just been added, and what is far below is not built.
    await WidgetsBinding.instance.endOfFrame;
    if (!scroll.hasClients) return;
    if (key.currentContext case final BuildContext field when field.mounted) {
      return Scrollable.ensureVisible(field,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
    final ScrollPosition position = scroll.position;
    if (position.pixels >= position.maxScrollExtent) return;
    scroll.jumpTo(math.min(position.pixels + position.viewportDimension,
        position.maxScrollExtent));
  }
}

/// An emoji, typed or chosen from those that fit and some for anything.
class EmojiField extends StatefulWidget {
  const EmojiField({
    super.key,
    required this.emoji,
    required this.fitting,
    required this.onPicked,
  });

  final String emoji;
  final List<String> fitting;
  final ValueChanged<String> onPicked;

  @override
  State<EmojiField> createState() => _EmojiFieldState();
}

class _EmojiFieldState extends State<EmojiField> {
  /// For anything, below those that fit.
  static const List<String> _common = <String>[
    '❤️', '🎂', '🎉', '✈️', '⭐', '💼', //
    '🎓', '🩺', '🏆', '💪', '🏠', '🎁',
  ];

  late final TextEditingController _text =
      TextEditingController(text: widget.emoji);

  @override
  void didUpdateWidget(EmojiField old) {
    super.didUpdateWidget(old);
    if (old.emoji != widget.emoji && _text.text != widget.emoji) {
      _text.text = widget.emoji;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Keeps one symbol: a new one replaces the old, and words are no symbol.
  void _onText(String text) {
    if (text.trim().isEmpty) return;
    // The new one may stand before the old one.
    final List<String> added = text.characters.toList();
    widget.emoji.characters.forEach(added.remove);
    // Digits such as 1️⃣ are symbols because of the marks that follow them.
    final RegExp noSymbol =
        RegExp(r'^[\p{L}\p{N}\p{P}\p{Z}\s][^\uFE0F\u20E3]*$', unicode: true);
    final String emoji = added.lastWhere((String c) => !noSymbol.hasMatch(c),
        orElse: () => widget.emoji);
    _text.value = TextEditingValue(
        text: emoji, selection: TextSelection.collapsed(offset: emoji.length));
    widget.onPicked(emoji);
  }

  Widget _choice(String emoji) {
    final LookStyle style = LookStyle.of(context);
    final bool selected = widget.emoji == emoji;
    return _AtEdge(
      space: 8,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkResponse(
          onTap: () {
            _text.text = emoji;
            widget.onPicked(emoji);
          },
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: selected
                ? BoxDecoration(
                    color: style.soft,
                    shape: BoxShape.circle,
                    border: Border.all(color: style.accent, width: 2),
                  )
                : null,
            child: Text(emoji,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 24)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _text,
            decoration: const InputDecoration(labelText: 'Emoji'),
            onChanged: _onText,
          ),
          const SizedBox(height: 6),
          Wrap(children: <Widget>[
            for (final String emoji in widget.fitting) _choice(emoji),
          ]),
          const SizedBox(height: 6),
          Wrap(children: <Widget>[
            for (final String emoji in _common)
              if (!widget.fitting.contains(emoji)) _choice(emoji),
          ]),
        ],
      );
}

/// One of [lookColors], or an own one.
class ColorField extends StatefulWidget {
  const ColorField({super.key, required this.color, required this.onPicked});

  final int color;
  final ValueChanged<int> onPicked;

  @override
  State<ColorField> createState() => _ColorFieldState();
}

class _ColorFieldState extends State<ColorField> {
  /// On offer besides [lookColors], whether they are chosen or not.
  late final Set<int> _own = <int>{widget.color};

  Future<void> _pick() async {
    hideKeyboard();
    final Color picked = await showColorPickerDialog(
      context,
      Color(widget.color),
      // Large enough for a finger.
      width: 48,
      height: 48,
    );
    final int color = picked.toARGB32();
    // The old one if the dialog was cancelled.
    if (!mounted || color == widget.color) return;
    _own.add(color);
    widget.onPicked(color);
  }

  Widget _choice(int value, String label) {
    final Color color = lookColour(context, value);
    final bool selected = value == widget.color;
    return _AtEdge(
      space: 6,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkResponse(
          onTap: () => widget.onPicked(value),
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  // Or a colour like that of the card could not be seen.
                  border: Border.all(
                      color: readableOn(LookStyle.of(context).card, color)),
                ),
                child: selected
                    ? Icon(Icons.check_rounded, color: inkOn(color))
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 4, runSpacing: 4, children: <Widget>[
        for (final (int i, int color) in lookColors.indexed)
          _choice(color, 'Colour ${i + 1}'),
        for (final (int i, int color)
            in _own.where((int c) => !lookColors.contains(c)).indexed)
          _choice(color, i == 0 ? 'Own colour' : 'Own colour ${i + 1}'),
        LookChoice(label: 'Other colour', selected: false, onTap: _pick),
      ]);
}
