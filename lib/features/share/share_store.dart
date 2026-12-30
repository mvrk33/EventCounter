import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/hive_boxes.dart';
import '../events/utils/milestones.dart';
import 'share_photo.dart';

/// What was chosen for shared cards. It is never uploaded by the app.
class ShareStore {
  const ShareStore({this.photos = const PhotoStore()});

  final PhotoStore photos;

  static const String _styleKey = 'share_style';
  static const String _storyKey = 'share_story';
  static const String _markKey = 'share_mark';
  static const String _wordsKey = 'share_words';

  /// Enough for all events that somebody shares, and never without an end.
  static const int _most = 200;

  Box<dynamic>? get _box => Hive.isBoxOpen(HiveBoxes.settings)
      ? Hive.box<dynamic>(HiveBoxes.settings)
      : null;

  String? get style => _box?.get(_styleKey) as String?;
  bool get isStory => _box?.get(_storyKey) == true;

  /// Whether the card says "Event Counter".
  bool get hasMark => _box?.get(_markKey) != false;

  Future<void> save(
      {required String style,
      required bool isStory,
      required bool hasMark}) async {
    await _box?.putAll(<String, dynamic>{
      _styleKey: style,
      _storyKey: isStory,
      _markKey: hasMark,
    });
  }

  /// The names are of other people. This file is also left out of the phone's own
  /// backup.
  Box<dynamic>? get _names => Hive.isBoxOpen(HiveBoxes.syncMeta)
      ? Hive.box<dynamic>(HiveBoxes.syncMeta)
      : null;

  Map<String, String> get _all => <String, String>{
        ...?(_names?.get(_wordsKey) as Map<dynamic, dynamic>?)
            ?.cast<String, String>(),
      };

  /// The place on a ticket has a key of its own beside the names.
  static String _placeKey(String id) => '$id#place';

  /// What the user has written for an event, or null.
  String? wordsOf(String eventId) => _all[savedEventId(eventId)];
  String? placeOf(String eventId) => _all[_placeKey(savedEventId(eventId))];

  /// Null to forget them.
  Future<void> setWords(String eventId, String? words) =>
      _set(savedEventId(eventId), words);
  Future<void> setPlace(String eventId, String? place) =>
      _set(_placeKey(savedEventId(eventId)), place);

  Future<void> _set(String key, String? text) async {
    final Map<String, String> all = _all..remove(key);
    if (text != null) all[key] = text;
    while (all.length > _most) {
      all.remove(all.keys.first);
    }
    await _names?.put(_wordsKey, all);
  }

  /// For when the event is deleted.
  Future<void> forget(String eventId) async {
    if (wordsOf(eventId) != null) await setWords(eventId, null);
    if (placeOf(eventId) != null) await setPlace(eventId, null);
    await photos.forget(savedEventId(eventId));
  }

  /// Forgets what was written for events that are not among [ids] any more,
  /// wherever they were deleted.
  Future<void> keepOnly(Set<String> ids) async {
    final Map<String, String> all = _all;
    final int before = all.length;
    all.removeWhere((String key, _) => !ids.contains(key.endsWith('#place')
        ? key.substring(0, key.length - '#place'.length)
        : key));
    if (all.length < before) await _names?.put(_wordsKey, all);
    await photos.keepOnly(ids);
  }

  /// For when the user has their data removed: names and photos are part of it.
  Future<void> clear() async {
    await _names?.delete(_wordsKey);
    await photos.clear();
  }
}

/// The last shared picture, in the temporary folder.
const String sharedPictureName = 'event_counter_share.png';

/// Deletes the last shared picture, also the copy of the plugin, once the other
/// app has had [after] to read it.
Future<void> deleteSharedPicture(
    {Duration after = const Duration(hours: 1)}) async {
  final Directory folder = await getTemporaryDirectory();
  final DateTime latest = DateTime.now().subtract(after);
  Future<void> delete(FileSystemEntity entry) async {
    if (entry is File && !(await entry.lastModified()).isAfter(latest)) {
      await entry.delete();
    }
  }

  await delete(File('${folder.path}/$sharedPictureName')).catchError(
      (Object error) => debugPrint('Shared picture not removed: $error'),
      test: (Object error) => error is FileSystemException);
  final Directory copies = Directory('${folder.path}/share_plus');
  if (!await copies.exists()) return;
  await for (final FileSystemEntity entry in copies.list(recursive: true)) {
    if (entry.path.endsWith('.png')) await delete(entry);
  }
}
