import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import '../../../shared/utils/date_helpers.dart';

/// What a folder is for. Only selects what is suggested for it. The names must
/// never change, as they are saved.
enum FolderKind {
  birthdays('Birthdays', '🎂', 0xFFE91E63, <String>['Birthday'], 'birthday'),
  home('Home', '🏠', 0xFF795548, <String>['Home'], 'home event'),
  health('Health', '🩺', 0xFF43A047, <String>['Health'], 'health event'),
  pet('Pet', '🐾', 0xFFFF9800, <String>['Pet'], 'pet event'),
  car('Car', '🚗', 0xFF1976D2, <String>['Vehicle'], 'car event'),
  own('My folder', '📁', 0xFF607D8B, <String>[], 'event');

  const FolderKind(
      this.title, this.emoji, this.color, this.categories, this._noun);

  /// The suggested name.
  final String title;
  final String emoji;
  final int color;

  /// The categories such a folder usually collects.
  final List<String> categories;
  final String _noun;

  /// For example "3 birthdays".
  String count(int events) => DateHelpers.plural(events, _noun);

  /// The first folder of a kind always has this id. So two phones that make one
  /// without a connection end up with one folder, and not with two.
  String get firstId => 'kind-$name';
}

class FolderFields {
  const FolderFields._();

  static const String id = 'id';
  static const String name = 'name';
  static const String emoji = 'emoji';
  static const String color = 'color';
  static const String kind = 'kind';
  static const String categories = 'categories';
  static const String order = 'order';
  static const String hideNames = 'hideNames';
  static const String createdAt = 'createdAt';
  static const String updatedAt = 'updatedAt';
  static const String needs = 'needs';
}

/// A folder for events. Which events are in it is worked out from them, see
/// [FolderIndex].
class Folder {
  const Folder({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    required this.kindName,
    this.categories = const <String>[],
    this.order = 0,
    this.hideNames = false,
    required this.createdAt,
    required this.updatedAt,
    this.needs = 1,
    this.other = const <String, dynamic>{},
  });

  final String id;
  final String name;
  final String emoji;
  final int color;

  /// The name of a [FolderKind]. Kept as it is, as a newer version of the app
  /// may have kinds that this one does not know.
  final String kindName;

  /// Events of these categories are in this folder unless the user chose
  /// another one, or none, for them.
  final List<String> categories;
  final int order;

  /// Whether notifications must not say what is in this folder.
  final bool hideNames;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The lowest [format] that can edit this folder.
  final int needs;

  /// What this version cannot read. It is kept and written back, so that nothing
  /// from a newer version gets lost.
  final Map<String, dynamic> other;

  /// Raise this when older versions would do harm by editing a folder.
  static const int format = 1;

  /// If false, the app has to be updated to change this folder.
  bool get canEdit => needs <= format;

  FolderKind get kind =>
      FolderKind.values.asNameMap()[kindName] ?? FolderKind.own;

  Folder copyWith({
    String? id,
    String? name,
    String? emoji,
    int? color,
    List<String>? categories,
    int? order,
    bool? hideNames,
    DateTime? updatedAt,
  }) {
    return Folder(
      id: id ?? this.id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      color: color ?? this.color,
      kindName: kindName,
      categories: categories ?? this.categories,
      order: order ?? this.order,
      hideNames: hideNames ?? this.hideNames,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      needs: needs,
      other: other,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      FolderFields.id: id,
      FolderFields.name: name,
      FolderFields.emoji: emoji,
      FolderFields.color: color,
      FolderFields.kind: kindName,
      FolderFields.categories: categories,
      FolderFields.order: order,
      FolderFields.hideNames: hideNames,
      // In UTC, so that a file can be read in another time zone.
      FolderFields.createdAt: createdAt.toUtc().toIso8601String(),
      FolderFields.updatedAt: updatedAt.toUtc().toIso8601String(),
      FolderFields.needs: needs,
      ...other,
    };
  }

  /// Reads whatever it can. An error here would stop the sync of the events as
  /// well, or make all folders unreadable.
  factory Folder.fromMap(Map<dynamic, dynamic> map) {
    final Map<String, dynamic> other = <String, dynamic>{
      for (final MapEntry<dynamic, dynamic> field in map.entries)
        if (field.value != null) field.key.toString(): field.value,
    };
    // Leaves a value of another type in [other].
    T? take<T extends Object>(String field) =>
        other[field] is T ? other.remove(field) as T : null;
    DateTime? takeMoment(String field) =>
        DateTime.tryParse(take<String>(field) ?? '')?.toLocal();

    // An unknown age must never replace a newer copy.
    final DateTime updatedAt =
        takeMoment(FolderFields.updatedAt) ?? DateTime(1970);
    // In [other], these would replace the right ones when it is saved. The time
    // of a document in the cloud could not even be saved.
    final String id = (other.remove(FolderFields.id) ?? '').toString();
    other.remove(FolderFields.updatedAt);
    return Folder(
      id: id,
      name: take<String>(FolderFields.name) ?? '',
      emoji: take<String>(FolderFields.emoji) ?? FolderKind.own.emoji,
      color: take<int>(FolderFields.color) ?? FolderKind.own.color,
      kindName: take<String>(FolderFields.kind) ?? FolderKind.own.name,
      categories: <String>[
        for (final dynamic category
            in take<List<dynamic>>(FolderFields.categories) ?? <dynamic>[])
          category.toString(),
      ],
      order: take<int>(FolderFields.order) ?? 0,
      hideNames: take<bool>(FolderFields.hideNames) ?? false,
      createdAt: takeMoment(FolderFields.createdAt) ?? updatedAt,
      updatedAt: updatedAt,
      needs: take<int>(FolderFields.needs) ?? 1,
      other: other,
    );
  }
}

/// Saves a folder as JSON in a single field, as that already keeps what a newer
/// version has added.
class FolderAdapter extends TypeAdapter<Folder> {
  @override
  final int typeId = 3;

  @override
  Folder read(BinaryReader reader) {
    final int numOfFields = reader.readByte();
    final Map<int, dynamic> fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Folder.fromMap(
        jsonDecode(fields[0] as String) as Map<String, dynamic>);
  }

  @override
  void write(BinaryWriter writer, Folder obj) {
    writer
      ..writeByte(1)
      ..writeByte(0)
      ..write(jsonEncode(obj.toJson()));
  }
}
