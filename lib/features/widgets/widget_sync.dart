import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/hive_boxes.dart';
import '../../core/pin_security_service.dart';
import '../../shared/utils/date_helpers.dart';
import '../../shared/widgets/fluent_picture.dart' show fluentNameOf;
import '../care/providers/care_provider.dart';
import '../events/models/event_model.dart';
import '../events/providers/events_provider.dart';
import '../events/providers/filtered_events_provider.dart';
import '../folders/providers/folders_provider.dart';
import '../habits/models/habit_model.dart';
import '../habits/providers/habits_provider.dart';
import '../looks/colour_scheme.dart';
import '../looks/look.dart';
import '../looks/look_board.dart';
import '../looks/look_colours.dart';
import '../looks/look_views.dart' show LookStyle, readableOn;
import '../notifications/inbox_sync.dart';
import '../special/day_facts.dart' show dayFactsProvider, factChoiceProvider;
import 'coming_rows.dart';
import 'home_screen.dart';
import 'widget_card.dart';
import 'widget_choices.dart';
import 'widget_kind.dart';
import 'widget_kinds.dart';

/// Keeps the widgets up to date, and takes over what was done in the
/// widgets. To be read once when the app starts.
final Provider<WidgetSync> widgetSyncProvider =
    Provider<WidgetSync>((Ref ref) {
  final WidgetSync sync = WidgetSync(ref);
  ref.onDispose(sync.dispose);
  if (!ref.read(homeScreenProvider).isSupported) return sync;

  ref.listen(habitsProvider, (_, __) => sync.runSoon());
  ref.listen(eventsProvider, (_, __) => sync.runSoon());
  ref.listen(remindersAheadProvider, (_, __) => sync.runSoon());
  ref.listen(countInProvider, (_, __) => sync.runSoon());
  ref.listen(countInOfProvider, (_, __) => sync.runSoon());
  ref.listen(todayProvider, (_, __) => sync.runSoon());
  // For the kinds in widget_kinds.dart.
  ref.listen(foldersProvider, (_, __) => sync.runSoon());
  ref.listen(dayFactsProvider, (_, __) => sync.runSoon());
  ref.listen(factChoiceProvider, (_, __) => sync.runSoon());
  ref.listen(careProvider, (_, __) => sync.runSoon());
  void onLook(Object? _, Object? __) {
    sync.runSoon();
    // The cards of the events have its colours as well.
    ref.read(eventsProvider.notifier).refreshOutsideViews();
  }

  ref.listen(lookProvider, onLook);
  ref.listen(lookColoursProvider, onLook);
  final Listenable? lockChanges =
      ref.read(pinSecurityServiceProvider).appLockChanges;
  lockChanges?.addListener(sync.runSoon);
  ref.onDispose(() => lockChanges?.removeListener(sync.runSoon));
  final AppLifecycleListener listener =
      AppLifecycleListener(onResume: sync.run, onInactive: sync.hurry);
  ref.onDispose(listener.dispose);
  sync.run();
  return sync;
});

class WidgetSync extends InboxSync<WidgetEntry> {
  WidgetSync(this._ref);

  final Ref _ref;
  late final SavedIds _savedEvents = SavedIds('widget_events_saved');

  HomeScreen get _homeScreen => _ref.read(homeScreenProvider);

  @override
  Future<List<WidgetEntry>?> readInbox() => _homeScreen.readInbox();

  @override
  Future<bool> save(WidgetEntry entry) async {
    switch (entry) {
      case NewEvent(:final String id, :final EventModel event):
        // It may have been deleted since, if confirming it failed.
        if (_savedEvents.contains(id)) return true;
        await _ref.read(eventsProvider.notifier).takeOver(event);
        await Hive.box<EventModel>(HiveBoxes.events).flush();
        await _savedEvents.add(id);
      case final HabitTick tick:
        await _ref.read(habitsProvider.notifier).takeOver(tick.habitId, tick.on);
        await Hive.box<HabitModel>(HiveBoxes.habits).flush();
    }
    return true;
  }

  @override
  Future<bool> confirm(List<WidgetEntry> entries) =>
      _homeScreen.confirm(entries);

  @override
  Future<bool> sendPlan() async {
    final List<PlacedWidget>? placed = await _homeScreen.placedWidgets();
    if (placed == null || isDisposed) return false;
    final DateTime today = DateHelpers.normalizeDay(DateTime.now());
    final bool isAppLocked =
        _ref.read(pinSecurityServiceProvider).isAppLockEnabled;
    final LookColours colours = _ref.read(lookColoursProvider);
    final LookStyle style =
        styleWith(_ref.read(lookViewsProvider).style(Brightness.light), colours);
    final List<EventModel> events =
        Hive.box<EventModel>(HiveBoxes.events).values.toList();
    WidgetInput input(List<PlacedWidget> own) => WidgetInput(
          today: today,
          isLocked: isAppLocked,
          scheme: switch (colours.accent) {
            null => null,
            final Tint tint => ColourScheme.of(tint.hue, tint.strength),
          },
          events: events,
          placed: own,
          read: _ref.read,
        );
    final Set<WidgetChoiceList> choices = <WidgetChoiceList>{
      for (final WidgetKind kind in widgetKinds)
        if (kind.choices case final WidgetChoiceList list when kind.isReady)
          list,
    };
    final Map<String, dynamic> plan = widgetPlan(
      // From the box, as the provider follows a moment later.
      habits: HabitsNotifier.sorted(Hive.box<HabitModel>(HiveBoxes.habits)),
      today: today,
      isAppLocked: isAppLocked,
      accent: rgbOf(
          readableOn(const Color(0xFFFFFFFF), style.accent, contrast: 4.5)),
      tint: colours.accent,
      events: events,
      reminders: _ref.read(remindersAheadProvider),
      countIn: _ref.read(countInProvider),
      countInOf: _ref.read(countInOfProvider),
    );
    return _homeScreen.sendPlan(<String, dynamic>{
      ...plan,
      'boards': <String, Object?>{
        ...widgetBoards(widgetKinds, placed: placed, input: input),
        // Needed before there is a widget.
        if (choices.isNotEmpty)
          'choices': widgetChoices(input(const <PlacedWidget>[]), choices),
      },
    });
  }
}

/// What Android keeps for the widgets: the habits with the days around [today],
/// what is coming up, and the colours. With [isAppLocked], nothing says what the habits are.
Map<String, dynamic> widgetPlan({
  required List<HabitModel> habits,
  required DateTime today,
  required bool isAppLocked,
  required int accent,
  required Tint? tint,
  Iterable<EventModel> events = const <EventModel>[],
  Iterable<EventModel> reminders = const <EventModel>[],
  CountIn countIn = CountIn.days,
  Map<String, CountIn> countInOf = const <String, CountIn>{},
}) {
  final ColourScheme? scheme =
      tint == null ? null : ColourScheme.of(tint.hue, tint.strength);
  // In another time zone it can be the day before or after.
  final List<DateTime> days = <DateTime>[
    for (int by = -2; by <= 1; by++)
      DateTime(today.year, today.month, today.day + by),
  ];
  String key(DateTime day) => day.toIso8601String().substring(0, 10);
  Map<String, dynamic> row(HabitModel habit) {
    final Color colour = scheme?.colourOf(habit.color) ?? Color(habit.color);
    return <String, dynamic>{
      'id': habit.id,
      if (!isAppLocked) ...<String, dynamic>{
        'title': habit.title,
        'emoji': habit.emoji,
        'picture': fluentNameOf(habit.emoji) ?? '',
        'color': rgbOf(
            readableOn(const Color(0xFFFFFFFF), colour, contrast: 4.5)),
      },
      'done': <String>[
        for (final DateTime day in days)
          if (habit.isCheckedOn(day)) key(day),
      ],
      // Later actions have to come after these, whatever the clock says.
      'log': <String, int>{
        for (final DateTime day in days)
          if (habit.dayLog[key(day)] case final int time) key(day): time.abs(),
      },
    };
  }

  return <String, dynamic>{
    'hidden': isAppLocked,
    'accent': accent,
    if (tint != null) ...<String, dynamic>{
      'hue': tint.hue,
      'strength': tint.strength,
    },
    'habits': <Map<String, dynamic>>[for (final HabitModel h in habits) row(h)],
    'unit': widgetUnitOf(countIn),
    'rows': comingRows(
        events: events,
        reminders: reminders,
        today: today,
        scheme: scheme,
        hideNames: isAppLocked,
        countInOf: countInOf),
  };
}
