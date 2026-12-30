import 'dart:ui' show Color;

import '../../../shared/widgets/fluent_picture.dart' show fluentNameOf;
import '../../care/providers/care_provider.dart';
import '../../events/models/event_model.dart';
import '../../folders/folder_index.dart';
import '../../folders/models/folder.dart';
import '../../folders/providers/folders_provider.dart';
import '../../looks/look_board.dart' show careIdIn, remindersAheadProvider;
import '../../looks/look_views.dart' show readableOn;
import '../widget_card.dart';
import '../widget_events.dart';
import '../widget_kind.dart';

const WidgetKind folderWidget = WidgetKind(
  name: 'folder',
  title: 'A folder',
  text: 'What comes next in it',
  picture: 'file_folder',
  color: 0xFFA92440,
  choices: WidgetChoiceList.folder,
  board: folderBoard,
);

/// More than the largest widget has room for, as some will be over soon.
const int _most = 40;

/// The chosen folders, and under "auto" the first one. That is missing if there is
/// no folder.
WidgetBoard folderBoard(WidgetInput input) {
  final List<Folder> folders = input.read(foldersProvider);
  return boardOfChoices(<String, WidgetBoard>{
    for (final Folder folder in folders)
      if (input.chosen.contains(folder.id))
        folder.id: folderEntry(folder, input),
    if (input.hasAutomatic && folders.isNotEmpty)
      'auto': folderEntry(folders.first, input),
  });
}

/// A folder with the events and reminders in it that are ahead.
Map<String, Object?> folderEntry(Folder folder, WidgetInput input,
    {int most = _most}) {
  final FolderIndex index = FolderIndex(input.read(foldersProvider));
  final Set<String> tasks = <String>{
    for (final DatedCare item in input.read(careOfFolderProvider(folder.id)))
      item.task.id,
  };
  final Color color = input.scheme?.colourOf(folder.color) ?? Color(folder.color);
  return <String, Object?>{
    'i': folder.id,
    if (!input.isLocked) ...<String, Object?>{
      't': folder.name,
      'c': rgbOf(readableOn(const Color(0xFFFFFFFF), color, contrast: 4.5)),
      'p': fluentNameOf(folder.emoji) ?? '',
    },
    'next': <Object?>[
      for (final EventModel event in comingEvents(<EventModel>[
        for (final EventModel event in input.events)
          if (index.folderOf(event)?.id == folder.id) event,
        for (final EventModel reminder in input.read(remindersAheadProvider))
          if (tasks.contains(careIdIn(reminder.id))) reminder,
      ], input.today)
          .take(most))
        widgetEvent(event, input, asRow: true),
    ],
  };
}
