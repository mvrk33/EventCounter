import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'classic_app.dart' show contrast;

void main() {
  const Map<Scene, String> titleOf = <Scene, String>{
    Scene.balloon: 'Something', Scene.birthday: 'Birthday', //
    Scene.flight: 'Flight', Scene.beach: 'Beach', Scene.love: 'Wedding',
    Scene.home: 'Home', Scene.nature: 'Dentist', Scene.school: 'Exam',
    Scene.work: 'Office', Scene.concert: 'Concert', Scene.food: 'Dinner',
    Scene.sport: 'Marathon', Scene.money: 'Rent', Scene.dog: 'Dog',
    Scene.cat: 'Cat', Scene.winter: 'Christmas', Scene.road: 'New car',
    Scene.fireworks: 'New year', Scene.memorial: 'Dad died',
    Scene.hard: 'Surgery', Scene.romance: 'Our first date',
  };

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
      // No wedding couple where there was no wedding.
      for (final String title in <String>[
        'Our first date', 'First kiss', 'The day we met', 'Marriage proposal',
        'Our engagement', "Valentine's Day", 'First met Arjun', //
      ])
        (event(title, emoji: '💍', category: 'Anniversary'), Scene.romance),
      (event('Us two', emoji: '❤️', category: 'Anniversary'), Scene.romance),
      (event('Us two', category: 'Anniversary'), Scene.love),
      (event('Engaged and married', emoji: '💍'), Scene.romance),
      (event('Project proposal'), Scene.work),
      (event('Business proposal'), Scene.balloon),
      (event('Dentist'), Scene.nature),
      (event('Something', category: 'Education'), Scene.school),
      (event('Something nice'), Scene.balloon),
    ]) {
      expect(Scene.of(event), scene, reason: event.title);
    }
  });

  test('every scene has four pictures that there are, day and night', () {
    for (final Scene scene in Scene.values) {
      for (final Brightness brightness in Brightness.values) {
        for (final String emoji in <String>[
          '', // Has none.
          ...scene.own.characters,
          if (scene == Scene.balloon) ...<String>['🗓️', '✨', '⭐', '🌙', '🔔'],
        ]) {
          final SceneArt art = emoji.isEmpty
              ? SceneArt.empty(brightness, scene: scene)
              : SceneArt.of(
                  event(titleOf[scene]!, emoji: emoji), brightness);
          final ScenePictures shown = art.pictures;
          expect(art.scene, scene, reason: emoji);
          final Set<String> names = <String>{
            shown.large, shown.small1, shown.small2, shown.small3, //
          };
          expect(names, hasLength(4), reason: '$scene $brightness $names');
          for (final String name in names) {
            expect(File('assets/fluent/$name.webp').existsSync(), isTrue,
                reason: '$scene: $name');
          }
          if (emoji.isNotEmpty) expect(shown.large, fluentNameOf(emoji));
          if (emoji != '🌙') {
            expect(names, isNot(contains(art.night ? 'sun' : 'crescent_moon')));
          }
        }
      }
    }
  });

  test('the own emoji is the large picture only if it says the same', () {
    String large(String title, String emoji) =>
        SceneArt.of(event(title, emoji: emoji), Brightness.light)
            .pictures
            .large;
    expect(large('Dentist', '🦷'), 'tooth');
    expect(large('Diwali', '🪔'), 'diya_lamp');
    expect(large('Eid', '🌙'), 'crescent_moon');
    expect(large('Something nice', '🔔'), 'bell');
    expect(large('Our first date', '💕'), 'two_hearts');
    expect(large('Our wedding', '💕'), 'bouquet');
    expect(large("Bruno's birthday", '🐶'), 'birthday_cake');
    // Without a picture of its own.
    expect(large('Something nice', '🦄'), 'spiral_calendar');
  });

  test('white words can be read on the card of every scene', () {
    for (final Scene scene in Scene.values) {
      for (final Brightness brightness in Brightness.values) {
        expect(
            contrast(SceneArt.empty(brightness, scene: scene).cardColour,
                Colors.white),
            greaterThanOrEqualTo(4.5),
            reason: '$scene');
      }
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
