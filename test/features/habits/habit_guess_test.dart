import 'package:event_counter/features/habits/habit_guess.dart';
import 'package:event_counter/features/habits/widgets/habit_form.dart';
import 'package:event_counter/features/looks/colour_scheme.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? of(String name) => guessHabitLook(name)?.emoji;

  test('a habit gets its picture from a word in its name', () {
    for (final (String name, String emoji) in const <(String, String)>[
      ('Read 20 pages', '📚'),
      ('Morning yoga', '🧘'),
      ('Morning walk', '👟'),
      ('Drink water', '💧'),
      ('GYM!', '🏋️'),
      ('Lift weights', '🏋️'),
      ('Check my weight', '📈'),
      ('No sugar', '🍬'),
      ('Quit smoking', '🚭'),
      ('10k steps', '👟'),
      ('Call mum', '📞'),
      ("Mum’s medicine", '💊'),
      ("Time for mum's garden", '🌱'),
      ('Dinner with dad', '🍽️'),
      ("Hug mom's kids", '❤️'),
      ('Go to bed early', '😴'),
      ('Make the bed', '🛏️'),
      ('Get up early', '⏰'),
      ('Table tennis', '🏓'),
      ('Green tea', '🍵'),
      ('Check blood sugar', '🩺'),
      ('Brush teeth', '🪥'),
    ]) {
      expect(of(name), emoji, reason: name);
    }
  });

  test('also in Hindi and Indian English, in Latin letters', () {
    for (final (String name, String emoji) in const <(String, String)>[
      ('Paani peena', '💧'),
      ('Kitab padhna', '📚'),
      ('Subah ki sair', '👟'),
      ('Kasrat', '🏋️'),
      ('Dhyan', '🧘'),
      ('Surya namaskar', '🧘'),
      ('Pooja', '🛕'),
      ('Namaz', '🕌'),
      ('Dawai lena', '💊'),
      ('Jaldi uthna', '⏰'),
      ('Jaldi sona', '😴'),
      ('Bachat', '💰'),
      ('Doodh', '🥛'),
      ('Maa ko phone', '📞'),
      ('Ghar ki safai', '🧹'),
      ('Riyaz', '🎤'),
      ('Paudhon ko paani', '🌱'),
    ]) {
      expect(of(name), emoji, reason: name);
    }
  });

  test('a thing says more than what is done with it', () {
    expect(of('Walk the dog'), '🐶');
    expect(of('Water the plants'), '🌱');
    expect(of('Learn guitar'), '🎸');
    expect(of('Wake up and pray'), '🙏');
  });

  test('only whole words count', () {
    for (final String name in <String>[
      'Bread', 'Runway', 'Scatter', 'Steam', 'Gymkhana', 'Grunt', 'Eaten', //
      '', '   ', '123', '🌵', 'Abc',
    ]) {
      expect(guessHabitLook(name), isNull, reason: name);
    }
  });

  test('every ready habit is known, and each has another picture', () {
    final Set<String?> pictures = ReadyHabits.names.map(of).toSet();
    expect(pictures, isNot(contains(null)));
    expect(pictures, hasLength(ReadyHabits.names.length));
  });

  test('every look has a picture of the app and a colour of the forms', () {
    for (final HabitLook look in <HabitLook>[usualHabitLook, ...knownLooks]) {
      expect(fluentNameOf(look.emoji), isNotNull, reason: look.emoji);
      expect(lookColors, contains(look.color));
    }
  });
}
