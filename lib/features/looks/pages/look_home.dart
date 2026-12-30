import 'dart:async';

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
import '../../share/share_page.dart' show SharePage, openShare;
import '../../special/discover_news.dart';
import '../../special/pages/discover_view.dart';
import '../../special/pages/sky_of_day.dart';
import '../../special/waiting_days.dart';
import '../../updates/update_dialog.dart';
import '../../widgets/widget_pages.dart';
import '../look.dart';
import '../look_board.dart';
import '../look_views.dart';
import '../views/main_top.dart';
import '../views/top_sliver.dart';
import 'add_sheet.dart';
import 'care_form_page.dart';
import 'care_list_page.dart';
import 'care_page.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'folder_form_page.dart';
import 'folder_page.dart';
import 'habit_page.dart';
import 'habit_parts.dart';
import 'look_parts.dart';
import 'milestone_page.dart';
import 'search_page.dart';
import 'shown_sheet.dart';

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

  /// Whether the first tab shows what there is to discover, and not the events.
  bool _isDiscover = false;

  @override
  void initState() {
    super.initState();
    _syncMeta.addListener(_checkPaused);
    // Also the tap that started the app.
    for (final NotifierProvider<OpenedItem, String?> opened
        in <NotifierProvider<OpenedItem, String?>>[
      openedCareTaskProvider,
      openedEventProvider,
      openedPageProvider,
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
        onResume: () => unawaited(_refreshMoney()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(moneyProvider.notifier).refresh();
      _forgetUnusedCategory(ref.read(lookCategoryProvider));
      _firstSync();
    });
  }

  /// Spendlight may still be writing down what was just saved, so it is read once
  /// more a little later.
  Future<void> _refreshMoney() async {
    for (final Duration wait in const <Duration>[
      Duration.zero,
      Duration(milliseconds: 1200),
    ]) {
      await Future<void>.delayed(wait);
      if (!mounted) return;
      final String? planned = await ref.read(moneyProvider.notifier).refresh();
      if (planned == null || !mounted) continue;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
            SnackBar(content: Text('$planned is planned in Spendlight.')));
      return;
    }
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
    _openEvent(event.id);
  }

  /// Or the milestone, if [id] is that of one.
  void _openEvent(String id) {
    final String saved = savedEventId(id);
    if (_milestoneIn(id) case final String label) {
      openMilestone(context, saved, label);
    } else {
      _open<void>(EventPage(id: saved), name: EventPage.routeOf(saved));
    }
  }

  /// "1000 days" if [id] is that of a [milestoneEvent] whose event is here.
  String? _milestoneIn(String id) => ref
      .read(eventsProvider)
      .where((EventModel e) => e.id == savedEventId(id))
      .map((EventModel e) => milestoneLabel(e.copyWith(id: id)))
      .firstOrNull;

  @override
  Future<void> addEvent({String? name, DateTime? day}) async {
    final String? category =
        await _open<String>(EventFormPage(name: name, day: day));
    if (!mounted || category == null) return;
    // Where the new event is.
    if (ref.read(lookCategoryProvider) != category) showCategory(null);
    _goTo(LookPage.today);
  }

  @override
  void addEventOn(DateTime day) => addEvent(day: day);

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
    if (event != null && event.startsWith(openedDayMark)) {
      _openDay(event.substring(openedDayMark.length));
    } else if (event != null && event.startsWith(shareMark)) {
      _shareTapped(event.substring(shareMark.length));
    } else if (event != null &&
        ref
            .read(eventsProvider)
            .any((EventModel e) => e.id == savedEventId(event)) &&
        // The widget also lists milestones.
        !_isOnTop(switch (_milestoneIn(event)) {
          null => EventPage.routeOf(event),
          final String label =>
            MilestonePage.routeOf(savedEventId(event), label),
        })) {
      _openEvent(event);
    }
    final String? page = ref.read(openedPageProvider.notifier).take();
    if (page != null) _openPage(page);
    final String? typed = ref.read(newEventTextProvider.notifier).take();
    if (typed != null) addEvent(name: typed);
  }

  /// All that is special about a day: the date and then the id of the event.
  void _openDay(String dayOfEvent) {
    final DateTime? day = DateTime.tryParse(dayOfEvent.substring(0, 10));
    final String id = dayOfEvent.substring(10);
    if (day == null) return;
    openSky(context,
        day: day,
        event: ref
            .read(eventsProvider)
            .where((EventModel e) => e.id == id)
            .firstOrNull);
  }

  /// The event whose "Share card" was tapped in a notification. On the day of a
  /// milestone, the page begins with that by itself.
  void _shareTapped(String id) {
    if (_isOnTop(SharePage.routeOf(id))) return;
    for (final EventModel event in ref.read(eventsProvider)) {
      if (event.id == id) openShare(context, event);
    }
  }

  /// What the tap on a widget asks for: a tab if no page is open above it, which
  /// may be a form that is half filled in.
  void _openPage(String name) {
    if (ModalRoute.of(context)?.isCurrent ?? true) {
      switch (name) {
        case 'discover':
          _goTo(LookPage.today);
          return showDiscover(true);
        case 'reminders':
          return _goTo(LookPage.reminders);
        case 'habits':
          return _goTo(LookPage.habits);
      }
    }
    final String route = 'widget/$name';
    if (_isOnTop(route)) return;
    if (name == 'today') {
      openSky(context, day: ref.read(todayProvider), route: route);
    } else if (widgetPage(ref, name) case final Widget page) {
      _open<void>(page, name: route);
    }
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
  void chooseShown() => showShownSheet(context, onCategory: showCategory);

  @override
  void showDiscover(bool on) {
    if (on) markDiscoverOpened(ref);
    setState(() => _isDiscover = on);
  }

  void _addCare() => _open<void>(const CareFormPage());

  void _add() => showAddSheet(
        context,
        onEvent: addEvent,
        onReminder: _addCare,
        onHabit: addHabit,
        onGreatDay: () => openGreatDays(context),
        onFolder: addFolder,
      );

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
    setState(() {
      _page = page;
      _isDiscover = false;
    });
  }

  /// The tabs, with what is to discover after the events.
  void _swipe(int by) {
    final int at = _isDiscover
        ? 1
        : _page == LookPage.today
            ? 0
            : lookTabs.indexOf(_page) + 1;
    switch (at + by) {
      case 0:
        showDiscover(false);
      case 1:
        if (_page != LookPage.today) _goTo(LookPage.today);
        showDiscover(true);
      case final int next when next > 1 && next <= lookTabs.length:
        _goTo(lookTabs[next - 1]);
    }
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
        ? greatDayNotice(ref)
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
      // Back leads to the events before it leaves the app.
      canPop: page == LookPage.today && !_isDiscover,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _goTo(LookPage.today);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(color),
        child: Scaffold(
          backgroundColor: color,
          body: _SwipeTabs(
            onSwipe: _swipe,
            child: switch (page) {
              LookPage.settings => const SettingsScreen(),
              LookPage.reminders => const NotificationsScreen(),
              _ => SafeArea(
                  top: !views.drawsBehindStatusBar(page),
                  bottom: false,
                  // The picture goes to the edges.
                  left: page != LookPage.today,
                  right: page != LookPage.today,
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    // Below the titles, which stay.
                    edgeOffset: page == LookPage.today
                        ? MainTop.heightOf(context)
                        : 0,
                    child: CustomScrollView(
                      // Each has its own place to come back to.
                      key: PageStorageKey<(LookPage, bool)>(
                          (page, _isDiscover)),
                      slivers: page == LookPage.today
                          ? <Widget>[
                              views.mainTop(context, data, this,
                                  isDiscover: _isDiscover,
                                  hasNews: !_isDiscover &&
                                      ref.watch(hasDiscoverNewsProvider)),
                              if (_isDiscover) ...const <Widget>[
                                SliverSafeArea(
                                  top: false,
                                  bottom: false,
                                  sliver: DiscoverView(),
                                ),
                                SliverToBoxAdapter(child: SizedBox(height: 28)),
                              ] else
                                ...views.today(context, data, this,
                                    // Only while there is something to say.
                                    notice: _notice()),
                              const TopSliverEnd(),
                            ]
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
            onAdd: switch (page) {
              LookPage.habits => addHabit,
              LookPage.reminders => _addCare,
              _ => _add,
            },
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
