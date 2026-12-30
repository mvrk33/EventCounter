import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/fluent_picture.dart';
import '../../looks/colour_scheme.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/colour_parts.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/views/scene_art.dart';
import '../../widgets/widget_card.dart';
import '../models/event_model.dart';
import '../services/home_widget_service.dart';
import '../utils/milestones.dart';

/// Sets up a home-screen widget for one event, or for a [milestone] of it.
class EventWidgetDialog extends ConsumerStatefulWidget {
  const EventWidgetDialog({required this.event, this.milestone, super.key});

  final EventModel event;
  final Milestone? milestone;

  @override
  ConsumerState<EventWidgetDialog> createState() => _EventWidgetDialogState();
}

class _EventWidgetDialogState extends ConsumerState<EventWidgetDialog> {
  static const MethodChannel _widgetChannel =
      MethodChannel('event_counter/app');

  late bool _transparent;
  late Color _bgColor;
  late bool _showEmoji;
  late bool _showTitle;
  late String _countUnit;

  /// What the widget begins with.
  late final EventModel _event = EventHomeWidgetService.eventsOfWidget(
      widget.event, widget.milestone,
      from: DateTime.now())
      .first;

  @override
  void initState() {
    super.initState();
    _transparent = false;
    // Solid, as the wallpaper behind it can have any colour.
    _bgColor =
        readableOn(Colors.white, Color(_event.color), contrast: 4.5);
    _showEmoji = true;
    _showTitle = true;
    _countUnit = 'days';
  }

  static const String _addItYourself =
      'Now add the Event Counter widget from the widget list of your home '
      'screen.';

  static const Color _textColor = Colors.white;

  Future<void> _pinEventWidget() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ModalRoute<Object?>? dialog = ModalRoute.of(context);
    String message;
    try {
      // Write pending widget data so the new widget slot picks up this event
      final ColourScheme? scheme = LookStyle.of(context).scheme;
      await EventHomeWidgetService(
              card: (EventModel event) => widgetCardOf(event, scheme))
          .pushPendingEventWidget(
        event: widget.event,
        milestone: widget.milestone,
        transparent: _transparent,
        bgColor: _bgColor,
        textColor: _textColor,
        showEmoji: _showEmoji,
        showTitle: _showTitle,
        countUnit: _countUnit,
      );

      // Attempt to pin the widget
      final bool result =
          (await _widgetChannel.invokeMethod<bool>('pinWidget')) ?? false;

      message = result
          ? 'Choose where to put it on your home screen.'
          : _addItYourself;
    } catch (e) {
      message = _addItYourself;
    }
    // The dialog may have been closed, or something opened over it, meanwhile.
    if (mounted && (dialog?.isActive ?? false)) {
      Navigator.of(context)
        ..popUntil((Route<dynamic> route) => route == dialog)
        ..pop();
    }
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The widget also takes a smaller unit while the count is still zero.
    final EventCountUnit unit = DateHelpers.eventDisplayUnit(_event
        .copyWith(countUnit: EventCountUnit.values.byName(_countUnit)));
    final Color previewText = _transparent ? scheme.onSurface : _textColor;
    final int value =
        DateHelpers.eventCountValue(_event, unit: unit).abs();
    // As in EventCounterWidgetProvider.
    final bool isToday = DateHelpers.sameDay(
        DateHelpers.effectiveDate(_event), DateTime.now());

    final SceneArt art = SceneArt.of(
        _event, Brightness.light, LookStyle.of(context).scheme);
    // Its box has a fixed size.
    final Widget preview = MediaQuery.withNoTextScaling(
      child: DefaultTextStyle.merge(
        style: TextStyle(color: previewText, height: 1.2),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(isToday ? 'Today!' : '$value',
                                style: const TextStyle(
                                    fontSize: 42,
                                    height: 1.1,
                                    fontWeight: FontWeight.w700)),
                          ),
                          if (!isToday)
                            Text(DateHelpers.unitLabel(unit, value),
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    if (_showEmoji) FluentPicture(art.pictures.large, 60),
                  ],
                ),
              ),
              if (_showTitle)
                Text(_event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      constraints: const BoxConstraints(maxWidth: 420),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Home screen widget',
                        style: Theme.of(context).textTheme.titleLarge),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: SizedBox.square(
                dimension: 150,
                child: _transparent
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: preview,
                      )
                    : WaveCard(
                        color: art.cardColour,
                        margin: EdgeInsets.zero,
                        child: preview,
                      ),
              ),
            ),
            const SizedBox(height: 16),
            _toggle('Show picture', _showEmoji,
                (bool on) => setState(() => _showEmoji = on)),
            _toggle('Show event name', _showTitle,
                (bool on) => setState(() => _showTitle = on)),
            _toggle('Transparent background', _transparent,
                (bool on) => setState(() => _transparent = on)),
            const SizedBox(height: 10),
            Text('Count in', style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 8),
            WordChoice<String>(
              choices: const <(String, String)>[
                ('days', 'Days'),
                ('months', 'Months'),
                ('years', 'Years'),
              ],
              chosen: _countUnit,
              onChanged: (String unit) => setState(() => _countUnit = unit),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _pinEventWidget,
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54)),
              child: const Text('Add widget', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _toggle(
          String label, bool value, ValueChanged<bool> onChanged) =>
      LookRow(
        title: label,
        onTap: () => onChanged(!value),
        trailing: <Widget>[Switch(value: value, onChanged: onChanged)],
      );
}
