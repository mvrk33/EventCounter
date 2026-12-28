import 'package:event_counter/features/updates/release_notes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> read(String markdown, {String? version}) => <String>[
        for (final NoteBlock block
            in readReleaseNotes(markdown, version: version))
          '$block',
      ];

  test('headings, lists and paragraphs are blocks', () {
    expect(
        read('Two lines\r\nof one paragraph.\r\n\r\n'
            '### Added\r\n'
            '- **Folders** for `events`\r\n'
            '  that belong together\r\n'
            '* Another\r\n'
            '    - Inside it\r\n'
            '\r\n---\r\n'
            '1. First\r\n'
            '2) Second\r\n'
            '\r\nThe end\r\n'),
        <String>[
          'paragraph: Two lines of one paragraph.',
          'heading: Added',
          'bullet: **Folders** for `events` that belong together',
          'bullet: Another',
          'bullet: Inside it',
          'bullet: First',
          'bullet: Second',
          'paragraph: The end',
        ]);
    final List<NoteBlock> list = readReleaseNotes('- a\n    - b\n1. c');
    expect(list.map((NoteBlock b) => b.depth), <int>[0, 1, 0]);
    expect(list.map((NoteBlock b) => b.marker), <String?>[null, null, '1.']);
  });

  test('links are only text, and nothing else of Markdown is left', () {
    expect(
        read('See [the **page**](https://example.com/a_(b) "Title"), '
            '![a picture](x.png), <https://example.com> and [this][1].'),
        <String>[
          'paragraph: See the **page**, a picture, https://example.com and this.'
        ]);
    expect(
        read('<!-- hidden\nlines --><details>*slanted* and _too_, '
            'but snake_case_name, 2 * 3 * 4, ~~gone~~ \\*star\\* &amp; more'
            '</details>'),
        <String>[
          'paragraph: slanted and too, but snake_case_name, 2 * 3 * 4, gone '
              '*star* & more'
        ]);
    expect(read('**Bold with `code` in it** and `**not bold**`'), <String>[
      'paragraph: **Bold with **`code`** in it** and `**not bold**`'
    ]);
    expect(read('An open ** mark and an open ` one'),
        <String>['paragraph: An open ** mark and an open ` one']);
    expect(read('a\u202Eb\u0000c'), <String>['paragraph: abc']);
  });

  test('what is for the page of the release is left out', () {
    const String changes = '### Fixed\n- A bug\n';
    const List<String> left = <String>['heading: Fixed', 'bullet: A bug'];
    for (final String end in <String>[
      '### Which file\n| File | For |\n|---|---|\n| a.apk | all |\n\nMore.',
      '## Which file?\n- a.apk\n\n### Older phones\nTake arm32.',
      '**Which file?**\n\n- `a.apk` for all',
      'If you have 1.4.0 or newer, the app can update itself.',
      'If you have **1.4.0** or later, look in the settings. Otherwise install '
          'the APK below.',
      'Download the APK and open it. Your events are kept.',
      '### Installation\nTo install, open the APK. If you have 1.4.0, use the '
          'app itself.',
      'Install the APK for your phone.\n\n### Which file\n- a',
    ]) {
      expect(read('$changes\n$end'), left, reason: end);
    }
    // Wherever it is, and nothing around it.
    expect(
        read('If you have 1.4.0 or newer, wait. It is faster now.\n\n'
            '### Which file\n- a\n\n### Fixed\n- A bug'),
        <String>['paragraph: It is faster now.', ...left]);
  });

  test('other mentions of files and versions stay', () {
    for (final String text in <String>[
      'Updates are smaller: the app downloads the APK for your phone.',
      'If you have many events, the list is faster.',
    ]) {
      expect(read(text), <String>['paragraph: $text']);
    }
    expect(read('- The app now installs its APK itself'),
        <String>['bullet: The app now installs its APK itself']);
  });

  test('a title that repeats the version is left out', () {
    expect(read('## [1.5.0] - 2027-01-05\nText', version: '1.5.0'),
        <String>['paragraph: Text']);
    expect(read('## Added\nText', version: '1.5.0'),
        <String>['heading: Added', 'paragraph: Text']);
  });

  test('there is an end to long notes, and to empty ones', () {
    for (final String text in <String>['', ' \n\n', '###', '---', '<br>']) {
      expect(readReleaseNotes(text), isEmpty, reason: text);
    }
    final Stopwatch time = Stopwatch()..start();
    for (final String part in <String>[
      '- word\n',
      'word ',
      '**a ',
      '`a ',
      '['
    ]) {
      final List<NoteBlock> blocks = readReleaseNotes(part * 200000);
      final int length =
          blocks.fold(0, (int sum, NoteBlock b) => sum + b.text.length);
      expect(length, lessThan(8100), reason: part);
    }
    expect(time.elapsed, lessThan(const Duration(seconds: 5)));
    expect(readReleaseNotes('- a line of words\n' * 1000).last.text, '…');
  });
}
