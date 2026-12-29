import 'dart:convert';
import 'dart:io';

import 'package:event_counter/core/constants.dart';
import 'package:event_counter/features/care/care_suggestions.dart';
import 'package:event_counter/features/events/utils/event_emoji_bank.dart';
import 'package:event_counter/features/events/utils/event_rules_data.dart';
import 'package:event_counter/features/folders/models/folder.dart';
import 'package:event_counter/features/looks/look.dart';
import 'package:event_counter/features/looks/look_colours.dart';
import 'package:event_counter/features/looks/pages/look_fields.dart';
import 'package:event_counter/features/looks/views/quiet_views.dart';
import 'package:event_counter/shared/widgets/fluent_names.dart';
import 'package:event_counter/shared/widgets/fluent_picture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// The pictures of Fluent Emoji and where they stand for an emoji.
void main() {
  bool isThere(String name) => File('assets/fluent/$name.webp').existsSync();

  test('every emoji the app can set has a picture', () {
    final Set<String> emojis = <String>{
      for (final String category in AppConstants.predefinedCategories)
        ...EventEmojiBank.alternatives(category),
      for (final CategoryRule rule in kEventRules) rule.emoji,
      for (final FolderKind kind in FolderKind.values) kind.emoji,
      for (final CareSuggestion s in CareSuggestion.of(null)) s.emoji,
      // Of older versions.
      '📅', '🗓️', '🗓',
    };
    expect(emojis.length, greaterThan(150));
    for (final String emoji in emojis) {
      expect(fluentNameOf(emoji), isNotNull, reason: emoji);
    }
  });

  test('so has every other one in the code, whatever it is for', () {
    // Those that are offered are not all in one list.
    final RegExp emoji = RegExp(
        r'[\u231A-\u23FF\u2600-\u27BF\u2B05-\u2B55\u{1F000}-\u{1FAFF}]\uFE0F?'
        r'(?:\u200D[\u2600-\u27BF\u{1F300}-\u{1FAFF}]\uFE0F?)*',
        unicode: true);
    int found = 0;
    for (final File file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))) {
      for (final String line in file.readAsLinesSync()) {
        if (line.trimLeft().startsWith('//')) continue;
        for (final RegExpMatch match in emoji.allMatches(line)) {
          found++;
          expect(fluentNameOf(match[0]!), isNotNull,
              reason: '${match[0]} in ${file.path}');
        }
      }
    }
    expect(found, greaterThan(500));
  });

  test('the list, the files and the list of the widget are the same', () {
    final Set<String> files = <String>{
      for (final File file
          in Directory('assets/fluent').listSync().whereType<File>())
        if (file.path.endsWith('.webp'))
          file.uri.pathSegments.last.replaceAll('.webp', ''),
    };
    expect(files, fluentNames.values.toSet());
    expect(files, containsAll(fluentDark));
    expect(tabPictures.values.every(isThere), isTrue);
    expect(jsonDecode(File('assets/fluent/names.json').readAsStringSync()),
        fluentNames);
  });

  test('the pictures of the settings are there', () {
    int found = 0;
    for (final File file in Directory('lib/features/settings/screens')
        .listSync()
        .whereType<File>()) {
      for (final RegExpMatch match
          in RegExp(r"picture: '(\w+)'").allMatches(file.readAsStringSync())) {
        found++;
        expect(isThere(match[1]!), isTrue, reason: match[1]);
      }
    }
    expect(found, greaterThan(15));
  });

  test('the mark for colour and the tone of skin do not matter', () {
    expect(fluentNameOf('✈️'), 'airplane');
    expect(fluentNameOf('✈'), 'airplane');
    expect(fluentNameOf('🏋🏽'), fluentNameOf('🏋️'));
    expect(fluentNameOf('🦄'), isNull);
    expect(fluentNameOf(''), isNull);
    // Not only its heart.
    expect(fluentNameOf('❤️‍🩹'), 'mending_heart');
    expect(fluentNameOf('❤️‍🔥'), isNull);
  });

  testWidgets('one without a picture is shown as the phone has it',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Column(children: <Widget>[
        QuietEmoji('🎂', size: 30),
        QuietEmoji('🦄', size: 30),
        EmojiText('🎂', 'Cakes'),
        EmojiText('🦄', 'Unicorns'),
      ]),
    ));
    expect(find.byType(FluentPicture), findsNWidgets(2));
    expect(find.text('🦄'), findsOneWidget);
    expect(find.text('🎂'), findsNothing);
    expect(find.text('🦄 Unicorns', findRichText: true), findsOneWidget);
    // Both are as high, so that rows with either are the same.
    expect(tester.getSize(find.byType(QuietEmoji).at(0)).height, 36);
    expect(tester.getSize(find.byType(QuietEmoji).at(1)).height, 36);
    final SemanticsHandle semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('🎂 Cakes'), findsOneWidget);
    expect(find.bySemanticsLabel('🦄 Unicorns'), findsOneWidget);
    expect(find.bySemanticsLabel('🦄'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a picture that cannot be read leaves the emoji',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: FluentPicture('no such picture', 30, instead: Text('🎂'))));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump();
    expect(find.text('🎂'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('pictures are read about as large as they are shown', () {
    int width(double size, double pixelRatio) =>
        (fluentImage('bell', size, pixelRatio) as ResizeImage).width!;
    expect(width(24, 2.625), 64);
    expect(width(36, 2.625), 96);
    expect(width(36, 3), 128);
    // Never larger than the file.
    expect(width(150, 3), 256);
    expect(fluentImage('bell', 30, 3), fluentImage('bell', 32, 3));
  });

  testWidgets('the field shows the picture of what is typed',
      (WidgetTester tester) async {
    String emoji = '🎂';
    await tester.pumpWidget(MaterialApp(
      theme: AppLook.classic.theme(Brightness.light, const LookColours()),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, StateSetter setState) => EmojiField(
            emoji: emoji,
            fitting: const <String>['🎂', '🎈'],
            onPicked: (String picked) => setState(() => emoji = picked),
          ),
        ),
      ),
    ));
    Finder inField() => find.descendant(
        of: find.byType(EditableText), matching: find.byType(QuietEmoji));
    expect(tester.widget<QuietEmoji>(inField()).emoji, '🎂');
    // The new one is typed behind the old.
    for (final (String typed, String kept) in <(String, String)>[
      ('🎂✈️', '✈️'),
      ('✈️🦄', '🦄'),
      ('🦄❤️‍🩹', '❤️‍🩹'),
      ('❤️‍🩹 words', '❤️‍🩹'),
    ]) {
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump();
      expect(emoji, kept);
      expect(find.widgetWithText(TextField, kept), findsOneWidget);
      expect(inField(), kept == '🦄' ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    final SemanticsHandle semantics = tester.ensureSemantics();
    expect(tester.getSemantics(find.bySemanticsLabel('🎈')),
        isSemantics(isButton: true, hasTapAction: true));
    semantics.dispose();
    await tester.tap(find.byWidgetPredicate(
        (Widget w) => w is QuietEmoji && w.emoji == '🎈'));
    await tester.pump();
    expect(emoji, '🎈');
    // Fonts must not come after the test.
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pump();
  });
}
