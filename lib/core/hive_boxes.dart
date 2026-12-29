import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

class HiveBoxes {
  const HiveBoxes._();

  static const String events = 'events_box';
  static const String habits = 'habits_box';
  static const String folders = 'folders_box';
  static const String care = 'care_box';
  static const String settings = 'settings_box';

  /// Left by older versions and no longer opened.
  static const String categories = 'categories_box';
  static const String syncMeta = 'sync_meta_box';
}

/// A data file that is damaged, or the copy that was kept of it.
class DamagedBox {
  const DamagedBox(this.name, this.file);

  final String name;
  final File file;

  /// The other files hold keys, which must not leave the phone.
  bool get canBeShared =>
      name == HiveBoxes.events ||
      name == HiveBoxes.habits ||
      name == HiveBoxes.folders ||
      name == HiveBoxes.care;

  /// Lets the app start without the file, which is kept under another name.
  Future<void> setAside() async {
    // Done before, if another file then failed.
    if (!await file.exists()) return;
    try {
      // Needs no free storage, unlike a copy.
      await file.rename(await _copyPath(name, file));
    } on FileSystemException {
      await _copy(name, file);
      await file.delete();
    }
  }

  /// The folders in which plugins keep copies of files that were shared or chosen
  /// for an import, all in the temporary folder.
  static const List<String> _copyFolders = <String>[
    'share_plus', 'file_picker', 'file_picker_save', 'flutter_file_picker', //
  ];

  /// Removes all copies, the last exports, the last shared picture and what was
  /// imported, for when the user has their data removed.
  static Future<void> deleteCopies() async {
    for (final Future<Directory> Function() folder
        in <Future<Directory> Function()>[
      getApplicationDocumentsDirectory,
      getTemporaryDirectory,
    ]) {
      try {
        await for (final FileSystemEntity entry in (await folder()).list()) {
          if (entry is! File ||
              !RegExp(r'[/\\](damaged_\w+\.hive|'
                      r'event_counter_(events\.(json|csv)|share\.png))$')
                  .hasMatch(entry.path)) {
            continue;
          }
          // One that cannot be removed must not keep the others.
          await entry.delete().catchError((Object error) {
            debugPrint('Copy of a damaged file not removed: $error');
            return entry;
          });
        }
      } catch (error) {
        debugPrint('Copies of damaged files not removed: $error');
      }
    }
    try {
      final String temporary = (await getTemporaryDirectory()).path;
      for (final String name in _copyFolders) {
        final Directory folder = Directory('$temporary/$name');
        if (!await folder.exists()) continue;
        await folder.delete(recursive: true).catchError((Object error) {
          debugPrint('Copies in "$name" not removed: $error');
          return folder;
        });
      }
    } catch (error) {
      debugPrint('Copies of shared files not removed: $error');
    }
  }

  static Future<File> _copy(String name, File file) async =>
      file.copy(await _copyPath(name, file));

  static Future<String> _copyPath(String name, File file) async {
    // The documents folder is part of backups of the phone, see above.
    final Directory dir = name == HiveBoxes.syncMeta
        ? await getTemporaryDirectory()
        : file.parent;
    return '${dir.path}/damaged_${name}_'
        '${DateTime.now().millisecondsSinceEpoch}.hive';
  }
}

/// Why the app could not start.
class StorageException implements Exception {
  const StorageException(
    this.cause, {
    this.damaged = const <DamagedBox>[],
    this.isStorageFull = false,
  });

  final Object cause;

  /// Whether the phone has to have free storage first.
  final bool isStorageFull;

  /// Empty if trying again may be enough.
  final List<DamagedBox> damaged;

  @override
  String toString() => '$cause';
}

/// Whether something failed because the phone has no free storage. The codes are
/// those of Android and iOS, and of Windows.
bool isStorageFullError(Object error) =>
    error is FileSystemException &&
    const <int>[28, 112].contains(error.osError?.errorCode);

/// Whether the only damage in a data file is a last record that was not written
/// to its end, as after a crash or when the storage ran full.
@visibleForTesting
bool endsUnfinished(Uint8List bytes) {
  final ByteData data = ByteData.sublistView(bytes);
  int number(int at) => data.getUint32(at, Endian.little);
  // A record is its length, the type of its key (0 or 1), the key, the value
  // and a checksum of all that.
  bool isRecord(int at) {
    final int left = bytes.length - at;
    if (left < 9) return false;
    final int length = number(at);
    return length >= 9 &&
        length <= left &&
        bytes[at + 4] <= 1 &&
        _crc32(bytes, at, at + length - 4) == number(at + length - 4);
  }

  // Where Hive finds the damage, and would cut off the file.
  int end = 0;
  while (isRecord(end)) {
    end += number(end);
  }
  final int left = bytes.length - end;
  if (left == 0) return false;
  if (left >= 4 && number(end) <= left) return false;
  if (left > 4 && bytes[end + 4] > 1) return false;
  // A damaged length looks the same, but has other records after it.
  for (int at = end + 1; at < bytes.length; at++) {
    if (isRecord(at)) return false;
  }
  return true;
}

/// The checksum Hive uses, which it does not make available.
int _crc32(Uint8List bytes, int start, int end) {
  int crc = 0xFFFFFFFF;
  for (int i = start; i < end; i++) {
    crc = _crcTable[(crc ^ bytes[i]) & 0xFF] ^ (crc >> 8);
  }
  return crc ^ 0xFFFFFFFF;
}

final List<int> _crcTable = List<int>.generate(256, (int value) {
  for (int bit = 0; bit < 8; bit++) {
    value = value.isOdd ? 0xEDB88320 ^ (value >> 1) : value >> 1;
  }
  return value;
});

/// Opens a box. If a part of its file is damaged, this keeps a copy, opens the
/// rest and returns the copy. Throws a [StorageException] if that fails.
Future<DamagedBox?> openHiveBox<T>(String name) async {
  Future<void> open({required bool recover}) =>
      Hive.openBox<T>(name, crashRecovery: recover)
          .timeout(const Duration(seconds: 6));
  Future<File> file() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/$name.hive');

  DamagedBox? copy;
  try {
    try {
      await open(recover: false);
    } on HiveError catch (error) {
      if (!error.message.contains('corrupted')) rethrow;
      final File damaged = await file();
      // Then all that is lost is a change that was never saved. That is no
      // reason to alarm anyone, or not to start without storage for a copy.
      final bool isUnfinished = endsUnfinished(await damaged.readAsBytes());
      // Recovering cuts off everything after the damaged place.
      try {
        final File kept = await DamagedBox._copy(name, damaged);
        if (!isUnfinished) copy = DamagedBox(name, kept);
      } catch (error) {
        if (!isUnfinished) rethrow;
        debugPrint('No copy of "$name" kept: $error');
      }
      await open(recover: true);
    }
    return copy;
  } catch (error) {
    final StateError cause =
        StateError('Failed to open local data box "$name": $error');
    // Then the file itself may be fine.
    if (error is TimeoutException || error is IOException) {
      throw StorageException(cause, isStorageFull: isStorageFullError(error));
    }
    throw StorageException(cause,
        damaged: <DamagedBox>[DamagedBox(name, await file())]);
  }
}
