import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'fluent_names.dart';

export 'fluent_names.dart' show fluentNames;

/// The picture for [emoji], or null for one that only the phone can show.
String? fluentNameOf(String emoji) =>
    fluentNames[emoji] ?? fluentNames[emoji.replaceAll(_marks, '')];

/// The mark for colour, and the tones of skin: there is one picture for all.
final RegExp _marks = RegExp('[\u{FE0F}\u{1F3FB}-\u{1F3FF}]', unicode: true);

/// How wide, in points of the screen, the pictures are kept in memory. Only a
/// few sizes, so that places of nearly the same size share one. The files are
/// as wide as the last.
const List<int> _widths = <int>[64, 96, 128, 192, 256];

/// The picture [name] of assets/fluent for a place of [size].
ImageProvider fluentImage(String name, double size, double pixelRatio) {
  final double wanted = size * pixelRatio;
  return ResizeImage(
    // Not AssetImage, which first looks for other sizes that there are not.
    ExactAssetImage('assets/fluent/$name.webp'),
    width: _widths.firstWhere((int w) => w >= wanted,
        orElse: () => _widths.last),
  );
}

/// Reads pictures before they are shown for the first time, so that they do not
/// appear a moment after everything else.
Future<void> loadFluent(
    Iterable<(String name, double size)> pictures, double pixelRatio) async {
  await Future.wait<void>(<Future<void>>[
    for (final ImageProvider image in <ImageProvider>{
      for (final (String name, double size) in pictures)
        fluentImage(name, size, pixelRatio),
    })
      _load(image),
  ]);
}

Future<void> _load(ImageProvider image) {
  final Completer<void> done = Completer<void>();
  final ImageStream stream = image.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  void finish() {
    if (!done.isCompleted) done.complete();
    scheduleMicrotask(() => stream.removeListener(listener));
  }

  listener = ImageStreamListener((ImageInfo info, _) {
    info.dispose();
    finish();
  }, onError: (_, __) => finish());
  stream.addListener(listener);
  return done.future;
}

/// One of the pictures in assets/fluent, which look the same on every phone.
/// Screen readers hear nothing of it.
class FluentPicture extends StatelessWidget {
  const FluentPicture(this.name, this.size,
      {super.key, this.instead, this.isOnColour = false});

  /// Without the folder and the ending, as "birthday_cake".
  final String name;
  final double size;

  /// Shown if the picture cannot be read.
  final Widget? instead;

  /// On a coloured card, where a dark picture is as hard to see as at night.
  final bool isOnColour;

  @override
  Widget build(BuildContext context) {
    final double pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final bool isTooDark = fluentDark.contains(name) &&
        (isOnColour || Theme.of(context).brightness == Brightness.dark);
    return Image(
      image: fluentImage(name, size, pixelRatio),
      width: size,
      height: size,
      // Also where it is larger than its file.
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      // Black notes on a black page.
      color: isTooDark ? const Color(0x66FFFFFF) : null,
      colorBlendMode: BlendMode.srcATop,
      // Larger than its file, it is smooth only with the best.
      filterQuality: size * pixelRatio > _widths.last
          ? FilterQuality.high
          : FilterQuality.medium,
      errorBuilder: (_, __, ___) => instead ?? SizedBox.square(dimension: size),
    );
  }
}

/// An emoji as the picture that belongs to it, or else as the phone shows it.
/// Either way it is as high as a line of text of [size].
class QuietEmoji extends StatelessWidget {
  const QuietEmoji(this.emoji,
      {super.key, required this.size, this.isOnColour = false});

  final String emoji;

  /// As of a font.
  final double size;

  /// See [FluentPicture.isOnColour].
  final bool isOnColour;

  static const double _height = 1.2;

  @override
  Widget build(BuildContext context) {
    final Widget text = ExcludeSemantics(
      child: Text(emoji,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size, height: _height)),
    );
    return switch (fluentNameOf(emoji)) {
      final String name => FluentPicture(name, size * _height,
          instead: text, isOnColour: isOnColour),
      null => text,
    };
  }
}

/// [text] behind the picture of [emoji], in one paragraph. Read as before: the
/// emoji and then the text.
class EmojiText extends StatelessWidget {
  const EmojiText(this.emoji, this.text,
      {super.key, this.style, this.maxLines, this.overflow, this.textAlign});

  final String emoji;
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: <InlineSpan>[
          emojiSpan(
              emoji,
              style?.fontSize ??
                  DefaultTextStyle.of(context).style.fontSize ??
                  14),
          TextSpan(text: ' $text'),
        ]),
        semanticsLabel: '$emoji $text',
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
}

/// [emoji] for a line of text of [size]. It grows with the text around it.
InlineSpan emojiSpan(String emoji, double size) => fluentNameOf(emoji) == null
    ? TextSpan(text: emoji)
    : WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: QuietEmoji(emoji, size: size),
      );

/// Of a field for an emoji: shows the picture where the emoji is typed.
class EmojiEditingController extends TextEditingController {
  EmojiEditingController({super.text});

  @override
  TextSpan buildTextSpan(
      {required BuildContext context,
      TextStyle? style,
      required bool withComposing}) {
    if (fluentNameOf(text) == null) {
      return super.buildTextSpan(
          context: context, style: style, withComposing: withComposing);
    }
    return TextSpan(style: style, children: <InlineSpan>[
      emojiSpan(text, style?.fontSize ?? 16),
      // The picture counts as one letter, but the field has as many as before.
      TextSpan(text: '\u200B' * (text.length - 1)),
    ]);
  }
}
