import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../folders/models/folder.dart';
import '../../folders/providers/folder_summaries_provider.dart';
import '../look_views.dart';
import 'look_parts.dart';

/// [color] of a folder where white text stands on it: it can be read, and the
/// folder can be told from the page.
Color folderColor(BuildContext context, int color) => readableOn(Colors.white,
    readableOn(LookStyle.of(context).ground, Color(color | 0xFF000000)),
    contrast: 4.5);

/// How wide the name of a folder in a row may get before it is cut off.
double folderNameWidth(BuildContext context) => math.min(
    170 * math.max(1, textScaleOf(context)),
    MediaQuery.sizeOf(context).width * 0.6);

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
          readableOn(style.card, Color(folder.color | 0xFF000000)),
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

/// Folders side by side, with a last small one that adds another. As high as
/// the highest.
class FolderRow extends StatelessWidget {
  const FolderRow({
    super.key,
    required this.folders,
    required this.actions,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
    this.spacing = 10,
    this.card,
    this.add,
  });

  final List<FolderSummary> folders;
  final LookActions actions;

  /// Around the folders, inside the part that scrolls.
  final EdgeInsets padding;
  final double spacing;

  /// How the look draws a folder, if not as a plain card.
  final Widget Function(FolderSummary folder, VoidCallback onTap)? card;
  final Widget Function(VoidCallback onTap)? add;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        // Without its own key it would share the position of the page.
        key: const PageStorageKey<String>('folders'),
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: IntrinsicHeight(
          child: Row(
            spacing: spacing,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final FolderSummary folder in folders)
                KeyedSubtree(
                  // One that is held stays the same if a sync moves it.
                  key: ValueKey<String>(folder.folder.id),
                  child: card?.call(
                          folder, () => actions.openFolder(folder.folder)) ??
                      _FolderCard(
                          folder: folder,
                          onTap: () => actions.openFolder(folder.folder)),
                ),
              add?.call(actions.addFolder) ??
                  _AddCard(onTap: actions.addFolder),
            ],
          ),
        ),
      );
}

/// Name and status of a folder in a row. Screen readers hear them from
/// [FolderButton].
class FolderWords extends StatelessWidget {
  const FolderWords(
    this.folder, {
    super.key,
    required this.name,
    required this.status,
    this.spacing = 1,
  });

  final FolderSummary folder;
  final TextStyle name;
  final TextStyle status;
  final double spacing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: folderNameWidth(context)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: spacing,
          children: <Widget>[
            Text(folder.folder.name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: name),
            Text(folder.status, style: status),
          ],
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

class _FolderCard extends StatelessWidget {
  const _FolderCard({required this.folder, required this.onTap});

  final FolderSummary folder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return FolderButton(
      label: folder.spoken,
      onTap: onTap,
      child: _Card(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
          child: Row(
            spacing: 9,
            children: <Widget>[
              FolderPicture(folder.folder),
              FolderWords(
                folder,
                name: style.body(
                    textStyle: TextStyle(
                        fontSize: 15,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: style.ink)),
                status: style.body(
                    textStyle: TextStyle(
                        fontSize: 13, height: 1.25, color: style.dim)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddCard extends StatelessWidget {
  const _AddCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FolderButton(
        label: newFolderLabel,
        onTap: onTap,
        child: _Card(
          onTap: onTap,
          child: SizedBox(
            width: 52,
            child: Icon(Icons.add_rounded, color: LookStyle.of(context).dim),
          ),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    return Material(
      color: style.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: style.edge,
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: child,
        ),
      ),
    );
  }
}

/// The page of a folder begins with the folder itself, in its colour.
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
    final Widget emoji = ExcludeSemantics(
      child: Container(
        width: 62,
        height: 62,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: style.card, borderRadius: BorderRadius.circular(18)),
        child: Text(folder.folder.emoji,
            textScaler: TextScaler.noScaling,
            style: const TextStyle(fontSize: 34, height: 1.2)),
      ),
    );
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(folder.folder.name,
              style: style.heading(
                  textStyle: const TextStyle(
                      fontSize: 26, height: 1.15, color: Colors.white))),
        ),
        Text(folder.details,
            style: style.body(
                textStyle: const TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: Colors.white))),
      ],
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(children: <Widget>[back, const Spacer(), ...actions]),
            const SizedBox(height: 6),
            CustomPaint(
              painter: _FrontPainter(folderColor(context, folder.folder.color)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 34, 16, 18),
                child: isTight(context)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: <Widget>[emoji, words],
                      )
                    : Row(
                        spacing: 14,
                        children: <Widget>[Expanded(child: words), emoji],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A folder as wide as the page: its back with the tab, and its front.
class _FrontPainter extends CustomPainter {
  const _FrontPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint back = Paint()..color = Color.lerp(color, Colors.black, 0.24)!;
    RRect box(double left, double top, double right) => RRect.fromLTRBR(
        left, top, right, size.height, const Radius.circular(20));
    canvas
      ..drawRRect(box(0, 0, math.min(150, size.width * 0.4)), back)
      ..drawRRect(box(0, 12, size.width), back)
      ..drawRRect(box(0, 20, size.width), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FrontPainter old) => old.color != color;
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
        padding: const EdgeInsets.fromLTRB(8, 4, 20, 14),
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

/// Refuses the offer of a folder for good.
class RefuseButton extends StatelessWidget {
  const RefuseButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'No, thanks',
        icon: const Icon(Icons.close_rounded, size: 20),
        color: LookStyle.of(context).dim,
        onPressed: onPressed,
      );
}
