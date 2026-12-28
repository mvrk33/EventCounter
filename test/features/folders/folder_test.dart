import 'dart:io';

import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/folder_index.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/fake_devices.dart' show event, folder;
import '../../legacy/v143/event_model.dart' as v143;

void main() {
  /// From a version that has more fields, one more kind, and a list as colour.
  final Map<String, dynamic> newer = <String, dynamic>{
    ...folder('f1', categories: <String>['Pet']).toJson(),
    'kind': 'boat',
    'color': <int>[1, 2],
    'needs': 2,
    'sharedWith': <String, dynamic>{
      'names': <String>['Ann'],
    },
  };

  group('the folder of an event', () {
    final EventModel birthday = event('e').copyWith(category: 'Birthday');
    EventModel inFolder(String? id) => birthday.copyWith(folderId: () => id);

    test('is the chosen one, none, or the one of its category', () {
      final FolderIndex index = FolderIndex(<Folder>[
        folder('all birthdays', categories: <String>['Birthday']),
        folder('family'),
      ]);
      expect(index.folderOf(inFolder('family'))?.id, 'family');
      expect(index.folderOf(birthday)?.id, 'all birthdays');
      expect(index.folderOf(inFolder(null))?.id, 'all birthdays');
      expect(index.folderOf(inFolder(EventModel.noFolder)), isNull);
      // The folder was deleted.
      expect(index.folderOf(inFolder('gone')), isNull);
      expect(index.folderOf(event('other')), isNull);
    });

    test('is the oldest that wants the category, on every phone', () {
      Folder at(String id, int day) => Folder.fromMap(<String, dynamic>{
            ...folder(id, categories: <String>['Birthday']).toJson(),
            'createdAt': DateTime.utc(2026, 1, day).toIso8601String(),
          });
      final List<Folder> folders = <Folder>[at('c', 2), at('b', 1), at('a', 2)];
      for (final Iterable<Folder> order in <Iterable<Folder>>[
        folders,
        folders.reversed,
      ]) {
        expect(FolderIndex(order).folderOf(birthday)?.id, 'b');
      }
      expect(FolderIndex(<Folder>[folders[0], folders[2]]).folderOf(birthday)?.id,
          'a');
    });
  });

  group('an event', () {
    test('tells "never chosen" from "no folder"', () {
      final EventModel never = event('e');
      expect(never.hasFolderField, isFalse);
      expect(never.toJson().containsKey('folderId'), isFalse);
      for (final String? id in <String?>['f1', EventModel.noFolder, null]) {
        final EventModel chosen =
            EventModel.fromJson(never.copyWith(folderId: () => id).toJson());
        expect((chosen.folderId, chosen.hasFolderField), (id, true));
        // Other changes do not touch it.
        final EventModel renamed = chosen.copyWith(title: 'New');
        expect((renamed.folderId, renamed.hasFolderField), (id, true));
      }
    });

    test('keeps the folder that a sync brought while its form was open', () {
      final EventModel before = event('e');
      final EventModel latest = before.copyWith(folderId: () => 'f1');
      final EventModel saved =
          latest.withEdits(before, before.copyWith(title: 'New'));
      expect((saved.title, saved.folderId), ('New', 'f1'));
      expect(before.withEdits(before, before).hasFolderField, isFalse);
      expect(
          latest
              .withEdits(latest, latest.copyWith(folderId: () => 'f2'))
              .folderId,
          'f2');
    });
  });

  group('a folder from a newer version', () {
    test('keeps what this one cannot read', () {
      final Folder read = Folder.fromMap(newer);
      expect(read.canEdit, isFalse);
      expect(read.kind, FolderKind.own);
      expect(read.name, 'Family');
      expect(read.copyWith(order: 3).toJson(),
          <String, dynamic>{...newer, 'order': 3});
    });

    test('never stops the others from being read', () {
      for (final String field in folder('f1').toJson().keys) {
        for (final Object? odd in <Object?>[
          null, 'text', 1, 1.5, true, <int>[1], <String, int>{'a': 1}, //
        ]) {
          expect(
              () => Folder.fromMap(<String, dynamic>{
                    ...folder('f1').toJson(),
                    field: odd,
                  }).toJson(),
              returnsNormally);
        }
      }
      // An id of another type must not come back beside the right one.
      final Folder numbered = Folder.fromMap(<String, dynamic>{
        ...folder('f1').toJson(), 'id': 5, 'updatedAt': 7, //
      });
      final Map<String, dynamic> saved = numbered.copyWith(id: 'f2').toJson();
      expect(numbered.id, '5');
      expect(saved['id'], 'f2');
      expect(numbered.updatedAt, DateTime(1970));
      expect(saved['updatedAt'], isA<String>());
      // An unknown age must not win over the copy on this device.
      expect(Folder.fromMap(const <String, dynamic>{}).updatedAt,
          DateTime(1970));
    });
  });

  group('the files on the phone', () {
    late Directory dir;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('folder_test');
      Hive
        ..init(dir.path)
        ..registerAdapter<EventModel>(EventModelAdapter(), override: true)
        ..registerAdapter<Folder>(FolderAdapter(), override: true);
    });

    tearDown(() async {
      await Hive.close();
      dir.deleteSync(recursive: true);
    });

    test('keep every field of a folder', () async {
      final Folder full = folder('f1', categories: <String>['Pet', 'Größe'])
          .copyWith(order: 2, hideNames: true);
      Box<Folder> box = await Hive.openBox<Folder>('folders');
      await box.put('f1', full);
      await box.put('f2', Folder.fromMap(newer));
      await box.close();
      box = await Hive.openBox<Folder>('folders');
      expect(box.get('f1')!.toJson(), full.toJson());
      expect(box.get('f2')!.toJson(), newer);
    });

    test('of events can be read by 1.4.3, and by this version after it',
        () async {
      Box<EventModel> box = await Hive.openBox<EventModel>('events');
      await box.putAll(<String, EventModel>{
        'in': event('in').copyWith(folderId: () => 'f1'),
        'none': event('none').copyWith(folderId: () => EventModel.noFolder),
        'back': event('back').copyWith(folderId: () => null),
        'never': event('never'),
      });
      await box.close();
      box = await Hive.openBox<EventModel>('events');
      expect(
          box.values.map((EventModel e) => (e.id, e.folderId, e.hasFolderField)),
          unorderedEquals(<(String, String?, bool)>[
            ('in', 'f1', true),
            ('none', EventModel.noFolder, true),
            ('back', null, true),
            ('never', null, false),
          ]));
      await box.close();

      Hive.registerAdapter<v143.EventModel>(v143.EventModelAdapter(),
          override: true);
      final Box<v143.EventModel> old =
          await Hive.openBox<v143.EventModel>('events');
      expect(old.length, 4);
      expect(old.get('in')!.title, 'Secret party');
      await old.put('in', old.get('in')!.copyWith(title: 'Renamed'));
      await old.close();

      Hive.registerAdapter<EventModel>(EventModelAdapter(), override: true);
      box = await Hive.openBox<EventModel>('events');
      expect(box.get('in')!.title, 'Renamed');
      expect(box.get('in')!.hasFolderField, isFalse);
      expect(box.get('none')!.folderId, EventModel.noFolder);
    });
  });
}
