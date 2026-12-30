import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../events/providers/filtered_events_provider.dart';
import '../folders/models/folder.dart';
import '../folders/providers/folders_provider.dart';
import '../looks/look_views.dart' show LookStyle;
import '../looks/pages/care_list_page.dart';
import '../looks/pages/folder_page.dart';
import '../special/day_facts.dart';
import '../special/great_day_words.dart' show lastDayOf;
import '../special/pages/discover_view.dart';
import '../special/pages/great_day_page.dart';
import '../special/pages/sky_page.dart';
import '../special/widgets/special_parts.dart';

/// The page that the tap on a widget opens, by the name that WidgetPlace.openPage
/// gives it, but for "today". Null if it is not here any more, or from a newer version. Tabs of the
/// main screen are pages of their own here, see LookHome. Events, milestones and
/// reminders have a way of their own, as their notifications open them too.
Widget? widgetPage(WidgetRef ref, String name) {
  final int cut = name.indexOf('/');
  final String id = cut < 0 ? '' : name.substring(cut + 1);
  switch (cut < 0 ? name : name.substring(0, cut)) {
    case 'folder':
      return ref.read(foldersProvider).any((Folder folder) => folder.id == id)
          ? FolderPage(id: id)
          : null;
    case 'great':
      return _GreatDay(id);
    case 'sky':
      return const SkyPage();
    case 'discover':
      return const SpecialPage(
          title: 'Discover', slivers: <Widget>[DiscoverView()]);
    case 'reminders':
      return const CareListPage();
  }
  return null;
}

/// The page of the great day with this id, or of the next one of a series. The app
/// may have been started by the tap, and has yet to read the facts.
class _GreatDay extends ConsumerWidget {
  const _GreatDay(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DayFacts facts = ref.watch(dayFactsProvider);
    if (facts is NoFacts) return const _Empty();
    final DateTime today = ref.watch(todayProvider);
    final GreatDay? day = facts.greatDay(id) ??
        facts
            .series(id)
            .where((GreatDay day) => !lastDayOf(day).isBefore(today))
            .firstOrNull;
    // Later facts can name it in another way.
    return day == null
        ? const SpecialPage(title: 'Discover', slivers: <Widget>[DiscoverView()])
        : GreatDayPage(day);
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) =>
      Scaffold(backgroundColor: LookStyle.of(context).ground);
}
