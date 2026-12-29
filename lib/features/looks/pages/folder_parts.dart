import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../folders/models/folder.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../look_views.dart';
import '../views/quiet_parts.dart';
import 'look_parts.dart';

/// [color] of a folder where white text stands on it: it can be read, and the
/// folder can be told from the page.
Color folderColor(BuildContext context, int color) => readableOn(Colors.white,
    readableOn(LookStyle.of(context).ground, lookColour(context, color)),
    contrast: 4.5);

/// A small folder with its emoji in front. Only a picture.
class FolderPicture extends StatelessWidget {
  const FolderPicture(this.folder, {super.key, this.width = 38});

  final Folder folder;
  final double width;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return ExcludeSemantics(
      child: CustomPaint(
        painter: _PicturePainter(
          readableOn(style.card, lookColour(context, folder.color)),
          style.card,
        ),
        child: SizedBox(
          width: width,
          height: width * 0.84,
          child: Padding(
            padding: EdgeInsets.only(top: width * 0.17),
            child: Center(
              child: Text(folder.emoji,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: width * 0.46, height: 1.15)),
            ),
          ),
        ),
      ),
    );
  }
}

class _PicturePainter extends CustomPainter {
  const _PicturePainter(this.color, this.card);

  final Color color;
  final Color card;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final Rect body = Rect.fromLTRB(0, w * 0.14, w, size.height);
    final Paint paint = Paint()..color = color;
    canvas
      ..drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w * 0.46, w * 0.4),
              Radius.circular(w * 0.13)),
          paint)
      ..drawRRect(
          RRect.fromRectAndRadius(body, Radius.circular(w * 0.15)), paint)
      ..drawRRect(
          RRect.fromRectAndRadius(
              body.deflate(w * 0.065), Radius.circular(w * 0.09)),
          Paint()..color = Color.lerp(color, card, 0.84)!);
  }

  @override
  bool shouldRepaint(_PicturePainter old) =>
      old.color != color || old.card != card;
}

/// Folders side by side, with the outline of one at the end that adds another.
/// As high as the highest.
class FolderRow extends StatelessWidget {
  const FolderRow({
    super.key,
    required this.folders,
    required this.actions,
    required this.side,
  });

  final List<FolderSummary> folders;
  final LookActions actions;

  /// Left and right of the folders, inside the part that scrolls.
  final double side;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        // Without its own key it would share the position of the page.
        key: const PageStorageKey<String>('folders'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: side),
        child: EvenHeight(
          child: Row(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final FolderSummary folder in folders)
                KeyedSubtree(
                  // One that is held stays the same if a sync moves it.
                  key: ValueKey<String>(folder.folder.id),
                  child: _FolderCard(
                      folder: folder,
                      onTap: () => actions.openFolder(folder.folder)),
                ),
              _AddFolder(onTap: actions.addFolder),
            ],
          ),
        ),
      );
}

/// One button with one sentence for screen readers.
class FolderButton extends StatelessWidget {
  const FolderButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: child,
      );
}

const String newFolderLabel = 'New folder';

/// A folder with a small picture looking out of it: the emoji on a hill.
class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.folder, required this.onTap});

  final FolderSummary folder;
  final VoidCallback onTap;

  /// Where the front of the folder begins.
  static const double _front = 42;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    TextStyle words(double size, FontWeight weight) => style.body(
        textStyle: TextStyle(
            fontSize: size,
            height: 1.25,
            fontWeight: weight,
            color: Colors.white));
    return FolderButton(
      label: folder.spoken,
      onTap: onTap,
      child: CustomPaint(
        painter: _FolderPainter(
          folderColor(context, folder.folder.color),
          front: _front,
          isNight: Theme.of(context).brightness == Brightness.dark,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: SizedBox(
              // As much wider as the text gets.
              width: 106 * math.max(1, textScaleOf(context)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _FolderEmoji(folder.folder.emoji, height: _front, size: 27),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 5, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(folder.folder.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: words(15, FontWeight.w600)),
                        Text(folder.status, style: words(13, FontWeight.w400)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stands on the front of its folder.
class _FolderEmoji extends StatelessWidget {
  const _FolderEmoji(this.emoji, {required this.height, required this.size});

  final String emoji;
  final double height;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Text(emoji,
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size, height: 1.1)),
          ),
        ),
      );
}

/// Back with a tab, a window with sky, sun and hills, and the front.
class _FolderPainter extends CustomPainter {
  const _FolderPainter(this.color,
      {required this.front, required this.isNight, this.isLarge = false});

  final Color color;

  /// Where the front begins.
  final double front;
  final bool isNight;
  final bool isLarge;

  @override
  void paint(Canvas canvas, Size size) {
    final double tab = isLarge ? 14 : 9;
    final double frame = isLarge ? 12 : 8;
    final Radius radius = Radius.circular(isLarge ? 22 : 14);
    final double w = size.width;
    final Paint back = Paint()..color = Color.lerp(color, Colors.black, 0.24)!;
    canvas
      ..drawRRect(
          RRect.fromLTRBR(0, 0, math.min(w * 0.42, 150), size.height, radius),
          back)
      ..drawRRect(RRect.fromLTRBR(0, tab, w, size.height, radius), back);

    final Rect window =
        Rect.fromLTRB(frame, tab + frame * 0.7, w - frame, front + radius.y);
    final Color sky = isNight
        ? Color.lerp(color, const Color(0xFF101A30), 0.72)!
        : Color.lerp(color, Colors.white, 0.8)!;
    Paint hill(double strength) => Paint()
      ..color = Color.lerp(sky, color, isNight ? strength + 0.1 : strength)!;
    final double h = front - window.top;
    canvas
      ..save()
      ..clipRRect(
          RRect.fromRectAndRadius(window, Radius.circular(isLarge ? 12 : 7)))
      ..drawRect(window, Paint()..color = sky)
      ..drawCircle(
          Offset(w * 0.84, window.top + h * 0.34),
          h * 0.16,
          Paint()
            ..color =
                isNight ? const Color(0xFFFFF0B8) : const Color(0xFFFFCB5C))
      ..drawOval(
          Rect.fromCenter(
              center: Offset(w * 0.2, front + h * 0.3),
              width: w * 0.95,
              height: h * 1.35),
          hill(0.26))
      ..drawOval(
          Rect.fromCenter(
              center: Offset(w * 0.86, front + h * 0.45),
              width: w,
              height: h * 1.3),
          hill(0.4))
      ..restore()
      ..drawRRect(RRect.fromLTRBR(0, front, w, size.height, radius),
          Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FolderPainter old) =>
      old.color != color ||
      old.front != front ||
      old.isNight != isNight ||
      old.isLarge != isLarge;
}

class _AddFolder extends StatelessWidget {
  const _AddFolder({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return FolderButton(
      label: newFolderLabel,
      onTap: onTap,
      child: CustomPaint(
        painter: _OutlinePainter(style.dim.withValues(alpha: 0.45)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(13),
            child: Container(
              width: 106 * math.max(1, textScaleOf(context)),
              constraints: const BoxConstraints(minHeight: 90),
              padding: const EdgeInsets.fromLTRB(8, 17, 8, 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(Icons.add_rounded, color: style.ink),
                  const SizedBox(height: 2),
                  Text(newFolderLabel,
                      textAlign: TextAlign.center,
                      style: style.body(
                          textStyle: TextStyle(
                              fontSize: 14,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: style.ink))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The outline of a folder with its tab, as [_FolderPainter] fills it.
class _OutlinePainter extends CustomPainter {
  const _OutlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const Radius radius = Radius.circular(14);
    final double w = size.width;
    final Path tab = Path()
      ..addRRect(
          RRect.fromLTRBR(0.75, 0.75, w * 0.42, size.height - 0.75, radius));
    final Path body = Path()
      ..addRRect(
          RRect.fromLTRBR(0.75, 9, w - 0.75, size.height - 0.75, radius));
    canvas.drawPath(
        Path.combine(PathOperation.union, tab, body),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => old.color != color;
}

/// The page of a folder begins with the folder itself, over the whole width.
class FolderHeader extends StatelessWidget {
  const FolderHeader({
    super.key,
    required this.folder,
    required this.back,
    required this.actions,
  });

  final FolderSummary folder;
  final Widget back;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final bool isLow = MediaQuery.sizeOf(context).height < 480;
    final double front = isLow ? 74 : 142;
    return SafeArea(
      bottom: false,
      child: LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(children: <Widget>[back, const Spacer(), ...actions]),
              const SizedBox(height: 4),
              CustomPaint(
                painter: _FolderPainter(
                  folderColor(context, folder.folder.color),
                  front: front,
                  isNight: Theme.of(context).brightness == Brightness.dark,
                  isLarge: true,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _FolderEmoji(folder.folder.emoji,
                        height: front, size: isLow ? 44 : 88),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text(folder.folder.name,
                                textScaler: quietScaler(context, 26, 34),
                                style: style.heading(
                                    textStyle: const TextStyle(
                                        fontSize: 26,
                                        height: 1.2,
                                        color: Colors.white))),
                          ),
                          Text(folder.details,
                              style: style.body(
                                  textStyle: const TextStyle(
                                      fontSize: 15,
                                      height: 1.35,
                                      color: Colors.white))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The title of a form with the folder as it will look.
class FolderFormHeader extends StatelessWidget {
  const FolderFormHeader({
    super.key,
    required this.draft,
    required this.title,
    required this.close,
  });

  final Folder draft;
  final String title;
  final Widget close;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 4, 24, 14),
        child: Row(
          children: <Widget>[
            close,
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title,
                    style: style.heading(
                        textStyle: TextStyle(fontSize: 23, color: style.ink))),
              ),
            ),
            FolderPicture(draft, width: 58),
          ],
        ),
      ),
    );
  }
}
