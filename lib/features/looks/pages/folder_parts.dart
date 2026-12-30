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
            readableOn(style.card, lookColour(context, folder.color))),
        child: SizedBox(
          width: width,
          height: width * 0.84,
          child: Padding(
            padding: EdgeInsets.only(top: width * 0.2),
            child: Center(
              child: QuietEmoji(folder.emoji,
                  size: width * 0.44, isOnColour: true),
            ),
          ),
        ),
      ),
    );
  }
}

class _PicturePainter extends CustomPainter {
  const _PicturePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final Radius radius = Radius.circular(w * 0.15);
    final Paint back = Paint()..color = Color.lerp(color, Colors.black, 0.24)!;
    canvas
      ..drawRRect(RRect.fromLTRBR(0, 0, w * 0.46, size.height, radius), back)
      ..drawRRect(RRect.fromLTRBR(0, w * 0.1, w, size.height, radius), back)
      ..drawRRect(RRect.fromLTRBR(0, w * 0.18, w, size.height, radius),
          Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PicturePainter old) => old.color != color;
}

/// Folders side by side, with the outline of one at the end that adds another
/// where [onAdd] is given.
/// Small, so that three fit on a phone, and as high as the highest.
class FolderRow extends StatelessWidget {
  const FolderRow({
    super.key,
    required this.folders,
    required this.onOpen,
    this.onAdd,
    required this.side,
    this.isForCare = false,
  });

  final List<FolderSummary> folders;
  final ValueChanged<Folder> onOpen;
  /// Null where a new one is made elsewhere.
  final VoidCallback? onAdd;

  /// Whether each says only what is due in it, for the page of the reminders.
  final bool isForCare;

  /// Left and right of the folders, inside the part that scrolls.
  final double side;

  static String _due(FolderSummary folder) => folder.due > 0
      ? '${folder.due} due'
      : folder.careCount > 0
          ? 'Nothing due'
          : 'No reminders';

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        // Without its own key it would share the position of the page.
        key: const PageStorageKey<String>('folders'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: side),
        child: EvenHeight(
          child: Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final FolderSummary folder in folders)
                KeyedSubtree(
                  // One that is held stays the same if a sync moves it.
                  key: ValueKey<String>(folder.folder.id),
                  child: _FolderCard(
                      folder: folder.folder,
                      status: isForCare ? _due(folder) : folder.status,
                      onTap: () => onOpen(folder.folder)),
                ),
              if (onAdd case final VoidCallback onAdd)
                _AddFolder(onTap: onAdd),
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

/// A folder with its name at the left and the picture of its emoji at the right.
class _FolderCard extends StatelessWidget {
  const _FolderCard(
      {required this.folder, required this.status, required this.onTap});

  final Folder folder;

  /// The one thing to know of what is in it.
  final String status;
  final VoidCallback onTap;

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
      label: 'Folder ${folder.name}, $status',
      onTap: onTap,
      child: CustomPaint(
        painter: _FolderPainter(folderColor(context, folder.color)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              // As wide as a long name needs, but not much wider than others.
              constraints: BoxConstraints(
                  minWidth: 112,
                  maxWidth: math.min(168 * math.max(1, textScaleOf(context)),
                      math.max(168, MediaQuery.sizeOf(context).width - 72)),
                  minHeight: 58),
              padding: const EdgeInsets.fromLTRB(11, 13, 6, 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 4,
                children: <Widget>[
                  Flexible(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(folder.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: words(14, FontWeight.w600)),
                        Text(status,
                            style: words(12.5, FontWeight.w400)),
                      ],
                    ),
                  ),
                  QuietEmoji(folder.emoji, size: 25, isOnColour: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back with a tab, and the front with fine waves.
class _FolderPainter extends CustomPainter {
  const _FolderPainter(this.color, {this.isLarge = false});

  final Color color;
  final bool isLarge;

  @override
  void paint(Canvas canvas, Size size) {
    final double tab = isLarge ? 14 : 8;
    final Radius radius = Radius.circular(isLarge ? 22 : 14);
    final double w = size.width;
    final Paint back = Paint()..color = Color.lerp(color, Colors.black, 0.24)!;
    final RRect front =
        RRect.fromLTRBR(0, tab + (isLarge ? 9 : 0), w, size.height, radius);
    canvas
      ..drawRRect(
          RRect.fromLTRBR(0, 0, math.min(w * 0.42, 150), size.height, radius),
          back)
      ..drawRRect(RRect.fromLTRBR(0, tab, w, size.height, radius), back)
      ..drawRRect(front, Paint()..color = color)
      ..save()
      ..clipRRect(front);
    WavePainter.drawWaves(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FolderPainter old) =>
      old.color != color || old.isLarge != isLarge;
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
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.fromLTRB(9, 13, 13, 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: <Widget>[
                  Icon(Icons.add_rounded, size: 21, color: style.ink),
                  Text(newFolderLabel,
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
    final TextStyle name = LookStyle.of(context).heading(
        textStyle:
            const TextStyle(fontSize: 26, height: 1.2, color: Colors.white));
    final bool isLow = MediaQuery.sizeOf(context).height < 480;
    return SafeArea(
      bottom: false,
      child: LookWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(children: <Widget>[
                RoundGround(child: back),
                const Spacer(),
                for (final Widget action in actions)
                  RoundGround(child: action),
              ]),
              const SizedBox(height: 4),
              CustomPaint(
                painter: _FolderPainter(
                  folderColor(context, folder.folder.color),
                  isLarge: true,
                ),
                child: Container(
                  constraints: BoxConstraints(minHeight: isLow ? 104 : 172),
                  padding: EdgeInsets.fromLTRB(20, isLow ? 32 : 40, 20, 16),
                  child: LayoutBuilder(
                    builder: (_, BoxConstraints box) {
                      // Smaller where the words need the room.
                      final Widget picture = QuietEmoji(folder.folder.emoji,
                          size: isLow || isTight(context) ? 50 : 92,
                          isOnColour: true);
                      final double beside = box.maxWidth -
                          12 -
                          (isLow || isTight(context) ? 50 : 92) * 1.2;
                      return _longestWord(context, name) <= beside
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              spacing: 12,
                              children: <Widget>[
                                Expanded(child: _words(context, name)),
                                picture,
                              ],
                            )
                          // Above them, rather than tearing a word apart.
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 6,
                              children: <Widget>[
                                Align(
                                    alignment: Alignment.centerRight,
                                    child: picture),
                                _words(context, name),
                              ],
                            );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context, TextStyle name) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(folder.folder.name,
                textScaler: quietScaler(context, 26, 34), style: name),
          ),
          Text(folder.details,
              style: LookStyle.of(context).body(
                  textStyle: const TextStyle(
                      fontSize: 15, height: 1.35, color: Colors.white))),
        ],
      );

  double _longestWord(BuildContext context, TextStyle style) {
    double longest = 0;
    for (final String word in folder.folder.name.split(' ')) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: Directionality.of(context),
        textScaler: quietScaler(context, 26, 34),
      )..layout();
      longest = math.max(longest, painter.width);
      painter.dispose();
    }
    return longest;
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
