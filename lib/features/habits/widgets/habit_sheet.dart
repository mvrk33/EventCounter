import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../looks/pages/look_fields.dart';
import '../models/habit_model.dart';
import '../providers/habits_provider.dart';

/// Creates a habit, or edits [existing].
Future<void> showHabitSheet(BuildContext context, {HabitModel? existing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => HabitSheet(existing: existing),
  );
}

class HabitSheet extends ConsumerStatefulWidget {
  const HabitSheet({super.key, this.existing});

  final HabitModel? existing;

  @override
  ConsumerState<HabitSheet> createState() => _HabitSheetState();
}

class _HabitSheetState extends ConsumerState<HabitSheet> {
  static const String _usual = '🌱';

  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title);
  late String _emoji = widget.existing?.emoji ?? _usual;
  late int _color = widget.existing?.color ?? lookColors[1];
  String? _error;

  /// A second tap while saving would create the habit twice.
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final String title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    setState(() => _saving = true);
    final ModalRoute<Object?>? sheet = ModalRoute.of(context);
    final String emoji = _emoji.trim().isEmpty ? _usual : _emoji.trim();
    final HabitsNotifier habits = ref.read(habitsProvider.notifier);
    final HabitModel? existing = widget.existing;
    try {
      if (existing == null) {
        await habits.addHabit(title: title, color: _color, emoji: emoji);
      } else {
        // Only what was changed: a sync may have brought the rest meanwhile.
        await habits.editHabit(
          existing,
          title: title == existing.title ? null : title,
          color: _color == existing.color ? null : _color,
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
    // The sheet may have been closed, or something opened over it, meanwhile.
    if (!mounted || !(sheet?.isActive ?? false)) return;
    Navigator.of(context)
      ..popUntil((Route<dynamic> route) => route == sheet)
      ..pop();
  }

  @override
  Widget build(BuildContext context) {
    final bool editing = widget.existing != null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 +
              MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(editing ? 'Edit habit' : 'New habit',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 20),
          TextField(
            controller: _title,
            autofocus: !editing,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Name',
              hintText: 'For example: Read 20 minutes',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          EmojiField(
            emoji: _emoji,
            fitting: const <String>['🌱', '📚', '👟', '💧', '🧘', '😴'],
            onPicked: (String emoji) => setState(() => _emoji = emoji),
          ),
          const SizedBox(height: 14),
          const Text('Colour'),
          const SizedBox(height: 6),
          ColorField(
            color: _color,
            onPicked: (int color) => setState(() => _color = color),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: Text(editing ? 'Save' : 'Create habit'),
          ),
        ],
      ),
    );
  }
}
