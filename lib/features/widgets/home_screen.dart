import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../events/models/event_model.dart';
import '../habits/models/habit_model.dart';
import 'widget_kind.dart' show PlacedWidget;

final Provider<HomeScreen> homeScreenProvider =
    Provider<HomeScreen>((Ref ref) => HomeScreen());

/// Whether the home screen lets apps add widgets.
final AutoDisposeFutureProvider<bool> canAddWidgetsProvider =
    FutureProvider.autoDispose<bool>(
        (Ref ref) => ref.watch(homeScreenProvider).canAdd());

/// The app's end of the widgets for habits and new events, which work without the
/// app: see WidgetReceiver.kt. What was done in them waits in an inbox. Except on
/// Android, nothing here does anything.
class HomeScreen {
  static const MethodChannel _channel = MethodChannel('event_counter/app');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Not confirmed yet, oldest first. Null if reading failed.
  Future<List<WidgetEntry>?> readInbox() async {
    try {
      final List<Object?>? lines =
          await _channel.invokeMethod<List<Object?>>('readWidgetInbox');
      return <WidgetEntry>[
        for (final Object? line in lines!)
          WidgetEntry.fromJson(
              jsonDecode(line! as String) as Map<String, dynamic>),
      ];
    } on Exception catch (e) {
      debugPrint('readWidgetInbox failed: $e');
      return null;
    }
  }

  Future<bool> confirm(List<WidgetEntry> entries) async =>
      entries.isEmpty ||
      await _send('confirmWidgetInbox',
          <String>[for (final WidgetEntry entry in entries) entry.id]);

  /// The widgets of the kinds in widget_kinds.dart that are on the home screen.
  /// Null if Android could not tell.
  Future<List<PlacedWidget>?> placedWidgets() async {
    try {
      final List<Object?> all =
          await _channel.invokeMethod<List<Object?>>('placedWidgets') ??
              const <Object?>[];
      return <PlacedWidget>[
        for (final Object? one in all)
          if (one case {'kind': final String kind, 'choice': final List<Object?> choice})
            (kind: kind, choice: <String>[...choice.whereType<String>()]),
      ];
    } on Exception catch (e) {
      debugPrint('placedWidgets failed: $e');
      return null;
    }
  }

  Future<bool> canAdd() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('canPinWidgets') ?? false;
    } on Exception catch (e) {
      debugPrint('canPinWidgets failed: $e');
      return false;
    }
  }

  /// Lets Android ask where to put a widget of this [kind]. Returns whether it
  /// does.
  Future<bool> add(String kind) async {
    try {
      return await _channel.invokeMethod<bool>('pinWidget', kind) ?? false;
    } on Exception catch (e) {
      debugPrint('pinWidget failed: $e');
      return false;
    }
  }

  /// Replaces what the widgets show.
  Future<bool> sendPlan(Map<String, dynamic> plan) =>
      _send('setWidgetPlan', jsonEncode(plan));

  Future<bool> _send(String method, Object arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
      return true;
    } on Exception catch (e) {
      debugPrint('$method failed: $e');
      return false;
    }
  }
}

/// Something that was done in a widget.
sealed class WidgetEntry {
  const WidgetEntry(this.id);

  factory WidgetEntry.fromJson(Map<String, dynamic> json) {
    final String id = json['id'] as String;
    return json['kind'] == 'event'
        ? NewEvent(
            id, EventModel.fromJson(json['event'] as Map<String, dynamic>))
        : HabitTick(
            id,
            habitId: json['habit'] as String,
            day: DateTime.parse(json['day'] as String),
            isDone: json['done'] as bool,
            at: json['at'] as int,
          );
  }

  final String id;
}

class NewEvent extends WidgetEntry {
  const NewEvent(super.id, this.event);

  final EventModel event;
}

/// A habit was ticked, or that was taken back.
class HabitTick extends WidgetEntry {
  const HabitTick(super.id,
      {required this.habitId,
      required this.day,
      required this.isDone,
      required this.at});

  final String habitId;

  /// The day the widget showed.
  final DateTime day;
  final bool isDone;

  /// In milliseconds since 1970.
  final int at;

  /// [habit] after this, or [habit] itself if it knows of it or of something
  /// later, here or on another phone. So it does no harm if it comes twice.
  HabitModel on(HabitModel habit) {
    final String key = day.toIso8601String().substring(0, 10);
    if ((habit.dayLog[key] ?? 0).abs() >= at) return habit;
    return habit.mergedWith(habit.copyWith(
      checkIns: <DateTime>[if (isDone) day],
      dayLog: <String, int>{key: isDone ? at : -at},
    ));
  }
}
