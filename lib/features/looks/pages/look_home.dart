import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/sync_service.dart';
import '../../events/models/event_model.dart';
import '../../events/screens/home_screen.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../habits/widgets/habit_sheet.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/widgets/sync_paused_banner.dart';
import '../look.dart';
import '../look_views.dart';
import 'event_form_page.dart';
import 'event_page.dart';
import 'habit_page.dart';
import 'search_page.dart';

/// The main screen in the look the user has chosen.
class LookHome extends ConsumerWidget {
  const LookHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LookViews? views = ref.watch(lookProvider).views;
    return views == null ? const HomeScreen() : LookShell(views: views);
  }
}

class LookShell extends ConsumerStatefulWidget {
  const LookShell({super.key, required this.views});

  final LookViews views;

  @override
  ConsumerState<LookShell> createState() => _LookShellState();
}

class _LookShellState extends ConsumerState<LookShell> implements LookActions {
  static const List<LookPage> _pages = <LookPage>[
    LookPage.today,
    LookPage.habits,
    LookPage.settings,
  ];

  late int _tab = ref.read(settingsOpenProvider) ? 2 : 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(syncServiceProvider).refreshIfStale().ignore());
  }

  Future<T?> _open<T>(Widget page) =>
      Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

  @override
  void openEvent(EventModel event) => _open<void>(EventPage(id: event.id));

  @override
  void addEvent() => _open<void>(const EventFormPage());

  @override
  void openHabit(HabitModel habit) => _open<void>(HabitPage(id: habit.id));

  @override
  void addHabit() => showHabitSheet(context);

  @override
  void search() => _open<void>(const SearchPage());

  @override
  void toggleHabit(HabitModel habit) {
    HapticFeedback.lightImpact();
    final HabitsNotifier habits = ref.read(habitsProvider.notifier);
    if (habit.isCheckedOn(DateTime.now())) {
      habits.undoToday(habit);
    } else {
      habits.checkInToday(habit);
    }
  }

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

  void _goTo(int tab) {
    ref.read(settingsOpenProvider.notifier).state = tab == 2;
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final LookViews views = widget.views;
    final LookPage page = _pages[_tab];
    final LookData data = ref.watch(lookDataProvider);
    final SyncService sync = ref.read(syncServiceProvider);
    final Color color = views.pageColor(context, page);

    return PopScope(
      // Back leads to the first tab before it leaves the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _goTo(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barStyleOn(color),
        child: Scaffold(
          backgroundColor: color,
          body: page == LookPage.settings
              ? const SettingsScreen()
              : SafeArea(
                  top: !views.drawsBehindStatusBar(page),
                  bottom: false,
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    // Only while there is something to say, so that the views
                    // do not need to leave room for nothing.
                    child: ValueListenableBuilder<Box<dynamic>>(
                      valueListenable:
                          Hive.box<dynamic>(HiveBoxes.syncMeta).listenable(),
                      builder: (BuildContext context, _, __) =>
                          CustomScrollView(
                        key: PageStorageKey<LookPage>(page),
                        slivers: page == LookPage.today
                            ? views.today(context, data, this,
                                notice: SyncPausedBanner.isPaused(sync)
                                    ? const SyncPausedBanner()
                                    : null)
                            : views.habits(context, data, this),
                      ),
                    ),
                  ),
                ),
          bottomNavigationBar: views.navBar(
            context,
            tab: _tab,
            onTab: _goTo,
            onAdd: page == LookPage.habits ? addHabit : addEvent,
          ),
        ),
      ),
    );
  }
}

/// Dark or light icons in the status bar, whichever can be seen on [color].
SystemUiOverlayStyle barStyleOn(Color color) =>
    ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
