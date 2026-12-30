import 'dart:math';

import 'package:event_counter/features/care/care_line.dart';
import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/care_suggestions.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' show folder;
import 'care_lines.dart';

/// A Wednesday.
final DateTime _now = DateTime(2026, 12, 30, 15, 20);

String _read(String line) {
  final CareLine read = CareLine.read(line, _now);
  String clock(int t) => '${t ~/ 60}:${'${t % 60}'.padLeft(2, '0')}';
  String day(DateTime d) => '${d.year}-${d.month}-${d.day}'
      '${read.unit == CareUnit.hours && d.hour > 0 ? ' ${clock(d.hour * 60 + d.minute)}' : ''}';
  final String guess = read.guessesTimes ? '~' : '';
  return <String>[
    read.title,
    if (read.unit != null)
      '${read.every} ${read.unit!.name}${read.guessesRhythm ? '?' : ''}',
    if (read.times case final List<int> times)
      guess +
          times
              .map((int t) =>
                  '${clock(t)}${read.unsureTimes.contains(t) ? '?' : ''}')
              .join('+')
    else if (read.guessesTimes)
      guess,
    if (read.start case final DateTime start) 'from ${day(start)}',
    if (read.until case final DateTime until) 'until ${day(until)}',
    for (final MapEntry<String, CareDoubt> open in read.unclear.entries)
      '${open.value.name}: ${open.key}',
  ].join(' | ');
}

void main() {
  for (final MapEntry<String, String> line in careLines.entries) {
    test('reads "${line.key}"',
        () => expect(_read(line.key), line.value));
  }

  test('a phone with 24 hours means what it shows', () {
    CareLine read(String line) =>
        CareLine.read(line, _now, uses24Hours: true);
    expect(read('Tablet daily at 3:00').times, <int>[180]);
    expect(read('Tablet daily at 3:00').unsureTimes, isEmpty);
    // This is how people speak, also with such a phone.
    expect(read('Tablet daily at 8').unsureTimes, <int>{480});
    expect(read('Tablet every evening at 8:00').times, <int>[1200]);
  });

  test('a course has its full length if today is over', () {
    final DateTime early = DateTime(2026, 12, 30, 7);
    expect(CareLine.read('Tablet at 8 am for 5 days', early).until,
        DateTime(2027, 1, 3));
    expect(CareLine.read('Tablet at 8 am for 5 days', _now).until,
        DateTime(2027, 1, 4));
  });

  test('the last day of the month, whenever it is typed', () {
    for (final (DateTime now, DateTime first) in <(DateTime, DateTime)>[
      (DateTime(2027, 2, 1, 7), DateTime(2027, 2, 28)),
      (DateTime(2027, 4, 30, 7), DateTime(2027, 4, 30)),
      (DateTime(2027, 6, 5, 7), DateTime(2027, 6, 30)),
      (DateTime(2027, 7, 5, 7), DateTime(2027, 7, 31)),
      (DateTime(2028, 2, 5, 7), DateTime(2028, 2, 29)),
    ]) {
      final CareLine line =
          CareLine.read('Pay rent on the last day of every month', now);
      final CareTask task = CareTask(
        id: 'rent',
        title: line.title,
        emoji: '',
        color: 0,
        every: line.every!,
        unitName: line.unit!.name,
        fromName: CareFrom.plan.name,
        start: line.start!,
        since: now,
        createdAt: now,
        editedAt: now,
        updatedAt: now,
      );
      expect(careStatus(task, now).slot!.at, first, reason: '$now');
      expect(line.start!.day, 31);
    }
  });

  test('no line is too strange, or takes long', () {
    final Random random = Random(7);
    final List<String> words = <String>[
      for (final String line in careLines.keys) ...line.split(' '),
    ];
    final Stopwatch watch = Stopwatch()..start();
    for (int i = 0; i < 1500; i++) {
      final String line = <String>[
        for (int n = 1 + random.nextInt(9); n > 0; n--)
          words[random.nextInt(words.length)],
      ].join(' ');
      final CareLine read = CareLine.read(line, _now);
      expect(
          (read.times ?? const <int>[]).every((int t) => t >= 0 && t < 1440),
          isTrue,
          reason: line);
      expect(read.every == null, read.unit == null, reason: line);
      if (read.until case final DateTime until) {
        expect(until.isBefore(DateTime(2026, 12, 30)), isFalse, reason: line);
      }
      expect(read.title, isNot(matches(RegExp('[\u0001\uE000-\uF8FF]'))),
          reason: line);
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 60)));
    printOnFailure('${watch.elapsed}');
  });

  test('a rhythm with a day keeps to the calendar', () {
    expect(CareLine.read('Bins on Mondays', _now).isByCalendar, isTrue);
    expect(CareLine.read('Bins every week', _now).isByCalendar, isFalse);
  });

  test('a name gives a picture that is in the app, and a rhythm', () {
    for (final (String name, String emoji, FolderKind? kind)
        in const <(String, String, FolderKind?)>[
      ('Flea treatment', '🐾', FolderKind.pet),
      ("Cut Bruno's nails", '✂️', FolderKind.pet),
      ('Blood pressure tablets', '💊', FolderKind.health),
      ('Eye drops', '💧', FolderKind.health),
      ('Medicine', '💊', FolderKind.health),
      ('Take out the bins', '🗑️', FolderKind.home),
      ('Wash the car', '🧽', FolderKind.car),
      ('Vaccination', '💉', null),
    ]) {
      final ({CareSuggestion suggestion, FolderKind? kind})? found =
          CareSuggestion.forTitle(name);
      expect((found?.suggestion.emoji, found?.kind), (emoji, kind),
          reason: name);
      expect(fluentNameOf(emoji), isNotNull, reason: emoji);
    }
    expect(CareSuggestion.forTitle('Call Mum'), isNull);
    expect(CareSuggestion.forTitle('Snails'), isNull);
    expect(CareSuggestion.forTitle('Flea treatment')!.suggestion.unit,
        CareUnit.months);
  });

  test('the folder is the one that is named, or the only one that fits', () {
    final Folder dog = folder('dog', name: 'Dog').copyWith(emoji: '🐶');
    final Folder bruno = folder('b', name: 'Bruno');
    final Folder health =
        folder('h', name: 'Me', categories: <String>['Health']);
    String? found(String text, FolderKind? kind, List<Folder> all) =>
        CareSuggestion.folderFor(text, kind, all)?.id;
    expect(found("cut bruno's nails", FolderKind.pet, <Folder>[dog, bruno]), 'b');
    expect(found('fleas', FolderKind.pet, <Folder>[health, dog]), 'dog');
    expect(found('pills', FolderKind.health, <Folder>[health, dog]), 'h');
    expect(found('call mum', null, <Folder>[health, dog]), isNull);
    expect(found('home work', FolderKind.home, <Folder>[health, dog]), isNull);
    // It could be either of them.
    expect(
        found('fleas', FolderKind.pet,
            <Folder>[dog, folder('c', name: 'Cat').copyWith(emoji: '🐱')]),
        isNull);
  });
}
