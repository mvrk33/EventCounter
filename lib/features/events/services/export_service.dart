import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/pin_security_service.dart';
import '../../habits/models/habit_model.dart';
import '../models/event_model.dart';

/// Everything a backup file can hold.
class BackupData {
  const BackupData({
    this.events = const <EventModel>[],
    this.habits = const <HabitModel>[],
    this.unreadable = 0,
  });

  final List<EventModel> events;
  final List<HabitModel> habits;

  /// Items that were left out because a date in them could not be read, for
  /// example after a spreadsheet program changed how dates are written.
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
    'undone',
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
            'undone': h.undone.isEmpty ? '' : jsonEncode(h.undone),
            'checkIns':
                (h.toJson()['checkIns'] as List<String>).join('|'),
          }),
    ];
    return const ListToCsvConverter().convert(<List<dynamic>>[
      _csvHeader,
      ...items.map((Map<String, dynamic> item) =>
          _csvHeader.map((String column) => item[column] ?? '').toList()),
    ]);
  }

  Future<File> exportJson(
    BackupData data, {
    PinSecurityService? security,
    String? passphraseForBackup,
  }) async {
    final Directory dir = await getApplicationDocumentsDirectory();
    final File file = File('${dir.path}/event_counter_events.json');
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
    final Directory dir = await getApplicationDocumentsDirectory();
    final File file = File('${dir.path}/event_counter_events.csv');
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
    final String raw =
        utf8.decode(await picked.readAsBytes(), allowMalformed: true);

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
    List<List<dynamic>> rows;
    try {
      final String normalized = raw.replaceAll('\r\n', '\n').trim();
      rows = const CsvToListConverter(eol: '\n', shouldParseNumbers: false)
          .convert(normalized);
    } on FormatException {
      try {
        rows = const CsvToListConverter(shouldParseNumbers: false).convert(raw);
      } on FormatException {
        return const BackupData();
      }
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
    for (final List<dynamic> row in rows.skip(1)) {
      if (row.every((dynamic value) => value.toString().trim().isEmpty)) {
        continue;
      }
      // Leaving empty cells out lets the models apply their own defaults, which
      // also covers columns that older exports did not have.
      final Map<String, dynamic> item = <String, dynamic>{
        for (final String column in header)
          if (_csvValue(row, header, column).isNotEmpty)
            column: _csvValue(row, header, column),
      };
      for (final String column in <String>[
        'color',
        'durationMinutes',
        'currentStreak',
        'longestStreak',
      ]) {
        item[column] = int.tryParse(item[column]?.toString() ?? '');
      }
      if (item['type'] == _habitRow) {
        item['checkIns'] = item['checkIns']?.toString().split('|');
        item['undone'] = _parseMap(item['undone']?.toString());
        habits.add(item);
        continue;
      }
      for (final String column in <String>[
        'isPinned',
        'liveNotification',
        'requiresTravel',
      ]) {
        item[column] = _parseBool(item[column]?.toString() ?? '');
      }
      item['reminderDays'] =
          _parseReminderDays(item['reminderDays']?.toString() ?? '');
      item['checklist'] = _parseChecklist(item['checklist']?.toString());
      item['checklistDone'] =
          _parseChecklist(item['checklistDone']?.toString());
      events.add(item);
    }

    return _backupFrom(events, habits);
  }

  /// Leaves out items with an unreadable date. Guessing one would move the event
  /// or lose check-ins, and could replace a correct copy on this device.
  BackupData _backupFrom(List<dynamic> events, List<dynamic> habits) {
    final List<Map<String, dynamic>> eventMaps = events
        .whereType<Map>()
        .map(_mapToStringDynamic)
        .toList(growable: false);
    final List<Map<String, dynamic>> habitMaps = habits
        .whereType<Map>()
        .map(_mapToStringDynamic)
        .toList(growable: false);
    final List<EventModel> readableEvents = eventMaps
        .where((Map<String, dynamic> e) => EventModel.parseDay(e['date']) != null)
        .map(EventModel.fromJson)
        .toList(growable: false);
    final List<HabitModel> readableHabits = habitMaps
        .where((Map<String, dynamic> h) => ((h['checkIns'] as List?) ?? const [])
            .every((dynamic day) => HabitModel.parseDay(day) != null))
        .map(HabitModel.fromJson)
        .toList(growable: false);
    return BackupData(
      events: readableEvents,
      habits: readableHabits,
      unreadable: eventMaps.length +
          habitMaps.length -
          readableEvents.length -
          readableHabits.length,
    );
  }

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
    return row[index].toString();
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
