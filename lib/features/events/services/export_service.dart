import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';

import '../../../core/pin_security_service.dart';
import '../../care/models/care_task.dart';
import '../../folders/models/folder.dart';
import '../../habits/models/habit_model.dart';
import '../models/event_model.dart';

/// Everything a backup file can hold.
class BackupData {
  const BackupData({
    this.events = const <EventModel>[],
    this.habits = const <HabitModel>[],
    this.folders = const <Folder>[],
    this.care = const <CareTask>[],
    this.unreadable = 0,
  });

  final List<EventModel> events;
  final List<HabitModel> habits;
  final List<Folder> folders;
  final List<CareTask> care;

  /// Items that were left out because something in them could not be read, for
  /// example a date after a spreadsheet program changed how dates are written.
  final int unreadable;

  bool get isEmpty =>
      events.isEmpty && habits.isEmpty && folders.isEmpty && care.isEmpty;
}

class ExportService {
  const ExportService();

  /// One table for all kinds of rows; cells that do not apply stay empty.
  static const List<String> _csvHeader = <String>[
    'type',
    'id',
    'title',
    'date',
    'category',
    'color',
    'emoji',
    'notes',
    'mode',
    'countUnit',
    'isPinned',
    'reminderDays',
    'recurrence',
    'liveNotification',
    'mood',
    'checklist',
    'checklistDone',
    'requiresTravel',
    'visualTheme',
    'durationMinutes',
    'checkIns',
    'dayLog',
    'currentStreak',
    'longestStreak',
    'createdAt',
    'updatedAt',
    // Since 1.5.0
    'folderId',
    'kind',
    'categories',
    'order',
    'hideNames',
    'needs',
    'other',
    // Since 1.6.0
    'every',
    'unit',
    'from',
    'start',
    'since',
    'times',
    'until',
    'remind',
    'again',
    'paused',
    'log',
    'editedAt',
  ];

  // Versions up to 1.4.3 take a row that is not a habit for an event, and 1.5.0
  // one that is not a folder either. As the date of folders and care tasks is
  // empty, they leave them out.
  static const String _eventRow = 'event';
  static const String _habitRow = 'habit';
  static const String _folderRow = 'folder';
  static const String _careRow = 'care';

  /// In the column folderId, as an empty cell says that nothing was chosen. Care
  /// tasks have no such difference, and an empty cell for no folder.
  static const String _noFolderCell = 'none';

  String buildJson(BackupData data) {
    return jsonEncode(<String, dynamic>{
      'formatVersion': 2,
      'events': data.events
          .map((EventModel e) => e.toJson())
          .toList(growable: false),
      'habits': data.habits
          .map((HabitModel h) => h.toJson())
          .toList(growable: false),
      'folders': data.folders
          .map((Folder f) => f.toJson())
          .toList(growable: false),
      'care': data.care
          .map((CareTask t) => t.toJson())
          .toList(growable: false),
    });
  }

  String buildCsv(BackupData data) {
    final List<Map<String, dynamic>> items = <Map<String, dynamic>>[
      ...data.events.map((EventModel e) => <String, dynamic>{
            ...e.toJson(),
            'type': _eventRow,
            'reminderDays': e.reminderDays.join('|'),
            // Free text, so it needs an encoding that survives any character.
            'checklist': e.checklist.isEmpty ? '' : jsonEncode(e.checklist),
            'checklistDone':
                e.checklistDone.isEmpty ? '' : jsonEncode(e.checklistDone),
            'folderId': e.folderId == EventModel.noFolder
                ? _noFolderCell
                : e.folderId,
            'other': e.other.isEmpty ? '' : jsonEncode(e.other),
          }),
      ...data.habits.map((HabitModel h) => <String, dynamic>{
            ...h.toJson(),
            'type': _habitRow,
            'dayLog': jsonEncode(h.dayLog),
            'checkIns':
                (h.toJson()['checkIns'] as List<String>).join('|'),
            'other': h.other.isEmpty ? '' : jsonEncode(h.other),
          }),
      ...data.folders.map((Folder f) => <String, dynamic>{
            ...f.toJson(),
            'type': _folderRow,
            'title': f.name,
            'date': '',
            'categories': jsonEncode(f.categories),
            'other': f.other.isEmpty ? '' : jsonEncode(f.other),
          }),
      ...data.care.map((CareTask t) => <String, dynamic>{
            ...t.toJson(),
            'type': _careRow,
            'date': '',
            'times': jsonEncode(t.times),
            'log': jsonEncode(t.log),
            'other': t.other.isEmpty ? '' : jsonEncode(t.other),
          }),
    ];
    return const ListToCsvConverter().convert(<List<dynamic>>[
      _csvHeader,
      ...items.map((Map<String, dynamic> item) =>
          _csvHeader.map((String column) => _escapeCell(item[column])).toList()),
    ]);
  }

  // Spreadsheet programs run cells that start like this as a formula, unless
  // there is an apostrophe before it.
  static final RegExp _formula = RegExp(r"^'*[=+\-@\t\r]");

  static dynamic _escapeCell(dynamic value) =>
      value is String && _formula.hasMatch(value) ? "'$value" : value ?? '';

  static String _unescapeCell(String cell) =>
      cell.startsWith("'") && _formula.hasMatch(cell)
          ? cell.substring(1)
          : cell;

  // Exports are written where the system clears up, as they are readable and
  // would otherwise outlive the data and end up in backups of the phone.

  static const String _jsonName = 'event_counter_events.json';
  static const String _csvName = 'event_counter_events.csv';

  /// Versions up to 1.3.0 kept the last export in the documents folder.
  static Future<void> removeOldExports() async {
    final Directory dir = await getApplicationDocumentsDirectory();
    for (final String name in <String>[_jsonName, _csvName]) {
      final File file = File('${dir.path}/$name');
      if (await file.exists()) await file.delete();
    }
  }

  Future<File> exportJson(
    BackupData data, {
    PinSecurityService? security,
    String? passphraseForBackup,
  }) async {
    final Directory dir = await getTemporaryDirectory();
    final File file = File('${dir.path}/$_jsonName');
    final String payload = buildJson(data);

    // Optional passphrase-based encryption (portable, cross-device).
    // If no passphrase is provided, export plaintext JSON for reinstall safety.
    if (passphraseForBackup != null &&
        passphraseForBackup.isNotEmpty &&
        security != null) {
      final String? salt = security.passphraseBackupSalt;
      if (salt != null) {
        final Map<String, String>? encrypted =
            await security.encryptStringWithPassphrase(
          payload,
          passphraseForBackup,
          salt: salt,
        );
        if (encrypted != null) {
          final String wrapped = jsonEncode(<String, dynamic>{
            'encrypted': true,
            'version': 2,
            'type': 'passphrase',
            'salt': salt,
            'payload': encrypted,
          });
          return file.writeAsString(wrapped, flush: true);
        }
      }
    }

    return file.writeAsString(payload, flush: true);
  }

  Future<File> exportCsv(BackupData data) async {
    final Directory dir = await getTemporaryDirectory();
    final File file = File('${dir.path}/$_csvName');
    // The byte order mark tells spreadsheet programs that this is UTF-8.
    return file.writeAsString('\uFEFF${buildCsv(data)}', flush: true);
  }

  /// Null if the user did not choose a file.
  Future<BackupData?> importFromPicker({
    PinSecurityService? security,
    String? passphraseForRestore,
  }) async {
    final PlatformFile? picked = await FilePicker.pickFile();
    if (picked == null) return null;
    final String raw;
    try {
      if ((picked.lengthSync() ?? 0) > _maxFileBytes) throw _tooLarge;
      raw = decodeText(await readLimited(picked.readAsByteStream()));
    } finally {
      await _removePickedCopy();
    }

    final BackupData parsed = await parseBackup(
      raw,
      security: security,
      passphraseForRestore: passphraseForRestore,
    );

    if (parsed.isEmpty && _isEncryptedBackupRaw(raw)) {
      throw const FormatException(
        'Encrypted backup could not be decrypted on this install. '
        'Use a passphrase backup, CSV, or restore on the original install.',
      );
    }

    return parsed;
  }

  /// The picker copies the chosen file into a folder of the app, where it would
  /// stay readable.
  static Future<void> _removePickedCopy() async {
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (error) {
      debugPrint('Copy of the imported file not removed: $error');
    }
  }

  /// More than twice what 5,000 events and 300 habits with years of check-ins
  /// need. Much larger files could use up the memory of the phone.
  static const int _maxFileBytes = 25 * 1024 * 1024;

  static const FormatException _tooLarge = FormatException(
      'This file is too large to be a backup of Event Counter.');

  /// Stops as soon as there is too much: not every app tells the size before.
  static Future<Uint8List> readLimited(Stream<List<int>> chunks) async {
    final BytesBuilder bytes = BytesBuilder(copy: false);
    await for (final List<int> chunk in chunks) {
      bytes.add(chunk);
      if (bytes.length > _maxFileBytes) throw _tooLarge;
    }
    return bytes.takeBytes();
  }

  /// The text of a file that may have been saved by another program.
  static String decodeText(List<int> bytes) {
    if (bytes.length > 1 && bytes[0] + bytes[1] == 0xFF + 0xFE) {
      final int high = bytes[0] == 0xFF ? 1 : 0;
      return String.fromCharCodes(<int>[
        for (int i = 2; i + 1 < bytes.length; i += 2)
          bytes[i + high] << 8 | bytes[i + 1 - high],
      ]);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      final String text = utf8.decode(bytes, allowMalformed: true);
      // A file that was cut off can end with half a character.
      final int firstBad = text.indexOf('\uFFFD');
      final bool isCutOff = text.substring(firstBad).length <= 3 &&
          text.substring(firstBad).replaceAll('\uFFFD', '').isEmpty;
      final bool hasMark =
          bytes.length > 1 && bytes[0] == 0xEF && bytes[1] == 0xBB;
      // A few damaged bytes must not change all other characters. The other
      // encoding rarely looks like UTF-8, but "É»" does.
      final int bad = '\uFFFD'.allMatches(text).length;
      final int good =
          text.runes.where((int r) => r >= 0x80 && r != 0xFFFD).length;
      if (isCutOff || hasMark || good > bad) return text;
      // Otherwise it is in the encoding older Windows programs use.
      return String.fromCharCodes(bytes.map((int byte) =>
          byte >= 0x80 && byte < 0xA0
              ? _windows1252.codeUnitAt(byte - 0x80)
              : byte));
    }
  }

  /// The characters 0x80 to 0x9F, where Windows-1252 differs from Latin-1.
  static const String _windows1252 =
      '\u20AC\u0081\u201A\u0192\u201E\u2026\u2020\u2021'
      '\u02C6\u2030\u0160\u2039\u0152\u008D\u017D\u008F'
      '\u0090\u2018\u2019\u201C\u201D\u2022\u2013\u2014'
      '\u02DC\u2122\u0161\u203A\u0153\u009D\u017E\u0178';

  Future<BackupData> parseBackup(
    String raw, {
    PinSecurityService? security,
    String? passphraseForRestore,
  }) async {
    if (raw.trim().isEmpty) {
      return const BackupData();
    }

    try {
      final BackupData parsedFromJson = await _tryParseFromJson(raw,
          security: security, passphraseForRestore: passphraseForRestore);
      return parsedFromJson.isEmpty && parsedFromJson.unreadable == 0
          ? _tryParseFromCsv(raw)
          : parsedFromJson;
    } on TypeError {
      throw const FormatException('This backup file is damaged.');
    }
  }

  Future<BackupData> _tryParseFromJson(
    String raw, {
    PinSecurityService? security,
    String? passphraseForRestore,
  }) async {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const BackupData();
    }

    if (decoded is List<dynamic>) {
      return _backupFrom(decoded);
    }

    if (decoded is! Map) {
      return const BackupData();
    }

    final Map<String, dynamic> map = _mapToStringDynamic(decoded);
    if (_looksEncryptedPayload(map)) {
      return _parseEncryptedJson(
        map,
        security: security,
        passphraseForRestore: passphraseForRestore,
      );
    }

    final dynamic eventsNode = map['events'] ?? map['data'] ?? map['items'];
    final dynamic habitsNode = map['habits'];
    final dynamic foldersNode = map['folders'];
    final dynamic careNode = map['care'];
    if (eventsNode is List<dynamic> ||
        habitsNode is List<dynamic> ||
        foldersNode is List<dynamic> ||
        careNode is List<dynamic>) {
      return _backupFrom(
        eventsNode is List<dynamic> ? eventsNode : const <dynamic>[],
        habits: habitsNode is List<dynamic> ? habitsNode : const <dynamic>[],
        folders: foldersNode is List<dynamic> ? foldersNode : const <dynamic>[],
        care: careNode is List<dynamic> ? careNode : const <dynamic>[],
      );
    }

    if (_looksLikeEventMap(map)) {
      return _backupFrom(<dynamic>[map]);
    }

    return const BackupData();
  }

  Future<BackupData> _parseEncryptedJson(
    Map<String, dynamic> decoded, {
    PinSecurityService? security,
    String? passphraseForRestore,
  }) async {
    if (security == null) {
      return const BackupData();
    }

    final dynamic payloadNode = decoded['payload'];
    final Map<String, dynamic>? payload = payloadNode is Map
        ? _mapToStringDynamic(payloadNode)
        : (_looksRawCipherMap(decoded) ? decoded : null);
    if (payload == null) {
      return const BackupData();
    }

    // Try passphrase-based decryption first (version 2)
    final int version = (decoded['version'] as num?)?.toInt() ?? 1;
    if (version == 2 &&
        decoded['type'] == 'passphrase' &&
        passphraseForRestore != null &&
        passphraseForRestore.isNotEmpty) {
      final String? salt = decoded['salt']?.toString();
      if (salt != null && salt.isNotEmpty) {
        final String? clear = await security.decryptStringWithPassphrase(
          payload,
          passphraseForRestore,
          salt: salt,
        );
        if (clear != null && clear.trim().isNotEmpty) {
          return _tryParseFromJson(clear, security: security);
        }
        return const BackupData();
      }
    }

    // Fall back to device-key decryption (version 1)
    final String? clear = await security.decryptString(payload);
    if (clear == null || clear.trim().isEmpty) {
      return const BackupData();
    }

    return _tryParseFromJson(clear, security: security);
  }

  BackupData _tryParseFromCsv(String raw) {
    // Line ends differ between programs. Those inside quotes belong to a text.
    final String text = raw
        .replaceFirst(RegExp('^\uFEFF'), '')
        .replaceAllMapped(RegExp(r'"[^"]*"|\r\n?'),
            (Match m) => m[0]!.startsWith('"') ? m[0]! : '\n');
    // Excel ends a row after its last cell that is not empty, so a short one is
    // only cut off if its line does not end, or ends inside a text.
    final bool isWhole =
        text.endsWith('\n') && '"'.allMatches(text).length.isEven;
    final String normalized = text.replaceFirst(RegExp(r'\n+$'), '');
    // Spreadsheet programs separate by semicolon where the comma is used in
    // numbers. The names of the columns contain none of these.
    final String firstLine = normalized.split('\n').first;
    final List<List<dynamic>> rows;
    try {
      rows = CsvToListConverter(
        fieldDelimiter: <String>[',', ';', '\t']
            .firstWhere(firstLine.contains, orElse: () => ','),
        eol: '\n',
        shouldParseNumbers: false,
      ).convert(normalized);
    } on FormatException {
      return const BackupData();
    }

    if (rows.length < 2) {
      return const BackupData();
    }

    final List<String> header =
        rows.first.map((dynamic e) => e.toString().trim()).toList();
    if (!_matchesCsvHeader(header)) {
      return const BackupData();
    }

    final List<Map<String, dynamic>> events = <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> habits = <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> folders = <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> care = <Map<String, dynamic>>[];
    int unreadable = 0;
    for (final List<dynamic> row in rows.skip(1)) {
      if (row.every((dynamic value) => value.toString().trim().isEmpty)) {
        continue;
      }
      if (!isWhole &&
          identical(row, rows.last) &&
          row.length < header.length) {
        // The file was cut off here, so the row can lack more than it seems.
        unreadable++;
        continue;
      }
      // For empty cells the models apply their own defaults.
      final Map<String, dynamic> item = <String, dynamic>{
        for (final String column in header)
          column: _csvValue(row, header, column).isEmpty
              ? null
              : _csvValue(row, header, column),
      };
      // Converts a cell, unless this file does not have the column.
      void convert(String column, dynamic Function(String? cell) read) {
        if (!item.containsKey(column)) return;
        final String? cell = item[column] as String?;
        final dynamic value = read(cell);
        if (cell != null && value == null) {
          item.remove(column);
        } else {
          item[column] = value;
        }
      }

      for (final String column in <String>[
        'color',
        'durationMinutes',
        'currentStreak',
        'longestStreak',
        'order',
        'needs',
        'every',
      ]) {
        convert(column, (String? cell) => int.tryParse(cell ?? ''));
      }
      // Without a word for yes or no, the cell counts as missing. Taking it for
      // "no" would silence reminders and show names that were hidden.
      void convertBool(String column) {
        final bool? value = _parseBool(item[column] as String?);
        value == null ? item.remove(column) : item[column] = value;
      }

      // What a program that cannot store emojis leaves of them.
      convert('emoji',
          (String? cell) => RegExp(r'^\?+$').hasMatch(cell ?? '') ? null : cell);
      // Not the cells of other kinds of rows, which the item would keep.
      Map<String, dynamic> itemOf(List<String> columns) {
        convert('other', _parseMap);
        return <String, dynamic>{
          for (final String column in columns)
            if (item.containsKey(column)) column: item[column],
          ...?(item['other'] as Map<dynamic, dynamic>?)
              ?.cast<String, dynamic>(),
        };
      }

      if (item['type'] == _habitRow) {
        convert('checkIns', (String? cell) => cell?.split('|'));
        convert('dayLog', _parseMap);
        habits.add(itemOf(_habitColumns));
        continue;
      }
      if (item['type'] == _folderRow) {
        convertBool('hideNames');
        convert('categories', _parseChecklist);
        folders.add(<String, dynamic>{
          FolderFields.name: item['title'],
          ...itemOf(_folderColumns),
        });
        continue;
      }
      if (item['type'] == _careRow) {
        <String>['remind', 'paused'].forEach(convertBool);
        // A cell that was spoiled stays as it is, and the task is left out.
        for (final String column in <String>['times', 'log']) {
          if (item.containsKey(column)) item[column] = _parseJson(item[column]);
        }
        care.add(itemOf(_careColumns));
        continue;
      }
      <String>['isPinned', 'liveNotification', 'requiresTravel']
          .forEach(convertBool);
      convert('reminderDays', (String? cell) => _parseReminderDays(cell ?? ''));
      convert('checklist', _parseChecklist);
      convert('checklistDone', _parseChecklist);
      if (item['folderId'] == null) {
        // Nothing was chosen, which must not undo a choice made on this device.
        item.remove('folderId');
      } else if (item['folderId'] == _noFolderCell) {
        item['folderId'] = EventModel.noFolder;
      }
      events.add(itemOf(_eventColumns));
    }

    return _backupFrom(events,
        habits: habits,
        folders: folders,
        care: care,
        unreadable: unreadable);
  }

  /// The columns of an event.
  static const List<String> _eventColumns = <String>[
    EventFields.id,
    EventFields.title,
    EventFields.date,
    EventFields.category,
    EventFields.color,
    EventFields.emoji,
    EventFields.notes,
    EventFields.mode,
    EventFields.countUnit,
    EventFields.isPinned,
    EventFields.reminderDays,
    EventFields.recurrence,
    EventFields.liveNotification,
    EventFields.mood,
    EventFields.checklist,
    EventFields.checklistDone,
    EventFields.requiresTravel,
    EventFields.visualTheme,
    EventFields.durationMinutes,
    EventFields.createdAt,
    EventFields.updatedAt,
    EventFields.folderId,
  ];

  /// Those of a habit.
  static const List<String> _habitColumns = <String>[
    HabitFields.id,
    HabitFields.title,
    HabitFields.color,
    HabitFields.emoji,
    HabitFields.checkIns,
    HabitFields.dayLog,
    HabitFields.currentStreak,
    HabitFields.longestStreak,
    HabitFields.createdAt,
    HabitFields.updatedAt,
  ];

  /// The columns of a folder that have the names of its fields.
  static const List<String> _folderColumns = <String>[
    FolderFields.id,
    FolderFields.emoji,
    FolderFields.color,
    FolderFields.kind,
    FolderFields.categories,
    FolderFields.order,
    FolderFields.hideNames,
    FolderFields.createdAt,
    FolderFields.updatedAt,
    FolderFields.needs,
  ];

  /// The same for care tasks.
  static const List<String> _careColumns = <String>[
    CareFields.id,
    CareFields.folderId,
    CareFields.title,
    CareFields.emoji,
    CareFields.color,
    CareFields.notes,
    CareFields.every,
    CareFields.unit,
    CareFields.from,
    CareFields.start,
    CareFields.since,
    CareFields.times,
    CareFields.until,
    CareFields.remind,
    CareFields.again,
    CareFields.paused,
    CareFields.log,
    CareFields.createdAt,
    CareFields.editedAt,
    CareFields.updatedAt,
    CareFields.needs,
  ];

  /// Leaves out items that cannot be read, for example because of their date.
  /// Guessing one would move the event or lose check-ins, and could replace a
  /// correct copy on this device.
  BackupData _backupFrom(List<dynamic> events,
      {List<dynamic> habits = const <dynamic>[],
      List<dynamic> folders = const <dynamic>[],
      List<dynamic> care = const <dynamic>[],
      int unreadable = 0}) {
    bool isDamaged = false;
    List<T> readAll<T>(
        List<dynamic> items, T? Function(Map<String, dynamic>) read) {
      final List<T> result = <T>[];
      for (final dynamic item in items) {
        T? value;
        try {
          value = read(_mapToStringDynamic(_wellFormed(item) as Map));
        } catch (_) {
          // For example of the wrong type, or a number that is too large.
          isDamaged = true;
        }
        value == null ? unreadable++ : result.add(value);
      }
      return result;
    }

    final List<EventModel> readableEvents =
        readAll(events, (Map<String, dynamic> map) {
      if (EventModel.parseDay(map['date']) == null) return null;
      final EventModel event = EventModel.fromJson(map);
      return _lacksFields(map, event.toJson())
          ? event.copyWith(updatedAt: _justBefore(event.updatedAt))
          : event;
    });
    final List<HabitModel> readableHabits =
        readAll(habits, (Map<String, dynamic> map) {
      if (((map['checkIns'] as List?) ?? const <dynamic>[])
          .any((dynamic day) => HabitModel.parseDay(day) == null)) {
        return null;
      }
      final HabitModel habit = HabitModel.fromJson(map);
      return _lacksFields(map, habit.toJson())
          ? habit.copyWith(
              updatedAt: _justBefore(habit.updatedAt),
              hasDayLog: habit.hasDayLog)
          : habit;
    });
    final List<Folder> readableFolders =
        readAll(folders, (Map<String, dynamic> map) {
      final Folder folder = Folder.fromMap(map);
      final Map<String, dynamic> complete = folder.toJson();
      // Fails for what could not be saved, such as a number that is too large.
      jsonEncode(complete);
      return _lacksFields(map, complete)
          ? folder.copyWith(updatedAt: _justBefore(folder.updatedAt))
          : folder;
    });
    final List<CareTask> readableCare =
        readAll(care, (Map<String, dynamic> map) {
      final CareTask task = CareTask.fromMap(map);
      // One from a newer version is kept, but not one that was spoiled.
      if (task.needs <= CareTask.format && !task.isUnderstood) return null;
      final Map<String, dynamic> complete = task.toJson();
      // Fails for what could not be saved, as for a folder.
      jsonEncode(complete);
      return _lacksFields(map, complete)
          ? task.changedAt(_justBefore(task.updatedAt))
          : task;
    });
    if (isDamaged &&
        readableEvents.isEmpty &&
        readableHabits.isEmpty &&
        readableFolders.isEmpty &&
        readableCare.isEmpty) {
      throw const FormatException('This backup file is damaged.');
    }
    return BackupData(
      events: readableEvents,
      habits: readableHabits,
      folders: readableFolders,
      care: readableCare,
      unreadable: unreadable,
    );
  }

  /// Whether the file does not say everything about an item, because an older
  /// version wrote it or a spreadsheet program spoiled a cell.
  static bool _lacksFields(
          Map<String, dynamic> map, Map<String, dynamic> complete) =>
      complete.keys.any((String field) => !map.containsKey(field));

  /// Makes an incomplete item count as older than a complete one of the same
  /// time, so that its defaults do not replace what is known here.
  static DateTime _justBefore(DateTime time) => time.year <= 1970
      ? time
      : time.subtract(const Duration(milliseconds: 1));

  /// Half an emoji cannot be shown and would break the screen it is on.
  static dynamic _wellFormed(dynamic value) => switch (value) {
        final String text => text.replaceAll(
            RegExp(r'[\uD800-\uDFFF]', unicode: true), '\uFFFD'),
        final List<dynamic> list => list.map(_wellFormed).toList(),
        final Map<dynamic, dynamic> map => map.map((dynamic key, dynamic item) =>
            MapEntry<dynamic, dynamic>(key, _wellFormed(item))),
        _ => value,
      };

  bool _looksEncryptedPayload(Map<String, dynamic> decoded) {
    if (decoded['encrypted'] == true) {
      return true;
    }
    final dynamic payload = decoded['payload'];
    if (payload is Map && _looksRawCipherMap(_mapToStringDynamic(payload))) {
      return true;
    }
    return _looksRawCipherMap(decoded);
  }

  bool _looksRawCipherMap(Map<String, dynamic> map) {
    return map.containsKey('nonce') &&
        map.containsKey('ciphertext') &&
        map.containsKey('mac');
  }

  bool _looksLikeEventMap(Map<String, dynamic> map) {
    return map.containsKey('id') &&
        map.containsKey('title') &&
        map.containsKey('date');
  }

  bool _isEncryptedBackupRaw(String raw) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return false;
    }
    if (decoded is! Map) {
      return false;
    }
    return _looksEncryptedPayload(_mapToStringDynamic(decoded));
  }

  /// Older exports have fewer columns, so only the essential ones are required.
  bool _matchesCsvHeader(List<String> header) {
    return header.contains('id') &&
        header.contains('title') &&
        header.contains('createdAt') &&
        header.contains('updatedAt');
  }

  String _csvValue(List<dynamic> row, List<String> header, String column) {
    final int index = header.indexOf(column);
    if (index < 0 || index >= row.length) {
      return '';
    }
    return _unescapeCell(row[index].toString());
  }

  List<dynamic> _parseChecklist(String? raw) {
    if (raw == null) return <dynamic>[];
    try {
      final dynamic decoded = jsonDecode(raw);
      return decoded is List ? decoded : <dynamic>[raw];
    } on FormatException {
      return <dynamic>[raw];
    }
  }

  Map<dynamic, dynamic>? _parseMap(String? raw) {
    if (raw == null) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      return decoded is Map ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  /// What is in a cell, or its text if that is not JSON.
  dynamic _parseJson(dynamic cell) {
    try {
      return cell is String ? jsonDecode(cell) : cell;
    } on FormatException {
      return cell;
    }
  }

  // What spreadsheet programs make of true and false in other languages. In
  // capitals, as those of Turkish and Greek have no single small form.
  static const Set<String> _yes = <String>{
    'TRUE', '1', 'YES', //
    'WAHR', 'VRAI', 'VERDADERO', 'VERO', 'VERDADEIRO', 'WAAR', 'SANT', 'SAND',
    'SANN', 'TOSI', 'PRAWDA', 'PRAVDA', 'IGAZ', 'ADEVĂRAT', 'DOĞRU', 'ΑΛΗΘΕΣ',
    'ΑΛΗΘΗΣ', 'ИСТИНА', 'ІСТИНА', 'ISTINA',
  };
  static const Set<String> _no = <String>{
    'FALSE', '0', 'NO', //
    'FALSCH', 'FAUX', 'FALSO', 'ONWAAR', 'FALSKT', 'FALSK', 'USANN', 'EPÄTOSI',
    'FAŁSZ', 'NEPRAVDA', 'HAMIS', 'FALS', 'YANLIŞ', 'ΨΕΥΔΕΣ', 'ΨΕΥΔΗΣ', 'ЛОЖЬ',
    'ХИБНІСТЬ', 'LAŽ',
  };

  /// Null if it is neither.
  bool? _parseBool(String? cell) {
    final String word = (cell ?? '').trim().toUpperCase();
    return _yes.contains(word) ? true : (_no.contains(word) ? false : null);
  }

  List<int> _parseReminderDays(String raw) {
    if (raw.trim().isEmpty) {
      return <int>[];
    }
    return raw
        .split('|')
        .map((String part) => int.tryParse(part.trim()))
        .whereType<int>()
        .toList(growable: false);
  }

  Map<String, dynamic> _mapToStringDynamic(Map<dynamic, dynamic> map) {
    return map.map<String, dynamic>(
      (dynamic key, dynamic value) =>
          MapEntry<String, dynamic>(key.toString(), value),
    );
  }
}
