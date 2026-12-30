import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../care/care_status.dart';
import '../../care/care_words.dart';
import '../../care/providers/care_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../../looks/look_views.dart';
import '../../looks/pages/care_actions.dart';
import '../../looks/pages/care_form_page.dart';
import '../../looks/pages/care_list_page.dart';
import '../../looks/pages/care_page.dart';
import '../../looks/pages/care_parts.dart';
import '../../looks/pages/care_views.dart';
import '../../looks/pages/folder_form_page.dart';
import '../../looks/pages/folder_order_page.dart';
import '../../looks/pages/folder_page.dart';
import '../../looks/pages/folder_parts.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/pages/search_page.dart';
import '../../looks/views/quiet_parts.dart';
import '../../settings/screens/notification_times_screen.dart';
import '../../settings/widgets/settings_tiles.dart';
import '../notifications_allowed.dart';

/// The reminders: what is due today, their folders, and what comes up.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  /// Of those that are due. With hundreds, the page would open slowly.
  static const int _shownDue = 30;
  static const int _shownNext = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<DatedCare> all = ref.watch(datedCareProvider);
    final List<FolderSummary> folders = ref.watch(folderSummariesProvider);
    final bool asCards = ref.watch(careCardsProvider(CarePlace.tab));
    final List<DatedCare> due = <DatedCare>[
      ...all.where((DatedCare c) => c.status.isOpen),
    ];
    final List<DatedCare> next = <DatedCare>[
      ...all.where((DatedCare c) => c.status.state == CareState.upcoming),
    ];
    final int shown =
        math.min(due.length, _shownDue) + math.min(next.length, _shownNext);
    Future<T?> open<T>(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<T>(builder: (_) => page));
    Future<void> addFolder() async {
      final Folder? made = await open<Folder>(const FolderFormPage());
      if (made != null && context.mounted) await open(FolderPage(id: made.id));
    }

    Widget group(String title, List<DatedCare> items, int most,
        {required bool hasSwitch}) {
      final List<DatedCare> seen = items.take(most).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CareHeading(title,
              count: items.length, place: hasSwitch ? CarePlace.tab : null),
          if (asCards)
            CareCards.box(seen)
          else
            LookCard(indent: 79, children: <Widget>[
              for (final DatedCare item in seen)
                CareRow(
                  item,
                  key: ValueKey<String>(item.task.id),
                  showsFolder: true,
                  inToday: item.status.isOpen,
                  onOpen: () => open<void>(CarePage(id: item.task.id)),
                ),
            ]),
        ],
      );
    }

    return LookSettingsPage(
      page: LookPage.reminders,
      title: 'Reminders',
      subtitle: '',
      isOff: ref.watch(notificationsAllowedProvider).valueOrNull == false,
      actions: <Widget>[
        IconButton(
          tooltip: 'Search',
          icon: const Icon(Icons.search_rounded),
          onPressed: () => open<void>(const SearchPage()),
        ),
        PopupMenuButton<void>(
          tooltip: 'More',
          icon: const Icon(Icons.more_vert_rounded),
          itemBuilder: (_) => <PopupMenuEntry<void>>[
            if (all.isNotEmpty)
              PopupMenuItem<void>(
                onTap: () => open<void>(const CareListPage()),
                child: const Text('All reminders'),
              ),
            PopupMenuItem<void>(
              onTap: addFolder,
              child: const Text(newFolderLabel),
            ),
            if (folders.length > 1)
              PopupMenuItem<void>(
                onTap: () => open<void>(const FolderOrderPage()),
                child: const Text('Order of folders'),
              ),
            PopupMenuItem<void>(
              onTap: () => open<void>(const NotificationTimesScreen()),
              child: const Text('Notifications'),
            ),
          ],
        ),
      ],
      children: <Widget>[
        const NotificationsOffLine(),
        if (all.isEmpty)
          _First(onAdd: () => open<void>(const CareFormPage()))
        else
          _DueCard(
              due: due.length,
              next: next.firstOrNull,
              onTap: () => open<void>(const CareListPage())),
        if (all.isNotEmpty || folders.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: FolderRow(
              folders: folders,
              isForCare: true,
              side: math.max(LookCard.side,
                  (MediaQuery.sizeOf(context).width - 680) / 2 + LookCard.side),
              onOpen: (Folder folder) => open<void>(FolderPage(id: folder.id)),
              onAdd: addFolder,
            ),
          ),
        if (due.isNotEmpty) group('Due today', due, _shownDue, hasSwitch: true),
        if (next.isNotEmpty)
          group('Coming up', next, _shownNext, hasSwitch: due.isEmpty),
        // Also those that are paused or over.
        if (all.length > shown)
          LookWidth(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: TextButton(
                  onPressed: () => open<void>(const CareListPage()),
                  child: Text('All ${all.length} reminders'),
                ),
              ),
            ),
          ),
        if (all.isNotEmpty)
          LookWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: OutlinedButton.icon(
                onPressed: () => open<void>(const CareFormPage()),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a reminder'),
              ),
            ),
          ),
      ],
    );
  }
}

/// How many are due, and which one is next, on a card in the accent.
class _DueCard extends StatelessWidget {
  const _DueCard({required this.due, required this.next, required this.onTap});

  final int due;
  final DatedCare? next;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (:Color ground, :Color ink) = settingsCardColours(context);
    final bool isLow = MediaQuery.sizeOf(context).height < 480;
    TextStyle words(double size, FontWeight weight) =>
        quietText(context, size, weight: weight, height: 1.3, color: ink);
    final String? coming = switch (next) {
      final DatedCare next => 'Next: ${next.task.title}, '
          '${asPart(careWhen(next.status, DateTime.now(), careClock(context)))}',
      null => null,
    };
    return LookWidth(
      child: Semantics(
        container: true,
        button: true,
        child: WaveCard(
          color: ground,
          lines: ink,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 14, 14),
            child: Row(
              spacing: 10,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (due > 0) ...<Widget>[
                        Text('$due',
                            textScaler: quietScaler(context, 44, 58),
                            style: words(44, FontWeight.w700)
                                .copyWith(height: 1.15)),
                        Text('due today', style: words(16, FontWeight.w600)),
                      ] else
                        Text('Nothing due now',
                            textScaler: quietScaler(context, 21, 34),
                            style: words(21, FontWeight.w700)),
                      if (coming != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child:
                              Text(coming, style: words(14, FontWeight.w400)),
                        ),
                    ],
                  ),
                ),
                if (!isTight(context))
                  FluentPicture('alarm_clock', isLow ? 56 : 84),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Before there is any reminder: what they are for.
class _First extends StatelessWidget {
  const _First({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final (:Color ground, :Color ink) = settingsCardColours(context);
    return LookWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          WaveCard(
            color: ground,
            lines: ink,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
              child: Row(
                spacing: 12,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'For medicine, plants, a dog\'s nails and the like: the '
                      'app tells you when it is time, and remembers when you '
                      'did it.',
                      style: quietText(context, 17,
                          weight: FontWeight.w600, height: 1.35, color: ink),
                    ),
                  ),
                  if (!isTight(context)) const FluentPicture('alarm_clock', 84),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add a reminder'),
            ),
          ),
        ],
      ),
    );
  }
}
