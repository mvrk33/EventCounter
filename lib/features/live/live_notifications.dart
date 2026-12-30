import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'live_cards.dart';

final Provider<LiveNotifications> liveNotificationsProvider =
    Provider<LiveNotifications>((Ref ref) => LiveNotifications());

/// The app's end of the live notifications, which Android shows, changes and ends
/// without the app: see LiveReceiver.kt. Except on Android, nothing here does
/// anything.
class LiveNotifications {
  static const MethodChannel _channel = MethodChannel('event_counter/app');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// What was ticked and not confirmed yet, oldest first. Null if reading failed.
  Future<List<LiveTick>?> readInbox() async {
    final List<Object?>? lines = await _call<List<Object?>>('readLiveInbox');
    if (lines == null) return null;
    return <LiveTick>[
      for (final Object? line in lines)
        LiveTick._(jsonDecode(line! as String) as Map<String, dynamic>),
    ];
  }

  /// Removes [ticks] from the inbox once they are saved, and no others.
  Future<bool> confirm(List<LiveTick> ticks) async {
    if (ticks.isEmpty) return true;
    if (!isSupported) return false;
    try {
      await _channel.invokeMethod<void>('confirmLiveInbox',
          <String>[for (final LiveTick tick in ticks) tick.id]);
      return true;
    } on Exception catch (e) {
      debugPrint('confirmLiveInbox failed: $e');
      return false;
    }
  }

  /// Replaces all cards, and the ordinary notifications. What is shown changes with
  /// them, or ends with its card. Null if it failed, as for [start] and [end].
  Future<LiveDays?> send(List<LiveCard> cards, List<LiveKeep> keeps) => _change(
      'setLiveCards',
      jsonEncode(<String, dynamic>{
        'cards': <Map<String, dynamic>>[
          for (final LiveCard card in cards) card.toJson(),
        ],
        'keeps': <Map<String, dynamic>>[
          for (final LiveKeep keep in keeps) keep.toJson(),
        ],
      }));

  /// Shows the card of an event that is today. It must have been sent.
  Future<LiveDays?> start(String eventId) => _change('startLive', eventId);

  Future<LiveDays?> end(String eventId) => _change('endLive', eventId);

  /// Whether the user has switched off that Android shows these at the top of the
  /// screen. False before Android 16, which cannot do that.
  Future<bool> isPromotionOff() async =>
      await _call<bool>('isLivePromotionOff') ?? false;

  Future<void> openPromotionSettings() =>
      _call<bool>('openLivePromotionSettings');

  Future<LiveDays?> _change(String method, String argument) async {
    final Map<Object?, Object?>? answer =
        await _call<Map<Object?, Object?>>(method, argument);
    Set<String> ids(String key) => <String>{
          for (final Object? id in answer![key]! as List<Object?>) id! as String,
        };
    return answer == null
        ? null
        : LiveDays(running: ids('running'), ended: ids('ended'));
  }

  Future<T?> _call<T>(String method, [Object? argument]) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<T>(method, argument);
    } on Exception catch (e) {
      debugPrint('$method failed: $e');
      return null;
    }
  }
}

/// The events with a live notification today, by ID.
@immutable
class LiveDays {
  const LiveDays({
    this.running = const <String>{},
    this.ended = const <String>{},
  });

  final Set<String> running;

  /// These do not come back by themselves today.
  final Set<String> ended;

  @override
  bool operator ==(Object other) =>
      other is LiveDays &&
      setEquals(other.running, running) &&
      setEquals(other.ended, ended);

  @override
  int get hashCode => Object.hash(
      Object.hashAllUnordered(running), Object.hashAllUnordered(ended));
}

/// One press of "Done" in a live notification.
@immutable
class LiveTick {
  const LiveTick({
    required this.id,
    required this.eventId,
    required this.item,
    required this.at,
  });

  LiveTick._(Map<String, dynamic> json)
      : id = json['id'] as String,
        eventId = json['event'] as String,
        item = json['item'] as String,
        at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);

  final String id;
  final String eventId;

  /// The text of the item, by which items are told apart.
  final String item;
  final DateTime at;
}
