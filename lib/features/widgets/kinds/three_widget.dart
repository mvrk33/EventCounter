import '../widget_events.dart';
import '../widget_kind.dart';

const WidgetKind threeWidget = WidgetKind(
  name: 'three',
  title: 'Three side by side',
  text: 'Your next three, or chosen',
  picture: 'birthday_cake',
  color: 0xFFB53A80,
  choices: WidgetChoiceList.event,
  board: eventsBoard,
);
