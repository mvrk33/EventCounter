import '../widget_events.dart';
import '../widget_kind.dart';

const WidgetKind photoWidget = WidgetKind(
  name: 'photo',
  title: 'Your own photo',
  text: 'One event, large',
  picture: 'camera',
  color: 0xFFB53A80,
  choices: WidgetChoiceList.event,
  board: eventsBoard,
);
