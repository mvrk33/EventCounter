import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../looks/look_views.dart';
import 'release_notes.dart';

/// How much of the card can stay in place while the rest scrolls.
enum _Fit {
  /// Only the text in the middle scrolls.
  roomy,

  /// Everything above the buttons scrolls, as on a phone held sideways.
  short,

  /// Everything scrolls, and the buttons come before the text, so that nobody
  /// has to scroll through long notes to reach them.
  tight,
}

/// The card for everything about updates. What it says at the top and in the
/// middle stays where it is; the [lower] part changes with every [step].
class UpdateCard extends StatefulWidget {
  const UpdateCard({
    super.key,
    this.state,
    this.isProblem = false,
    required this.title,
    this.detail,
    this.text,
    this.footnote,
    required this.lower,
    this.lowerHeight = 0,
    this.step,
  });

  /// What is going on, for example "Downloading".
  final String? state;
  final bool isProblem;
  final String title;

  /// A quiet line below the title.
  final String? detail;

  /// Between two lines, and scrolls by itself if it is long.
  final Widget? text;

  /// A quiet line below [text].
  final String? footnote;

  /// Gets whether there is little height, so that it should be as low as
  /// possible.
  final Widget Function(bool isLow) lower;

  /// The least height of [lower] if there is room for it, so that the card
  /// keeps its size from one step to the next.
  final double lowerHeight;
  final Object? step;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  final ScrollController _scroll = ScrollController();
  _Fit _fit = _Fit.roomy;
  double _side = 24;

  @override
  void didUpdateWidget(UpdateCard old) {
    super.didUpdateWidget(old);
    if (widget.step == old.step) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Back to the top, where something new is shown. Otherwise only the notes
      // scroll, and stay where the user reads.
      if (_fit != _Fit.roomy && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final LookStyle? style = Theme.of(context).extension<LookStyle>();
    final Widget content = LayoutBuilder(builder: _content);
    final BorderRadius? corners =
        style == null ? null : BorderRadius.circular(style.cardRadius);
    final Size screen = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
          horizontal: 16, vertical: screen.height < 480 ? 10 : 24),
      constraints: const BoxConstraints(maxWidth: 380, maxHeight: 640),
      // The look draws its own card, some with an outline and a shadow.
      backgroundColor: style == null ? null : Colors.transparent,
      clipBehavior: style == null ? Clip.antiAlias : null,
      shape: corners == null
          ? null
          : RoundedRectangleBorder(borderRadius: corners),
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: style == null
            ? content
            : DecoratedBox(
                decoration: style.floatingBox,
                child: ClipRRect(
                  borderRadius: corners!,
                  child: Padding(
                    padding: EdgeInsets.all(style.outline == BorderSide.none
                        ? 1
                        : style.outline.width),
                    child: content,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _content(BuildContext context, BoxConstraints box) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    _fit = box.maxHeight >= 320 + 220 * scale
        ? _Fit.roomy
        : box.maxHeight >= 300 * scale - 20
            ? _Fit.short
            : _Fit.tight;
    _side = box.maxWidth < 320 ? 20 : 24;
    final bool isLow = _fit == _Fit.short && box.maxHeight < 400;
    final Widget line =
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant);
    final Widget? text = widget.text == null
        ? null
        : Padding(
            padding: EdgeInsets.symmetric(
                horizontal: _side, vertical: isLow ? 12 : 16),
            child: widget.text,
          );
    final Widget header = _header(context, box, scale);
    final Widget? footnote = widget.footnote == null
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(_side, 12, _side, 0),
            child: _Quiet(widget.footnote!, size: 13),
          );
    final Widget lower = Padding(
      padding: isLow
          ? EdgeInsets.fromLTRB(_side, 12, _side, 6)
          : EdgeInsets.fromLTRB(_side, 16, _side, 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            minHeight: _fit == _Fit.roomy ? widget.lowerHeight : 0),
        child: widget.lower(isLow),
      ),
    );
    return switch (_fit) {
      _Fit.roomy => _column(<Widget>[
          header,
          if (text != null) ...<Widget>[
            line,
            Flexible(child: _scrolling(text)),
            line,
          ],
          if (footnote != null) footnote,
          lower,
        ]),
      _Fit.short => _column(<Widget>[
          Flexible(
            child: _scrolling(_column(<Widget>[
              header,
              if (text != null) ...<Widget>[line, text],
              if (footnote != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: footnote,
                ),
            ])),
          ),
          line,
          // Always enough left above it to read.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.75),
            child: SingleChildScrollView(primary: false, child: lower),
          ),
        ]),
      _Fit.tight => _scrolling(_column(<Widget>[
          header,
          lower,
          if (text != null) ...<Widget>[line, text],
          if (footnote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: footnote,
            ),
        ])),
    };
  }

  static Widget _column(List<Widget> children) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );

  Widget _scrolling(Widget child) => RawScrollbar(
        controller: _scroll,
        // Says that there is more.
        thumbVisibility: true,
        interactive: false,
        thickness: 4,
        radius: const Radius.circular(2),
        crossAxisMargin: 4,
        // Not in the round corner of the card.
        mainAxisMargin: _fit == _Fit.roomy ? 6 : 18,
        thumbColor: Theme.of(context)
            .colorScheme
            .onSurfaceVariant
            .withValues(alpha: 0.5),
        child: SingleChildScrollView(controller: _scroll, child: child),
      );

  Widget _header(BuildContext context, BoxConstraints box, double scale) {
    final ThemeData theme = Theme.of(context);
    final LookStyle? style = theme.extension<LookStyle>();
    // Beside each other if there is little height but enough width.
    final bool isRow =
        _fit != _Fit.roomy && box.maxWidth - 2 * _side >= 290 * scale;
    final bool isSmall = isRow || box.maxHeight < 600;
    final TextAlign align = isRow ? TextAlign.start : TextAlign.center;
    final Widget words = _column(<Widget>[
      if (widget.state != null)
        Semantics(
          // Read aloud whenever it changes.
          liveRegion: true,
          child: Text(
            widget.state!,
            textAlign: align,
            style: theme.textTheme.labelLarge!.copyWith(
                color: widget.isProblem
                    ? theme.colorScheme.error
                    : style?.link ?? theme.colorScheme.primary),
          ),
        ),
      const SizedBox(height: 2),
      Semantics(
        header: true,
        namesRoute: true,
        child: Text(
          widget.title,
          textAlign: align,
          // It is large already.
          textScaler:
              MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
          style: theme.textTheme.titleLarge!
              .copyWith(fontSize: isRow ? 20 : 24, height: 1.25),
        ),
      ),
      if (widget.detail != null) ...<Widget>[
        const SizedBox(height: 4),
        _Quiet(widget.detail!, align: align),
      ],
    ]);
    return Padding(
      padding: isRow
          ? EdgeInsets.symmetric(horizontal: _side, vertical: 12)
          : EdgeInsets.fromLTRB(
              _side, isSmall ? 16 : 24, _side, isSmall ? 14 : 18),
      child: isRow
          ? Row(children: <Widget>[
              const _AppIcon(size: 56),
              const SizedBox(width: 14),
              Expanded(child: words),
            ])
          : _column(<Widget>[
              if (_fit != _Fit.tight) ...<Widget>[
                Center(child: _AppIcon(size: isSmall ? 60 : 72)),
                SizedBox(height: isSmall ? 10 : 14),
              ],
              words,
            ]),
    );
  }
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text, {this.align = TextAlign.center, this.size = 14});

  final double size;
  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: align,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontSize: size,
            height: 1.35,
            color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
}

/// As on the home screen of the phone.
class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.25),
        child: SizedBox.square(
          dimension: size,
          child: ColoredBox(
            color: const Color(0xFF1E2A78),
            // The drawing has an empty edge and is not in its middle.
            child: Transform.translate(
              offset: Offset(0, size * 0.074),
              child: Transform.scale(
                scale: 1.12,
                child: Image.asset(AppConstants.logoAssetPath,
                    excludeFromSemantics: true,
                    filterQuality: FilterQuality.medium),
              ),
            ),
          ),
        ),
      );
}

/// The notes of a release.
class ReleaseNotes extends StatelessWidget {
  const ReleaseNotes(this.blocks, {super.key});

  final List<NoteBlock> blocks;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (int i, NoteBlock block) in blocks.indexed)
            Padding(
              padding: EdgeInsets.only(
                  top: i == 0
                      ? 0
                      : block.kind == NoteKind.heading
                          ? 18
                          : 7),
              child: _block(context, block),
            ),
        ],
      );

  Widget _block(BuildContext context, NoteBlock block) {
    final ThemeData theme = Theme.of(context);
    final TextStyle plain =
        theme.textTheme.bodyMedium!.copyWith(fontSize: 15, height: 1.42);
    // A font for each weight: a weight that is only set would be imitated.
    final TextStyle bold =
        theme.textTheme.labelLarge!.copyWith(fontSize: 15, height: 1.42);
    if (block.kind == NoteKind.heading) {
      return Semantics(
        header: true,
        child: Text(block.text, style: bold.copyWith(fontSize: 16)),
      );
    }
    final Widget text = Text.rich(
      TextSpan(children: <InlineSpan>[
        for (final NoteSpan span in block.spans)
          TextSpan(
            text: span.text,
            style: span.isCode
                ? plain.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 14,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest)
                : span.isBold
                    ? bold
                    : null,
          ),
      ]),
      style: plain,
    );
    if (block.kind == NoteKind.paragraph) return text;
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: 16.0 * block.depth),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ConstrainedBox(
              constraints: block.marker == null
                  ? BoxConstraints.tightFor(width: scaler.scale(15))
                  : BoxConstraints(minWidth: scaler.scale(24)),
              // Drawn, as the dots of the fonts differ a lot.
              child: block.marker == null
                  ? Container(
                      height: scaler.scale(15 * 1.42),
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        width: scaler.scale(5),
                        height: scaler.scale(5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : Text('${block.marker} ', style: plain),
            ),
            Expanded(child: text),
          ],
        ),
      ),
    );
  }
}
