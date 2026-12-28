import 'package:material_ui/material_ui.dart';

/// Asks how many days before an event to remind. Null if it is cancelled.
Future<int?> showCustomDayDialog(BuildContext context) =>
    showDialog<int>(context: context, builder: (_) => const _CustomDayDialog());

class _CustomDayDialog extends StatefulWidget {
  const _CustomDayDialog();

  @override
  State<_CustomDayDialog> createState() => _CustomDayDialogState();
}

class _CustomDayDialogState extends State<_CustomDayDialog> {
  /// NotificationService does not schedule reminders that are further ahead.
  static const int _maxDays = 366;

  final TextEditingController _days = TextEditingController();
  String? _error;

  void _add() {
    final int? days = int.tryParse(_days.text.trim());
    if (days == null || days < 1 || days > _maxDays) {
      setState(() => _error = 'Enter a number from 1 to $_maxDays.');
      return;
    }
    Navigator.of(context).pop(days);
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Custom reminder'),
      content: TextField(
        controller: _days,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(
          hintText: 'e.g. 10',
          suffixText: 'days before',
          errorText: _error,
          errorMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _add,
          child: const Text('Add'),
        ),
      ],
    );
  }
}
