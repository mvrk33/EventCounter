import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../look_views.dart';
import 'event_page.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final List<EventModel> found = <EventModel>[
      for (final (:EventModel event, next: _) in ref.watch(datedEventsProvider))
        if ('${event.title} ${event.notes} ${event.category}'
            .toLowerCase()
            .contains(_query))
          event,
    ];
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          onChanged: (String text) =>
              setState(() => _query = text.trim().toLowerCase()),
          decoration: const InputDecoration(
            hintText: 'Search events',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      ),
      body: found.isEmpty
          ? const Center(child: Text('No events found'))
          : ListView(
              children: <Widget>[
                for (final EventModel event in found)
                  ListTile(
                    leading: Text(event.emoji,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(fontSize: 26)),
                    title: Text(event.title),
                    subtitle: Text('${shortDate(eventDate(event))}, '
                        '${EventCount.of(event).sentence}'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => EventPage(id: event.id)),
                    ),
                  ),
              ],
            ),
    );
  }
}
