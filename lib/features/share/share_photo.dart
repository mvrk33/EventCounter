import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/hive_boxes.dart';
import 'collage.dart' show mostPhotos;

/// What came from the picker.
class PickedPhotos {
  const PickedPhotos(this.images, {this.tooMany = 0, this.unread = 0});

  final List<ui.Image> images;

  /// How many were left out for want of room, and how many could not be opened.
  final int tooMany;
  final int unread;
}

/// Lets the user choose photos in the phone's own picker, which needs no
/// permission, and takes the first [most] of them. Empty if they chose none.
Future<PickedPhotos> pickPhotos(int most) async {
  final List<PlatformFile> picked =
      await FilePicker.pickFiles(type: FileType.image);
  final List<ui.Image> images = <ui.Image>[];
  int unread = 0;
  try {
    // One after the other: a large one needs a lot of memory for a moment.
    for (final PlatformFile file in picked.take(most)) {
      try {
        images.add(await photoFrom(await file.readAsBytes()));
      } catch (error) {
        debugPrint('Photo not read: $error');
        unread++;
      }
    }
  } finally {
    // The picker copies the photos into a folder of the app.
    if (picked.isNotEmpty) {
      try {
        await FilePicker.clearTemporaryFiles();
      } catch (error) {
        debugPrint('Copies of the photos not removed: $error');
      }
    }
  }
  return PickedPhotos(images,
      tooMany: math.max(0, picked.length - most), unread: unread);
}

/// Only as large as a card shows it: photos of a new phone would need hundreds
/// of megabytes, and there can be six.
@visibleForTesting
Future<ui.Image> photoFrom(Uint8List bytes) async {
  const double width = 1080;
  const double height = 1420;
  // Also for a very long one.
  const double most = 1.6e6;
  final ui.ImmutableBuffer buffer =
      await ui.ImmutableBuffer.fromUint8List(bytes);
  final ui.Codec codec = await ui.instantiateImageCodecWithSize(buffer,
      getTargetSize: (int w, int h) {
    final double scale = math.min(math.sqrt(most / (w * h)),
        math.min(1, math.max(width / w, height / h)));
    return ui.TargetImageSize(
        width: math.max(1, (w * scale).round()),
        height: math.max(1, (h * scale).round()));
  });
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

/// A small copy without the place and the time that a photo carries with it.
Future<Uint8List> _copyOf(ui.Image image) async {
  const double most = 0.8e6;
  final double scale =
      math.min(1, math.sqrt(most / (image.width * image.height)));
  final int width = math.max(1, (image.width * scale).round());
  final int height = math.max(1, (image.height * scale).round());
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium);
  final ui.Picture picture = recorder.endRecording();
  final ui.Image small = await picture.toImage(width, height);
  picture.dispose();
  try {
    return (await small.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
  } finally {
    small.dispose();
  }
}

/// The photos chosen for the cards of an event, in the app's own folder. They
/// are never uploaded, and Android leaves the folder out of its backup, see
/// backup_rules.xml.
class PhotoStore {
  const PhotoStore({this.folder = _ownFolder});

  final Future<Directory> Function() folder;

  static Future<Directory> _ownFolder() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/card_photos');

  static const String _key = 'share_photos';

  Box<dynamic>? get _box => Hive.isBoxOpen(HiveBoxes.syncMeta)
      ? Hive.box<dynamic>(HiveBoxes.syncMeta)
      : null;

  Map<String, List<String>> get _all => <String, List<String>>{
        for (final MapEntry<dynamic, dynamic> e
            in (_box?.get(_key) as Map<dynamic, dynamic>? ??
                    const <dynamic, dynamic>{})
                .entries)
          '${e.key}': (e.value as List<dynamic>).cast<String>(),
      };

  /// The names of the files for an event, in the order of the photos.
  List<String> of(String eventId) => _all[eventId] ?? const <String>[];

  Future<void> set(String eventId, List<String> names) async {
    final Map<String, List<String>> all = _all..remove(eventId);
    if (names.isNotEmpty) all[eventId] = names;
    await _box?.put(_key, all);
  }

  Future<ui.Image> read(String name) async =>
      photoFrom(await File('${(await folder()).path}/$name').readAsBytes());

  /// Saves a copy of [image] and gives its name.
  Future<String> add(ui.Image image) async {
    final Uint8List bytes = await _copyOf(image);
    final Directory place = await folder();
    await place.create(recursive: true);
    final String name = '${DateTime.now().microsecondsSinceEpoch}.png';
    await File('${place.path}/$name').writeAsBytes(bytes, flush: true);
    return name;
  }

  Future<void> remove(Iterable<String> names) async {
    if (names.isEmpty) return;
    try {
      final String place = (await folder()).path;
      for (final String name in names) {
        final File file = File('$place/$name');
        if (await file.exists()) await file.delete();
      }
    } catch (error) {
      // Tried again by [keepOnly] when the app starts.
      debugPrint('Photo of a card not removed: $error');
    }
  }

  /// For when the event is deleted.
  Future<void> forget(String eventId) async {
    final List<String> names = of(eventId);
    if (names.isEmpty) return;
    await set(eventId, const <String>[]);
    await remove(names);
  }

  /// Forgets those of events that are not among [ids] any more, and files that
  /// belong to none.
  Future<void> keepOnly(Set<String> ids) async {
    final Map<String, List<String>> all = _all;
    final int before = all.length;
    all.removeWhere((String id, _) => !ids.contains(id));
    if (all.length < before) await _box?.put(_key, all);
    try {
      final Directory place = await folder();
      if (!await place.exists()) return;
      final Set<String> kept =
          all.values.expand((List<String> names) => names).toSet();
      await for (final FileSystemEntity entry in place.list()) {
        if (!kept.contains(entry.uri.pathSegments.last)) await entry.delete();
      }
    } catch (error) {
      debugPrint('What was left of photos not removed: $error');
    }
  }

  /// For when the user has their data removed.
  Future<void> clear() async {
    final List<String> names =
        _all.values.expand((List<String> names) => names).toList();
    if (names.isEmpty) return;
    await _box?.delete(_key);
    await remove(names);
  }
}

class _Photo {
  _Photo(this.image, [this.name]);

  final ui.Image image;

  /// Of its file, once it is saved.
  String? name;
}

/// The photos for the cards of one event, on its pages. There is only one for each
/// event, however many of its pages are open: each of them would save its own
/// list otherwise, and what the others have added would be lost.
class EventPhotos extends ChangeNotifier {
  EventPhotos._(this.eventId, this.store) {
    _names = store.of(eventId);
    // They can be other ones once a page that was just closed is done with them.
    _isLoading = _names.isNotEmpty || _turns.containsKey(eventId);
    if (_isLoading) unawaited(_load());
  }

  /// Those of [eventId], which other pages may have open too. Whoever opens them
  /// has to [close] them.
  factory EventPhotos.open(String eventId,
      {PhotoStore store = const PhotoStore()}) {
    final EventPhotos photos =
        _open[(eventId, store)] ??= EventPhotos._(eventId, store);
    photos._users++;
    return photos;
  }

  static final Map<(String, PhotoStore), EventPhotos> _open =
      <(String, PhotoStore), EventPhotos>{};
  int _users = 0;

  /// The last one that closes them takes them out of the memory.
  void close() {
    if (--_users > 0) return;
    _open.remove((eventId, store));
    dispose();
  }

  /// Of the event that is saved.
  final String eventId;
  final PhotoStore store;

  final List<_Photo> _photos = <_Photo>[];
  late List<String> _names;
  bool _isGone = false;

  /// What happens with the files of an event happens in turn, also after a page
  /// that was just closed.
  static final Map<String, Future<void>> _turns = <String, Future<void>>{};
  Future<void> get _turn => _turns[eventId] ?? Future<void>.value();

  List<ui.Image> get images =>
      <ui.Image>[for (final _Photo photo in _photos) photo.image];
  int get length => _photos.length;
  bool get isEmpty => _photos.isEmpty;
  int get room => mostPhotos - length;

  /// Whether there are some that are not shown yet.
  bool get isLoading => _isLoading;
  late bool _isLoading;

  Future<void> _load() async {
    await _turn;
    final List<_Photo> read = <_Photo>[];
    for (final String name in store.of(eventId)) {
      try {
        read.add(_Photo(await store.read(name), name));
      } catch (error) {
        debugPrint('Photo of a card is gone: $error');
      }
    }
    if (_isGone) {
      for (final _Photo photo in read) {
        photo.image.dispose();
      }
      return;
    }
    _names = store.of(eventId);
    _isLoading = false;
    // Those that were chosen meanwhile come after them.
    _photos.insertAll(0, read);
    while (_photos.length > mostPhotos) {
      _dispose(_photos.removeLast());
    }
    _changed();
  }

  void add(List<ui.Image> images) {
    for (final ui.Image image in images) {
      if (room > 0 && !_isGone) {
        _photos.add(_Photo(image));
      } else {
        image.dispose();
      }
    }
    _changed();
  }

  void swap(int a, int b) {
    if (a == b) return;
    final _Photo photo = _photos[a];
    _photos[a] = _photos[b];
    _photos[b] = photo;
    _changed();
  }

  void removeAt(int index) {
    _dispose(_photos.removeAt(index));
    _changed();
  }

  void _changed() {
    if (_isGone) return;
    notifyListeners();
    final Future<void> turn = _turn.then((_) => _save());
    _turns[eventId] = turn;
    unawaited(turn.whenComplete(() {
      if (identical(_turns[eventId], turn)) _turns.remove(eventId);
    }));
  }

  Future<void> _save() async {
    // While the first ones are read, their names are not known here.
    if (_isLoading) return;
    try {
      final List<_Photo> photos = List<_Photo>.of(_photos);
      for (final _Photo photo in photos) {
        photo.name ??= await store.add(photo.image);
      }
      final List<String> names = <String>[
        for (final _Photo photo in photos) photo.name!,
      ];
      if (listEquals(names, _names)) return;
      final List<String> before = _names;
      _names = names;
      await store.set(eventId, names);
      await store
          .remove(before.where((String name) => !names.contains(name)).toList());
    } catch (error) {
      // The card can be shared all the same.
      debugPrint('Photos of a card not kept: $error');
    }
  }

  /// It is still painted for a moment, and perhaps being saved.
  void _dispose(_Photo photo) => unawaited(_turn.then((_) => WidgetsBinding
      .instance
      .addPostFrameCallback((_) => photo.image.dispose())));

  @override
  void dispose() {
    _isGone = true;
    final List<_Photo> photos = List<_Photo>.of(_photos);
    unawaited(_turn.then((_) {
      for (final _Photo photo in photos) {
        photo.image.dispose();
      }
    }));
    super.dispose();
  }
}
