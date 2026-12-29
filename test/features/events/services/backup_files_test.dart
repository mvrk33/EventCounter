import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/services/export_service.dart';
import 'package:event_counter/features/habits/models/habit_model.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/fake_devices.dart';

/// Copies the chosen file into a folder of the app, as on a phone.
class _FakePicker extends FilePickerPlatform {
  _FakePicker(this.copy);

  final File copy;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async =>
      _PickedFile(copy);

  @override
  Future<void> clearTemporaryFiles() => copy.delete();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

base class _PickedFile extends PlatformFile {
  _PickedFile(this._file);

  final File _file;

  @override
  String get name => 'backup.json';

  @override
  Uri get uri => _file.uri;

  @override
  int? lengthSync() => _file.lengthSync();

  @override
  Stream<Uint8List> readAsByteStream() =>
      _file.openRead().map(Uint8List.fromList);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Backup files that other programs have changed, that are damaged, or that are
/// meant to do harm.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ExportService service = ExportService();

  Future<BackupData> open(List<int> bytes) =>
      service.parseBackup(ExportService.decodeText(bytes));

  const String table = 'type,id,title,date,createdAt,updatedAt\r\n'
      'event,e1,Müller,2026-01-01,2026-01-01,2026-01-01\r\n';

  List<int> utf16(String text, {required bool littleEndian}) => <int>[
        for (final int unit in '\uFEFF$text'.codeUnits)
          ...littleEndian
              ? <int>[unit & 0xFF, unit >> 8]
              : <int>[unit >> 8, unit & 0xFF],
      ];

  final Map<String, List<int>> saved = <String, List<int>>{
    'with semicolons': utf8.encode(table.replaceAll(',', ';')),
    'with tabs': utf8.encode(table.replaceAll(',', '\t')),
    'with old Mac line ends': utf8.encode(table.replaceAll('\r\n', '\r')),
    'in Windows-1252': latin1.encode(table),
    'in UTF-16': utf16(table, littleEndian: true),
    'in big-endian UTF-16': utf16(table, littleEndian: false),
  };
  saved.forEach((String how, List<int> bytes) {
    test('reads a table saved $how', () async {
      expect((await open(bytes)).events.single.title, 'Müller');
    });
  });

  test('text keeps its characters in every format', () async {
    for (final String text in <String>[
      'one\r\ntwo\rthree\n',
      '=1+1', '+49', '-5', '@SUM(A1)', '\tx', "'=1", "'quoted'", //
      '"a", b; c', '🎂 مرحبا', ' ',
    ]) {
      final BackupData data = BackupData(events: <EventModel>[
        event('e1', title: text).copyWith(notes: text, checklist: <String>[text]),
      ]);
      for (final String raw in <String>[
        service.buildCsv(data),
        service.buildJson(data),
      ]) {
        final EventModel read = (await open(utf8.encode(raw))).events.single;
        expect(read.toJson(), data.events.single.toJson());
      }
    }
  });

  test('one damaged byte does not change the other characters', () async {
    final List<int> bytes =
        utf8.encode(table.replaceFirst('Müller', 'Müller xx Köln 🎂'));
    bytes[bytes.indexOf(0x78)] = 0xFF;
    expect((await open(bytes)).events.single.title, 'Müller \uFFFDx Köln 🎂');

    // In Windows-1252, this has two neighbours that are also valid UTF-8.
    const String title = '«CAFÉ» Müller, Köln';
    final List<int> windows =
        latin1.encode(table.replaceFirst('Müller', '"$title"'));
    expect((await open(windows)).events.single.title, title);
  });

  test('a spreadsheet program does not run what is in a cell', () {
    final String csv = service.buildCsv(BackupData(events: <EventModel>[
      event('e1', title: '=HYPERLINK("http://x")').copyWith(notes: '@x'),
    ]));
    expect(csv, contains('"\'=HYPERLINK('));
    expect(csv, contains(",'@x,"));
  });

  test('one unreadable item does not stop the others', () async {
    final Map<String, dynamic> good = event('e1').toJson();
    final String raw = jsonEncode(<dynamic>[
      good,
      <String, dynamic>{...good, 'color': 'blue'},
      <String, dynamic>{...good, 'reminderDays': <dynamic>['@']},
      null,
    ]).replaceFirst('"@"', '1e999');
    final BackupData data = await service.parseBackup(raw);
    expect((data.events.length, data.unreadable), (1, 3));
  });

  test('a table that was cut off never loses check-ins silently', () async {
    final String csv = service.buildCsv(BackupData(habits: <HabitModel>[
      habit('h1', checkIns: <DateTime>[
        for (int day = 1; day < 9; day++) DateTime(2026, 1, day),
      ]),
    ]));
    for (int length = csv.indexOf('habit'); length < csv.length; length++) {
      final BackupData data = await service.parseBackup(csv.substring(0, length));
      expect(data.habits.every((HabitModel h) => h.checkIns.length == 8), isTrue);
      expect(data.habits.length + data.unreadable, lessThanOrEqualTo(1));
    }
  });

  test('a table is whole if its last line is, also when that is short',
      () async {
    // Excel leaves out the separators of empty cells at the end of later rows.
    const String excel = 'type,id,title,date,createdAt,updatedAt,folderId,log\r\n'
        'event,e1,One,2026-01-01,2026-01-01,2026-01-01,,\r\n'
        'event,e2,Two,2026-01-02,2026-01-01,2026-01-01\r\n';
    final BackupData data = await open(utf8.encode(excel));
    expect((data.events.length, data.unreadable), (2, 0));

    // A line that ends inside a text does not.
    final BackupData cut = await open(
        utf8.encode(excel.replaceFirst('Two,2026-01-02', '"Two\r\nlines')));
    expect((cut.events.length, cut.unreadable), (1, 1));
  });

  test('half an emoji is replaced, as it cannot be shown', () async {
    final BackupData data = await service.parseBackup(
        r'[{"id":"e1","title":"Party \ud83c","date":"2026-01-01"}]');
    expect(data.events.single.title, 'Party \uFFFD');
  });

  test('refuses a file that is too large before reading all of it', () async {
    int sent = 0;
    Stream<List<int>> endless() async* {
      while (true) {
        sent++;
        yield Uint8List(1024 * 1024);
      }
    }

    await expectLater(
        ExportService.readLimited(endless()), throwsFormatException);
    expect(sent, lessThan(30));
  });

  test('no copy of an imported file is left', () async {
    final Directory dir = Directory.systemTemp.createTempSync('import_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File copy = File('${dir.path}/backup.json');
    FilePickerPlatform.instance = _FakePicker(copy);

    copy.writeAsStringSync(
        service.buildJson(BackupData(events: <EventModel>[event('e1')])));
    expect((await service.importFromPicker())!.events, hasLength(1));
    expect(copy.existsSync(), isFalse);

    copy.writeAsStringSync('{"events": [1]}');
    await expectLater(service.importFromPicker(), throwsFormatException);
    expect(copy.existsSync(), isFalse);
  });

  test('exports are written to the temporary folder only', () async {
    final Directory dir = Directory.systemTemp.createTempSync('export_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (MethodCall call) async => call.method == 'getTemporaryDirectory'
                ? dir.path
                : throw StateError(call.method));
    final BackupData data = BackupData(events: <EventModel>[event('e1')]);
    for (final File file in <File>[
      await service.exportJson(data),
      await service.exportCsv(data),
    ]) {
      expect(file.parent.path, dir.path);
      expect((await open(file.readAsBytesSync())).events, hasLength(1));
    }
  });
}
