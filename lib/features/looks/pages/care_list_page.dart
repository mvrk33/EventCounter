import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../care/care_status.dart';
import '../../care/providers/care_provider.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'care_form_page.dart';
import 'care_page.dart';
import 'care_parts.dart';
import 'look_fields.dart';
import 'look_parts.dart';

/// All reminders, whatever folder they are in, also those in none.
class CareListPage extends ConsumerWidget {
  const CareListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<DatedCare> all = ref.watch(datedCareProvider);
    final LookStyle style = LookStyle.of(context);
    void open(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    final List<(String, List<DatedCare>)> groups = <(String, List<DatedCare>)>[
      ('Due', <DatedCare>[...all.where((DatedCare c) => c.status.isOpen)]),
      (
        'Coming up',
        <DatedCare>[
          ...all.where((DatedCare c) => c.status.state == CareState.upcoming),
        ]
      ),
      (
        'Paused or finished',
        <DatedCare>[...all.where((DatedCare c) => c.status.slot == null)]
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders in folders')),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: <Widget>[
            if (all.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
                  child: Text('Nothing here yet',
                      textAlign: TextAlign.center,
                      style: quietText(context, 16, color: style.dim)),
                ),
              ),
            for (final (String title, List<DatedCare> items) in groups)
              if (items.isNotEmpty) ...<Widget>[
                SliverToBoxAdapter(
                  child: LookWidth(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: QuietGroupTitle(title,
                          count: items.length, noun: 'reminder'),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, int i) => LookWidth(
                    key: ValueKey<String>(items[i].task.id),
                    child: CareRow(
                      items[i],
                      showsFolder: true,
                      onOpen: () => open(CarePage(id: items[i].task.id)),
                    ),
                  ),
                ),
              ],
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        ),
      ),
      bottomNavigationBar: LookBottomBar(
        child: FilledButton.icon(
          onPressed: () => open(const CareFormPage()),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Reminder', semanticsLabel: 'Add a reminder'),
        ),
      ),
    );
  }
}
