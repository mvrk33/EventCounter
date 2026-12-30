import 'dart:ui' show Brightness, Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets/fluent_picture.dart';
import '../care/providers/care_provider.dart';
import '../events/models/event_model.dart';
import '../events/utils/calm.dart';
import '../folders/providers/folder_summaries_provider.dart';
import '../special/day_facts.dart' show GreatDay;
import 'look_board.dart';
import 'look_views.dart';
import 'main_days.dart';
import 'views/quiet_views.dart';
import 'views/scene_art.dart';
import 'views/scenery.dart';

/// Reads the pictures that the main screen begins with, so that it does not
/// come without them. What is below is read as it is scrolled to.
Future<void> loadFirstPictures(
    ProviderContainer container, double pixelRatio) async {
  final LookData data = container.read(boardDataProvider);
  final List<EventModel> listed = <EventModel>[
    for (final WeekDay day in data.week) ...day.events.take(1),
    for (final EventGroup group in data.groups) ...group.events.take(8),
  ];
  await loadFluent(<(String, double)>[
    for (final String name in tabPictures.values) (name, 34),
    // The next one can be swiped to at once.
    for (final EventModel event in data.large.take(2))
      // The names are the same by day and by night, but for the moon.
      for (final Brightness brightness in Brightness.values)
        ...switch (SceneArt.of(event, brightness)) {
          final SceneArt art => <(String, double)>[
              // Of the looks without a scenery, and of the one with it.
              (art.pictures.large, 140),
              (art.pictures.small1, 44),
              (art.pictures.small2, 40),
              if (art.hasMedal) (SceneArt.medal, 46),
              for (final SceneryPicture picture
                  in Scenery(art, const Size(390, 248), isOnGround: true)
                      .pictures)
                (picture.name, picture.place.width),
            ],
        },
    for (final String emoji in <String>[
      for (final FolderSummary folder in data.folders.take(6))
        folder.folder.emoji,
      for (final DatedCare item in data.due.take(4)) item.task.emoji,
      for (final EventModel event in listed.take(16)) shownEmoji(event),
    ])
      if (fluentNameOf(emoji) case final String name) (name, 34),
    for (final GreatDay day in data.great) (day.picture, 30),
    if (data.groups.isEmpty)
      for (final String name in moreEventsPictures) (name, 44),
  ], pixelRatio)
      // Better late than a start that waits.
      .timeout(const Duration(milliseconds: 400), onTimeout: () {});
}
