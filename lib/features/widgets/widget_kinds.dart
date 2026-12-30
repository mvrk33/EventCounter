import 'kinds/due_widget.dart';
import 'kinds/entry_widget.dart';
import 'kinds/folder_widget.dart';
import 'kinds/line_widget.dart';
import 'kinds/month_widget.dart';
import 'kinds/moon_widget.dart';
import 'kinds/photo_widget.dart';
import 'kinds/row_widget.dart';
import 'kinds/special_widget.dart';
import 'kinds/three_widget.dart';
import 'kinds/wait_widget.dart';
import 'kinds/year_widget.dart';
import 'widget_kind.dart';

/// All that are drawn from boards, in the order of the page. The same are in
/// WidgetKinds.kt.
const List<WidgetKind> widgetKinds = <WidgetKind>[
  lineWidget,
  moonWidget,
  waitWidget,
  dueWidget,
  photoWidget,
  threeWidget,
  monthWidget,
  specialWidget,
  yearWidget,
  folderWidget,
  entryWidget,
  rowWidget,
];

/// Those from before, which stand alone. Here only for the page.
const List<WidgetKind> olderWidgets = <WidgetKind>[
  WidgetKind(
      name: 'event',
      title: 'One event',
      text: 'The next, or one you choose',
      picture: 'birthday_cake',
      color: 0xFFB53A80),
  WidgetKind(
      name: 'habits',
      title: 'Habits as a list',
      text: 'Tick them right there',
      picture: 'check_mark_button',
      color: 0xFF0F7A55),
  WidgetKind(
      name: 'new',
      title: 'A new event',
      text: 'A plus to tap',
      picture: 'sparkles',
      color: 0xFFB4400F),
];
