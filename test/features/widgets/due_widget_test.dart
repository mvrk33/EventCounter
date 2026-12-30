import 'dart:convert';
import 'dart:io';

import 'package:event_counter/features/care/care_status.dart';
import 'package:event_counter/features/care/models/care_task.dart';
import 'package:event_counter/features/care/providers/care_provider.dart';
import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/folders/providers/folders_provider.dart';
import 'package:event_counter/features/widgets/kinds/due_widget.dart';
import 'package:event_counter/features/widgets/widget_kind.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/fake_devices.dart' as fake;

/// The widget with the reminders that are due. DueWidgetTest.kt tests Android with
/// the same example.
void main() {
  final DateTime now = DateTime(2026, 12, 30, 9, 41);

  CareTask task(String id, String title, String emoji, DateTime start,
          {int every = 1,
          CareUnit unit = CareUnit.days,
          CareFrom from = CareFrom.plan,
          List<int> times = const <int>[],
          String folderId = '',
          bool remind = true}) =>
      withRhythm(
          fake
              .careTask(id,
                  title: title,
                  every: every,
                  unit: unit,
                  from: from,
                  folderId: folderId)
              .copyWith(
                emoji: emoji,
                color: 0xFF7A4B2E,
                remind: remind,
              ),
          start,
          start: start,
          times: times);

  final Folder dad = fake.folder('dad', name: 'Dad').copyWith(hideNames: true);
  final List<CareTask> tasks = <CareTask>[
    task('nails', "Cut Bruno's nails", '✂️', DateTime(2026, 12, 27),
        every: 3, unit: CareUnit.weeks, from: CareFrom.done),
    task('pills', 'Blood pressure tablets', '💊', DateTime(2026, 12, 30),
        times: <int>[480, 1200]),
    task('plants', 'Water the plants', '🪴', DateTime(2026, 12, 30),
        every: 1, unit: CareUnit.weeks, remind: false),
    task('walk', 'Walk with him', '🚶', DateTime(2026, 12, 30),
        every: 2, times: <int>[1080], folderId: 'dad'),
  ];

  WidgetInput input({List<CareTask>? of, bool isLocked = false}) => WidgetInput(
        today: DateTime(2026, 12, 30),
        isLocked: isLocked,
        scheme: null,
        events: const <EventModel>[],
        placed: const <PlacedWidget>[(kind: 'due', choice: <String>[])],
        read: <T>(ProviderListenable<T> provider) {
          final Object asked = provider;
          return switch (asked) {
            _ when asked == careProvider => of ?? tasks,
            _ when asked == foldersProvider => <Folder>[dad],
            _ => throw StateError('$provider'),
          } as T;
        },
      );
  Map<String, dynamic> board(WidgetInput input) =>
      jsonDecode(jsonEncode(dueBoard(input, now: now))) as Map<String, dynamic>;
  Map<String, dynamic> of(Map<String, dynamic> board, String id) =>
      (board['tasks'] as Map<String, dynamic>)[id] as Map<String, dynamic>;

  test('the reminders are what Android is tested with', () {
    final File file = File('test/features/widgets/due_board.json');
    final Map<String, dynamic> sent = board(input());
    expect(sent, jsonDecode(file.readAsStringSync()));
    expect(jsonEncode(sent).length, lessThan(12000));
  });

  test('also those that do not ring are there, and paused ones are not', () {
    final Map<String, dynamic> sent = board(input(of: <CareTask>[
      tasks[2],
      tasks[1].copyWith(paused: true),
    ]));
    expect((sent['tasks'] as Map<String, dynamic>).keys, <String>['plants']);
  });

  test('the names of a folder can be hidden, and all of them by the lock', () {
    final Map<String, dynamic> open = board(input());
    expect(of(open, 'pills')['t'], 'Blood pressure tablets');
    expect(of(open, 'pills')['p'], 'pill');
    expect(of(open, 'walk')['f'], 'Dad');
    expect(jsonEncode(of(open, 'walk')), isNot(contains('Walk')));

    final Map<String, dynamic> locked = board(input(isLocked: true));
    for (final MapEntry<String, dynamic> task
        in (locked['tasks'] as Map<String, dynamic>).entries) {
      expect((task.value as Map<String, dynamic>).keys,
          everyElement(isIn(<String>['s', 'repeat', 'over'])));
    }
    for (final String secret in <String>['Bruno', 'Blood', 'plants the', 'Dad', 'pill"']) {
      expect(jsonEncode(locked), isNot(contains(secret)));
    }
  });

  test('it knows when something was done last, and of nothing without any', () {
    final CareTask done = tasks[1].withEntry(CareAction.done, '202612300800',
        now: now, doneAt: now);
    final Map<String, dynamic> sent = board(input(of: <CareTask>[done]));
    expect(sent['last'], '2026-12-30');
    expect((of(sent, 'pills')['s'] as List<dynamic>).first, '202612302000');

    final Map<String, dynamic> none = board(input(of: const <CareTask>[]));
    expect(none['tasks'], isEmpty);
    expect(none.containsKey('last'), isFalse);
    expect(none['end'], '2028-02-03');
  });

  test('very many are cut off, and the widget then asks for the app sooner', () {
    final Map<String, dynamic> sent = board(input(of: <CareTask>[
      for (int i = 0; i < 40; i++)
        task('id-$i', 'Tablet $i', '💊', DateTime(2026, 12, 30),
            times: <int>[480, 840, 1200]),
    ]));
    final int count = (sent['tasks'] as Map<String, dynamic>).values.fold(
        0,
        (int sum, dynamic task) =>
            sum + ((task as Map<String, dynamic>)['s'] as List<dynamic>).length);
    expect(count, 1200);
    expect(sent['end'], '2027-01-08');
    expect(jsonEncode(sent).length, lessThan(50000));
  });
}
