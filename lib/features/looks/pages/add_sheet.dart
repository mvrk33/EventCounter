import 'package:material_ui/material_ui.dart';

import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'look_parts.dart';
import 'shown_sheet.dart';

/// Asks what to add. The sheet is closed before one of them is called.
Future<void> showAddSheet(
  BuildContext context, {
  required VoidCallback onEvent,
  required VoidCallback onReminder,
  required VoidCallback onHabit,
  required VoidCallback onGreatDay,
  required VoidCallback onFolder,
}) async {
  final VoidCallback? chosen = await showModalBottomSheet<VoidCallback>(
    context: context,
    backgroundColor: LookStyle.of(context).ground,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: <Widget>[
            const SheetTitle('Add'),
            for (final (String picture, String name, String text, VoidCallback go)
                in <(String, String, String, VoidCallback)>[
              (
                'spiral_calendar',
                'An event',
                'A birthday, a trip, a day to remember',
                onEvent
              ),
              ('bell', 'A reminder', 'What comes again and again', onReminder),
              ('fire', 'A habit', 'Something for every day', onHabit),
              (
                'diya_lamp',
                'A festival or great day',
                'Ugadi, Pushkaralu, Kumbh Mela, eclipse',
                onGreatDay
              ),
              (
                'card_index_dividers',
                'A folder',
                'Birthdays, home, a pet: what belongs together',
                onFolder
              ),
            ])
              _Choice(
                picture: picture,
                name: name,
                text: text,
                onTap: () => Navigator.of(context).pop(go),
              ),
          ],
        ),
      ),
    ),
  );
  chosen?.call();
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.picture,
    required this.name,
    required this.text,
    required this.onTap,
  });

  final String picture;
  final String name;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: DecoratedBox(
          decoration: style.boxOf(22),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(22),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                child: Row(
                  spacing: 12,
                  children: <Widget>[
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Color.lerp(style.card, style.accent,
                            style.isDark ? 0.2 : 0.12),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: FluentPicture(picture, 30),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(name,
                              style: quietText(context, 16.5,
                                  weight: FontWeight.w700, height: 1.25)),
                          Text(text,
                              style: quietText(context, 13,
                                  height: 1.35, color: style.dim)),
                        ],
                      ),
                    ),
                    if (!isTight(context))
                      Icon(Icons.chevron_right_rounded, color: style.dim),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
