import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folder_offers_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/widgets/habit_sheet.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/widgets/sync_paused_banner.dart';
import '../../updates/update_dialog.dart';
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'event_tools.dart';
import 'folder_form_page.dart';
import 'folder_page.dart';
import 'habit_page.dart';
import 'habit_parts.dart';
import 'look_parts.dart';
import 'search_page.dart';

/// The main screen in the look the user has chosen.
class LookHome extends ConsumerWidget {
  const LookHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      UpdateNotice(child: LookShell(views: ref.watch(lookViewsProvider)));
}

class LookShell extends ConsumerStatefulWidget {
  const LookShell({super.key, required this.views});

  final LookViews views;

  @override
  ConsumerState<LookShell> createState() => _LookShellState();
}

class _LookShellState extends ConsumerState<LookShell> implements LookActions {
  /// Not its number, which differs between the looks.
  late LookPage _page =
      ref.read(settingsOpenProvider) ? LookPage.settings : LookPage.today;

  @override
  void initState() {
    super.initState();
    _syncMeta.addListener(_checkPaused);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _forgetUnusedCategory(ref.read(lookCategoryProvider));
      _firstSync();
    });
  }

  /// A category without events counts as all. Kept, it would come back by itself
  /// with the next event in it, and hide the others.
  void _forgetUnusedCategory(String? category) {
    if (category == null && ref.read(eventFiltersProvider).category != 'All') {
      _showAllCategories();
    }
  }

  /// Whether changes from other devices are on their way.
  bool _isSyncing = false;

  Future<void> _firstSync() async {
    if (!mounted) return;
    setState(() => _isSyncing = ref.read(authServiceProvider).isSignedIn);
    try {
      await ref.read(syncServiceProvider).refreshIfStale();
    } catch (e) {
      // The events on this phone can still be seen.
      debugPrint('The first sync failed: $e');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  void dispose() {
    _syncMeta.removeListener(_checkPaused);
    super.dispose();
  }

  final ValueListenable<Box<dynamic>> _syncMeta =
      Hive.box<dynamic>(HiveBoxes.syncMeta).listenable();
  late bool _isPaused =
      SyncPausedBanner.isPaused(ref.read(syncServiceProvider));

  /// The box changes several times with every sync, which must not draw the
  /// whole page again.
  void _checkPaused() {
    final bool isPaused =
        SyncPausedBanner.isPaused(ref.read(syncServiceProvider));
    if (isPaused != _isPaused) setState(() => _isPaused = isPaused);
  }

  Future<T?> _open<T>(Widget page) =>
      Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

  @override
  void openEvent(EventModel event) => _open<void>(EventPage(id: event.id));

  @override
  Future<void> addEvent() async {
    final String? category = await _open<String>(const EventFormPage());
    if (!mounted || category == null) return;
    // Where the new event is.
    if (ref.read(lookCategoryProvider) != category) _showAllCategories();
    _goTo(LookPage.today);
  }

  void _showAllCategories() => ref
      .read(eventFiltersProvider.notifier)
      .update((EventFilters filters) => filters.copyWith(category: 'All'));

  @override
  void openHabit(HabitModel habit) => _open<void>(HabitPage(id: habit.id));

  @override
  void addHabit() => showHabitSheet(context);

  @override
  void search() => _open<void>(const SearchPage());

  @override
  void openFolder(Folder folder) => _open<void>(FolderPage(id: folder.id));

  @override
  Future<void> addFolder([FolderKind? kind]) async {
    final Folder? made = await _open<Folder>(FolderFormPage(kind: kind));
    // Shows what is in it already.
    if (made != null && mounted) openFolder(made);
  }

  @override
  void refuseFolder(FolderKind kind) =>
      ref.read(refusedFolderOffersProvider.notifier).refuse(kind);

  @override
  void openReminders() => widget.views.pages.contains(LookPage.reminders)
      ? _goTo(LookPage.reminders)
      : _open<void>(const NotificationsScreen());

  @override
  void toggleFiveWeeks() => setFiveWeeks(ref, !ref.read(fiveWeeksProvider));

  @override
  void toggleHabit(HabitModel habit) =>
      toggleHabitDay(context, habit.id, DateTime.now());

  Future<void> _refresh() async {
    if (!ref.read(authServiceProvider).isSignedIn) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final SyncService sync = ref.read(syncServiceProvider);
    // The notice on the page explains the other reasons.
    if (!await sync.synchronize() && !SyncPausedBanner.isPaused(sync)) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not sync. Check your connection.')));
    }
  }

  void _goTo(LookPage page) {
    ref.read(settingsOpenProvider.notifier).state = page == LookPage.settings;
    setState(() => _page = page);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(lookCategoryProvider,
        (_, String? category) => _forgetUnusedCategory(category));
    final LookViews views = widget.views;
    final List<LookPage> pages = views.pages;
    final LookPage page = _page;
    final int tab = pages.indexOf(page);
    final LookData data = ref.watch(boardDataProvider);
    final bool hasCategories = ref.watch(usedCategoriesProvider
        .select((List<String> categories) => categories.length > 1));
    final Color color = views.pageColor(context, page);
    // Signing in with another account in the settings changes this, but not the
    // box.
    _isPaused = SyncPausedBanner.isPaused(ref.read(syncServiceProvider));

    return PopScope(
      // Back leads to the first tab before it leaves the app.
      canPop: page == LookPage.today,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _goTo(LookPage.today);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(color),
        child: Scaffold(
          backgroundColor: color,
          body: _SwipeTabs(
            onSwipe: (int by) {
              final int next = tab + by;
              if (next >= 0 && next < pages.length) _goTo(pages[next]);
            },
            child: switch (page) {
              LookPage.settings => const SettingsScreen(),
              LookPage.reminders => const NotificationsScreen(),
              _ => SafeArea(
                  top: !views.drawsBehindStatusBar(page),
                  bottom: false,
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: CustomScrollView(
                      key: PageStorageKey<LookPage>(page),
                      slivers: page == LookPage.today
                          ? views.today(context, data, this,
                              // Only while there is something to say, so that
                              // the views need not leave room for nothing.
                              notice: _isPaused
                                  ? const SyncPausedBanner()
                                  : _isSyncing
                                      ? const _SyncNotice()
                                      : null,
                              tools: data.eventCount == 0
                                  ? null
                                  : LookTools(
                                      bar: EventToolsBar(
                                          onSearch: search,
                                          onNewFolder: addFolder),
                                      filter: hasCategories
                                          ? CategoryFilter(
                                              padding: EdgeInsets.symmetric(
                                                  horizontal:
                                                      LookStyle.of(context)
                                                              .sideSpace ??
                                                          18))
                                          : null,
                                    ))
                          : views.habits(context, data, this),
                    ),
                  ),
                ),
            },
          ),
          bottomNavigationBar: views.navBar(
            context,
            tab: tab,
            onTab: (int tab) => _goTo(pages[tab]),
            onAdd: page == LookPage.habits ? addHabit : addEvent,
          ),
        ),
      ),
    );
  }
}

/// Changes the tab with a quick sideways swipe, where nothing else scrolls that
/// way.
class _SwipeTabs extends StatefulWidget {
  const _SwipeTabs({required this.onSwipe, required this.child});

  /// 1 for the next tab, -1 for the one before.
  final ValueChanged<int> onSwipe;
  final Widget child;

  @override
  State<_SwipeTabs> createState() => _SwipeTabsState();
}

class _SwipeTabsState extends State<_SwipeTabs> {
  /// Android takes a touch over that turns out to be its own back gesture. The
  /// drag then ends like any other.
  bool _isTakenOver = false;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _isTakenOver = false,
        onPointerCancel: (_) => _isTakenOver = true,
        child: GestureDetector(
          // The bar is there for screen readers.
          excludeFromSemantics: true,
          onHorizontalDragEnd: (DragEndDetails details) {
            final double speed = details.primaryVelocity ?? 0;
            if (!_isTakenOver && speed.abs() > 400) {
              widget.onSwipe(speed < 0 ? 1 : -1);
            }
          },
          child: widget.child,
        ),
      );
}

class _SyncNotice extends StatelessWidget {
  const _SyncNotice();

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: style.sideSpace ?? 18, vertical: 6),
      child: Row(
        children: <Widget>[
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: style.dim),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Looking for changes from your other devices',
                style: style.body(
                    textStyle: TextStyle(fontSize: 14, color: style.dim))),
          ),
        ],
      ),
    );
  }
}
