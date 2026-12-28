import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/utils/date_helpers.dart';
import '../../looks/look_views.dart';
import '../models/event_model.dart';
import '../services/home_widget_service.dart';

/// Sets up a home-screen widget for one event.
class EventWidgetDialog extends ConsumerStatefulWidget {
  const EventWidgetDialog({required this.event, super.key});

  final EventModel event;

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

  @override
  void initState() {
    super.initState();
    _transparent = false;
    // Solid, as the wallpaper behind it can have any colour.
    _bgColor =
        readableOn(Colors.white, Color(widget.event.color), contrast: 4.5);
    _showEmoji = true;
    _showTitle = true;
    _countUnit = 'days';
  }

  static const Color _textColor = Colors.white;

  Future<void> _pinEventWidget() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ModalRoute<Object?>? dialog = ModalRoute.of(context);
    String message;
    try {
      // Write pending widget data so the new widget slot picks up this event
      await EventHomeWidgetService().pushPendingEventWidget(
        event: widget.event,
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
          ? 'Widget created! Choose where to place it on your home screen.'
          : 'Widget configured. Add it from your launcher widgets list.';
    } catch (e) {
      message = 'Widget configured. Add it from your launcher.';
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
    final EventCountUnit unit = DateHelpers.eventDisplayUnit(widget.event
        .copyWith(countUnit: EventCountUnit.values.byName(_countUnit)));
    final Color previewText = _transparent ? scheme.onSurface : _textColor;
    final int value =
        DateHelpers.eventCountValue(widget.event, unit: unit).abs();
    // As in EventCounterWidgetProvider.
    final bool isToday = DateHelpers.sameDay(
        DateHelpers.effectiveDate(widget.event), DateTime.now());

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(28),
        ),
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Widget Preview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Live preview - styled like a real widget
              Center(
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    color: _transparent
                        ? scheme.surfaceContainerHighest.withValues(alpha: 0.3)
                        : _bgColor,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: <BoxShadow>[
                      if (!_transparent)
                        BoxShadow(
                          color: _bgColor.withValues(alpha: 0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -15,
                        top: -15,
                        child: Container(
                          width: 70,
                          height: 70,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                      ),
                      // Its box has a fixed size.
                      Positioned.fill(
                        child: MediaQuery.withNoTextScaling(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                if (_showEmoji)
                                  Text(
                                    widget.event.emoji,
                                    maxLines: 1,
                                    style: const TextStyle(
                                        fontSize: 32, height: 1.2),
                                  ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    isToday ? '🎉' : '$value',
                                    style: TextStyle(
                                      fontSize: 36,
                                      fontWeight: FontWeight.w900,
                                      color: previewText,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                                Text(
                                  isToday
                                      ? 'Today!'
                                      : DateHelpers.unitLabel(unit, value),
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                    color: previewText,
                                  ),
                                ),
                                if (_showTitle)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      widget.event.title,
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.2,
                                        fontWeight: FontWeight.w600,
                                        color: previewText,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _buildConfigSection(
                context,
                'OPTIONS',
                Column(
                  children: [
                    _ConfigToggle(
                      label: 'Show emoji',
                      value: _showEmoji,
                      onChanged: (v) => setState(() => _showEmoji = v),
                    ),
                    _ConfigToggle(
                      label: 'Show event name',
                      value: _showTitle,
                      onChanged: (v) => setState(() => _showTitle = v),
                    ),
                    _ConfigToggle(
                      label: 'Transparent background',
                      value: _transparent,
                      onChanged: (v) => setState(() => _transparent = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _buildConfigSection(
                context,
                'COUNT UNIT',
                Wrap(
                  spacing: 8,
                  children: <String>['days', 'months', 'years'].map((String u) {
                    final bool selected = _countUnit == u;
                    return ChoiceChip(
                      label: Text(u[0].toUpperCase() + u.substring(1)),
                      selected: selected,
                      onSelected: (_) => setState(() => _countUnit = u),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _pinEventWidget,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.add_to_home_screen_rounded),
                  label: const Text(
                    'Add Widget',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConfigSection(BuildContext context, String title, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _ConfigToggle extends StatelessWidget {
  const _ConfigToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
