import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../care/models/care_task.dart';
import '../../care/providers/care_reminders_provider.dart';
import '../../care/providers/care_provider.dart';
import '../../events/utils/milestones.dart';
import '../../events/models/event_model.dart';
import '../../events/providers/filtered_events_provider.dart';
import '../../events/providers/events_provider.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folder_offers_provider.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/widgets/habit_form.dart';
import '../../money/money_link.dart';
import '../../money/money_provider.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../settings/widgets/encryption_dialogs.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/widgets/sync_paused_banner.dart';
import '../../settings/widgets/unprotected_items_banner.dart';
import '../../updates/update_dialog.dart';
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import 'care_list_page.dart';
import 'care_page.dart';
import 'event_form_page.dart';
import 'event_page.dart';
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
  late LookPage _page =
      ref.read(settingsOpenProvider) ? LookPage.settings : LookPage.today;

  @override
  void initState() {
    super.initState();
    _syncMeta.addListener(_checkPaused);
    // Also the tap that started the app.
    for (final NotifierProvider<OpenedItem, String?> opened
        in <NotifierProvider<OpenedItem, String?>>[
      openedCareTaskProvider,
      openedEventProvider,
      newEventTextProvider,
    ]) {
      ref.listenManual<String?>(opened, (_, String? id) {
        if (id == null) return;
        WidgetsBinding.instance
          ..addPostFrameCallback((_) => _openTapped())
          ..ensureVisualUpdate();
      }, fireImmediately: true);
    }
    _lifecycle = AppLifecycleListener(
        onResume: () => ref.read(moneyProvider.notifier).refresh());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(moneyProvider.notifier).refresh();
      _forgetUnusedCategory(ref.read(lookCategoryProvider));
      _firstSync();
    });
  }

  /// A category without events counts as all. Kept, it would come back by itself
  /// with the next event in it, and hide the others.
  void _forgetUnusedCategory(String? category) {
    if (category == null && ref.read(eventFiltersProvider).category != 'All') {
      showCategory(null);
    }
  }

  /// Something may have changed in Spendlight meanwhile.
  late final AppLifecycleListener _lifecycle;

  /// Whether changes from other devices are on their way.
  bool _isSyncing = false;

  Future<void> _firstSync() async {
    // Without an account there is nothing to draw the page again for.
    if (!mounted || !ref.read(authServiceProvider).isSignedIn) return;
    setState(() => _isSyncing = true);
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
    _lifecycle.dispose();
    super.dispose();
  }

  final ValueListenable<Box<dynamic>> _syncMeta =
      Hive.box<dynamic>(HiveBoxes.syncMeta).listenable();
  late bool _isPaused =
      SyncPausedBanner.isPaused(ref.read(syncServiceProvider));

  /// Whether the user has closed the notice, until backup stops once more.
  bool _isPauseClosed = false;

  /// How many items are left out, see [SyncService.unprotectedCount].
  late int _unprotected = ref.read(syncServiceProvider).unprotectedCount;
  bool _isUnprotectedClosed = false;

  /// The box changes several times with every sync, which must not draw the
  /// whole page again.
  void _checkPaused() {
    final int unprotected = ref.read(syncServiceProvider).unprotectedCount;
    if (unprotected != _unprotected) {
      setState(() {
        _unprotected = unprotected;
        _isUnprotectedClosed = false;
      });
    }
    final bool isPaused =
        SyncPausedBanner.isPaused(ref.read(syncServiceProvider));
    if (isPaused != _isPaused) {
      setState(() {
        _isPaused = isPaused;
        _isPauseClosed = false;
      });
    }
  }

  Future<T?> _open<T>(Widget page, {String? name}) =>
      Navigator.of(context).push<T>(MaterialPageRoute<T>(
          builder: (_) => page, settings: RouteSettings(name: name)));

  @override
  void openEvent(EventModel event) {
    if (moneyIdIn(event.id) case final String id) {
      askSpendlight(context, (MoneyLink link) => link.open(id));
      return;
    }
    if (careIdIn(event.id) case final String id) {
      _openCare(id);
      return;
    }
    _openEvent(savedEventId(event.id), openedAs: event.id);
  }

  void _openEvent(String id, {String? openedAs}) =>
      _open<void>(EventPage(id: id, openedAs: openedAs),
          name: EventPage.routeOf(id));

  @override
  Future<void> addEvent({String? name}) async {
    final String? category = await _open<String>(EventFormPage(name: name));
    if (!mounted || category == null) return;
    // Where the new event is.
    if (ref.read(lookCategoryProvider) != category) showCategory(null);
    _goTo(LookPage.today);
  }

  @override
  void showCategory(String? category) =>
      ref.read(eventFiltersProvider.notifier).update((EventFilters filters) =>
          filters.copyWith(category: category ?? 'All'));

  @override
  void openHabit(HabitModel habit) => _open<void>(HabitPage(id: habit.id));

  @override
  void addHabit() => showHabitForm(context);

  @override
  void search() => _open<void>(const SearchPage());

  @override
  void openFolder(Folder folder) => _open<void>(FolderPage(id: folder.id));

  @override
  void openCare(CareTask task) => _openCare(task.id);

  void _openCare(String id) =>
      _open<void>(CarePage(id: id), name: _careRoute(id));

  static String _careRoute(String id) => 'care/$id';

  @override
  void showAllCare() => _open<void>(const CareListPage());

  /// Opens the reminder whose notification was tapped, or the event whose widget
  /// was, unless it is gone.
  void _openTapped() {
    if (!mounted) return;
    final String? care = ref.read(openedCareTaskProvider.notifier).take();
    if (care != null &&
        ref.read(careProvider).any((CareTask task) => task.id == care) &&
        !_isOnTop(_careRoute(care))) {
      _openCare(care);
    }
    final String? event = ref.read(openedEventProvider.notifier).take();
    if (event != null &&
        ref
            .read(eventsProvider)
            .any((EventModel e) => e.id == savedEventId(event)) &&
        !_isOnTop(EventPage.routeOf(savedEventId(event)))) {
      // The widget also lists milestones.
      _openEvent(savedEventId(event), openedAs: event);
    }
    final String? typed = ref.read(newEventTextProvider.notifier).take();
    if (typed != null) addEvent(name: typed);
  }

  /// Whether the user sees the page with this [route] already.
  bool _isOnTop(String route) {
    bool isOpen = false;
    Navigator.of(context).popUntil((Route<dynamic> top) {
      isOpen = top.settings.name == route;
      return true;
    });
    return isOpen;
  }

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
  Future<void> repeatBirthdays() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final EventsNotifier events = ref.read(eventsProvider.notifier);
    final List<String> ids = <String>[
      for (final EventModel event in ref.read(birthdaysOverProvider)) event.id,
    ];
    await events.setRecurrence(ids, EventRecurrence.yearly);
    messenger.showSnackBar(SnackBar(
      content: Text(ids.length == 1
          ? 'The birthday comes back every year.'
          : 'The birthdays come back every year.'),
      persist: false,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => events.setRecurrence(ids, EventRecurrence.once),
      ),
    ));
  }

  @override
  void refuseBirthdays() => stopAskingForBirthdays(ref);

  @override
  void countInMonths(bool on) => setCountsInMonths(ref, on);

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
      messenger.showSnackBar(SnackBar(
          content: Text(syncFailure(sync) ??
              'Could not sync. Check your connection.')));
    }
  }

  void _goTo(LookPage page) {
    ref.read(settingsOpenProvider.notifier).state = page == LookPage.settings;
    setState(() => _page = page);
  }

  Widget? _notice() {
    if (_isPaused) {
      return _isPauseClosed
          ? null
          : SyncPausedBanner(
              onClose: () => setState(() => _isPauseClosed = true));
    }
    if (_isSyncing) {
      return LookNotice(
        icon: Icons.sync_rounded,
        title: 'Looking for changes from your other devices',
        onClose: () => setState(() => _isSyncing = false),
      );
    }
    return _unprotected == 0 || _isUnprotectedClosed
        ? null
        : UnprotectedItemsBanner(
            count: _unprotected,
            onClose: () => setState(() => _isUnprotectedClosed = true));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(lookCategoryProvider,
        (_, String? category) => _forgetUnusedCategory(category));
    final LookViews views = widget.views;
    final LookPage page = _page;
    final LookData data = ref.watch(boardDataProvider);
    final Color color = views.pageColor(context, page);
    // Signing in with another account in the settings changes this, but not the
    // box.
    _isPaused = SyncPausedBanner.isPaused(ref.read(syncServiceProvider));
    _unprotected = ref.read(syncServiceProvider).unprotectedCount;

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
              final int next = lookTabs.indexOf(page) + by;
              if (next >= 0 && next < lookTabs.length) _goTo(lookTabs[next]);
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
                              // Only while there is something to say.
                              notice: _notice())
                          : views.habits(context, data, this),
                    ),
                  ),
                ),
            },
          ),
          bottomNavigationBar: views.navBar(
            context,
            page: page,
            onPage: _goTo,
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
