import 'dart:convert';
import 'dart:io';

import 'package:event_counter/core/pin_security_service.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/export_service.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

class _FakePinSecurityService extends PinSecurityService {
  _FakePinSecurityService() : super(settingsBox: null);

  @override
  Future<String?> decryptString(Map<String, dynamic> payload) async {
    return payload['ciphertext']?.toString();
  }

  @override
  String? get passphraseBackupSalt => 'fake_salt';

  @override
  Future<Map<String, String>?> encryptStringWithPassphrase(
    String clearText,
    String passphrase, {
    required String salt,
  }) async {
    // Fake encryption that just returns the plaintext as ciphertext
    return <String, String>{
      'nonce': 'n_pass',
      'ciphertext': clearText,
      'mac': 'm_pass',
    };
  }

  @override
  Future<String?> decryptStringWithPassphrase(
    Map<String, dynamic> payload,
    String passphrase, {
    required String salt,
  }) async {
    // Fake decryption that returns ciphertext as plaintext if passphrase is correct
    if (passphrase == 'correct_pass') {
      return payload['ciphertext']?.toString();
    }
    return null; // Wrong passphrase
  }
}

void main() {
  group('ExportService backup parsing', () {
    const ExportService service = ExportService();

    Map<String, dynamic> sampleEventJson() {
      return <String, dynamic>{
        'id': 'e1',
        'title': 'Birthday',
        'date': '2026-04-20T00:00:00.000',
        'category': 'Personal',
        'color': 4280391411,
        'emoji': '🎂',
        'notes': 'Cake day',
        'mode': 'countdown',
        'countUnit': 'days',
        'isPinned': true,
        'reminderDays': <int>[1, 3],
        'createdAt': '2026-04-01T10:00:00.000',
        'updatedAt': '2026-04-10T10:00:00.000',
      };
    }

    test('parses plain JSON list backup', () async {
      final String raw = jsonEncode(<Map<String, dynamic>>[sampleEventJson()]);

      final parsed = await service.parseBackup(raw);

      expect(parsed.events, hasLength(1));
      expect(parsed.events.first.title, 'Birthday');
    });

    test('parses encrypted JSON wrapper backup', () async {
      final _FakePinSecurityService security = _FakePinSecurityService();
      final String clearPayload =
          jsonEncode(<Map<String, dynamic>>[sampleEventJson()]);
      final String raw = jsonEncode(<String, dynamic>{
        'encrypted': true,
        'version': 1,
        'payload': <String, String>{
          'nonce': 'n',
          'ciphertext': clearPayload,
          'mac': 'm',
        },
      });

      final parsed =
          await service.parseBackup(raw, security: security);

      expect(parsed.events, hasLength(1));
      expect(parsed.events.first.id, 'e1');
    });

    test('parses passphrase-encrypted JSON backup', () async {
      final _FakePinSecurityService security =
          _FakePinSecurityService();
      final String clearPayload =
          jsonEncode(<Map<String, dynamic>>[sampleEventJson()]);
      final String raw = jsonEncode(<String, dynamic>{
        'encrypted': true,
        'version': 2,
        'type': 'passphrase',
        'salt': 'fake_salt',
        'payload': <String, String>{
          'nonce': 'n_pass',
          'ciphertext': clearPayload,
          'mac': 'm_pass',
        },
      });

      final parsed = await service.parseBackup(
        raw,
        security: security,
        passphraseForRestore: 'correct_pass',
      );

      expect(parsed.events, hasLength(1));
      expect(parsed.events.first.id, 'e1');
    });

    test('rejects passphrase-encrypted backup with wrong passphrase', () async {
      final _FakePinSecurityService security =
          _FakePinSecurityService();
      final String clearPayload =
          jsonEncode(<Map<String, dynamic>>[sampleEventJson()]);
      final String raw = jsonEncode(<String, dynamic>{
        'encrypted': true,
        'version': 2,
        'type': 'passphrase',
        'salt': 'fake_salt',
        'payload': <String, String>{
          'nonce': 'n_pass',
          'ciphertext': clearPayload,
          'mac': 'm_pass',
        },
      });

      final parsed = await service.parseBackup(
        raw,
        security: security,
        passphraseForRestore: 'wrong_pass',
      );

      expect(parsed.isEmpty, isTrue);
    });

    test('parses CSV backup', () async {
      const String csv =
          'id,title,date,category,color,emoji,notes,mode,countUnit,isPinned,reminderDays,createdAt,updatedAt\n'
          'e1,Birthday,2026-04-20T00:00:00.000,Personal,4280391411,🎂,Cake day,countdown,days,true,1|3,2026-04-01T10:00:00.000,2026-04-10T10:00:00.000\n';

      final parsed = await service.parseBackup(csv);

      expect(parsed.events, hasLength(1));
      expect(parsed.events.first.reminderDays, <int>[1, 3]);
      expect(parsed.events.first.isPinned, isTrue);
    });

    final EventModel fullEvent = EventModel(
      id: 'e1',
      title: '007',
      date: DateTime(2020, 2, 29),
      category: 'Birthday',
      color: 0xFF2196F3,
      emoji: '🎂',
      notes: 'Line one, with "quotes"\nLine two',
      mode: EventMode.countup,
      reminderDays: const <int>[0, 10],
      countUnit: EventCountUnit.years,
      isPinned: true,
      createdAt: DateTime(2020),
      updatedAt: DateTime(2021, 1, 1, 10, 30),
      recurrence: EventRecurrence.yearly,
      liveNotification: true,
      mood: 'High Energy',
      checklist: const <String>['Cake | candles', 'Call, then "sing"'],
      checklistDone: const <String>['Cake | candles'],
      requiresTravel: true,
      visualTheme: 'party',
      duration: const Duration(minutes: 90),
      folderId: 'f1',
      other: const <String, dynamic>{
        'place': <String, dynamic>{'name': 'Rome, "old" town'},
      },
    );
    final EventModel plainEvent = EventModel(
      id: 'e2',
      title: 'Plain',
      date: DateTime(2030),
      category: 'Other',
      color: 0xFF000000,
      emoji: '📌',
      notes: '',
      mode: EventMode.countdown,
      reminderDays: const <int>[],
      countUnit: EventCountUnit.days,
      createdAt: DateTime(2020),
      updatedAt: DateTime(2021),
    );
    HabitModel habit(String id, List<DateTime> checkIns) => HabitModel(
          id: id,
          title: 'Read',
          color: 0xFF4CAF50,
          emoji: '📚',
          checkIns: checkIns,
          currentStreak: checkIns.length,
          longestStreak: 5,
          createdAt: DateTime(2020),
          updatedAt: DateTime(2021),
          other: const <String, dynamic>{'goal': 3},
        );
    final BackupData full = BackupData(
      events: <EventModel>[fullEvent, plainEvent],
      habits: <HabitModel>[
        habit('h1', <DateTime>[DateTime(2021, 1, 1), DateTime(2021, 1, 2)]),
        habit('h2', <DateTime>[]),
      ],
    );

    for (final (String name, String Function(BackupData) build)
        in <(String, String Function(BackupData))>[
      ('JSON', service.buildJson),
      ('CSV', service.buildCsv),
    ]) {
      test('$name export restores every field of events and habits', () async {
        final BackupData parsed = await service.parseBackup(build(full));

        expect(parsed.events.map((EventModel e) => e.toJson()),
            full.events.map((EventModel e) => e.toJson()));
        expect(parsed.habits.map((HabitModel h) => h.toJson()),
            full.habits.map((HabitModel h) => h.toJson()));
      });

      test('$name export works with habits only', () async {
        final BackupData parsed = await service
            .parseBackup(build(BackupData(habits: full.habits)));

        expect(parsed.events, isEmpty);
        expect(parsed.habits, hasLength(2));
      });
    }

    test('storage on the phone keeps every field as well', () async {
      Hive.registerAdapter(EventModelAdapter());
      Hive.registerAdapter(HabitModelAdapter());
      final Directory dir = Directory.systemTemp.createTempSync('fields_test');
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        dir.deleteSync(recursive: true);
      });
      final Box<EventModel> events = await Hive.openBox<EventModel>('events');
      final Box<HabitModel> habits = await Hive.openBox<HabitModel>('habits');
      await events.addAll(full.events);
      await habits.addAll(full.habits);
      await Hive.close();
      expect(
          (await Hive.openBox<EventModel>('events'))
              .values
              .map((EventModel e) => e.toJson()),
          full.events.map((EventModel e) => e.toJson()));
      expect(
          (await Hive.openBox<HabitModel>('habits'))
              .values
              .map((HabitModel h) => h.toJson()),
          full.habits.map((HabitModel h) => h.toJson()));
    });

    test('CSV quotes a lone carriage return', () {
      final BackupData data = BackupData(
          events: <EventModel>[plainEvent.copyWith(notes: 'one\rtwo')]);
      expect(service.buildCsv(data), contains('"one\rtwo"'));
    });

    test('reports a damaged backup', () {
      expect(
        service.parseBackup('{"events":[{"id":"e1","date":"2026-01-01","reminderDays":"x"}]}'),
        throwsFormatException,
      );
    });
  });

  group('PinSecurityService passphrase encryption', () {
    test('encryptStringWithPassphrase and decryptStringWithPassphrase work',
        () async {
      final security = PinSecurityService(settingsBox: null);
      const String clearText = 'Hello, passphrase-protected backup!';
      const String passphrase = 'my_secure_passphrase';
      const String salt = 'my_unique_salt';

      final Map<String, String>? encrypted =
          await security.encryptStringWithPassphrase(
        clearText,
        passphrase,
        salt: salt,
      );

      expect(encrypted, isNotNull);
      expect(encrypted, containsPair('nonce', anything));
      expect(encrypted, containsPair('ciphertext', anything));
      expect(encrypted, containsPair('mac', anything));

      final String? decrypted = await security.decryptStringWithPassphrase(
        encrypted!,
        passphrase,
        salt: salt,
      );

      expect(decrypted, clearText);
    });

    test('decryptStringWithPassphrase fails with wrong passphrase', () async {
      final security = PinSecurityService(settingsBox: null);
      const String clearText = 'Secret data';
      const String passphrase = 'correct_passphrase';
      const String salt = 'salt123';

      final Map<String, String>? encrypted =
          await security.encryptStringWithPassphrase(
        clearText,
        passphrase,
        salt: salt,
      );

      final String? decrypted = await security.decryptStringWithPassphrase(
        encrypted!,
        'wrong_passphrase',
        salt: salt,
      );

      expect(decrypted, isNull);
    });
  });

  test('dates rewritten by a spreadsheet are reported, not guessed', () async {
    const ExportService service = ExportService();
    final BackupData parsed = await service.parseBackup(
        'type,id,title,date,checkIns,createdAt,updatedAt\n'
        'event,ok,A,2026-05-01T00:00:00.000,,2026-01-01,1/2/2026 10:00\n'
        'event,bad,B,5/1/2026,,2026-01-01,2026-01-01\n'
        'habit,h,C,,1/2/2026,2026-01-01,2026-01-01\n');
    expect(parsed.events.single.id, 'ok');
    expect(parsed.events.single.date, DateTime(2026, 5));
    // An unknown age must not win over the copy on this device.
    expect(parsed.events.single.updatedAt, DateTime(1970));
    expect(parsed.habits, isEmpty);
    expect(parsed.unreadable, 2);
  });
}
