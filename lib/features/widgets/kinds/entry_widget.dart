import '../widget_kind.dart';

/// Looks like a field, and opens the small sheet for a new event. Android needs
/// nothing for it but the accent.
const WidgetKind entryWidget = WidgetKind(
  name: 'entry',
  title: 'New event in one line',
  text: 'Tap it and type',
  picture: 'sparkles',
  color: 0xFF7A4B2E,
);
