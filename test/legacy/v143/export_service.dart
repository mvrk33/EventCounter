// Copied from version 1.4.3 for the tests. Only the imports differ.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'package:event_counter/core/pin_security_service.dart';
import 'habit_model.dart';
import 'event_model.dart';

/// Everything a backup file can hold.
class BackupData {
  const BackupData({
    this.events = const <EventModel>[],
    this.habits = const <HabitModel>[],
    this.unreadable = 0,
  });

  final List<EventModel> events;
  final List<HabitModel> habits;

  /// Items that were left out because something in them could not be read, for
  /// example a date after a spreadsheet program changed how dates are written.
  final int unreadable;

  bool get isEmpty => events.isEmpty && habits.isEmpty;
}

class ExportService {
  const ExportService();

  /// One table for both kinds of rows; cells that do not apply stay empty.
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
  ];

  static const String _eventRow = 'event';
  static const String _habitRow = 'habit';

  String buildJson(BackupData data) {
    return jsonEncode(<String, dynamic>{
      'formatVersion': 2,
      'events': data.events
          .map((EventModel e) => e.toJson())
          .toList(growable: false),
      'habits': data.habits
          .map((HabitModel h) => h.toJson())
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
          }),
      ...data.habits.map((HabitModel h) => <String, dynamic>{
            ...h.toJson(),
            'type': _habitRow,
            'dayLog': jsonEncode(h.dayLog),
            'checkIns':
                (h.toJson()['checkIns'] as List<String>).join('|'),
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

  Future<BackupData> importFromPicker({
    PinSecurityService? security,
    String? passphraseForRestore,
  }) async {
    final PlatformFile? picked = await FilePicker.pickFile();
    if (picked == null) {
      return const BackupData();
    }
    if ((picked.lengthSync() ?? 0) > _maxFileBytes) throw _tooLarge;
    final String raw = decodeText(await readLimited(picked.readAsByteStream()));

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
      return _backupFrom(decoded, const <dynamic>[]);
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
    if (eventsNode is List<dynamic> || habitsNode is List<dynamic>) {
      return _backupFrom(
        eventsNode is List<dynamic> ? eventsNode : const <dynamic>[],
        habitsNode is List<dynamic> ? habitsNode : const <dynamic>[],
      );
    }

    if (_looksLikeEventMap(map)) {
      return _backupFrom(<dynamic>[map], const <dynamic>[]);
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
    final String normalized = raw
        .replaceFirst(RegExp('^\uFEFF'), '')
        .replaceAllMapped(RegExp(r'"[^"]*"|\r\n?'),
            (Match m) => m[0]!.startsWith('"') ? m[0]! : '\n')
        .replaceFirst(RegExp(r'\n+$'), '');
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
    int unreadable = 0;
    for (final List<dynamic> row in rows.skip(1)) {
      if (row.every((dynamic value) => value.toString().trim().isEmpty)) {
        continue;
      }
      if (identical(row, rows.last) && row.length < header.length) {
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
      ]) {
        convert(column, (String? cell) => int.tryParse(cell ?? ''));
      }
      // What a program that cannot store emojis leaves of them.
      convert('emoji',
          (String? cell) => RegExp(r'^\?+$').hasMatch(cell ?? '') ? null : cell);
      if (item['type'] == _habitRow) {
        convert('checkIns', (String? cell) => cell?.split('|'));
        convert('dayLog', _parseMap);
        habits.add(item);
        continue;
      }
      for (final String column in <String>[
        'isPinned',
        'liveNotification',
        'requiresTravel',
      ]) {
        convert(column, (String? cell) => _parseBool(cell ?? ''));
      }
      convert('reminderDays', (String? cell) => _parseReminderDays(cell ?? ''));
      convert('checklist', _parseChecklist);
      convert('checklistDone', _parseChecklist);
      events.add(item);
    }

    return _backupFrom(events, habits, unreadable: unreadable);
  }

  /// Leaves out items that cannot be read, for example because of their date.
  /// Guessing one would move the event or lose check-ins, and could replace a
  /// correct copy on this device.
  BackupData _backupFrom(List<dynamic> events, List<dynamic> habits,
      {int unreadable = 0}) {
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
    if (isDamaged && readableEvents.isEmpty && readableHabits.isEmpty) {
      throw const FormatException('This backup file is damaged.');
    }
    return BackupData(
      events: readableEvents,
      habits: readableHabits,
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

  bool _parseBool(String value) {
    final String normalized = value.trim().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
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
