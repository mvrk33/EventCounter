import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:flutter_test/flutter_test.dart';

import 'classic_app.dart' show contrast;

void main() {
  EventModel event(String title, {String emoji = '⭐', String category = ''}) =>
      EventModel.fromMap(<String, dynamic>{
        'id': title,
        'title': title,
        'emoji': emoji,
        'category': category,
        'date': DateTime(2026).toIso8601String(),
      });

  test('the title says more about the picture than emoji and category', () {
    for (final (EventModel event, Scene scene) in <(EventModel, Scene)>[
      (event("Bruno's birthday", emoji: '🐶', category: 'Pet'), Scene.birthday),
      (event('Aunt Leela', emoji: '🎂'), Scene.birthday),
      (event('Flight to Paris'), Scene.flight),
      (event('Our wedding', category: 'Travel'), Scene.love),
      (event('Dentist'), Scene.nature),
      (event('Something', category: 'Education'), Scene.school),
      (event('Something nice'), Scene.balloon),
    ]) {
      expect(Scene.of(event), scene, reason: event.title);
    }
  });

  test('the words on every picture are easy to read', () {
    for (final Scene scene in Scene.values) {
      for (int seed = 0; seed < 12; seed++) {
        for (final bool night in <bool>[false, true]) {
          final SceneColors colors = SceneColors.of(scene, seed, night: night);
          expect(contrast(colors.ink, colors.sky), greaterThanOrEqualTo(4.5),
              reason: '$scene $night');
          expect(
              contrast(colors.onDeep, colors.deep), greaterThanOrEqualTo(4.5),
              reason: '$scene $night');
        }
      }
    }
  });
}
