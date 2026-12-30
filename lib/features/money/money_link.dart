/// What Spendlight, a money planner by the same developer, shares with this app
/// on the same phone. Nothing of it is saved or synced here.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../shared/utils/date_helpers.dart';
import '../events/models/event_model.dart';

enum MoneyKind {
  bill('🧾', 0xFF2E7D6B),
  loan('🏦', 0xFF3F5F9E),
  goal('🎯', 0xFFB7791F);

  const MoneyKind(this.emoji, this.color);
  final String emoji;
  final int color;
}

/// A day on which money matters.
@immutable
class MoneyDate {
  const MoneyDate({
    required this.id,
    required this.kind,
    required this.name,
    required this.day,
    this.amount,
  });

  final String id;
  final MoneyKind kind;
  final String name;
  final DateTime day;

  /// As Spendlight writes it, if the user shares amounts.
  final String? amount;

  String get title => <String>[
        kind == MoneyKind.loan ? '$name ends' : name,
        if (amount != null) amount!,
      ].join(', ');
}

/// The budget made for an event.
@immutable
class MoneyBudget {
  const MoneyBudget({
    required this.id,
    required this.eventId,
    this.name,
    this.planned,
    this.spent,
    this.part,
  });

  final String id;

  /// See [moneyIdOf].
  final String eventId;
  final String? name;
  final String? planned;
  final String? spent;

  /// How much of it is spent. More than 1 if it was too little.
  final double? part;

  /// "₹18,000 of ₹50,000 spent", or null without amounts.
  String? get text => switch ((spent, planned)) {
        (final String spent, final String planned) => '$spent of $planned spent',
        (final String spent, null) => '$spent spent',
        _ => null,
      };
}

/// What is saved for an event, such as a gift.
@immutable
class MoneyGoal {
  const MoneyGoal({
    required this.id,
    required this.eventId,
    this.name,
    this.planned,
    this.saved,
    this.now,
    this.part,
    this.isDone = false,
  });

  final String id;

  /// See [moneyIdOf].
  final String eventId;
  final String? name;
  final String? planned;
  final String? saved;

  /// What is still to be put aside this month.
  final String? now;

  /// How much of it is saved.
  final double? part;
  final bool isDone;

  /// "₹500 of ₹3,000 saved", or null without amounts.
  String? get text => switch ((saved, planned)) {
        (final String saved, final String planned) => '$saved of $planned saved',
        _ => null,
      };
}

@immutable
class MoneyState {
  const MoneyState({
    this.isThere = false,
    this.shares = false,
    this.dates = const <MoneyDate>[],
    this.budgets = const <MoneyBudget>[],
    this.goals = const <MoneyGoal>[],
  });

  /// Reads what the phone gives, without what cannot be understood.
  factory MoneyState.fromPhone(Map<Object?, Object?>? answer) {
    if (answer == null) return const MoneyState();
    final bool shares = answer['shares'] == true;
    dynamic all;
    try {
      all = shares ? jsonDecode(answer['json'] as String? ?? '{}') : null;
    } on FormatException {
      all = null;
    }
    List<Map<String, dynamic>> rows(String name) => <Map<String, dynamic>>[
          if (all is Map && all[name] is List)
            ...(all[name] as List<dynamic>).whereType<Map<String, dynamic>>(),
        ];
    return MoneyState(
      isThere: true,
      shares: shares,
      dates: <MoneyDate>[
        for (final Map<String, dynamic> row in rows('dates'))
          if ((
            _text(row['id']),
            MoneyKind.values.asNameMap()[row['kind']],
            _text(row['name']),
            _day(row['day']),
          )
              case (
                final String id,
                final MoneyKind kind,
                final String name,
                final DateTime day,
              ))
            MoneyDate(
                id: id,
                kind: kind,
                name: name,
                day: day,
                amount: _text(row['amount'])),
      ],
      budgets: <MoneyBudget>[
        for (final Map<String, dynamic> row in rows('budgets'))
          if ((_text(row['id']), _text(row['eventId']))
              case (final String id, final String eventId))
            MoneyBudget(
              id: id,
              eventId: eventId,
              name: _text(row['name']),
              planned: _text(row['planned']),
              spent: _text(row['spent']),
              part: _part(row['part']),
            ),
      ],
      goals: <MoneyGoal>[
        for (final Map<String, dynamic> row in rows('goals'))
          if ((_text(row['id']), _text(row['eventId']))
              case (final String id, final String eventId))
            MoneyGoal(
              id: id,
              eventId: eventId,
              name: _text(row['name']),
              planned: _text(row['planned']),
              saved: _text(row['saved']),
              now: _text(row['now']),
              part: _part(row['part']),
              isDone: row['done'] == true,
            ),
      ],
    );
  }

  /// Whether Spendlight is on this phone and new enough.
  final bool isThere;

  /// Whether the user has allowed it to share its dates.
  final bool shares;
  final List<MoneyDate> dates;
  final List<MoneyBudget> budgets;
  final List<MoneyGoal> goals;

  MoneyGoal? goalOf(String eventId) =>
      goals.where((MoneyGoal g) => g.eventId == eventId).firstOrNull;

  MoneyBudget? budgetOf(String eventId) =>
      budgets.where((MoneyBudget b) => b.eventId == eventId).firstOrNull;

  static double? _part(dynamic value) =>
      value is num && value.isFinite && value >= 0 ? value.toDouble() : null;

  static String? _text(dynamic value) {
    if (value is! String || value.trim().isEmpty) return null;
    // By whole characters: half an emoji cannot be drawn.
    return String.fromCharCodes(value
        .trim()
        .runes
        .where((int rune) => rune < 0xD800 || rune > 0xDFFF)
        .take(200));
  }

  static DateTime? _day(dynamic value) {
    if (value is! String || !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(value)) {
      return null;
    }
    final DateTime? day = DateTime.tryParse(value);
    // "2027-02-31" would become another day.
    return day != null && _dayText(day) == value ? day : null;
  }
}

const String _mark = '#money:';

/// [date] as an event for the lists. It is never saved: [moneyIdIn] says what a
/// tap opens in Spendlight.
EventModel moneyEvent(MoneyDate date) => EventModel(
      id: '$_mark${date.id}',
      title: date.title,
      date: date.day,
      category: 'Finance',
      color: date.kind.color,
      emoji: date.kind.emoji,
      notes: '',
      mode: EventMode.countdown,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      createdAt: date.day,
      updatedAt: date.day,
    );

/// The ID in Spendlight if [eventId] is that of a [moneyEvent].
String? moneyIdIn(String eventId) =>
    eventId.startsWith(_mark) ? eventId.substring(_mark.length) : null;

/// By which Spendlight knows [event]. One that repeats has a budget of its own
/// every time. Only the year or month of it is named, so that a festival whose
/// day is corrected keeps its budget. [on] is the day of another time than the
/// next one.
String moneyIdOf(EventModel event, {DateTime? on}) {
  final String day = _dayText(on ?? moneyDayOf(event));
  return switch (event.recurrence) {
    EventRecurrence.once => event.id,
    EventRecurrence.yearly => '${event.id}@${day.substring(0, 4)}',
    EventRecurrence.monthly => '${event.id}@${day.substring(0, 7)}',
    EventRecurrence.weekly => '${event.id}@$day',
  };
}

/// The day to plan money for: the next time.
DateTime moneyDayOf(EventModel event) =>
    event.occurrenceOnOrAfter(DateHelpers.normalizeDay(DateTime.now()));

String _dayText(DateTime day) =>
    '${'${day.year}'.padLeft(4, '0')}-${'${day.month}'.padLeft(2, '0')}-'
    '${'${day.day}'.padLeft(2, '0')}';

final RegExp _wedding =
    RegExp(r'\b(wedding|marriage|engagement|reception)\b', caseSensitive: false);
final RegExp _festival = RegExp(
    r'\b(diwali|deepavali|holi|eid|christmas|pongal|sankranti|ugadi|onam|'
    r'navratri|dussehra|dasara|durga puja|rakhi|raksha bandhan|ganesh|'
    r'new year|easter|festival)\b',
    caseSensitive: false);
final RegExp _party = RegExp(r'\bparty\b', caseSensitive: false);

/// What Spendlight calls such an event.
String occasionKindOf(EventModel event) {
  if (_wedding.hasMatch(event.title) &&
      !event.title.toLowerCase().contains('anniversary')) {
    return 'wedding';
  }
  if (_festival.hasMatch(event.title)) return 'festival';
  if (event.category == 'Travel') return 'trip';
  if (_party.hasMatch(event.title) ||
      event.category == 'Birthday' ||
      event.category == 'Anniversary') {
    return 'party';
  }
  return 'other';
}

/// The app's end of SpendlightLink.kt. Android only.
class MoneyLink {
  const MoneyLink();

  static const MethodChannel _channel = MethodChannel('event_counter/app');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<MoneyState> read() async {
    if (!isSupported) return const MoneyState();
    try {
      return MoneyState.fromPhone(await _channel
          .invokeMethod<Map<Object?, Object?>>('readSpendlight'));
    } on Exception {
      return const MoneyState();
    }
  }

  /// Plans the money for [event]. Opens its budget if it has one.
  Future<bool> plan(EventModel event) => _ask(<String, String>{
        'what': 'occasion',
        'name': event.title,
        'day': _dayText(moneyDayOf(event)),
        'kind': occasionKindOf(event),
        'eventId': moneyIdOf(event),
      });

  /// Starts to save for a gift for [event].
  Future<bool> saveForGift(EventModel event) => _ask(<String, String>{
        'what': 'goal',
        'name': 'Gift: ${event.title}',
        'day': _dayText(moneyDayOf(event)),
        'eventId': moneyIdOf(event),
      });

  /// Where Spendlight is told what this app may show.
  Future<bool> openSharing() => open('sharing');

  /// Notes what [name] has cost. For an [event] it counts in its budget.
  Future<bool> addExpense(String name, {EventModel? event}) =>
      _ask(<String, String>{
        'what': 'expense',
        'name': name,
        if (event != null) 'eventId': moneyIdOf(event),
      });

  Future<bool> open(String id) =>
      _ask(<String, String>{'what': 'open', 'id': id});

  /// Opens Spendlight as its icon does.
  Future<bool> start() => _ask(const <String, String>{});

  Future<bool> _ask(Map<String, String> wish) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('askSpendlight', wish) ?? false;
    } on Exception {
      return false;
    }
  }
}
