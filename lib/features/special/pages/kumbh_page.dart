import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../events/providers/filtered_events_provider.dart';
import '../day_facts.dart';
import '../great_day_words.dart';
import '../widgets/special_parts.dart';

/// The Kumbh Melas that come, at their four places.
class KumbhPage extends ConsumerWidget {
  const KumbhPage({super.key});

  static String? _riverAt(GreatDay day) {
    final String place = '${day.series} ${day.place ?? ''}'.toLowerCase();
    if (place.contains('haridwar')) return 'on the Ganga';
    if (place.contains('nashik') || place.contains('trimbak')) {
      return 'on the Godavari';
    }
    if (place.contains('ujjain')) return 'on the Shipra';
    return place.contains('prayag') ? 'where Ganga and Yamuna meet' : null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final List<GreatDay> days = ref
        .watch(dayFactsProvider)
        .greatDays(today, DateTime(today.year + 13, 12, 31))
        .where(isKumbh)
        .toList();
    return SpecialPage(
      title: 'Kumbh Mela',
      slivers: <Widget>[
        SliverList.builder(
          itemCount: days.length,
          itemBuilder: (_, int i) => SpecialBox(
              child: GreatDayCard(days[i],
                  about: _riverAt(days[i]), hasStatus: true)),
        ),
        const SliverToBoxAdapter(
          child: SpecialNote('Four places take turns. Add the ones you want to '
              'hear about. With "Tell me", the app offers to add one as soon '
              'as its days are known.'),
        ),
      ],
    );
  }
}
