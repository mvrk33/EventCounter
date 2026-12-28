import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import '../../../core/auth_service.dart';
import '../../../core/hive_boxes.dart';
import '../../../core/constants.dart';
import '../../../core/sync_service.dart';
import '../../../core/user_context_provider.dart';
import '../../../shared/utils/date_helpers.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/confirm_delete.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../../habits/models/habit_model.dart';
import '../../habits/providers/habits_provider.dart';
import '../../habits/screens/habits_screen.dart';
import '../../looks/look.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/widgets/sync_paused_banner.dart';
import '../models/event_model.dart';
import '../providers/events_provider.dart';
import '../providers/filtered_events_provider.dart';
import '../services/event_actions.dart';
import '../widgets/event_detail_modal.dart';
import '../widgets/event_widget_dialog.dart';
import 'add_edit_event_screen.dart';

final StateProvider<BoardViewMode> boardViewProvider =
    StateProvider<BoardViewMode>((Ref ref) => BoardViewMode.list);

enum BoardViewMode { list, grid }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late int _navIndex = ref.read(settingsOpenProvider) ? 4 : 0;
  late final PageController _pageController =
      PageController(initialPage: _tabIndexFromNav(_navIndex));

  /// Created once: new instances would rebuild the board on every tab change.
  late final List<Widget> _tabs = <Widget>[
    _BoardTab(onOpenHabits: () => _goToTab(1)),
    const HabitsScreen(),
    const NotificationsScreen(),
    const SettingsScreen(),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PageView(
          controller: _pageController,
          onPageChanged: (int pageIndex) {
            setState(() {
              _navIndex = _navIndexFromTab(pageIndex);
            });
          },
          children: _tabs,
        ),
      ),
      bottomNavigationBar: BottomNav(
        currentIndex: _navIndex,
        onTap: (int index) {
          if (index == 2) {
            // Back to the board, where the new event is.
            Navigator.of(context)
                .push(
              MaterialPageRoute<void>(
                  builder: (_) => const AddEditEventScreen()),
            )
                .then((_) {
              if (mounted) {
                _goToTab(0);
              }
            });
            return;
          }
          _goToTab(_tabIndexFromNav(index));
        },
      ),
    );
  }

  /// Jumps rather than slides, as sliding would build every tab in between.
  void _goToTab(int tabIndex) {
    _pageController.jumpToPage(tabIndex);
    ref.read(settingsOpenProvider.notifier).state = tabIndex == 3;
    setState(() => _navIndex = _navIndexFromTab(tabIndex));
  }

  int _tabIndexFromNav(int navIndex) {
    if (navIndex <= 1) return navIndex;
    if (navIndex == 3) return 2;
    return 3;
  }

  int _navIndexFromTab(int tabIndex) {
    if (tabIndex <= 1) return tabIndex;
    if (tabIndex == 2) return 3;
    return 4;
  }
}

/// The Board tab. A separate widget so that switching tabs does not rebuild it.
class _BoardTab extends ConsumerStatefulWidget {
  const _BoardTab({required this.onOpenHabits});

  final VoidCallback onOpenHabits;

  @override
  ConsumerState<_BoardTab> createState() => _BoardTabState();
}

class _BoardTabState extends ConsumerState<_BoardTab>
    with AutomaticKeepAliveClientMixin {
  static const String _homeCardViewSettingKey = 'home_card_view_v1';
  static const String _boardViewModeSettingKey = 'board_view_mode_v1';

  // The filters outlive this screen, which is built anew when the look changes.
  late final TextEditingController _searchController =
      TextEditingController(text: ref.read(eventFiltersProvider).searchQuery);
  final FocusNode _searchFocus = FocusNode();
  Timer? _searchDebounce;

  late bool _filtersExpanded = ref.read(eventFiltersProvider).category != 'All';
  bool _isSyncing = false;
  _HomeCardView _cardView = _HomeCardView.comfortable;

  @override
  void initState() {
    super.initState();
    // Initialize persisted settings
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSettings();
      _initialCloudSync();
    });
  }

  void _loadSettings() {
    if (!Hive.isBoxOpen(HiveBoxes.settings)) return;
    final box = Hive.box<dynamic>(HiveBoxes.settings);

    // Card View
    final String? rawCardView = box.get(_homeCardViewSettingKey) as String?;
    if (rawCardView != null) {
      for (final view in _HomeCardView.values) {
        if (view.name == rawCardView) {
          setState(() => _cardView = view);
          break;
        }
      }
    }

    // Board View Mode
    final String? rawBoardMode = box.get(_boardViewModeSettingKey) as String?;
    if (rawBoardMode == BoardViewMode.grid.name) {
      ref.read(boardViewProvider.notifier).state = BoardViewMode.grid;
    }
  }

  Future<void> _initialCloudSync() async {
    final auth = ref.read(authServiceProvider);
    if (!auth.isSignedIn || !mounted) return;
    setState(() => _isSyncing = true);
    try {
      await ref.read(syncServiceProvider).refreshIfStale();
    } catch (_) {
      // Silently ignore — events already in local Hive remain visible.
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _refresh() async {
    if (!ref.read(authServiceProvider).isSignedIn) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final SyncService sync = ref.read(syncServiceProvider);
    // The banner above the search explains the other reasons.
    if (!await sync.synchronize() && !SyncPausedBanner.isPaused(sync)) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not sync. Check your connection.')));
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final events = ref.watch(datedEventsProvider);
    final today = ref.watch(todayProvider);
    final visibleEvents = ref.watch(filteredEventsProvider);
    final habits = ref.watch(habitsProvider);
    final viewMode = ref.watch(boardViewProvider);
    final filters = ref.watch(eventFiltersProvider);

    // PERFORMANCE OPTIMIZATION: Use select for stress level
    final isStressed = ref.watch(userContextProvider
        .select((ctx) => ctx.stressLevel == UserStressLevel.high));

    // Sorted by date, so the upcoming events are everything from the first one
    // that is not in the past.
    final int firstUpcoming =
        events.indexWhere((DatedEvent e) => !e.next.isBefore(today));
    final List<DatedEvent> upcoming = firstUpcoming < 0
        ? const <DatedEvent>[]
        : events.sublist(firstUpcoming);
    final DateTime weekEnd = DateTime(today.year, today.month, today.day + 7);
    final int thisWeekCount =
        upcoming.takeWhile((DatedEvent e) => !e.next.isAfter(weekEnd)).length;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: <Widget>[
          // ── New Hero Header with Modern Design ──────────────────────
          SliverToBoxAdapter(
            key: const ValueKey<String>('hero'),
            child: RepaintBoundary(
              child: _buildModernHeroHeader(
                  context, thisWeekCount, habits.length, events.length),
            ),
          ),

          // ── Dashboard Insights (Conditional) ────────────────────────
          if (filters.searchQuery.isEmpty &&
              filters.category == 'All' &&
              !isStressed)
            SliverToBoxAdapter(
              key: const ValueKey<String>('insights'),
              child: _buildInsightDashboard(context, events, upcoming, habits),
            ),

          // ── Sync Banner ─────────────────────────────────────────────
          if (_isSyncing)
            SliverToBoxAdapter(
              key: const ValueKey<String>('sync'),
              child: _buildSyncBanner(context),
            ),

          SliverToBoxAdapter(
            key: const ValueKey<String>('sync-paused'),
            child: const SyncPausedBanner(),
          ),

          // ── Integrated Search & Tool Bar ────────────────────────────
          SliverPersistentHeader(
            key: const ValueKey<String>('search'),
            pinned: true,
            delegate: _SliverSearchDelegate(
              // The padding of the bar and of the field, and a line of text.
              height: math.max(
                  74,
                  40 +
                      (MediaQuery.textScalerOf(context).scale(16) * 1.55)
                          .ceilToDouble()),
              child: _buildSearchBar(context),
            ),
          ),

          // ── Expandable Filter Panel ─────────────────────────────────
          SliverToBoxAdapter(
            key: const ValueKey<String>('filters'),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              alignment: Alignment.topCenter,
              child: _filtersExpanded
                  ? _buildFilterPanel(
                      context, events.length, visibleEvents.length)
                  : const SizedBox(width: double.infinity),
            ),
          ),

          // ── Events Grid or List with Modern Redesign ─────────────────
          if (events.isEmpty)
            SliverFillRemaining(
              key: const ValueKey<String>('empty'),
              hasScrollBody: false,
              child: _buildEmptyState(context, isEmpty: true),
            )
          else if (visibleEvents.isEmpty)
            SliverFillRemaining(
              key: const ValueKey<String>('empty'),
              hasScrollBody: false,
              child: _buildEmptyState(context, isEmpty: false),
            )
          else if (viewMode == BoardViewMode.grid)
            _buildModernEventsGrid(context, visibleEvents)
          else
            ..._buildModernSectionedSlivers(context, visibleEvents),

          const SliverToBoxAdapter(
            key: ValueKey<String>('end'),
            child: SizedBox(height: 100),
          ),
        ],
      ),
    );
  }

  Widget _buildModernEventsGrid(BuildContext context, List<DatedEvent> events) {
    final TextScaler text = MediaQuery.textScalerOf(context);
    return SliverPadding(
      key: const ValueKey<String>('grid'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          // Fixed parts, and the lines of text at the user's text size. Each
          // font size on its own, as Android enlarges big text less.
          mainAxisExtent: 110 +
              text.scale(42) +
              1.5 * (text.scale(24) + text.scale(13) + text.scale(12)),
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) =>
              _buildModernGridEventCard(context, events[index].event, index),
          childCount: events.length,
        ),
      ),
    );
  }

  Widget _buildModernGridEventCard(
      BuildContext context, EventModel event, int index) {
    final EventCountUnit unit = DateHelpers.eventDisplayUnit(event);
    final int value = DateHelpers.eventCountValue(event, unit: unit);

    return _EntryAnimation(
      key: ValueKey<String>(event.id),
      index: index,
      from: const Offset(0, 20),
      child: GestureDetector(
        onTap: () => _showEventDetail(event),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(event.color).withValues(alpha: 0.9),
                Color(event.color).withValues(alpha: 0.7),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Color(event.color).withValues(alpha: 0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Decorative background emoji
              Positioned(
                right: -15,
                top: -15,
                child: Text(
                  event.emoji,
                  style: TextStyle(
                    fontSize: 100,
                    color: Colors.white.withValues(alpha: 0.15),
                  ),
                ),
              ),
              // Content
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            event.emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              event.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (event.isPinned)
                      const Icon(Icons.push_pin_rounded,
                          size: 16,
                          color: Colors.white,
                          semanticLabel: 'Pinned'),
                    // Smaller rather than broken in the middle of the number.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          text: '$value',
                          children: <InlineSpan>[
                            TextSpan(
                              text: ' ${DateHelpers.unitLabel(unit, value)}',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ],
                        ),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 42,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      event.title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.95),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          DateHelpers.isCountingDown(event)
                              ? Icons.schedule_rounded
                              : Icons.trending_up_rounded,
                          color: Colors.white.withValues(alpha: 0.7),
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            DateHelpers.eventCountDescription(event),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInsightDashboard(BuildContext context, List<DatedEvent> events,
      List<DatedEvent> upcoming, List<HabitModel> habits) {
    final insights = _generateIntelligentInsights(events, upcoming, habits);

    if (insights.isEmpty) return const SizedBox.shrink();

    // OPTIMIZATION: Use select to watch only stressLevel instead of entire userContext
    // Prevents unnecessary rebuilds on motion/time updates
    final isStressed = ref.watch(
      userContextProvider
          .select((ctx) => ctx.stressLevel == UserStressLevel.high),
    );

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final TextScaler text = MediaQuery.textScalerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Text(
                'INSIGHTS',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.4)
                      : Colors.black.withValues(alpha: 0.3),
                  letterSpacing: 2.0,
                ),
              ),
              const Spacer(),
              _buildInsightPageIndicator(insights.length),
            ],
          ),
        ),
        SizedBox(
          // The frame, and the lines of text at the user's text size: the tag,
          // two for the title and the subtitle.
          height: 116 +
              1.5 * (text.scale(12) + text.scale(isStressed ? 12 : 14)) +
              2.2 * text.scale(isStressed ? 22 : 26),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            physics: const BouncingScrollPhysics(),
            itemCount: insights.length,
            itemBuilder: (context, index) {
              final insight = insights[index];
              return Container(
                width: MediaQuery.of(context).size.width *
                    (isStressed ? 0.75 : 0.82),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: _StaggeredAnimatedInsightCard(
                  insight: insight,
                  index: index,
                  compact: isStressed,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildInsightPageIndicator(int count) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: List.generate(
        count,
        (index) => Container(
          width: 4,
          height: 4,
          margin: const EdgeInsets.only(left: 4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (isDark ? Colors.white : Colors.black)
                .withValues(alpha: index == 0 ? 0.6 : 0.2),
          ),
        ),
      ),
    );
  }

  List<_DashboardInsight> _generateIntelligentInsights(List<DatedEvent> events,
      List<DatedEvent> upcoming, List<HabitModel> habits) {
    final List<_DashboardInsight> insights = [];
    final today = ref.read(todayProvider);

    // 1. Next Up (Primary Insight)
    if (upcoming.isNotEmpty) {
      final next = upcoming.first.event;
      final diff = DateHelpers.daysBetween(today, upcoming.first.next);

      insights.add(_DashboardInsight(
        tag: 'COMING UP',
        icon: Icons.auto_awesome_rounded,
        title: next.title,
        subtitle: diff == 0
            ? 'Happening Today'
            : 'In ${DateHelpers.plural(diff, 'day')}',
        gradient: [const Color(0xFF6366F1), const Color(0xFF4338CA)],
        backgroundEmoji: next.emoji,
        width: 220,
        titleSize: 14,
        onTap: () => _showEventDetail(next),
      ));
    }

    // 2. High Density Day
    final Map<DateTime, int> dayCounts = {};
    for (final e in upcoming) {
      dayCounts[e.next] = (dayCounts[e.next] ?? 0) + 1;
    }

    DateTime? busyDay;
    int maxCount = 0;
    dayCounts.forEach((date, count) {
      if (count > 1 && count > maxCount) {
        maxCount = count;
        busyDay = date;
      }
    });

    if (busyDay != null && DateHelpers.daysBetween(today, busyDay!) <= 14) {
      final dayName = DateFormat('EEEE').format(busyDay!);
      insights.add(_DashboardInsight(
        tag: 'BUSY DAY',
        icon: Icons.calendar_month_rounded,
        title: '$maxCount events on $dayName',
        subtitle: busyDay == today ? 'Better get ready!' : 'Mark your calendar',
        gradient: [const Color(0xFFEC4899), const Color(0xFFBE185D)],
        width: 220,
      ));
    }

    // 3. Habit Momentum
    if (habits.isNotEmpty) {
      HabitModel? topHabit;
      int maxStreak = 0;
      for (final h in habits) {
        final int streak = h.currentStreakOn(DateTime.now());
        if (streak > maxStreak) {
          maxStreak = streak;
          topHabit = h;
        }
      }

      if (maxStreak >= 3) {
        insights.add(_DashboardInsight(
          tag: 'MOMENTUM',
          icon: Icons.local_fire_department_rounded,
          title: '$maxStreak Day Streak',
          subtitle: 'Keep it up with ${topHabit!.title}!',
          gradient: [const Color(0xFFF59E0B), const Color(0xFFD97706)],
          backgroundEmoji: topHabit.emoji,
          width: 220,
          onTap: widget.onOpenHabits,
        ));
      }
    }

    // 4. Milestone Alert (Count-ups)
    for (final (:event, next: _) in events) {
      if (DateHelpers.isCountingDown(event)) continue;
      final days = DateHelpers.daysBetween(event.date, today);
      if (days > 0 && (days % 100 == 0 || days == 365 || days == 30)) {
        insights.add(_DashboardInsight(
          tag: 'MILESTONE',
          icon: Icons.emoji_events_rounded,
          title: '$days Days Since',
          subtitle: event.title,
          gradient: [const Color(0xFF10B981), const Color(0xFF059669)],
          backgroundEmoji: '🎉',
          width: 220,
        ));
        break; // Just show one milestone at a time
      }
    }

    // 5. Category Balance
    if (events.length > 5) {
      final Map<String, int> catCounts = {};
      for (final e in events) {
        final String category = e.event.category;
        catCounts[category] = (catCounts[category] ?? 0) + 1;
      }

      String? majorCat;
      int catMax = 0;
      catCounts.forEach((cat, count) {
        if (count > catMax) {
          catMax = count;
          majorCat = cat;
        }
      });

      if (majorCat != null && catMax > events.length / 2) {
        insights.add(_DashboardInsight(
          tag: 'BALANCE',
          icon: Icons.pie_chart_rounded,
          title: 'Focusing on $majorCat',
          subtitle: 'That\'s $catMax of your markers!',
          gradient: [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)],
          width: 220,
        ));
      }
    }

    return insights;
  }

  // Removed _buildNextUpCard as it is replaced by _buildInsightDashboard

  Widget _buildModernHeroHeader(BuildContext context, int thisWeekCount,
      int habitCount, int totalEvents) {
    final scheme = Theme.of(context).colorScheme;
    final hour = DateTime.now().hour;
    final isStressed = ref.watch(
      userContextProvider
          .select((ctx) => ctx.stressLevel == UserStressLevel.high),
    );

    final String greeting;
    if (isStressed) {
      greeting = 'Breathe deep';
    } else if (hour < 5) {
      greeting = 'Late hours';
    } else if (hour < 12) {
      greeting = 'Rise & shine';
    } else if (hour < 17) {
      greeting = 'Keep going';
    } else {
      greeting = 'Wind down';
    }

    final String dayStr = DateFormat('EEEE').format(DateTime.now());
    final String dateStr = DateFormat('MMMM d').format(DateTime.now());

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.3),
            scheme.primaryContainer.withValues(alpha: 0.1),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with greeting and time
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary.withValues(alpha: 0.7),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Smaller rather than broken in the middle of the word.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (bounds) => LinearGradient(
                          colors: [
                            scheme.primary,
                            scheme.primary.withValues(alpha: 0.7)
                          ],
                        ).createShader(bounds),
                        child: Text(
                          dayStr,
                          maxLines: 1,
                          softWrap: false,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w900,
                            fontSize: 48,
                            letterSpacing: -2,
                            height: 1.0,
                            // For the tail of a "y", which the mask does not
                            // reach.
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        dateStr.toUpperCase(),
                        maxLines: 1,
                        softWrap: false,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface.withValues(alpha: 0.65),
                          letterSpacing: 2.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildModernLiveClock(context),
            ],
          ),
          const SizedBox(height: 24),
          // Stats row
          Row(
            children: [
              _buildStatCard(
                context,
                icon: Icons.event_rounded,
                label: 'Events',
                value: '$totalEvents',
                color: scheme.primary,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                context,
                icon: Icons.calendar_today_rounded,
                label: 'This Week',
                value: '$thisWeekCount',
                color: scheme.tertiary,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                context,
                icon: Icons.local_fire_department_rounded,
                label: 'Habits',
                value: '$habitCount',
                color: scheme.secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: color.withValues(alpha: 0.15),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color.withValues(alpha: 0.8)),
            const SizedBox(height: 6),
            Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernLiveClock(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: _LiveClockText(
        style: GoogleFonts.plusJakartaSans(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: scheme.primary,
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filters = ref.watch(eventFiltersProvider);
    final viewMode = ref.watch(boardViewProvider);

    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 15,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                onChanged: (String value) {
                  _searchDebounce?.cancel();
                  _searchDebounce =
                      Timer(const Duration(milliseconds: 120), () {
                    if (!mounted) return;
                    ref.read(eventFiltersProvider.notifier).update(
                          (s) => s.copyWith(searchQuery: value.trim()),
                        );
                  });
                },
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded,
                      color: scheme.primary.withValues(alpha: 0.5)),
                  hintText: 'Search events',
                  hintStyle: TextStyle(
                      color: scheme.onSurface.withValues(alpha: 0.65),
                      fontSize: 14),
                  fillColor:
                      scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  filled: true,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: filters.searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            ref.read(eventFiltersProvider.notifier).update(
                                  (s) => s.copyWith(searchQuery: ''),
                                );
                          },
                          icon: Icon(Icons.close_rounded,
                              color: scheme.onSurface.withValues(alpha: 0.65),
                              size: 18),
                        )
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildToolButton(
            context,
            icon: Icons.tune_rounded,
            isSelected: _filtersExpanded,
            onPressed: () =>
                setState(() => _filtersExpanded = !_filtersExpanded),
          ),
          const SizedBox(width: 6),
          _buildToolButton(
            context,
            icon: viewMode == BoardViewMode.list
                ? Icons.grid_view_rounded
                : Icons.view_agenda_rounded,
            isSelected: false,
            onPressed: () {
              final newMode = viewMode == BoardViewMode.list
                  ? BoardViewMode.grid
                  : BoardViewMode.list;
              ref.read(boardViewProvider.notifier).state = newMode;
              if (Hive.isBoxOpen(HiveBoxes.settings)) {
                Hive.box<dynamic>(HiveBoxes.settings)
                    .put(_boardViewModeSettingKey, newMode.name);
              }
              HapticFeedback.lightImpact();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildToolButton(
    BuildContext context, {
    required IconData icon,
    required bool isSelected,
    required VoidCallback onPressed,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: isSelected
            ? scheme.primary
            : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.1),
        ),
      ),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(
          icon,
          color: isSelected
              ? scheme.onPrimary
              : scheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
    );
  }

  Widget _buildFilterPanel(
      BuildContext context, int totalCount, int visibleCount) {
    final scheme = Theme.of(context).colorScheme;
    final filters = ref.watch(eventFiltersProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(24),
          border:
              Border.all(color: scheme.outlineVariant.withValues(alpha: 0.1)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children:
                    <String>['All', ...AppConstants.predefinedCategories].map(
                  (String cat) {
                    final bool selected = filters.category == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat),
                        selected: selected,
                        selectedColor: scheme.primary,
                        showCheckmark: false,
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: selected ? scheme.onPrimary : scheme.onSurface,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                        backgroundColor: scheme.surface,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        onSelected: (_) {
                          ref.read(eventFiltersProvider.notifier).update(
                                (s) => s.copyWith(category: cat),
                              );
                        },
                      ),
                    );
                  },
                ).toList(growable: false),
              ),
            ),
            const SizedBox(height: 16),
            // Below each other if the text is large.
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 12,
                children: <Widget>[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SORT BY',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: scheme.onSurface.withValues(alpha: 0.65),
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color:
                                  scheme.outlineVariant.withValues(alpha: 0.1)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: DropdownButton<EventSort>(
                              value: filters.sort,
                              isDense: true,
                              icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                              onChanged: (EventSort? value) {
                                if (value != null) {
                                  ref
                                      .read(eventFiltersProvider.notifier)
                                      .update(
                                        (s) => s.copyWith(sort: value),
                                      );
                                }
                              },
                              items: EventSort.values
                                  .map(
                                    (EventSort s) =>
                                        DropdownMenuItem<EventSort>(
                                      value: s,
                                      child: Text(s.label),
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CARD STYLE',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: scheme.onSurface.withValues(alpha: 0.65),
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ViewOptionIcon(
                            icon: Icons.view_agenda_rounded,
                            isSelected: _cardView == _HomeCardView.comfortable,
                            onTap: () =>
                                _setCardView(_HomeCardView.comfortable),
                          ),
                          const SizedBox(width: 8),
                          _ViewOptionIcon(
                            icon: Icons.view_headline_rounded,
                            isSelected: _cardView == _HomeCardView.compact,
                            onTap: () => _setCardView(_HomeCardView.compact),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            // Not a spinner: that would redraw the screen for as long as a slow
            // connection takes.
            Icon(Icons.cloud_sync_outlined, size: 18, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Syncing your events from cloud…',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, {required bool isEmpty}) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            // Illustration
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    scheme.primaryContainer.withValues(alpha: 0.55),
                    scheme.primaryContainer.withValues(alpha: 0.15),
                  ],
                ),
              ),
              child: Center(
                child: Text(
                  isEmpty ? '🗓️' : '🔍',
                  // Its box has a fixed size.
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 48),
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              isEmpty ? 'No events yet' : 'No matching events',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              isEmpty
                  ? 'Tap the ＋ button below\nto create your first event.'
                  : 'Try adjusting your search\nor clear the active filters.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.65),
                    height: 1.6,
                  ),
              textAlign: TextAlign.center,
            ),
            if (!isEmpty) ...<Widget>[
              const SizedBox(height: 28),
              FilledButton.tonal(
                onPressed: _clearFilters,
                child: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    ref.read(eventFiltersProvider.notifier).state = const EventFilters();
  }

  List<Widget> _buildModernSectionedSlivers(
      BuildContext context, List<DatedEvent> events) {
    final EventSort sort =
        ref.watch(eventFiltersProvider.select((EventFilters f) => f.sort));
    if (sort != EventSort.nearest) {
      // Sections would break up any other order.
      return <Widget>[
        _buildModernSectionHeader(
            context, 'all', sort.label.toUpperCase(), events.length),
        _buildModernEventList(context, 'all',
            events.map((DatedEvent e) => e.event).toList(growable: false)),
      ];
    }
    final DateTime today = ref.watch(todayProvider);
    final Map<BoardSection, List<EventModel>> sections =
        <BoardSection, List<EventModel>>{};
    for (final DatedEvent item in events) {
      (sections[boardSectionOf(item, today)] ??= <EventModel>[])
          .add(item.event);
    }
    return <Widget>[
      for (final BoardSection section in BoardSection.values)
        if (sections[section] case final List<EventModel> list) ...<Widget>[
          _buildModernSectionHeader(
              context, section.name, section.title, list.length),
          _buildModernEventList(context, section.name, list),
        ],
    ];
  }

  Widget _buildModernSectionHeader(
      BuildContext context, String key, String title, int count) {
    final scheme = Theme.of(context).colorScheme;
    return SliverToBoxAdapter(
      key: ValueKey<String>('$key-header'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: scheme.onSurface.withValues(alpha: 0.7),
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    DateHelpers.plural(count, 'item'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Container(
              height: 3,
              width: 40,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernEventList(
      BuildContext context, String key, List<EventModel> events) {
    return SliverList(
      key: ValueKey<String>('$key-list'),
      delegate: SliverChildBuilderDelegate(
        (BuildContext context, int index) =>
            _buildModernEventTile(context, events[index], index),
        childCount: events.length,
      ),
    );
  }

  Widget _buildModernEventTile(
      BuildContext context, EventModel event, int index) {
    final scheme = Theme.of(context).colorScheme;
    final EventCountUnit unit = DateHelpers.eventDisplayUnit(event);
    final int value = DateHelpers.eventCountValue(event, unit: unit);
    final bool compact = _cardView == _HomeCardView.compact;

    return _EntryAnimation(
      key: ValueKey<String>(event.id),
      index: index,
      from: const Offset(-20, 0),
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 4 : 10),
        child: GestureDetector(
          onTap: () => _showEventDetail(event),
          child: Container(
            padding: EdgeInsets.all(compact ? 8 : 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: scheme.surfaceContainerLow,
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.15),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Emoji badge
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Color(event.color).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Text(
                      event.emoji,
                      // Its box has a fixed size.
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(fontSize: 32),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // Event info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (event.isPinned)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Icon(Icons.push_pin_rounded,
                                  size: 14,
                                  color: scheme.primary,
                                  semanticLabel: 'Pinned'),
                            ),
                          Expanded(
                            child: Text(
                              event.title,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Below each other if there is no room.
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Color(event.color).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              event.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(event.color),
                              ),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                DateHelpers.isCountingDown(event)
                                    ? Icons.schedule_rounded
                                    : Icons.trending_up_rounded,
                                size: 14,
                                color: scheme.onSurface.withValues(alpha: 0.65),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  DateHelpers.eventCountDescription(event),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurface
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Counter badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(event.color).withValues(alpha: 0.8),
                        Color(event.color).withValues(alpha: 0.6),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$value',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                      Text(
                        DateHelpers.unitLabel(unit, value),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// With the context of the board: the section or card that was tapped can be
  /// gone by the time the sheet closes.
  Future<void> _showEventDetail(EventModel event) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => EventDetailModal(event: event),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
    );
    if (!mounted) return;
    // Items may have been ticked off, or the event pinned, in the sheet.
    final EventModel latest = ref
        .read(eventsProvider)
        .firstWhere((EventModel e) => e.id == event.id, orElse: () => event);

    if (result == 'edit') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
            builder: (_) => AddEditEventScreen(existing: latest)),
      );
    } else if (result == 'delete') {
      if (await confirmDelete(context, kind: 'event', title: event.title) &&
          mounted) {
        await ref.read(eventsProvider.notifier).deleteEvent(event.id);
      }
    } else if (result == 'share') {
      await shareEvent(latest);
    } else if (result == 'add_widget') {
      _addEventToHomeScreen(latest);
    }
  }

  Future<void> _addEventToHomeScreen(EventModel event) async {
    // Show a dialog for per-event widget configuration
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => EventWidgetDialog(event: event),
    );
  }

  void _setCardView(_HomeCardView view) {
    if (_cardView == view) {
      return;
    }
    setState(() => _cardView = view);
    if (Hive.isBoxOpen(HiveBoxes.settings)) {
      Hive.box<dynamic>(HiveBoxes.settings)
          .put(_homeCardViewSettingKey, view.name);
    }
  }
}

// ── Helpers ────────────────────────────────────────────────────────────────

/// Fades and slides in the first few items of a list. Items further down are
/// only built while scrolling and must be visible right away.
class _EntryAnimation extends StatelessWidget {
  const _EntryAnimation({
    required this.index,
    required this.from,
    required this.child,
    super.key,
  });

  static const int _animatedItems = 6;

  final int index;
  final Offset from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (index >= _animatedItems) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 200 + index * 30),
      curve: Curves.easeOut,
      builder: (BuildContext context, double value, Widget? child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: from * (1 - value), child: child),
      ),
      child: child,
    );
  }
}

/// Current time as HH:mm, refreshed as each minute starts.
class _LiveClockText extends StatefulWidget {
  const _LiveClockText({required this.style});

  final TextStyle style;

  @override
  State<_LiveClockText> createState() => _LiveClockTextState();
}

class _LiveClockTextState extends State<_LiveClockText> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleTick();
  }

  void _scheduleTick() {
    _timer = Timer(Duration(seconds: 60 - DateTime.now().second), () {
      setState(() {});
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(DateFormat('HH:mm').format(DateTime.now()),
        style: widget.style);
  }
}

class _SliverSearchDelegate extends SliverPersistentHeaderDelegate {
  _SliverSearchDelegate({required this.height, required this.child});
  final double height;
  final Widget child;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    // The child must fill the declared extent or the sliver fails to lay out.
    return SizedBox(height: height, child: child);
  }

  @override
  bool shouldRebuild(_SliverSearchDelegate oldDelegate) => true;
}

class _ViewOptionIcon extends StatelessWidget {
  const _ViewOptionIcon({
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isSelected ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.2),
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isSelected
              ? scheme.onPrimary
              : scheme.onSurface.withValues(alpha: 0.65),
        ),
      ),
    );
  }
}

class _DashboardInsight {
  const _DashboardInsight({
    required this.tag,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
    this.backgroundEmoji,
    this.width = 200,
    this.titleSize = 18,
    this.onTap,
  });

  final String tag;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final String? backgroundEmoji;
  final double width;
  final double titleSize;
  final VoidCallback? onTap;
}

class _DashboardTag extends StatelessWidget {
  const _DashboardTag({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color contentColor = isDark ? Colors.white : Colors.black;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: contentColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: contentColor.withValues(alpha: 0.1), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: contentColor.withValues(alpha: 0.8), size: 12),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: contentColor.withValues(alpha: 0.8),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

enum _HomeCardView {
  comfortable('Comfortable', Icons.view_agenda_rounded),
  compact('Compact', Icons.view_headline_rounded);

  const _HomeCardView(this.label, this.icon);
  final String label;
  final IconData icon;
}

// Per-event widget size selection and configuration dialog
class _StaggeredAnimatedInsightCard extends StatelessWidget {
  const _StaggeredAnimatedInsightCard({
    required this.insight,
    required this.index,
    this.compact = false,
  });

  final _DashboardInsight insight;
  final int index;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const curve = Curves.easeInOut;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: curve,
      margin: compact
          ? const EdgeInsets.only(right: 12)
          : const EdgeInsets.symmetric(vertical: 6),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 1.0),
        duration: const Duration(milliseconds: 300),
        curve: curve,
        builder: (context, scale, child) {
          return Transform.scale(
            scale: scale,
            child: _GlassInsightCard(
              insight: insight,
              onTap: insight.onTap,
              compact: compact,
            ),
          );
        },
      ),
    );
  }
}

class _GlassInsightCard extends ConsumerWidget {
  const _GlassInsightCard({
    required this.insight,
    required this.onTap,
    this.compact = false,
  });

  final _DashboardInsight insight;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStressed = ref.watch(userContextProvider
        .select((UserContext c) => c.stressLevel == UserStressLevel.high));
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color contentColor = isDark ? Colors.white : Colors.black;

    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showQuickPreview(context, insight),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: insight.gradient.first
                  .withValues(alpha: isDark ? 0.15 : 0.08),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: LiquidGlassContainer(
          borderRadius: 32,
          opacity:
              isDark ? (isStressed ? 0.12 : 0.08) : (isStressed ? 0.18 : 0.12),
          color: insight.gradient.first,
          child: Stack(
            children: [
              // Decorative inner glow
              Positioned(
                top: -20,
                right: -20,
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        contentColor.withValues(alpha: 0.1),
                        contentColor.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              if (insight.backgroundEmoji != null)
                Positioned(
                  right: 12,
                  bottom: -10,
                  child: Text(
                    insight.backgroundEmoji!,
                    style: TextStyle(
                      fontSize: compact ? 80 : 110,
                      color: contentColor.withValues(alpha: 0.06),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DashboardTag(label: insight.tag, icon: insight.icon),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          insight.title,
                          style: GoogleFonts.plusJakartaSans(
                            color: contentColor.withValues(alpha: 0.95),
                            fontSize: compact ? 22 : 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.0,
                            height: 1.1,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            insight.subtitle,
                            style: GoogleFonts.plusJakartaSans(
                              color: contentColor.withValues(alpha: 0.5),
                              fontSize: compact ? 12 : 14,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: contentColor.withValues(alpha: 0.3),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQuickPreview(BuildContext context, _DashboardInsight insight) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                insight.title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                insight.subtitle,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  if (insight.onTap != null)
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        insight.onTap?.call();
                      },
                      child: const Text('View details'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
