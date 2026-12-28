import 'package:flutter/foundation.dart';

enum NoteKind { heading, bullet, paragraph }

/// A part of the notes that stands on its own.
@immutable
class NoteBlock {
  const NoteBlock(this.kind, this.spans, {this.marker, this.depth = 0});

  final NoteKind kind;
  final List<NoteSpan> spans;

  /// For example "2." in a numbered list. Null for an ordinary bullet.
  final String? marker;

  /// How deep a bullet is inside others, from 0 to 2.
  final int depth;

  String get text => spans.map((NoteSpan s) => s.text).join();

  @override
  String toString() => '${kind.name}: ${spans.join()}';
}

/// Text that is written in one way.
@immutable
class NoteSpan {
  const NoteSpan(this.text, {this.isBold = false, this.isCode = false});

  final String text;
  final bool isBold;
  final bool isCode;

  /// As in Markdown, for tests.
  @override
  String toString() => isCode
      ? '`$text`'
      : isBold
          ? '**$text**'
          : text;
}

/// More than this is neither saved nor read.
const int maxNotesLength = 20000;

/// More than this is not shown; the page of the release has the rest.
const int _maxShownLength = 8000;
const int _maxBlockLength = 2000;

/// Reads the notes of a release, which GitHub gives as Markdown. They are only
/// data: links and pictures are reduced to their text, and HTML is left out.
///
/// Also leaves out what only makes sense on the page of the release: which file
/// to take and how to install it, and a title that repeats [version].
List<NoteBlock> readReleaseNotes(String markdown, {String? version}) {
  final List<_Raw> raw = _split(markdown);
  _leaveOutFiles(raw);
  if (version != null &&
      raw.isNotEmpty &&
      raw.first.level > 0 &&
      raw.first.text.contains(version)) {
    raw.removeAt(0);
  }

  final List<NoteBlock> blocks = <NoteBlock>[];
  int length = 0;
  for (final _Raw part in raw) {
    final List<NoteSpan> spans = _spans(part.text, isHeading: part.level > 0);
    if (spans.isEmpty) continue;
    final NoteBlock block =
        NoteBlock(part.kind, spans, marker: part.marker, depth: part.depth);
    length += block.text.length;
    if (length > _maxShownLength) {
      blocks
          .add(const NoteBlock(NoteKind.paragraph, <NoteSpan>[NoteSpan('…')]));
      break;
    }
    blocks.add(block);
  }
  return blocks;
}

/// A block whose text is still Markdown.
class _Raw {
  _Raw(this.kind, this.text, {this.level = 0, this.marker, this.depth = 0});

  final NoteKind kind;
  String text;

  /// Of a heading: 1 is the highest, 7 a line that is only bold.
  final int level;
  final String? marker;
  final int depth;
}

final RegExp _heading = RegExp(r'^ {0,3}(#{1,6})(?:\s+(.*?))?\s*#*\s*$');
final RegExp _bullet = RegExp(r'^(\s*)(?:[-*+•]|(\d{1,3})[.)])\s+(.*)$');
final RegExp _rule =
    RegExp(r'^\s*(?:(?:-\s*){3,}|(?:\*\s*){3,}|(?:_\s*){3,}|=+)$');
final RegExp _fence = RegExp(r'^\s*(?:```|~~~)');
final RegExp _tableRule = RegExp(r'^\s*\|?[\s:|-]*-[\s:|-]*\|[\s:|-]*$');
final RegExp _boldLine = RegExp(r'^(?:\*\*|__)([^*_]+)(?:\*\*|__):?$');

/// Characters that cannot be seen but change how the text around them looks.
final RegExp _invisible =
    RegExp('[\u0000-\u0008\u000B-\u001F\u007F\u200B\u200E\u200F'
        '\u202A-\u202E\u2060-\u2069\uFEFF]');

List<_Raw> _split(String markdown) {
  final String text = markdown
      .substring(0, markdown.length.clamp(0, maxNotesLength))
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(_invisible, '')
      .replaceAll(RegExp(r'<!--[\s\S]*?(?:-->|$)'), '')
      .replaceAll(RegExp(r'</?(?!https?:|mailto:)[a-zA-Z][^<>]{0,500}>'), '');
  final List<_Raw> blocks = <_Raw>[];
  // Whether the next line of text belongs to the last block.
  bool isOpen = false;
  for (String line in text.split('\n')) {
    line = line.replaceFirst(RegExp(r'^\s{0,3}(?:>\s?)+'), '').trimRight();
    if (line.trim().isEmpty ||
        _rule.hasMatch(line) ||
        _fence.hasMatch(line) ||
        _tableRule.hasMatch(line)) {
      isOpen = false;
      continue;
    }
    if (_heading.firstMatch(line) case final RegExpMatch match) {
      blocks
          .add(_Raw(NoteKind.heading, match[2] ?? '', level: match[1]!.length));
      isOpen = false;
    } else if (_bullet.firstMatch(line) case final RegExpMatch match) {
      final int indent = match[1]!.replaceAll('\t', '    ').length;
      blocks.add(_Raw(NoteKind.bullet, match[3]!,
          marker: match[2] == null ? null : '${match[2]}.',
          depth: indent < 2
              ? 0
              : indent < 6
                  ? 1
                  : 2));
      isOpen = true;
    } else if (line.trimLeft().startsWith('|')) {
      final Iterable<String> cells = line
          .split('|')
          .map((String cell) => cell.trim())
          .where((String cell) => cell.isNotEmpty);
      blocks.add(_Raw(NoteKind.paragraph, cells.join(' · ')));
      isOpen = false;
    } else if (isOpen) {
      blocks.last.text += ' ${line.trim()}';
    } else {
      blocks.add(_Raw(NoteKind.paragraph, line.trim()));
      isOpen = true;
    }
  }
  return <_Raw>[
    for (final _Raw block in blocks)
      if (_boldLine.firstMatch(block.text) case final RegExpMatch match
          when block.kind == NoteKind.paragraph)
        _Raw(NoteKind.heading, match[1]!, level: 7)
      else
        block,
  ];
}

final RegExp _whichFile =
    RegExp(r'^\W*which (?:file|apk|download)\b', caseSensitive: false);

/// "If you have 1.4.0 or newer, the app can also update itself."
final RegExp _ifYouHave = RegExp(
    r'(^|[.!?]\s+)[*_]*If you have [*_`]*(?:version )?v?\d+(?:\.\d+)+'
    r'.*?(?:[.!?][*_]*(?=\s|$)|$)\s*',
    caseSensitive: false);
final RegExp _installing = RegExp(
    r'\bAPK\b.*\b(?:install|download|open|tap)|'
    r'\b(?:install|download|open|tap)\w*\b.*\bAPK\b',
    caseSensitive: false);

void _leaveOutFiles(List<_Raw> blocks) {
  int? section;
  blocks.removeWhere((_Raw block) {
    if (block.level > 0) {
      if (section != null && block.level <= section!) section = null;
      if (section == null && _whichFile.hasMatch(block.text)) {
        section = block.level;
      }
    }
    return section != null;
  });
  for (final _Raw block in blocks) {
    if (block.kind == NoteKind.paragraph) {
      block.text = block.text
          .replaceAllMapped(_ifYouHave, (Match match) => match[1]!)
          .trim();
    }
  }
  bool isEmpty(_Raw block) => block.text.trim().isEmpty;
  blocks.removeWhere(isEmpty);
  // Only at the end, and not the only thing the notes say.
  if (blocks.length > 1 &&
      blocks.last.kind == NoteKind.paragraph &&
      _installing.hasMatch(blocks.last.text)) {
    blocks.removeLast();
  }
  // Nothing is left below it.
  while (blocks.isNotEmpty && blocks.last.level > 0) {
    blocks.removeLast();
  }
}

/// Code, then bold text. Whatever has no end is ordinary text.
final RegExp _marked = RegExp(r'(`+)(.+?)\1(?!`)|(\*\*|__)(?=\S)(.+?)\3');

List<NoteSpan> _spans(String markdown, {required bool isHeading}) {
  final String text = _withoutLinks(
          markdown.substring(0, markdown.length.clamp(0, _maxBlockLength)))
      .trim();
  final List<NoteSpan> spans = <NoteSpan>[];
  void add(String text, {bool isBold = false, bool isCode = false}) {
    final String plain = isCode ? text.trim() : _plain(text);
    if (plain.isEmpty) return;
    spans.add(NoteSpan(plain, isBold: isBold && !isHeading, isCode: isCode));
  }

  void read(String text, {bool isBold = false}) {
    int end = 0;
    for (final RegExpMatch match in _marked.allMatches(text)) {
      add(text.substring(end, match.start), isBold: isBold);
      if (match[2] case final String code) {
        add(code, isCode: true);
      } else {
        // Code can be inside bold text, but not the other way round.
        read(match[4]!, isBold: true);
      }
      end = match.end;
    }
    add(text.substring(end), isBold: isBold);
  }

  read(text);
  return spans;
}

/// "[text](address)" and "![text](address)" become "text".
String _withoutLinks(String markdown) => markdown
    .replaceAllMapped(
        RegExp(r'!?\[([^\[\]]*)\](?:\([^()\s]*(?:\([^()\s]*\)[^()\s]*)?'
            r'(?:\s+"[^"]*")?\)|\[[^\[\]]*\])'),
        (Match match) => match[1]!)
    .replaceAllMapped(
        RegExp(r'<((?:https?://|mailto:)[^<>\s]*)>'), (Match m) => m[1]!);

/// Without the marks of slanted and crossed out text and what stands for
/// special characters.
String _plain(String text) => text
    .replaceAllMapped(
        RegExp(r'(?<![\w*\\])([*_])(?=\S)([^*_]+?)(?<=\S)\1(?![\w*])'),
        (Match match) => match[2]!)
    .replaceAll('~~', '')
    .replaceAllMapped(
        RegExp(r'\\([!-/:-@\[-`{-~])'), (Match match) => match[1]!)
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll(RegExp(r'\s+'), ' ');
