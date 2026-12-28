import 'package:material_ui/material_ui.dart';

/// Asks before something is deleted for good. [kind] is for example "event".
Future<bool> confirmDelete(
  BuildContext context, {
  required String kind,
  required String title,
}) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text('Delete $kind?'),
      content: Text('Delete "$title"? This cannot be undone.'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
