import 'package:daymark/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('unreadable check-ins do not become today', () {
    final HabitModel h = HabitModel.fromMap(<String, dynamic>{
      'id': 'h',
      'checkIns': <String>['2026-01-01T00:00:00.000', '1/2/2026'],
    });
    expect(h.checkIns, <DateTime>[DateTime(2026, 1, 1)]);
  });
}
