import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() {
  HabitModel habit(List<DateTime> days) =>
      HabitModel.fromMap(<String, dynamic>{'id': 'h'}).withCheckIns(days);

  test('a streak lasts through the next day and then ends', () {
    final HabitModel h = habit(<DateTime>[
      DateTime(2026, 3, 27),
      DateTime(2026, 3, 28, 22),
      DateTime(2026, 3, 29),
    ]);
    expect(h.longestStreak, 3);
    expect(h.currentStreakOn(DateTime(2026, 3, 29, 8)), 3);
    expect(h.currentStreakOn(DateTime(2026, 3, 30, 23)), 3);
    expect(h.currentStreakOn(DateTime(2026, 3, 31)), 0);
  });

  test('gaps and repeated days are not counted', () {
    final HabitModel h = habit(<DateTime>[
      DateTime(2026, 1, 9),
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 2),
      DateTime(2026, 1, 2, 12),
    ]);
    expect(h.checkIns.length, 3);
    expect(h.longestStreak, 2);
    expect(h.currentStreakOn(DateTime(2026, 1, 9)), 1);
    expect(habit(<DateTime>[]).currentStreakOn(DateTime(2026, 1, 9)), 0);
  });

  group('undoing', () {
    final DateTime now = DateTime.now();
    final DateTime day = DateTime(now.year, now.month, now.day);
    final HabitModel checked = habit(<DateTime>[day]);
    final HabitModel undone = checked.toggled(day);

    test('wins over the check-in it took back', () {
      expect(undone.checkIns, isEmpty);
      expect(undone.longestStreak, 0);
      expect(checked.mergedWith(undone).checkIns, isEmpty);
      expect(undone.mergedWith(checked), same(undone));
      expect(HabitModel.fromJson(undone.toJson()).mergedWith(checked).checkIns,
          isEmpty);
    });

    test('loses to a later check-in, also on another device', () async {
      final HabitModel again = undone.toggled(day);
      expect(undone.mergedWith(again).checkIns, <DateTime>[day]);

      await Future<void>.delayed(const Duration(milliseconds: 5));
      // This device has not heard of the undo.
      final HabitModel elsewhere = habit(<DateTime>[]).toggled(day);
      expect(elsewhere.mergedWith(undone).checkIns, <DateTime>[day]);
      expect(undone.mergedWith(elsewhere).checkIns, <DateTime>[day]);
    });

    test('gives the same result on both devices, also in a tie', () {
      final int time = undone.dayLog.values.single.abs();
      final HabitModel same = checked.copyWith(
          dayLog: <String, int>{undone.dayLog.keys.single: time});
      expect(undone.mergedWith(same).checkIns, <DateTime>[day]);
      expect(same.mergedWith(undone).checkIns, <DateTime>[day]);
    });

    test('settles with a device that has an older version', () {
      final Map<String, dynamic> json =
          checked.copyWith(updatedAt: DateTime(now.year + 1)).toJson()
            ..remove('dayLog');
      final HabitModel old = HabitModel.fromJson(json);
      final HabitModel merged = undone.mergedWith(old);
      expect(merged.checkIns, <DateTime>[day]);
      expect(merged.mergedWith(old), same(merged));
      // An older habit does not bring the check-in back.
      final HabitModel older = HabitModel.fromJson(
          <String, dynamic>{...json, 'updatedAt': '2020-01-01T00:00:00.000Z'});
      expect(undone.mergedWith(older).checkIns, isEmpty);
    });
  });

  test('a habit stored by an older version is known to lack the log', () {
    final DateTime day = DateTime.utc(2026, 3, 1);
    // Version 1.1.x wrote nine fields, without the log.
    final List<dynamic> fields = <dynamic>[
      'h', 'Read', 0xFF4CAF50, '📚', <DateTime>[day], 1, 1, day, day, //
    ];
    final HabitModel read = HabitModelAdapter().read(_StoredFields(<dynamic>[
      fields.length,
      for (final (int i, dynamic value) in fields.indexed) ...<dynamic>[i, value],
    ]));
    expect(read.checkIns, <DateTime>[DateTime(2026, 3, 1)]);
    expect(read.hasDayLog, isFalse);
  });

  test('unreadable check-ins do not become today', () {
    final HabitModel h = HabitModel.fromMap(<String, dynamic>{
      'id': 'h',
      'checkIns': <String>['2026-01-01T00:00:00.000', '1/2/2026'],
    });
    expect(h.checkIns, <DateTime>[DateTime(2026, 1, 1)]);
  });
}

class _StoredFields extends Fake implements BinaryReader {
  _StoredFields(this._values);

  final List<dynamic> _values;

  @override
  int readByte() => _values.removeAt(0) as int;

  @override
  dynamic read([int? typeId]) => _values.removeAt(0);
}
